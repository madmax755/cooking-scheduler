#!/usr/bin/env python3
"""Simmer TestFlight signing, adapted from Fall Line.

Use the shared distribution identity and a supplied or managed App Store
profile. Cleanup removes local signing material from the runner.
"""

import argparse
import base64
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE = "com.maxkendall.simmer"
API_BASE = "https://api.appstoreconnect.apple.com"
TOKEN_LIFETIME = 600
RETRIES = 3


class Failure(Exception):
    """A message safe to show in the workflow log."""


def log(message):
    print(message, flush=True)


def warn(message):
    log(f"::warning::{message}")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _der_read(data, pos, tag):
    """Reads one DER element with the given tag at pos; returns (value, next)."""
    if pos >= len(data) or data[pos] != tag:
        raise ValueError(f"DER: expected tag 0x{tag:02x} at {pos}")
    pos += 1
    if pos >= len(data):
        raise ValueError("DER: truncated length")
    length = data[pos]
    pos += 1
    if length & 0x80:
        n = length & 0x7F
        if n == 0 or n > 4 or pos + n > len(data):
            raise ValueError("DER: bad long-form length")
        length = int.from_bytes(data[pos:pos + n], "big")
        pos += n
    if pos + length > len(data):
        raise ValueError("DER: element runs past the end")
    return data[pos:pos + length], pos + length


def der_to_raw_ecdsa(der, size=32):
    """ECDSA-Sig-Value ::= SEQUENCE { r INTEGER, s INTEGER } -> r || s."""
    seq, end = _der_read(der, 0, 0x30)
    if end != len(der):
        raise ValueError("DER: trailing bytes after the signature")
    r, pos = _der_read(seq, 0, 0x02)
    s, pos = _der_read(seq, pos, 0x02)
    if pos != len(seq):
        raise ValueError("DER: trailing bytes in the signature sequence")
    out = b""
    for part in (r, s):
        part = part.lstrip(b"\x00")
        if len(part) > size:
            raise ValueError("DER: integer longer than the curve size")
        out += part.rjust(size, b"\x00")
    return out


def make_jwt(key_id, issuer_id, key_path, openssl="openssl", now=None):
    now = int(time.time() if now is None else now)
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {"iss": issuer_id, "iat": now, "exp": now + TOKEN_LIFETIME,
               "aud": "appstoreconnect-v1"}
    signing_input = (b64url(json.dumps(header, separators=(",", ":")).encode())
                     + "." + b64url(json.dumps(payload, separators=(",", ":")).encode()))
    proc = subprocess.run([openssl, "dgst", "-sha256", "-sign", key_path],
                          input=signing_input.encode(), capture_output=True)
    if proc.returncode != 0:
        raise Failure("openssl could not sign the API token with the .p8 key "
                      f"(exit {proc.returncode}). Is it an EC P-256 private key?")
    raw = der_to_raw_ecdsa(proc.stdout)
    return signing_input + "." + b64url(raw)


# ------------------------------------------------------------ REST API client


