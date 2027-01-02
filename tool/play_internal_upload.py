"""Publish Simmer's signed AAB to Google Play internal testing."""

from __future__ import annotations

import base64
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode, urlsplit
from urllib.request import Request, urlopen

PACKAGE = "com.maxkendall.simmer"
TRACK = "internal"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
TOKEN_URL = "https://oauth2.googleapis.com/token"
PLAY_HOST = "https://androidpublisher.googleapis.com"
EDIT_PATH = f"/androidpublisher/v3/applications/{PACKAGE}/edits"
REVIEW_FLAG = "changesNotSentForReview"


class Failure(Exception):
    """An error safe to include in workflow logs."""


class RequestFailure(Failure):
    def __init__(self, message: str, *, needs_review_flag: bool) -> None:
        super().__init__(message)
        self.needs_review_flag = needs_review_flag


def b64url(data: bytes) -> bytes:
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def load_account(raw: str) -> tuple[str, str]:
    if not raw.strip():
        raise Failure("Set the PLAY_SERVICE_ACCOUNT_JSON repository secret.")
    try:
        account = json.loads(raw)
    except ValueError:
        raise Failure("PLAY_SERVICE_ACCOUNT_JSON is not valid JSON.") from None
    if not isinstance(account, dict) or account.get("type") != "service_account":
        raise Failure("PLAY_SERVICE_ACCOUNT_JSON must contain a service account key.")
    email, key = account.get("client_email"), account.get("private_key")
    if not all(isinstance(value, str) and value.strip() for value in (email, key)):
        raise Failure(
            "The Play service account key needs client_email and private_key."
        )
    return email, key


def make_jwt(email: str, private_key: str) -> str:
    issued = int(time.time())
    header = {"alg": "RS256", "typ": "JWT"}
    claims = {
        "iss": email,
        "scope": SCOPE,
        "aud": TOKEN_URL,
        "iat": issued,
        "exp": issued + 3600,
    }
    message = b".".join(b64url(json.dumps(part).encode()) for part in (header, claims))
    # NamedTemporaryFile is owner-only and cleans up on exit, including sign failures.
    with tempfile.NamedTemporaryFile(mode="w") as key_file:
        key_file.write(private_key)
        key_file.flush()
        signed = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", key_file.name],
            input=message,
            capture_output=True,
            check=False,
        )
    if signed.returncode:
        raise Failure("OpenSSL could not sign the Play service account assertion.")
    return (message + b"." + b64url(signed.stdout)).decode("ascii")


def request_json(
    method: str,
    url: str,
    *,
    data: bytes | None = None,
    headers: dict[str, str] | None = None,
    timeout: int = 60,
) -> dict:
    request = Request(url, data=data, headers=headers or {}, method=method)
    operation = f"{method} {urlsplit(url).path}"
    try:
        with urlopen(request, timeout=timeout) as response:
            content = response.read()
            payload = json.loads(content) if content else {}
            if not isinstance(payload, dict):
                raise Failure(f"{operation} returned an invalid JSON object.")
            return payload
    except HTTPError as error:
        with error:
            needs_review_flag = (
                error.code == 400
                and url.startswith(PLAY_HOST)
                and url.endswith(":commit")
                and REVIEW_FLAG.encode() in error.read()
            )
        # Server error bodies can contain credential material.
        raise RequestFailure(
            f"{operation} returned HTTP {error.code}.",
            needs_review_flag=needs_review_flag,
        ) from None
    except (URLError, TimeoutError, OSError):
        raise Failure(f"{operation} failed due to a network error.") from None
    except ValueError:
        raise Failure(f"{operation} returned an invalid JSON object.") from None


def access_token(email: str, private_key: str) -> str:
    form = urlencode(
        {
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": make_jwt(email, private_key),
        }
    ).encode()
    response = request_json(
        "POST",
        TOKEN_URL,
        data=form,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
    )
    token = response.get("access_token")
    if not isinstance(token, str) or not token.strip():
        raise Failure(
            "Google did not return an access token for the Play service account."
        )
    return token


class PlayClient:
    def __init__(self, token: str) -> None:
        self.token = token

    def request(
        self,
        method: str,
        path: str,
        *,
        body: dict | bytes | None = None,
        timeout: int = 60,
    ) -> dict:
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
        }
        if isinstance(body, bytes):
            headers["Content-Type"] = "application/octet-stream"
        elif body is not None:
            body = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        return request_json(
            method, PLAY_HOST + path, data=body, headers=headers, timeout=timeout
        )


def upload_internal(client: PlayClient, aab: bytes, code: int, name: str) -> None:
    edit_id = client.request("POST", EDIT_PATH, body={}).get("id")
    if not isinstance(edit_id, str) or not edit_id:
        raise Failure("Play did not return an edit ID.")
    edit = f"{EDIT_PATH}/{quote(edit_id, safe='')}"
    try:
        bundles = client.request("GET", f"{edit}/bundles").get("bundles", [])
        tracks = client.request("GET", f"{edit}/tracks").get("tracks", [])
        apks = client.request("GET", f"{edit}/apks").get("apks", [])
        used_codes = {int(artifact["versionCode"]) for artifact in bundles + apks}
        used_codes.update(
            int(version)
            for track in tracks
            for release in track.get("releases", [])
            for version in release.get("versionCodes", [])
        )
        if code in used_codes:
            raise Failure(f"versionCode {code} already exists on Google Play.")
        latest_code = max(used_codes, default=0)
        if code <= latest_code:
            raise Failure(
                f"versionCode {code} must be higher than Google Play's {latest_code}."
            )

        uploaded = client.request(
            "POST", f"/upload{edit}/bundles?uploadType=media", body=aab, timeout=300
        )
        if uploaded.get("versionCode") != code:
            raise Failure(
                f"Play did not confirm that the uploaded bundle has versionCode {code}."
            )
        client.request(
            "PUT",
            f"{edit}/tracks/{TRACK}",
            body={
                "track": TRACK,
                "releases": [
                    {
                        "name": name,
                        "status": "completed",
                        "versionCodes": [str(code)],
                    }
                ],
            },
        )
        try:
            client.request("POST", f"{edit}:commit")
        except RequestFailure as error:
            if not error.needs_review_flag:
                raise
            client.request("POST", f"{edit}:commit?{REVIEW_FLAG}=true")
            print(
                "::warning::Play required committing without sending changes for "
                "review. Check the internal release in Play Console.",
                flush=True,
            )
    except Exception:
        try:
            client.request("DELETE", edit)
        except Failure as error:
            print(f"::warning::Could not discard the Play edit. {error}", flush=True)
        raise
    print(
        f"Committed Simmer {name} (versionCode {code}) as completed on Play internal.",
        flush=True,
    )


def main() -> None:
    email, key = load_account(os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", ""))
    try:
        path = Path(os.environ["AAB_PATH"])
        name = os.environ["VERSION_NAME"]
        code = int(os.environ["VERSION_CODE"])
    except (KeyError, ValueError):
        raise Failure("Set AAB_PATH, VERSION_NAME and a valid VERSION_CODE.") from None
    if not name or code < 1:
        raise Failure("Set a version name and a positive version code.")
    aab = path.read_bytes()
    if not aab:
        raise Failure("The signed bundle is empty.")
    token = access_token(email, key)
    upload_internal(PlayClient(token), aab, code, name)


if __name__ == "__main__":
    try:
        main()
    except Failure as error:
        sys.exit(f"::error::Play upload failed. {error}")
    except (OSError, ValueError, KeyError, TypeError):
        sys.exit(
            "::error::Play upload failed while reading the bundle or processing a response."
        )
