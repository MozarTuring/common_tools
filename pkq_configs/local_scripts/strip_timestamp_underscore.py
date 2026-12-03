"""Rename run folders like 20260511_165116 to 20260511165116.

Looks at every folder two levels below the root (root/<project>/<run>) and renames
those whose name matches YYYYMMDD_HHMMSS. Folders whose new name already exists are skipped.

With --tex, also rewrites YYYYMMDD\\_HHMMSS (and YYYYMMDD_HHMMSS) to YYYYMMDDHHMMSS
inside the given .tex files.

Args:
    --root     root directory (default /Users/jinma63/project/zzzpkqoutput)
    --tex      one or more .tex files to rewrite
    --dry_run  only print the planned renames and replacements

Example:
    python3 strip_timestamp_underscore.py --dry_run
    python3 strip_timestamp_underscore.py --tex pkq_configs/docs/experiment_log.tex
"""

import argparse
import re
from pathlib import Path

PATTERN = re.compile(r"^(\d{8})_(\d{6})$")
TEX_PATTERN = re.compile(r"(?<!\d)(\d{8})\\?_(\d{6})(?!\d)")


def rewrite_tex(path, dry_run):
    text = path.read_text()
    new_text, n = TEX_PATTERN.subn(r"\1\2", text)
    for m in TEX_PATTERN.finditer(text):
        print(f"{path}: {m.group(0)} -> {m.group(1)}{m.group(2)}")
    print(f"{path}: {n} replacement(s)")
    if n and not dry_run:
        path.write_text(new_text)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default="/Users/jinma63/project/zzzpkqoutput")
    parser.add_argument("--tex", nargs="+", default=[])
    parser.add_argument("--dry_run", action="store_true")
    args = parser.parse_args()

    for tex in args.tex:
        rewrite_tex(Path(tex), args.dry_run)

    root = Path(args.root)
    for project in sorted(p for p in root.iterdir() if p.is_dir()):
        for run in sorted(p for p in project.iterdir() if p.is_dir()):
            m = PATTERN.match(run.name)
            if not m:
                continue
            target = run.with_name(m.group(1) + m.group(2))
            if target.exists():
                print(f"skip (exists): {run} -> {target.name}")
                continue
            print(f"{run} -> {target.name}")
            if not args.dry_run:
                run.rename(target)


if __name__ == "__main__":
    main()