class Api:
    def __init__(self, key_id, issuer_id, key_path, openssl):
        self.key_id, self.issuer_id, self.key_path = key_id, issuer_id, key_path
        self.openssl = openssl
        self._token, self._token_time = None, 0.0

    def _auth(self):
        if self._token is None or time.time() - self._token_time > TOKEN_LIFETIME / 2:
            self._token = make_jwt(self.key_id, self.issuer_id, self.key_path, self.openssl)
            self._token_time = time.time()
        return "Bearer " + self._token

    def request(self, method, path, query=None, body=None):
        url = path if path.startswith("http") else API_BASE + path
        if not url.startswith(API_BASE + "/v1/"):
            raise Failure("Unexpected App Store Connect URL.")
        if query:
            url += "?" + urllib.parse.urlencode(query)
        data = json.dumps(body).encode() if body is not None else None
        what = f"{method} {urllib.parse.urlsplit(url).path}"
        for attempt in range(1, RETRIES + 1):
            req = urllib.request.Request(url, data=data, method=method)
            req.add_unredirected_header("Authorization", self._auth())
            req.add_header("Accept", "application/json")
            if data is not None:
                req.add_header("Content-Type", "application/json")
            retry_reason = None
            try:
                with urllib.request.urlopen(req, timeout=60) as resp:
                    raw = resp.read()
                    return json.loads(raw) if raw.strip() else {}
            except urllib.error.HTTPError as e:
                status = e.code
                try:
                    payload = json.loads(e.read() or b"{}")
                except (ValueError, OSError):
                    payload = {}
                errors = describe_errors(payload)
                if method == 'GET' and (status >= 500 or status == 429) and attempt < RETRIES:
                    retry_reason = f"HTTP {status}{errors}"
                else:
                    raise Failure(f"{what} failed: HTTP {status}{errors}")
            except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
                reason = getattr(e, "reason", e)
                if method == 'GET' and attempt < RETRIES:
                    retry_reason = f"network error: {reason}"
                else:
                    raise Failure(f"{what} failed: network error: {reason}")
            delay = 5 * 2 ** (attempt - 1)
            log(f"{what}: {retry_reason}; retrying in {delay}s ({attempt}/{RETRIES - 1})")
            time.sleep(delay)
        raise AssertionError("unreachable")

    def get_all(self, path, query):
        items, url, q = [], path, dict(query, limit=200)
        while url:
            page = self.request("GET", url, q)
            items.extend(page.get("data") or [])
            url, q = (page.get("links") or {}).get("next"), None
        return items


def describe_errors(payload):
    errors = payload.get("errors") if isinstance(payload, dict) else None
    if not errors:
        return ""
    parts = []
    for err in errors:
        bits = [str(err.get(k)) for k in ("code", "title", "detail") if err.get(k)]
        parts.append(" / ".join(bits))
    return ": " + "; ".join(parts)


def command(*argv):
    # Never include tool arguments or stderr containing credentials in the log.
    result = subprocess.run(argv, capture_output=True)
    if result.returncode:
        raise Failure(f"{argv[0]} {argv[1]} failed (exit {result.returncode}).")
    return result.stdout


def connect():
    return Api(os.environ["APP_STORE_CONNECT_KEY_ID"].strip(),
               os.environ["APP_STORE_CONNECT_ISSUER_ID"].strip(),
               os.environ["KEY_PATH"], "openssl")


def run_dir():
    run = os.environ["GITHUB_RUN_ID"]
    attempt = os.environ["GITHUB_RUN_ATTEMPT"]
    if not run.isdigit() or not attempt.isdigit():
        raise Failure("Expected a GitHub Actions run and attempt number.")
    return Path(os.environ["RUNNER_TEMP"]).resolve() / f"simmer-signing-{run}-{attempt}"


def register(work, key, value):
    # Persist each resource immediately so cleanup can handle partial setup.
    (work / key).write_text(value, encoding="utf-8")


def decode(value):
    return base64.b64decode("".join(value.split()), validate=True)


def distribution_certificate_id(api, p12_path):
    configured_id = os.getenv("IOS_DISTRIBUTION_CERT_ID", "").strip()
    if configured_id:
        return configured_id

    certificate = command("openssl", "pkcs12", "-in", p12_path, "-clcerts",
                          "-nokeys", "-passin", "env:IOS_DISTRIBUTION_P12_PASSWORD")
    result = subprocess.run(["openssl", "x509", "-noout", "-serial"],
                            input=certificate, capture_output=True)
    prefix, separator, serial = result.stdout.decode().strip().partition("=")
    if result.returncode or prefix.lower() != "serial" or not separator:
        raise Failure("Could not read the distribution certificate serial number from the P12.")
    serial_number = int(serial, 16)

    certificates = api.get_all("/v1/certificates", {"filter[certificateType]": "DISTRIBUTION"})
    for certificate in certificates:
        candidate = certificate["attributes"].get("serialNumber")
        if candidate and int(candidate, 16) == serial_number:
            return certificate["id"]
    raise Failure("The shared P12 certificate was not found in App Store Connect.")


