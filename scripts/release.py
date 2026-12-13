#!/usr/bin/python3
"""Prepare and publish SpotLite releases."""

from __future__ import annotations

import argparse
import hashlib
import os
import plistlib
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from build import ROOT, build_app, run

PLIST = ROOT / "Resources/Info.plist"
CASK = Path("Casks/spotlite.rb")
REPO = "emtxt/SpotLite"


def output(*args: str | Path, cwd: Path = ROOT) -> str:
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def require(condition: bool, message: str) -> None:
    if not condition:
        sys.exit(message)


def check_checkout(repo: Path) -> None:
    require(
        output("git", "branch", "--show-current", cwd=repo) == "main",
        f"Switch to main in {repo}.",
    )
    require(
        not output("git", "status", "--porcelain", cwd=repo),
        f"Commit or stash pending changes in {repo}.",
    )


def version_number(value: str) -> tuple[int, int, int]:
    require(
        re.fullmatch(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){1,2}", value)
        is not None,
        "Use a numeric version like 1.2 or 1.2.3.",
    )
    major, minor, *patch = map(int, value.split("."))
    return major, minor, patch[0] if patch else 0


def bump(current: str, version: str) -> None:
    require(
        version_number(version) > version_number(current),
        "The new version must be higher than the current version.",
    )
    tag = f"v{version}"
    require(not output("git", "tag", "--list", tag), f"{tag} already exists.")
    # Preserve the source plist's formatting and DOCTYPE.
    text = PLIST.read_text()
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        text, count = re.subn(
            rf"(<key>{key}</key>\s*<string>)[^<]*(</string>)",
            rf"\g<1>{version}\g<2>",
            text,
        )
        require(count == 1, f"Expected one {key} in {PLIST}.")
    PLIST.write_text(text)
    run("git", "commit", "-m", f"Bump SpotLite to {version}", "--", PLIST)
    run("git", "tag", "-a", tag, "-m", f"SpotLite {version}")


def checksum(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def cask_contents(path: Path, version: str, digest: str) -> str:
    text = path.read_text()
    for key, value in (("version", version), ("sha256", digest)):
        text, count = re.subn(
            rf'^  {key} "[^"]*"$', f'  {key} "{value}"', text, flags=re.MULTILINE
        )
        require(count == 1, f"Expected one {key} in {path}.")
    return text


def build(tap: Path, version: str, archive: Path, flags: list[str]) -> None:
    app = build_app(flags, release=True)
    require(
        output("lipo", "-archs", app / "Contents/MacOS/SpotLite") == "arm64",
        "Expected an arm64 build.",
    )
    archive.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=archive.parent) as staging:
        zip_path = Path(staging) / archive.name
        run("ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", app, zip_path)
        zip_path.replace(archive)
    digest = checksum(archive)
    print(f'Archive: {archive}\nsha256 "{digest}"')
    cask = tap / CASK
    updated = cask_contents(cask, version, digest)
    if updated != cask.read_text():
        cask.write_text(updated)
        run("git", "commit", "-m", f"Update SpotLite to {version}", "--", CASK, cwd=tap)


def publish(tap: Path, version: str, archive: Path) -> None:
    tag = f"v{version}"
    digest = checksum(archive)
    require(
        cask_contents(tap / CASK, version, digest) == (tap / CASK).read_text(),
        "Cask and ZIP disagree. Run build first.",
    )
    require(
        output("git", "diff", "--name-only", "origin/main..HEAD", cwd=tap)
        in ("", str(CASK)),
        "The tap has unrelated changes pending publication.",
    )
    gh = ("gh", "release")
    run("gh", "auth", "status", "--hostname", "github.com")
    run("git", "push", "--atomic", "origin", "main", f"refs/tags/{tag}")
    # A previous attempt may have published the ZIP before the tap push failed.
    if subprocess.run(
        [*gh, "view", tag, "--repo", REPO],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode:
        run(
            *gh,
            "create",
            tag,
            archive,
            "--repo",
            REPO,
            "--verify-tag",
            "--title",
            f"SpotLite {version}",
            "--generate-notes",
        )
    require(
        output(
            *gh, "view", tag, "--repo", REPO, "--json", "isDraft", "--jq", ".isDraft"
        )
        == "false",
        "The GitHub release is still a draft. Tap push stopped.",
    )
    with tempfile.TemporaryDirectory() as directory:
        run(
            *gh,
            "download",
            tag,
            "--repo",
            REPO,
            "--pattern",
            archive.name,
            "--dir",
            directory,
        )
        require(
            checksum(Path(directory) / archive.name) == digest,
            "GitHub ZIP differs from the local build. Tap push stopped.",
        )
    run("git", "push", "origin", "main", cwd=tap)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("bump", help="Commit and tag a new version").add_argument(
        "version"
    )
    commands.add_parser(
        "build", help="Package the app and commit the local cask"
    ).add_argument(
        "flags", nargs=argparse.REMAINDER, help="Swift build options after --"
    )
    commands.add_parser(
        "publish", help="Push main and tag, publish the ZIP, then push the tap"
    )
    args = parser.parse_args()
    check_checkout(ROOT)
    info = plistlib.loads(PLIST.read_bytes())
    if args.command == "bump":
        return bump(info["CFBundleShortVersionString"], args.version)

    version = info["CFBundleShortVersionString"]
    version_number(version)
    require(
        info["CFBundleVersion"] == version
        and output("git", "describe", "--exact-match", "--match", f"v{version}")
        == f"v{version}",
        "Expected both plist versions and an annotated tag at HEAD to match.",
    )
    tap = Path(
        os.environ.get("SPOTLITE_TAP_DIR") or output("brew", "--repo", "emtxt/tap")
    ).resolve()
    require((tap / CASK).is_file(), "Set SPOTLITE_TAP_DIR to your emtxt/tap checkout.")
    check_checkout(tap)
    archive = ROOT / f".build/releases/{version}/SpotLite-{version}-arm64.zip"
    if args.command == "build":
        build(
            tap,
            version,
            archive,
            args.flags[1:] if args.flags[:1] == ["--"] else args.flags,
        )
    else:
        publish(tap, version, archive)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
