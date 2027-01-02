"""Exercise TestFlight credential and profile selection without Apple access."""

import os
from datetime import datetime, timedelta, timezone
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

import asc_dist_signing as signing


class SigningTest(unittest.TestCase):
    def test_p12_secrets_are_required_even_with_static_profile(self):
        environment = {
            "IOS_DISTRIBUTION_P12_BASE64": "cDEy",
            "IOS_DISTRIBUTION_P12_PASSWORD": "password",
            "IOS_PROVISIONING_PROFILE_BASE64": "cHJvZmlsZQ==",
        }
        for missing in ("IOS_DISTRIBUTION_P12_BASE64", "IOS_DISTRIBUTION_P12_PASSWORD"):
            with self.subTest(missing=missing), patch.dict(os.environ, environment, clear=True):
                del os.environ[missing]
                with self.assertRaisesRegex(signing.Failure, missing):
                    signing.credentials(Path("unused"))

    def test_static_profile_bypasses_app_store_connect(self):
        environment = {
            "IOS_DISTRIBUTION_P12_BASE64": "cDEy",
            "IOS_DISTRIBUTION_P12_PASSWORD": "password",
            "IOS_PROVISIONING_PROFILE_BASE64": "cHJvZmlsZQ==",
        }
        with tempfile.TemporaryDirectory() as directory, patch.dict(
            os.environ, environment, clear=True
        ), patch.object(signing, "connect") as connect:
            work = Path(directory)
            self.assertEqual(signing.credentials(work), ("password", b"profile"))
            self.assertEqual((work / "signing.p12").read_bytes(), b"p12")
            connect.assert_not_called()

    def test_certificate_lookup_matches_hex_serial(self):
        api = Mock()
        api.get_all.return_value = [
            {"id": "other", "attributes": {"serialNumber": "10"}},
            {"id": "shared", "attributes": {"serialNumber": "a1"}},
        ]
        with patch.dict(os.environ, {}, clear=True), patch.object(
            signing, "command", return_value=b"PEM"
        ), patch.object(
            signing.subprocess, "run",
            return_value=subprocess.CompletedProcess([], 0, stdout=b"serial=00A1\n"),
        ):
            self.assertEqual(signing.distribution_certificate_id(api, Path("signing.p12")), "shared")
        api.get_all.assert_called_once_with(
            "/v1/certificates", {"filter[certificateType]": "DISTRIBUTION"}
        )

    def test_configured_certificate_id_bypasses_lookup(self):
        api = Mock()
        with patch.dict(os.environ, {"IOS_DISTRIBUTION_CERT_ID": "shared"}, clear=True):
            self.assertEqual(signing.distribution_certificate_id(api, Path("unused")), "shared")
        api.get_all.assert_not_called()

    def test_reuses_only_matching_profile_with_enough_time_remaining(self):
        api = self.profile_api([
            self.profile(bundle="other"),
            self.profile(certificate="other"),
            self.profile(days=6),
            self.profile(),
        ])
        self.assertEqual(signing.app_store_profile(api, "run", "shared"), b"profile")
        api.request.assert_not_called()

    def test_creates_profile_with_shared_certificate_when_none_match(self):
        api = self.profile_api([self.profile(days=6)])
        api.request.return_value = {"data": self.profile()}
        self.assertEqual(signing.app_store_profile(api, "run", "shared"), b"profile")
        api.request.assert_called_once_with("POST", "/v1/profiles", body={"data": {
            "type": "profiles",
            "attributes": {"name": "run", "profileType": "IOS_APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": "app"}},
                "certificates": {"data": [{"type": "certificates", "id": "shared"}]},
            },
        }})

    def test_cleanup_ignores_remote_resource_markers(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(
            signing, "connect"
        ) as connect:
            work = Path(directory) / "signing"
            work.mkdir()
            (work / "bundle-id").write_text(signing.BUNDLE)
            (work / "cert-id").write_text("shared")
            (work / "profile-id").write_text("profile")
            signing.cleanup(work)
            self.assertFalse(work.exists())
            connect.assert_not_called()

    @staticmethod
    def profile_api(profiles):
        api = Mock()
        api.get_all.side_effect = [[
            {"id": "app", "attributes": {"identifier": signing.BUNDLE, "platform": "IOS"}},
        ], profiles]
        return api

    @staticmethod
    def profile(*, bundle="app", certificate="shared", days=8):
        return {
            "attributes": {
                "profileContent": "cHJvZmlsZQ==",
                "expirationDate": (datetime.now(timezone.utc) + timedelta(days=days)).isoformat(),
            },
            "relationships": {
                "bundleId": {"data": {"id": bundle}},
                "certificates": {"data": [{"id": certificate}]},
            },
        }


if __name__ == "__main__":
    unittest.main()