def app_store_profile(api, profile_name, certificate_id):
    bundles = api.get_all("/v1/bundleIds", {"filter[identifier]": BUNDLE})
    bundle = next((b for b in bundles if b["attributes"]["identifier"] == BUNDLE
                   and b["attributes"]["platform"] in ("IOS", "UNIVERSAL")), None)
    if not bundle:
        raise Failure(f"Register the app ID {BUNDLE} before running TestFlight.")

    profiles = api.get_all("/v1/profiles", {
        "filter[profileType]": "IOS_APP_STORE",
        "filter[profileState]": "ACTIVE",
        "include": "bundleId,certificates",
    })
    cutoff = datetime.now(timezone.utc) + timedelta(days=7)
    for profile in profiles:
        relationships = profile["relationships"]
        if relationships["bundleId"].get("data", {}).get("id") != bundle["id"]:
            continue
        certificates = relationships["certificates"].get("data", [])
        if not any(cert["id"] == certificate_id for cert in certificates):
            continue
        attributes = profile["attributes"]
        expires = datetime.fromisoformat(attributes["expirationDate"].replace("Z", "+00:00"))
        if expires > cutoff:
            log(f"Reusing an App Store provisioning profile for {BUNDLE}.")
            return decode(attributes["profileContent"])

    log(f"Creating an App Store provisioning profile for {BUNDLE}.")
    profile = api.request("POST", "/v1/profiles", body={"data": {
        "type": "profiles",
        "attributes": {"name": profile_name, "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
            "certificates": {"data": [{"type": "certificates", "id": certificate_id}]},
        },
    }})["data"]
    return decode(profile["attributes"]["profileContent"])


def credentials(work):
    p12 = os.getenv("IOS_DISTRIBUTION_P12_BASE64")
    password = os.getenv("IOS_DISTRIBUTION_P12_PASSWORD")
    if not p12 or not p12.strip():
        raise Failure("Set the IOS_DISTRIBUTION_P12_BASE64 GitHub Actions secret.")
    if not password:
        raise Failure("Set the IOS_DISTRIBUTION_P12_PASSWORD GitHub Actions secret.")

    p12_path = work / "signing.p12"
    p12_path.write_bytes(decode(p12))
    profile = os.getenv("IOS_PROVISIONING_PROFILE_BASE64")
    if profile:
        log("Using the supplied App Store provisioning profile.")
        return password, decode(profile)

    api = connect()
    certificate_id = distribution_certificate_id(api, p12_path)
    return password, app_store_profile(api, work.name, certificate_id)


def install_identity(work, password, profile):
    keychain = work / "signing.keychain-db"
    secret = secrets.token_urlsafe(32)
    existing = [line.strip().strip('"') for line in
                command("security", "list-keychains", "-d", "user").decode().splitlines()]
    command("security", "create-keychain", "-p", secret, keychain)
    command("security", "set-keychain-settings", "-lut", "3600", keychain)
    command("security", "unlock-keychain", "-p", secret, keychain)
    command("security", "list-keychains", "-d", "user", "-s", keychain, *existing)
    command("security", "import", work / "signing.p12", "-k", keychain, "-f", "pkcs12",
            "-P", password, "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    command("security", "set-key-partition-list", "-S", "apple-tool:,apple:", "-s",
            "-k", secret, keychain)

    # Xcode identifies signing identities by the certificate's SHA-1 fingerprint.
    permitted = {hashlib.sha1(cert).hexdigest().upper() for cert in profile["DeveloperCertificates"]}
    listing = command("security", "find-identity", "-v", "-p", "codesigning", keychain)
    for fingerprint, name in re.findall(r'([0-9A-F]{40}) "([^"]+)"', listing.decode()):
        if fingerprint in permitted:
            return fingerprint, name
    raise Failure("The provisioning profile does not match a valid signing identity.")


