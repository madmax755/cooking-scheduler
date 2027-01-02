"""Exercise version planning without creating real tags."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

PREPARE = Path(__file__).with_name("ci_prepare.sh")


class PrepareTest(unittest.TestCase):
    def prepare(self, *, remote_tag="v1.0.2", **event):
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            output = temp / "output"
            output.touch()
            git = temp / "git"
            git.write_text(
                f"#!/bin/sh\nprintf '%s\\n' 'deadbeef refs/tags/{remote_tag}'\n"
            )
            git.chmod(0o700)
            result = subprocess.run(
                [str(PREPARE.resolve())],
                env={
                    "PATH": f"{temp}:{os.environ['PATH']}",
                    "GITHUB_OUTPUT": str(output),
                    **event,
                },
                text=True,
                capture_output=True,
                check=True,
            )
            return dict(
                line.split("=", 1) for line in output.read_text().splitlines()
            ), result

    def test_automatic_builds_use_tag_version(self):
        for event, tag, name, number, code in [
            (
                {"EVENT_NAME": "push", "REF": "refs/tags/v1.0.2"},
                "v1.0.2",
                "1.0.2",
                10002,
                12002,
            ),
            (
                {"EVENT_NAME": "release", "RELEASE_EVENT_TAG": "v2.12.34"},
                "v2.12.34",
                "2.12.34",
                21234,
                23234,
            ),
        ]:
            with self.subTest(event=event):
                outputs, _ = self.prepare(**event)
                self.assertEqual(outputs["release_tag"], tag)
                self.assertEqual(outputs["build_name"], name)
                self.assertEqual(int(outputs["build_number"]), number)
                self.assertEqual(2000 + int(outputs["build_number"]), code)

    def test_automatic_builds_ignore_prerelease_tags(self):
        for event in [
            {"EVENT_NAME": "push", "REF": "refs/tags/v1.2.3-rc1"},
            {"EVENT_NAME": "release", "RELEASE_EVENT_TAG": "v1.2.3-rc1"},
        ]:
            with self.subTest(event=event):
                outputs, result = self.prepare(**event)
                self.assertEqual(outputs, {})
                self.assertIn("Ignoring non-stable tag", result.stdout)

    def test_manual_builds_support_explicit_tags_and_all_bumps(self):
        for inputs, tag, code in [
            ({"DISPATCH_TAG": "v1.0.2"}, "v1.0.2", 12002),
            ({}, "v1.0.3", 12003),
            ({"BUMP": "minor"}, "v1.1.0", 12100),
            ({"BUMP": "major"}, "v2.0.0", 22000),
        ]:
            with self.subTest(inputs=inputs):
                outputs, _ = self.prepare(EVENT_NAME="workflow_dispatch", **inputs)
                self.assertEqual(outputs["release_tag"], tag)
                self.assertEqual(2000 + int(outputs["build_number"]), code)
