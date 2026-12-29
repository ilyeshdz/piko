#!/usr/bin/env python3
"""Generate SHA256SUMS.txt, update-manifest.json, and RELEASE_NOTES.md for Piko alpha releases."""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys

CONVENTIONAL_RE = re.compile(
    r"^(?P<type>[a-zA-Z]+)(?:\((?P<scope>[^)]+)\))?(?P<bang>!)?:\s*(?P<desc>.+)$"
)
NOISE_TYPES = {"chore", "ci", "test", "build", "style", "refactor"}


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_git(args: list[str]) -> str:
    result = subprocess.run(
        ["git", *args],
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        return ""
    return result.stdout.strip()


def find_previous_alpha_tag(current_tag: str) -> str | None:
    raw = run_git(["tag", "--list", "alpha-*", "--sort=-version:refname"])
    if not raw:
        return None
    for line in raw.splitlines():
        tag = line.strip()
        if tag and tag != current_tag:
            return tag
    return None


def clean_subject(subject: str) -> tuple[str, bool]:
    """Return (formatted_bullet, is_noise)."""
    text = subject.strip()
    match = CONVENTIONAL_RE.match(text)
    if not match:
        cleaned = text.rstrip(".")
        return (cleaned[0].upper() + cleaned[1:] if cleaned else ""), False

    commit_type = match.group("type").lower()
    scope = (match.group("scope") or "").strip()
    desc = match.group("desc").strip().rstrip(".")
    if not desc:
        return "", True
    sentence = desc[0].upper() + desc[1:]
    if scope:
        sentence = f"{scope.capitalize()}: {sentence[0].lower() + sentence[1:]}"
    return sentence, commit_type in NOISE_TYPES


def collect_changes(current_tag: str, source_sha: str) -> list[str]:
    prev_tag = find_previous_alpha_tag(current_tag)
    if prev_tag:
        raw = run_git(["log", "--no-merges", "--format=%s", f"{prev_tag}..{source_sha}"])
    else:
        raw = run_git(["log", "--no-merges", "-n", "10", "--format=%s", source_sha])

    subjects = [line.strip() for line in raw.splitlines() if line.strip()]
    primary: list[str] = []
    maintenance: list[str] = []
    seen: set[str] = set()

    for subject in subjects:
        bullet, is_noise = clean_subject(subject)
        if not bullet or bullet.lower() in seen:
            continue
        seen.add(bullet.lower())
        if is_noise:
            maintenance.append(bullet)
        else:
            primary.append(bullet)

    if primary:
        return primary[:20]
    if maintenance:
        return maintenance[:5]
    return ["Ongoing alpha fixes, polish, and stability improvements."]


def build_release_notes(
    *,
    run_number: int,
    source_sha: str,
    repository: str,
    changes: list[str],
    custom_notes: str,
) -> str:
    short_sha = source_sha[:7]
    lines = [
        f"## Piko Alpha · build {run_number}",
        "",
        "This is an early alpha build and may contain bugs or unfinished features. "
        "Installed copies check for newer alpha builds automatically on launch.",
        "",
        f"Built from commit [`{short_sha}`](https://github.com/{repository}/commit/{source_sha}).",
    ]
    if custom_notes:
        lines.extend(["", custom_notes.strip()])

    lines.extend(["", "### What's changed", ""])
    for item in changes:
        lines.append(f"- {item}")

    lines.extend(
        [
            "",
            "### Downloads",
            "",
            "- **macOS**: download and unzip `piko-macos.zip`, move `Piko.app` into **Applications**, and open it once. Future alpha builds update automatically.",
            "- **Windows**: download and unzip `piko-windows-x64.zip`, move the `Piko` folder somewhere writable, and launch `piko.exe`. Future alpha builds update automatically.",
            "- `SHA256SUMS.txt` and `update-manifest.json` contain checksums and auto-updater metadata.",
            "",
        ]
    )
    return "\n".join(lines)


def main() -> int:
    dist_dir = pathlib.Path(os.environ.get("DIST_DIR", "dist")).resolve()
    run_number = int(os.environ["RUN_NUMBER"])
    source_sha = os.environ["SOURCE_SHA"].strip()
    repository = os.environ["REPOSITORY"].strip()
    tag = os.environ.get("TAG", f"alpha-{run_number}").strip()
    version = os.environ.get("VERSION", f"0.1.0-alpha.{run_number}").strip()
    channel = os.environ.get("CHANNEL", "alpha").strip()
    custom_notes = os.environ.get("CUSTOM_NOTES", "").strip()

    assets_spec = [
        ("macos", "piko-macos.zip"),
        ("windows-x64", "piko-windows-x64.zip"),
    ]

    checksum_lines: list[str] = []
    platforms: dict[str, dict[str, object]] = {}

    for platform_key, file_name in assets_spec:
        archive_path = dist_dir / file_name
        if not archive_path.is_file():
            print(f"Missing expected release archive: {archive_path}", file=sys.stderr)
            return 1
        digest = sha256_file(archive_path)
        size_bytes = archive_path.stat().st_size
        checksum_lines.append(f"{digest}  {file_name}")
        platforms[platform_key] = {
            "fileName": file_name,
            "url": f"https://github.com/{repository}/releases/download/{tag}/{file_name}",
            "sha256": digest,
            "sizeBytes": size_bytes,
        }

    (dist_dir / "SHA256SUMS.txt").write_text(
        "\n".join(checksum_lines) + "\n",
        encoding="utf-8",
    )

    changes = collect_changes(tag, source_sha)
    notes = build_release_notes(
        run_number=run_number,
        source_sha=source_sha,
        repository=repository,
        changes=changes,
        custom_notes=custom_notes,
    )
    (dist_dir / "RELEASE_NOTES.md").write_text(notes, encoding="utf-8")

    published_at = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    manifest = {
        "schemaVersion": 1,
        "channel": channel,
        "tag": tag,
        "version": version,
        "buildNumber": run_number,
        "commitSha": source_sha,
        "publishedAt": published_at,
        "releaseUrl": f"https://github.com/{repository}/releases/tag/{tag}",
        "changes": changes,
        "notes": notes,
        "platforms": platforms,
    }
    (dist_dir / "update-manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n",
        encoding="utf-8",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
