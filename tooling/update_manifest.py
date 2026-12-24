#!/usr/bin/env python3
import argparse
import json
import re
from pathlib import Path

VERSION_PATTERN = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$", re.IGNORECASE)
SHA256_PATTERN = re.compile(r"^[a-fA-F0-9]{64}$")


def parse_version(value: str) -> tuple[str, tuple[int, int, int]]:
    match = VERSION_PATTERN.fullmatch(value.strip())
    if match is None:
        raise ValueError("Version must have the form vX.Y.Z.")
    parts = tuple(int(part) for part in match.groups())
    if parts[1] >= 1000 or parts[2] >= 1000:
        raise ValueError("Minor and patch versions must be below 1000.")
    version = ".".join(str(part) for part in parts)
    return version, parts


def version_code(value: str) -> int:
    _, (major, minor, patch) = parse_version(value)
    result = major * 1_000_000 + minor * 1_000 + patch
    if result <= 0 or result > 2_100_000_000:
        raise ValueError("Version is outside the supported Android build-number range.")
    return result


def merge_manifest(args: argparse.Namespace) -> None:
    version, _ = parse_version(args.version)
    minimum, _ = parse_version(args.minimum_supported_version)
    if args.tag.removeprefix("v") != version:
        raise ValueError("Release tag and manifest version must match.")
    force_update = args.force_update.lower()
    if force_update not in {"true", "false"}:
        raise ValueError("Force update must be either true or false.")
    if not SHA256_PATTERN.fullmatch(args.sha256):
        raise ValueError("Artifact SHA-256 must contain 64 hexadecimal characters.")
    if not args.asset_url.startswith(
        f"https://github.com/{args.owner}/{args.repository}/releases/download/{args.tag}/"
    ):
        raise ValueError("Artifact URL must point to this tag's GitHub release.")

    manifest = {}
    base_file = Path(args.base_file) if args.base_file else None
    if base_file is not None and base_file.is_file():
        with base_file.open(encoding="utf-8") as source:
            manifest = json.load(source)
        if not isinstance(manifest, dict):
            raise ValueError("Existing update.json must be a JSON object.")
        if manifest.get("version") and parse_version(manifest["version"])[0] != version:
            raise ValueError("Existing manifest version does not match this release.")

    notes = [line.strip().lstrip("-*• ").strip() for line in args.release_notes.splitlines()]
    notes = [line for line in notes if line]
    manifest.update(
        {
            "version": version,
            "versionCode": version_code(version),
            "minimumSupportedVersion": minimum,
            "forceUpdate": force_update == "true",
            "title": f"IBRIX {version}",
            "description": f"تحديث IBRIX للإصدار {version}",
        }
    )
    if notes:
        manifest["releaseNotes"] = notes
    else:
        manifest.setdefault("releaseNotes", [])

    if args.platform == "android":
        manifest["apkUrl"] = args.asset_url
        manifest["sha256"] = args.sha256.lower()
    else:
        manifest["windowsUrl"] = args.asset_url
        manifest["windowsSha256"] = args.sha256.lower()

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    code_parser = commands.add_parser("version-code")
    code_parser.add_argument("version")
    merge_parser = commands.add_parser("merge")
    merge_parser.add_argument("--platform", choices=("android", "windows"), required=True)
    merge_parser.add_argument("--version", required=True)
    merge_parser.add_argument("--tag", required=True)
    merge_parser.add_argument("--owner", required=True)
    merge_parser.add_argument("--repository", required=True)
    merge_parser.add_argument("--asset-url", required=True)
    merge_parser.add_argument("--sha256", required=True)
    merge_parser.add_argument("--minimum-supported-version", default="1.0.0")
    merge_parser.add_argument("--force-update", default="false")
    merge_parser.add_argument("--release-notes", default="")
    merge_parser.add_argument("--base-file")
    merge_parser.add_argument("--output", required=True)
    args = parser.parse_args()
    if args.command == "version-code":
        print(version_code(args.version))
    else:
        merge_manifest(args)


if __name__ == "__main__":
    main()