def setup(work):
    work.mkdir(mode=0o700)
    register(work, "bundle-id", BUNDLE)
    password, content = credentials(work)
    source = work / "profile.mobileprovision"
    source.write_bytes(content)
    profile = plistlib.loads(command("security", "cms", "-D", "-i", source))
    entitlements = profile["Entitlements"]
    team = os.environ["APPLE_TEAM_ID"].strip()
    if (entitlements.get("application-identifier") != f"{team}.{BUNDLE}"
            or entitlements.get("get-task-allow") or profile.get("ProvisionedDevices")
            or profile.get("ProvisionsAllDevices")):
        raise Failure("Expected an App Store profile for Simmer and the configured Apple team.")
    uuid = profile["UUID"]
    if not re.fullmatch(r"[a-fA-F0-9-]{36}", uuid):
        raise Failure("Invalid provisioning profile UUID.")
    fingerprint, name = install_identity(work, password, profile)
    destination = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
    destination.mkdir(parents=True, exist_ok=True)
    target = destination / f"{uuid}.mobileprovision"
    if not target.exists():
        with target.open("xb") as f:
            f.write(content)
        register(work, "installed-uuid", uuid)
    elif target.read_bytes() != content:
        raise Failure("A different provisioning profile already exists at the destination.")

    outputs = {"signing_identity": name, "signing_sha1": fingerprint,
               "profile_name": profile["Name"], "profile_uuid": uuid,
               "keychain": str(work / "signing.keychain-db")}
    with open(os.environ["GITHUB_OUTPUT"], "a") as f:
        for key, value in outputs.items():
            if value.splitlines() != [value]:
                raise Failure("Invalid signing metadata.")
            print(f"{key}={value}", file=f)


def cleanup(work):
    marker = work / "bundle-id"
    if work.is_symlink() or not marker.is_file() or marker.read_text() != BUNDLE:
        return
    if (work / "installed-uuid").exists():
        uuid = (work / "installed-uuid").read_text()
        if re.fullmatch(r"[a-fA-F0-9-]{36}", uuid):
            target = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles" / f"{uuid}.mobileprovision"
            if target.exists() and target.read_bytes() == (work / "profile.mobileprovision").read_bytes():
                target.unlink()
    keychain = work / "signing.keychain-db"
    if keychain.exists():
        subprocess.run(["security", "delete-keychain", keychain], check=False)
    shutil.rmtree(work)


def build_status(args):
    """Report App Store Connect's processing state of an uploaded build."""
    api = connect()
    apps = [a for a in api.get_all("/v1/apps", {"filter[bundleId]": BUNDLE})
            if a["attributes"].get("bundleId") == BUNDLE]
    if not apps:
        warn(f"No App Store Connect app with bundle id {BUNDLE}")
        return 0
    app_id = apps[0]["id"]
    deadline = time.time() + args.wait
    while True:
        builds = api.get_all("/v1/builds", {"filter[app]": app_id,
                                            "filter[version]": args.build_number})
        if builds:
            a = builds[0]["attributes"]
            log(f"App Store Connect build {args.build_number}: processingState={a.get('processingState')} "
                f"expired={a.get('expired')} uploadedDate={a.get('uploadedDate')} (app id {app_id})")
            if a.get("processingState") != "PROCESSING":
                return 0
        else:
            log(f"App Store Connect does not list build {args.build_number} yet (app id {app_id})")
        if time.time() >= deadline:
            return 0
        time.sleep(30)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["setup", "cleanup", "build-status"])
    parser.add_argument("--build-number", default=os.getenv("BUILD_NUMBER"))
    parser.add_argument("--wait", type=int, default=int(os.getenv("WAIT_SECONDS") or 0))
    args = parser.parse_args()
    if os.getenv("BUNDLE_ID", BUNDLE) != BUNDLE:
        raise Failure(f"Only {BUNDLE} is supported.")
    os.umask(0o077)
    if args.command == "cleanup":
        cleanup(run_dir())
    elif args.command == "setup":
        setup(run_dir())
    elif args.build_number:
        return build_status(args)
    else:
        raise Failure("Enter a build number to check.")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (Failure, OSError, ValueError, KeyError) as error:
        sys.exit(f"::error::Signing failed: {error}")
