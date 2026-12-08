import json
import subprocess
import sys
from pathlib import Path


def format_nix_file(path):
    if path.suffix != ".nix" or not path.is_file():
        return

    try:
        subprocess.run(
            ["nixfmt", str(path)],
            cwd=path.parent,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except OSError:
        # A missing or broken formatter should not stop the rest of the patch.
        pass


def main():
    event = json.load(sys.stdin)
    response = event.get("tool_response")
    if not isinstance(response, str) or not response.startswith("Exit code: 0\n"):
        return

    _, _, output = response.partition("\nOutput:\n")
    summary, _, changes = output.partition("\n")
    if summary != "Success. Updated the following files:":
        return

    # The summary reports the destination when apply_patch moves a file.
    cwd = Path(event["cwd"])
    for change in changes.split("\n"):
        if change.startswith(("A ", "M ")):
            format_nix_file(cwd / change[2:])


if __name__ == "__main__":
    main()
