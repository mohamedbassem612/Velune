#!/usr/bin/env python3
"""
Create a platform update manifest and a ZIP containing only changed files.

Manifest schema:
{
  "schemaVersion": 1,
  "version": "1.2.3",
  "platform": "linux-x86_64",
  "deltaAsset": "Velune-Desktop-linux-x86_64-delta.zip" | null,
  "fullPackageAsset": "Velune-Desktop-linux-x86_64.tar.gz",
  "files": [
    {"path": "velune", "size": 123, "sha256": "..."}
  ],
  "removed": ["old-file"]
}

The delta ZIP contains files at their package-relative paths.
Removed paths are recorded in the manifest for the updater helper.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import zipfile


def safe_relative_path(value: str) -> str:
    """Validate and normalize a package-relative POSIX path."""
    path = PurePosixPath(value)

    if (
        not value
        or path.is_absolute()
        or "\\" in value
        or "\x00" in value
        or any(part in ("", ".", "..") for part in path.parts)
        or ":" in path.parts[0]
    ):
        raise ValueError(f"Unsafe package path: {value!r}")

    return path.as_posix()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_previous(path: Path | None, expected_platform: str) -> dict[str, dict]:
    if path is None:
        return {}

    if not path.is_file():
        raise FileNotFoundError(f"Previous manifest does not exist: {path}")

    document = json.loads(path.read_text(encoding="utf-8"))

    if document.get("schemaVersion") != 1:
        raise ValueError("Unsupported previous manifest schemaVersion")

    if document.get("platform") != expected_platform:
        raise ValueError(
            f"Previous manifest platform mismatch: "
            f"{document.get('platform')!r} != {expected_platform!r}"
        )

    previous = {}
    for item in document.get("files", []):
        relative = safe_relative_path(item["path"])
        size = item["size"]
        digest = item["sha256"]

        if not isinstance(size, int) or size < 0:
            raise ValueError(f"Invalid previous file size: {relative}")
        if not isinstance(digest, str) or len(digest) != 64:
            raise ValueError(f"Invalid previous SHA-256: {relative}")

        previous[relative] = {
            "size": size,
            "sha256": digest.lower(),
        }

    return previous


def collect_files(package: Path) -> dict[str, dict]:
    if not package.is_dir():
        raise NotADirectoryError(f"Package directory does not exist: {package}")

    result = {}

    for path in sorted(package.rglob("*")):
        if path.is_symlink():
            raise ValueError(f"Symlinks are not supported in update packages: {path}")

        if not path.is_file():
            continue

        relative = safe_relative_path(path.relative_to(package).as_posix())

        result[relative] = {
            "size": path.stat().st_size,
            "sha256": sha256_file(path),
            "source": path,
        }

    if not result:
        raise ValueError("Package contains no files")

    return result


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate a Velune desktop update manifest and delta ZIP."
    )
    parser.add_argument("--package", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--platform", required=True)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--delta", required=True, type=Path)
    parser.add_argument("--delta-asset", required=True)
    parser.add_argument("--full-package-asset", required=True)
    parser.add_argument("--previous-manifest", type=Path)
    args = parser.parse_args()

    if not args.version or any(ch.isspace() for ch in args.version):
        parser.error("--version must be a non-empty version string")

    if args.platform not in ("linux-x86_64", "windows-x64"):
        parser.error("Unsupported platform")

    current = collect_files(args.package)
    previous = load_previous(args.previous_manifest, args.platform)

    changed = []
    for relative, metadata in current.items():
        old = previous.get(relative)
        if (
            old is None
            or old["size"] != metadata["size"]
            or old["sha256"] != metadata["sha256"]
        ):
            changed.append(relative)

    removed = sorted(set(previous) - set(current))

    # A delta is only valid when we have a previous manifest to compare with.
    has_previous = args.previous_manifest is not None
    delta_asset = args.delta_asset if has_previous else None

    manifest_files = [
        {
            "path": relative,
            "size": current[relative]["size"],
            "sha256": current[relative]["sha256"],
        }
        for relative in sorted(current)
    ]

    document = {
        "schemaVersion": 1,
        "version": args.version,
        "platform": args.platform,
        "deltaAsset": delta_asset,
        "fullPackageAsset": args.full_package_asset,
        "files": manifest_files,
        "removed": removed,
    }

    args.manifest.parent.mkdir(parents=True, exist_ok=True)
    args.manifest.write_text(
        json.dumps(document, indent=2, sort_keys=False) + "\n",
        encoding="utf-8",
    )

    # Never create a delta when there is no baseline manifest.
    if not has_previous:
        if args.delta.exists():
            args.delta.unlink()
        print(
            f"Created manifest for {args.platform} {args.version}: "
            f"{len(current)} files. No previous manifest; delta omitted."
        )
        return

    args.delta.parent.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(
        args.delta,
        mode="w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=6,
    ) as archive:
        for relative in changed:
            source = current[relative]["source"]
            archive.write(source, arcname=relative)

    print(
        f"Created manifest for {args.platform} {args.version}: "
        f"{len(current)} total files, {len(changed)} changed, "
        f"{len(removed)} removed."
    )
    print(f"Delta ZIP: {args.delta} ({os.path.getsize(args.delta)} bytes)")


if __name__ == "__main__":
    main()

