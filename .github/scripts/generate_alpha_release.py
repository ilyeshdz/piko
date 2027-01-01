#!/usr/bin/env python3
"""Generate SHA256SUMS.txt, update-manifest.json, and RELEASE_NOTES.md for Piko alpha releases."""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
from dataclasses import dataclass

RELEASE_HEADING = re.compile(
    r"\[(?P<version>(?P<base>[0-9]+\.[0-9]+\.[0-9]+)-alpha\.(?P<number>[1-9][0-9]*))\] "
    r"- (?P<date>[0-9]{4}-[0-9]{2}-[0-9]{2})"
)
TAG_PATTERN = re.compile(r"alpha-([1-9][0-9]*)")


@dataclass(frozen=True)
class AlphaRelease:
    version: str
    base_version: str
    build_number: int
    notes: str

    @property
    def tag(self) -> str:
        return f"alpha-{self.build_number}"

    @property
    def changes(self) -> list[str]:
        return re.findall(r"^- (.+)$", self.notes, re.MULTILINE)


def read_changelog(path: pathlib.Path) -> list[AlphaRelease]:
    sections = re.split(r"^## (.+)$", path.read_text(encoding="utf-8"), flags=re.MULTILINE)
    if sections[1:2] != ["[Unreleased]"]:
        raise ValueError("CHANGELOG.md must start with an Unreleased section.")

    releases = []
    for heading, body in zip(sections[3::2], sections[4::2]):
        match = RELEASE_HEADING.fullmatch(heading)
        if not match:
            raise ValueError(f"Invalid changelog release heading: {heading}")
        dt.date.fromisoformat(match["date"])
        release = AlphaRelease(
            version=match["version"],
            base_version=match["base"],
            build_number=int(match["number"]),
            notes=body.strip(),
        )
        if releases and release.build_number >= releases[-1].build_number:
            raise ValueError("Changelog build numbers must be unique and newest first.")
        if not release.changes:
            raise ValueError(f"{release.version} needs at least one changelog bullet.")
        releases.append(release)

    if not releases:
        raise ValueError("CHANGELOG.md must include at least one versioned alpha.")
    return releases


def plan_release(candidate: AlphaRelease) -> None:
    tags = subprocess.check_output(["git", "tag", "--list", "alpha-*"], text=True)
    tag_numbers = [
        int(match[1])
        for tag in tags.splitlines()
        if (match := TAG_PATTERN.fullmatch(tag))
    ]
    latest = max(tag_numbers, default=0)

    outputs = {"should_release": "false"}
    if candidate.build_number > latest:
        if candidate.build_number != latest + 1:
            raise ValueError(f"Expected build {latest + 1}, found {candidate.build_number}.")
        outputs = {
            "should_release": "true",
            "build_number": str(candidate.build_number),
            "version": candidate.version,
            "base_version": candidate.base_version,
            "tag": candidate.tag,
        }
        print(f"Preparing {candidate.version} from CHANGELOG.md.")
    else:
        print(f"No new versioned changelog entry after alpha-{latest}.")

    with pathlib.Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as handle:
        for name, value in outputs.items():
            handle.write(f"{name}={value}\n")


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_release_notes(
    *,
    release: AlphaRelease,
    source_sha: str,
    repository: str,
) -> str:
    short_sha = source_sha[:7]
    lines = [
        f"## Piko Alpha · build {release.build_number}",
        "",
        "This is an early alpha build and may contain bugs or unfinished features. "
        "Installed copies check for newer alpha builds automatically on launch.",
        "",
        f"Built from commit [`{short_sha}`](https://github.com/{repository}/commit/{source_sha}).",
    ]
    changes = re.sub(r"^### ", "#### ", release.notes, flags=re.MULTILINE)
    lines.extend(["", "### What's changed", "", changes])

    lines.extend(
        [
            "",
            "### Downloads",
            "",
            "- **macOS**: download `piko-macos.dmg`, drag `Piko.app` into **Applications**, and open it once. (`piko-macos.zip` is also included for automatic updates.)",
            "- **Windows**: run `piko-windows-x64-setup.exe` for a per-user install with no admin prompt, or unzip `piko-windows-x64.zip` into a writable folder and run `piko.exe`.",
            "- **Linux**: download `piko-linux-x86_64.AppImage` (supports automatic in-place updates), `piko-linux-amd64.deb`, `piko-linux-x86_64.rpm`, or `piko-linux-x86_64.tar.gz`.",
            "- `SHA256SUMS.txt` and `update-manifest.json` contain checksums and auto-updater metadata.",
            "",
        ]
    )
    return "\n".join(lines)


