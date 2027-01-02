"""Test the Play uploader without contacting Google."""

import io
import json
import os
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.parse import parse_qs

import play_internal_upload as play

EDIT = play.PLAY_HOST + play.EDIT_PATH + "/edit-1"
BUNDLE = (
    play.PLAY_HOST + "/upload" + play.EDIT_PATH + "/edit-1/bundles?uploadType=media"
)
INTERNAL_TRACK = EDIT + "/tracks/internal"


def response(payload):
    return io.BytesIO(json.dumps(payload).encode())


def http_error(url, code, body):
    return HTTPError(url, code, "test response", {}, io.BytesIO(body))


class UploadTest(unittest.TestCase):
    def setUp(self):
        self.client = play.PlayClient("fake-token")
        self.urlopen = self.enterContext(patch.object(play, "urlopen"))
        self.enterContext(patch("sys.stdout", new_callable=io.StringIO))

    def upload(self):
        play.upload_internal(self.client, b"signed-aab", 12003, "1.0.3")

    def responses_before_track_update(self, code=12003):
        return [
            response({"id": "edit-1"}),
            response({"bundles": [{"versionCode": 12002}]}),
            response({"apks": [{"versionCode": 12001}]}),
            response(
                {
                    "tracks": [
                        {
                            "track": "production",
                            "releases": [{"versionCodes": ["12002"]}],
                        }
                    ]
                }
            ),
            response({"versionCode": code}),
        ]

    def requests(self):
        return [call.args[0] for call in self.urlopen.call_args_list]

    def test_uploads_and_commits_only_the_internal_track(self):
        self.urlopen.side_effect = self.responses_before_track_update() + [
            response({}),
            response({}),
        ]
        self.upload()
        requests = self.requests()
        self.assertEqual(
            [(request.method, request.full_url) for request in requests],
            [
                ("POST", play.PLAY_HOST + play.EDIT_PATH),
                ("GET", EDIT + "/bundles"),
                ("GET", EDIT + "/tracks"),
                ("GET", EDIT + "/apks"),
                ("POST", BUNDLE),
                ("PUT", INTERNAL_TRACK),
                ("POST", EDIT + ":commit"),
            ],
        )
        self.assertTrue(
            all(
                request.get_header("Authorization") == "Bearer fake-token"
                for request in requests
            )
        )
        self.assertEqual(requests[4].data, b"signed-aab")
        self.assertEqual(
            requests[4].get_header("Content-type"), "application/octet-stream"
        )
        self.assertEqual(
            json.loads(requests[5].data),
            {
                "track": "internal",
                "releases": [
                    {
                        "name": "1.0.3",
                        "status": "completed",
                        "versionCodes": ["12003"],
                    }
                ],
            },
        )

    def test_rejects_reused_or_lower_codes_before_upload(self):
        for bundle_code, track_code, apk_code, reason in [
            (12003, 12002, 12001, "versionCode 12003 already exists"),
            (12002, 12003, 12001, "versionCode 12003 already exists"),
            (12002, 12002, 12003, "versionCode 12003 already exists"),
            (12002, 12004, 12001, "must be higher than Google Play's 12004"),
        ]:
            with self.subTest(bundle=bundle_code, track=track_code, apk=apk_code):
                self.urlopen.reset_mock()
                self.urlopen.side_effect = [
                    response({"id": "edit-1"}),
                    response({"bundles": [{"versionCode": bundle_code}]}),
                    response(
                        {
                            "tracks": [
                                {
                                    "track": "alpha",
                                    "releases": [{"versionCodes": [str(track_code)]}],
                                }
                            ]
                        }
                    ),
                    response({"apks": [{"versionCode": apk_code}]}),
                    response({}),
                ]
                with self.assertRaisesRegex(play.Failure, reason):
                    self.upload()
                self.assertEqual(
                    [request.method for request in self.requests()],
                    ["POST", "GET", "GET", "GET", "DELETE"],
                )

    def test_discards_edit_when_uploaded_code_is_wrong_or_missing(self):
        for code in (12004, None):
            with self.subTest(code=code):
                self.urlopen.reset_mock()
                self.urlopen.side_effect = self.responses_before_track_update(code) + [
                    response({})
                ]
                with self.assertRaisesRegex(play.Failure, "did not confirm"):
                    self.upload()
                self.assertEqual(self.requests()[-1].method, "DELETE")
                self.assertFalse(
                    any(request.method == "PUT" for request in self.requests())
                )

    def test_discards_edit_on_upload_failure(self):
        self.urlopen.side_effect = self.responses_before_track_update()[:-1] + [
            http_error(BUNDLE, 403, b"sensitive server response"),
            response({}),
        ]
        with self.assertRaisesRegex(play.Failure, r"HTTP 403\.$"):
            self.upload()
        self.assertEqual(self.requests()[-1].method, "DELETE")

    def test_discards_edit_on_commit_failure(self):
        self.urlopen.side_effect = self.responses_before_track_update() + [
            response({}),
            http_error(EDIT + ":commit", 500, b"unexpected failure"),
            response({}),
        ]
        with self.assertRaisesRegex(play.Failure, "HTTP 500"):
            self.upload()
        self.assertEqual(self.requests()[-1].method, "DELETE")
        self.assertEqual(self.requests()[-1].full_url, EDIT)

    def test_retries_commit_once_when_play_requires_review_flag(self):
        self.urlopen.side_effect = self.responses_before_track_update() + [
            response({}),
            http_error(
                EDIT + ":commit", 400, b"Please set changesNotSentForReview to true"
            ),
            response({}),
        ]
        self.upload()
        self.assertEqual(
            [request.full_url for request in self.requests()[-2:]],
            [EDIT + ":commit", EDIT + ":commit?changesNotSentForReview=true"],
        )


class AuthTest(unittest.TestCase):
    def test_missing_secret_fails_before_any_connection(self):
        for env in ({}, {"PLAY_SERVICE_ACCOUNT_JSON": "  \n"}):
            with (
                self.subTest(env=env),
                patch.dict(os.environ, env, clear=True),
                patch.object(play, "urlopen") as urlopen,
            ):
                with self.assertRaisesRegex(
                    play.Failure, "Set the PLAY_SERVICE_ACCOUNT_JSON"
                ):
                    play.main()
                urlopen.assert_not_called()

    def test_rejects_user_keys(self):
        with self.assertRaisesRegex(play.Failure, "service account"):
            play.load_account('{"type":"authorized_user","client_email":"example"}')

    def test_oauth_sends_form_encoded_jwt(self):
        with (
            patch.object(play, "make_jwt", return_value="signed.assertion") as make_jwt,
            patch.object(
                play, "urlopen", return_value=response({"access_token": "fake-token"})
            ) as urlopen,
        ):
            self.assertEqual(
                play.access_token("fake@example.com", "fake-key"), "fake-token"
            )
        make_jwt.assert_called_once_with("fake@example.com", "fake-key")
        request = urlopen.call_args.args[0]
        self.assertEqual(request.full_url, play.TOKEN_URL)
        self.assertEqual(
            request.get_header("Content-type"), "application/x-www-form-urlencoded"
        )
        self.assertEqual(
            parse_qs(request.data.decode()),
            {
                "grant_type": ["urn:ietf:params:oauth:grant-type:jwt-bearer"],
                "assertion": ["signed.assertion"],
            },
        )


if __name__ == "__main__":
    unittest.main()
