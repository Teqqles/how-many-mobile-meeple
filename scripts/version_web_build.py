#!/usr/bin/env python3
"""Give the web build's code files new paths whenever their contents change.

Flutter names the app's code main.dart.js and main.dart.js_<n>.part.js in every
release. A browser holding some of last release's files can then load them next
to this release's, and the app's deferred parts fail to load. This moves the
code into js/<hash>/, named after its contents, and points index.html there.
dart2js loads each part from the folder its main script came from, so the parts
move with it. Old folders can stay on the server for pages still running them.

Run after `flutter build web`:  python scripts/version_web_build.py [build/web]
"""

import hashlib
import shutil
import sys
from pathlib import Path

CODE_FOLDER = "js"
HASH_LENGTH = 12
MAIN_SCRIPT = "main.dart.js"


def code_files(build: Path) -> list[Path]:
    """The main script, its deferred parts and their source maps."""
    files = [build / MAIN_SCRIPT]
    files += sorted(build.glob(MAIN_SCRIPT + "_*.part.js"))
    files += [Path(str(f) + ".map") for f in list(files) if Path(str(f) + ".map").exists()]
    return files


def content_hash(files: list[Path]) -> str:
    digest = hashlib.sha256()
    for f in sorted(f for f in files if f.suffix == ".js"):
        digest.update(f.name.encode())
        digest.update(f.read_bytes())
    return digest.hexdigest()[:HASH_LENGTH]


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"Expected '{old}' once in {path}, found it {count} times")
    path.write_text(text.replace(old, new), encoding="utf-8")


def main() -> None:
    build = Path(sys.argv[1] if len(sys.argv) > 1 else "build/web")
    if not (build / MAIN_SCRIPT).exists():
        raise SystemExit(f"No {MAIN_SCRIPT} in {build}: run `flutter build web` first")

    files = code_files(build)
    version = content_hash(files)
    target = build / CODE_FOLDER / version

    # Only this build's folder is uploaded; earlier ones are already on the server.
    shutil.rmtree(build / CODE_FOLDER, ignore_errors=True)
    target.mkdir(parents=True)
    for f in files:
        shutil.move(str(f), target / f.name)

    path = f"{CODE_FOLDER}/{version}/{MAIN_SCRIPT}"
    replace_once(build / "index.html", f'src="{MAIN_SCRIPT}"', f'src="{path}"')
    bootstrap = build / "flutter_bootstrap.js"
    if bootstrap.exists():
        replace_once(bootstrap, f'"mainJsPath":"{MAIN_SCRIPT}"', f'"mainJsPath":"{path}"')

    print(f"Moved {len(files)} code files to {target}")


if __name__ == "__main__":
    main()
