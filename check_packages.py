"""Check that a `pip list` output satisfies the `pip install` lines of a common.sh.

Usage: python3 check_packages.py <common.sh> <packages.txt>

Exits 0 when every package installed by common.sh is in packages.txt and satisfies its version spec
(==, !=, >=, <=, >, <); otherwise prints each mismatch and exits 1. A `pip install -e <path>` counts as
installed when ${PWD}/<path> is an editable project location in packages.txt; each such path is printed.
`pip install -r <file>` checks each requirement of <file> (following its own -r lines); a missing <file> and
requirements with an environment marker (`; python_version > '3.11'`) are skipped, with a printed note.
Only the two text files are read: nothing is looked up in the python environment this script runs in.
Run it from the directory common.sh runs in (the run directory).
"""

import os
import re
import shlex
import sys

# options of `pip install` that take a value: the value is not a package
TAKES_VALUE = {"-i", "--index-url", "--extra-index-url", "-f", "--find-links", "-c", "--constraint"}
SPEC_RE = re.compile(r"(==|!=|>=|<=|>|<)\s*([^,\s]+)")
REQ_RE = re.compile(r"([A-Za-z0-9][A-Za-z0-9._-]*)(\[[^\]]*\])?((?:\s*(?:==|!=|>=|<=|>|<)\s*[^,\s]+\s*,?)*)")


def norm(name):
    # pip treats -, _ and . alike and ignores case
    return re.sub(r"[-_.]+", "-", name).lower()


def vkey(v):
    # numeric release parts: 4.39 -> (4, 39), 2.1.0+cu121 -> (2, 1, 0)
    m = re.match(r"\d+(\.\d+)*", v)
    return tuple(int(p) for p in m.group(0).split(".")) if m else ()


def satisfies(have, op, want):
    a, b = vkey(have), vkey(want)
    n = max(len(a), len(b))
    a, b = a + (0,) * (n - len(a)), b + (0,) * (n - len(b))
    return {"==": a == b, "!=": a != b, ">=": a >= b, "<=": a <= b, ">": a > b, "<": a < b}[op]


def read_installed(path):
    # pip list: "Package  Version" header, a dashes line, then "<name> <version> [editable project location]"
    installed, editable_locs = {}, set()
    with open(path) as f:
        for line in f:
            parts = line.split()
            if len(parts) >= 2 and parts[0] != "Package" and not parts[0].startswith("-"):
                installed[norm(parts[0])] = parts[1]
                if len(parts) >= 3:
                    editable_locs.add(os.path.normpath(parts[2]))
    return installed, editable_locs


def read_requirements(path):
    # yields (token, editable) for the package tokens of every `pip install` line, options and their values dropped
    with open(path) as f:
        for line in f:
            m = re.search(r"(?:^|\s)pip3?\s+install\s+(.*)", line.split("#", 1)[0])
            if not m:
                continue
            toks = iter(shlex.split(m.group(1)))
            editable = False
            for t in toks:
                if t in ("-e", "--editable"):
                    editable = True
                    continue
                if t in ("-r", "--requirement"):
                    req_file = next(toks, None)
                    if req_file:
                        yield from read_req_file(os.path.expanduser(req_file))
                    continue
                if t.startswith("-"):
                    if t in TAKES_VALUE:
                        next(toks, None)
                    continue
                yield t, editable
                editable = False


def read_req_file(path):
    # yields (requirement, False) for the lines of a requirements file, following its -r lines
    if not os.path.isfile(path):
        # a file that common.sh generates at run time is missing until common.sh has run in this directory
        print(f"packages check: -r {path} not found, skipped")
        return
    with open(path) as f:
        for line in f:
            code = re.split(r"(?:^|\s)#", line, maxsplit=1)[0].strip()
            if code.startswith(("-r ", "--requirement ")):
                yield from read_req_file(os.path.join(os.path.dirname(path), code.split(None, 1)[1]))
            elif ";" in code:
                print(f"packages check: {code} has an environment marker, skipped")
            elif code and not code.startswith("-"):
                yield code, False


def main(common_sh, packages_txt):
    installed, editable_locs = read_installed(packages_txt)
    bad = []
    for req, editable in read_requirements(common_sh):
        if editable:
            merged = os.path.normpath(os.path.join(os.getcwd(), os.path.expanduser(req)))
            found = merged in editable_locs
            print(f"packages check: -e {req} -> {merged} ({'installed' if found else 'not installed'})")
            if not found:
                bad.append(f"editable {merged} not in packages.txt")
            continue
        m = REQ_RE.fullmatch(req)
        if not m:
            bad.append(f"cannot check {req}")
            continue
        name = norm(m.group(1))
        if name not in installed:
            bad.append(f"missing {name}")
            continue
        for op, want in SPEC_RE.findall(m.group(3)):
            if not satisfies(installed[name], op, want):
                bad.append(f"{name} {installed[name]} does not satisfy {op}{want}")
    for b in bad:
        print("packages check:", b)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
