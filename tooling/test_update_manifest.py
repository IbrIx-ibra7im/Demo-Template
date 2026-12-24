import argparse
import json
import tempfile
import unittest
from pathlib import Path

from update_manifest import merge_manifest, version_code


class UpdateManifestTests(unittest.TestCase):
    def test_version_code_is_stable_for_both_platform_builds(self):
        self.assertEqual(version_code("v1.2.3"), 1_002_003)

    def test_windows_merge_preserves_android_asset_and_build_number(self):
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
                        "apkUrl": "https://github.com/owner/repo/releases/download/v1.2.3/app.apk",
                        "sha256": "a" * 64,
                    }
                ),
                encoding="utf-8",
            )
            merge_manifest(
                argparse.Namespace(
                    version="1.2.3",
                    minimum_supported_version="1.0.0",
                    sha256="b" * 64,
                    asset_url="https://github.com/owner/repo/releases/download/v1.2.3/setup.exe",
                    owner="owner",
                    repository="repo",
                    tag="v1.2.3",
                    base_file=str(base_path),
                    force_update="false",
                    release_notes="",
                    platform="windows",
                    output=str(output_path),
                )
            )

            manifest = json.loads(output_path.read_text(encoding="utf-8"))
            self.assertEqual(manifest["versionCode"], 1_002_003)
            self.assertEqual(manifest["apkUrl"].endswith("app.apk"), True)
            self.assertEqual(manifest["windowsUrl"].endswith("setup.exe"), True)

    def test_merge_rejects_an_external_artifact_url(self):
        with self.assertRaises(ValueError):
            merge_manifest(
                argparse.Namespace(
                    version="1.2.3",
                    minimum_supported_version="1.0.0",
                    sha256="c" * 64,
                    asset_url="https://attacker.example/setup.exe",
                    owner="owner",
                    repository="repo",
                    tag="v1.2.3",
                    base_file=None,
                    force_update="false",
                    release_notes="",
                    platform="windows",
                    output="ignored.json",
                )
            )


if __name__ == "__main__":
    unittest.main()