def generate_release(release: AlphaRelease) -> int:
    dist_dir = pathlib.Path(os.environ.get("DIST_DIR", "dist")).resolve()
    source_sha = os.environ["SOURCE_SHA"].strip()
    repository = os.environ["REPOSITORY"].strip()
    tag = release.tag

    release_files = [
        "piko-macos.dmg",
        "piko-macos.zip",
        "piko-windows-x64-setup.exe",
        "piko-windows-x64.zip",
        "piko-linux-x86_64.AppImage",
        "piko-linux-amd64.deb",
        "piko-linux-x86_64.rpm",
        "piko-linux-x86_64.tar.gz",
    ]
    updater_platform_map = {
        "macos": "piko-macos.zip",
        "windows-x64": "piko-windows-x64.zip",
        "linux-appimage": "piko-linux-x86_64.AppImage",
    }
    installer_map = {
        "macos-dmg": "piko-macos.dmg",
        "windows-setup": "piko-windows-x64-setup.exe",
        "linux-appimage": "piko-linux-x86_64.AppImage",
        "linux-deb": "piko-linux-amd64.deb",
        "linux-rpm": "piko-linux-x86_64.rpm",
        "linux-tarball": "piko-linux-x86_64.tar.gz",
    }

    checksum_lines: list[str] = []
    file_entries: dict[str, dict[str, object]] = {}

    for file_name in release_files:
        archive_path = dist_dir / file_name
        if not archive_path.is_file():
            print(f"Missing expected release archive: {archive_path}", file=sys.stderr)
            return 1
        digest = sha256_file(archive_path)
        size_bytes = archive_path.stat().st_size
        checksum_lines.append(f"{digest}  {file_name}")
        file_entries[file_name] = {
            "fileName": file_name,
            "url": f"https://github.com/{repository}/releases/download/{tag}/{file_name}",
            "sha256": digest,
            "sizeBytes": size_bytes,
        }

    platforms = {
        key: file_entries[file_name]
        for key, file_name in updater_platform_map.items()
    }
    installers = {
        key: file_entries[file_name]
        for key, file_name in installer_map.items()
    }

    (dist_dir / "SHA256SUMS.txt").write_text(
        "\n".join(checksum_lines) + "\n",
        encoding="utf-8",
    )

    notes = build_release_notes(
        release=release,
        source_sha=source_sha,
        repository=repository,
    )
    (dist_dir / "RELEASE_NOTES.md").write_text(notes, encoding="utf-8")

    published_at = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    manifest = {
        "schemaVersion": 1,
        "channel": "alpha",
        "tag": tag,
        "version": release.version,
        "buildNumber": release.build_number,
        "commitSha": source_sha,
        "publishedAt": published_at,
        "releaseUrl": f"https://github.com/{repository}/releases/tag/{tag}",
        "changes": release.changes,
        "notes": notes,
        "platforms": platforms,
        "installers": installers,
    }
    (dist_dir / "update-manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n",
        encoding="utf-8",
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "command",
        choices=("validate", "plan", "generate"),
        nargs="?",
        default="generate",
    )
    args = parser.parse_args()
    try:
        releases = read_changelog(pathlib.Path("CHANGELOG.md"))
        if args.command == "validate":
            return 0
        if args.command == "plan":
            plan_release(releases[0])
            return 0

        tag = os.environ["TAG"]
        for release in releases:
            if release.tag == tag:
                return generate_release(release)
        raise ValueError(f"{tag} has no versioned entry in CHANGELOG.md.")
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
