import argparse
import json
import tempfile
import unittest
from pathlib import Path

from update_manifest import merge_manifest, version_code


class UpdateManifestTests(unittest.TestCase):
    def test_version_code_is_stable_for_android_builds(self):
        self.assertEqual(version_code("v1.2.3"), 1_002_003)

    def test_android_merge_updates_apk_and_preserves_existing_notes(self):
        with tempfile.TemporaryDirectory() as directory:
            base_path = Path(directory) / "base.json"
            output_path = Path(directory) / "update.json"
            base_path.write_text(
                json.dumps(
                    {
                        "version": "1.2.3",
                        "versionCode": 1_002_003,
                        "minimumSupportedVersion": "1.0.0",
                        "forceUpdate": False,
                        "releaseNotes": ["Feature"],
                    }
                ),
                encoding="utf-8",
            )
            merge_manifest(
                argparse.Namespace(
                    version="1.2.3",
                    minimum_supported_version="1.0.0",
                    sha256="a" * 64,
                    asset_url="https://github.com/owner/repo/releases/download/v1.2.3/app.apk",
                    owner="owner",
                    repository="repo",
                    tag="v1.2.3",
                    base_file=str(base_path),
                    force_update="false",
                    release_notes="",
                    platform="android",
                    output=str(output_path),
                )
            )

            manifest = json.loads(output_path.read_text(encoding="utf-8"))
            self.assertEqual(manifest["versionCode"], 1_002_003)
            self.assertTrue(manifest["apkUrl"].endswith("app.apk"))
            self.assertEqual(manifest["sha256"], "a" * 64)
            self.assertEqual(manifest["releaseNotes"], ["Feature"])

    def test_merge_rejects_an_external_artifact_url(self):
        with self.assertRaises(ValueError):
            merge_manifest(
                argparse.Namespace(
                    version="1.2.3",
                    minimum_supported_version="1.0.0",
                    sha256="c" * 64,
                    asset_url="https://attacker.example/app.apk",
                    owner="owner",
                    repository="repo",
                    tag="v1.2.3",
                    base_file=None,
                    force_update="false",
                    release_notes="",
                    platform="android",
                    output="ignored.json",
                )
            )


if __name__ == "__main__":
    unittest.main()
