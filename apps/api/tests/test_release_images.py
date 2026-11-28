"""The images a release's offline bundle holds (deploy/release/images.sh).

Only a tag runs kit.sh's bundle step, so a compose variable it could not fill once failed the
v0.2.0-rc.1 release after every image was published. This runs the same listing on every check.
Docker is required, as for test_compose_contract; its absence fails here rather than skipping.
"""

from __future__ import annotations

import subprocess
from pathlib import Path
from typing import Final

import nexovue_api

DEPLOY: Final = Path(nexovue_api.__file__).parents[4] / "deploy"


def test_the_bundle_lists_both_of_our_images_at_the_release_s_version() -> None:
    listed = subprocess.run(
        [str(DEPLOY / "release" / "images.sh"), "1.2.3", str(DEPLOY / "compose")],
        capture_output=True,
        text=True,
        check=False,
        timeout=60,
    )
    assert listed.returncode == 0, listed.stderr
    images = listed.stdout.split()
    assert "ghcr.io/nexovue-tech/nexovue:1.2.3" in images
    assert "ghcr.io/nexovue-tech/nexovue-pipeline:1.2.3" in images
