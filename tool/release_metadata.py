"""Validate a release tag against pubspec.yaml without third-party dependencies."""

import argparse
from pathlib import Path
import re
import sys


VERSION_PATTERN = re.compile(
    r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
    r"(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?"
)


def release_metadata(pubspec: str, tag: str) -> dict[str, str]:
    versions = re.findall(r"^version:\s*([^\r\n#]+)", pubspec, re.MULTILINE)
    if len(versions) != 1:
        raise ValueError("pubspec.yaml must contain exactly one top-level version")
    version = versions[0].strip().strip("\"'")
    name, separator, number = version.partition("+")
    match = VERSION_PATTERN.fullmatch(name)
    if not match or not separator or not re.fullmatch(r"[1-9][0-9]*", number):
        raise ValueError("Use version: X.Y.Z+N or X.Y.Z-rc.1+N (N is positive)")
    prerelease = match.group(4)
    if prerelease and any(
        part.isdigit() and len(part) > 1 and part.startswith("0")
        for part in prerelease.split(".")
    ):
        raise ValueError("Numeric prerelease identifiers cannot have leading zeros")
    if int(number) > 2100000000:
        raise ValueError("Android versionCode must not exceed 2100000000")
    if tag != f"v{name}":
        raise ValueError(f"Release tag must be v{name}, matching pubspec.yaml")
    return {"tag": tag, "version_name": name, "version_code": number}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--pubspec", type=Path, default=Path("pubspec.yaml"))
    parser.add_argument("--github-output", type=Path)
    args = parser.parse_args()
    try:
        metadata = release_metadata(args.pubspec.read_text(encoding="utf-8-sig"), args.tag)
    except (OSError, ValueError) as error:
        print(f"Release validation failed: {error}", file=sys.stderr)
        return 1
    output = "".join(f"{key}={value}\n" for key, value in metadata.items())
    if args.github_output:
        with args.github_output.open("a", encoding="utf-8") as target:
            target.write(output)
    print(output, end="")
    return 0


if __name__ == "__main__":
    sys.exit(main())
