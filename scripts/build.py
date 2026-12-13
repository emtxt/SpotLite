#!/usr/bin/python3
"""Run unit tests and verify a debug bundle, or install and run SpotLite locally."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def run(*args: str | Path, cwd: Path = ROOT) -> None:
    subprocess.run(args, cwd=cwd, check=True)


def build_app(flags: list[str], *, release: bool, sandbox: bool = True) -> Path:
    configuration = "release" if release else "debug"
    swift = os.environ.get("SWIFT", "swift")
    options = ["--configuration", configuration, *flags]
    if release:
        run(swift, "build", "--product", "SpotLite", *options)
    else:
        # SwiftPM also builds the executable during the test run.
        run(swift, "test", "--disable-xctest", *options)

    bin_dir = subprocess.check_output(
        [swift, "build", "--show-bin-path", *options], cwd=ROOT, text=True
    ).strip()
    app = ROOT / ".build/bundles" / configuration / "SpotLite.app"
    contents = app / "Contents"
    (contents / "MacOS").mkdir(parents=True, exist_ok=True)
    (contents / "Resources").mkdir(exist_ok=True)
    shutil.copy(Path(bin_dir) / "SpotLite", contents / "MacOS/SpotLite")
    shutil.copy(ROOT / "Resources/Info.plist", contents)
    shutil.copy(ROOT / "Resources/SpotLite.icns", contents / "Resources")
    shutil.copy(ROOT / "LICENSE.txt", contents / "Resources")

    signing = ["--options", "runtime"] if release else []
    if sandbox:
        signing.extend(["--entitlements", "Resources/Sandbox.entitlements"])
    run("codesign", "--force", "--sign", "-", *signing, app)
    run("codesign", "--verify", "--strict", app)
    print(f"Verified {app}")
    return app


def deploy(app: Path, *, reset_settings: bool) -> None:
    destination = Path.home() / "Applications" / app.name
    destination.parent.mkdir(exist_ok=True)
    if subprocess.run(["killall", "-q", "SpotLite"], check=False).returncode == 0:
        deadline = time.monotonic() + 10
        while (
            subprocess.run(
                ["pgrep", "-x", "SpotLite"], stdout=subprocess.DEVNULL, check=False
            ).returncode
            == 0
        ):
            if time.monotonic() >= deadline:
                sys.exit("SpotLite is still running. Quit it and retry deployment.")
            time.sleep(0.1)

    if destination.exists():
        shutil.rmtree(destination)
    run("ditto", app, destination)
    if reset_settings:
        run("open", "-n", "-W", "-a", destination, "--args", "--reset-settings")
    run("open", destination)


def main() -> None:
    options = argparse.ArgumentParser(add_help=False)
    options.add_argument(
        "--no-sandbox",
        action="store_false",
        dest="sandbox",
        default=argparse.SUPPRESS,
        help="Disable App Sandbox for local diagnostics",
    )
    parser = argparse.ArgumentParser(
        description=__doc__, parents=[options], epilog="Pass Swift options after --."
    )
    commands = parser.add_subparsers(dest="command")
    local = commands.add_parser(
        "deploy",
        parents=[options],
        help="Skip tests, install a release build in ~/Applications and launch it",
    )
    local.add_argument(
        "--reset-settings",
        action="store_true",
        help="Clear saved settings before launching",
    )
    argv = sys.argv[1:]
    separator = argv.index("--") if "--" in argv else len(argv)
    args = parser.parse_args(
        argv[:separator], namespace=argparse.Namespace(sandbox=True)
    )
    deploying = args.command == "deploy"
    app = build_app(argv[separator + 1 :], release=deploying, sandbox=args.sandbox)
    if deploying:
        deploy(app, reset_settings=args.reset_settings)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
