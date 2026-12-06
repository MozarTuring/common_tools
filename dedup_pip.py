"""Comment out in a common.sh the packages it installs twice.

Usage: python3 dedup_pip.py <common.sh> [--output <file> | --in_place]

A package gets a version spec from a `pip install` token (`torch==2.9.0`, `"kernels>=0.10.2,<0.11"`,
`pkg @ url`), a `-r` requirements file, or the `[project] dependencies` of a local project the file
installs (`pip install -e .`, `pip install ./sub`, unless the line has --no-deps). Of the specs of one
package only the last one installed is kept: a `pip install` token with a spec that is specified again
later is commented out. A bare token (`transformers`) is commented out when the package has a spec
anywhere, or when it repeats a bare token of an earlier line. A line whose packages are all commented out
is commented out as a whole; otherwise the original line is kept above it, commented out, and the line
loses those tokens. Paths are taken relative to the project root (the parent of common.sh's folder).
The result goes to stdout (or --output, or back into common.sh with --in_place); each change, and each
package with several different specs, is reported on stderr.

Example: python3 dedup_pip.py ~/project/auditing-agents/pkq_configs/common.sh > /tmp/common.sh
"""

import argparse
import os
import re
import shlex
import sys

from check_packages import norm

TAKES_VALUE = {"-i", "--index-url", "--extra-index-url", "-f", "--find-links", "-c", "--constraint"}
PIP_RE = re.compile(r"(?:^|\s)pip3?\s+install\s+")
TOKEN_RE = re.compile(r"\"[^\"]*\"|'[^']*'|\S+")
REQ_RE = re.compile(r"\s*([A-Za-z0-9][A-Za-z0-9._-]*)\s*(\[[^\]]*\])?\s*(.*)")
DEPS_RE = re.compile(r"^\[project\]\s*$(?:(?!^\[).)*?^dependencies\s*=\s*\[(.*?)^\s*\]", re.M | re.S)


def split_comment(line):
    m = re.search(r"(^|\s)#", line)
    return (line[: m.start()], line[m.start():]) if m else (line, "")


def parse_req(req):
    # (normalized name, spec) of a requirement string; spec is "" for a bare name, None for a path/url
    req = req.split(";", 1)[0].strip()
    if req.startswith((".", "/", "~")) or "://" in req.split("@", 1)[0]:
        return None
    m = REQ_RE.fullmatch(req)
    return (norm(m.group(1)), m.group(3).strip()) if m else None


def read_req_file(path, seen=None):
    seen = set() if seen is None else seen
    if not os.path.isfile(path) or path in seen:
        print(f"dedup: skipped requirements file {path} (missing or repeated)", file=sys.stderr)
        return []
    seen.add(path)
    reqs = []
    with open(path) as f:
        for line in f:
            code = split_comment(line)[0].strip()
            if not code:
                continue
            if code.startswith(("-r ", "--requirement ")):
                sub = code.split(None, 1)[1]
                reqs += read_req_file(os.path.join(os.path.dirname(path), sub), seen)
            elif not code.startswith("-"):
                reqs.append(code)
    return reqs


def read_project_deps(path):
    p = os.path.join(path, "pyproject.toml")
    if not os.path.isfile(p):
        print(f"dedup: no pyproject.toml in {path}, its dependencies are not read", file=sys.stderr)
        return []
    with open(p) as f:
        m = DEPS_RE.search(f.read())
    return re.findall(r"[\"']([^\"']+)[\"']", m.group(1)) if m else []


def pip_lines(lines):
    # yields (line index, start of the args in the line, [(start, end, unquoted token)]) per `pip install` line
    for i, line in enumerate(lines):
        code = split_comment(line)[0]
        m = PIP_RE.search(code)
        if not m:
            continue
        toks = [(t.start() + m.end(), t.end() + m.end(), shlex.split(t.group(0))[0] if t.group(0) else "")
                for t in TOKEN_RE.finditer(code[m.end():])]
        yield i, toks


def classify(toks):
    # yields (kind, token index, value): kind is "pkg", "local", "reqfile"; stops at a shell operator
    skip = False
    for j, (_, _, t) in enumerate(toks):
        if skip:
            skip = False
            continue
        if t in ("|", "||", "&&", ";") or re.match(r"\d*[<>]", t):
            return
        if t in ("-r", "--requirement"):
            if j + 1 < len(toks):
                yield "reqfile", j + 1, toks[j + 1][2]
            skip = True
        elif t in ("-e", "--editable"):
            continue
        elif t.startswith("-"):
            skip = t in TAKES_VALUE
        elif parse_req(t) is None:
            yield "local", j, t
        else:
            yield "pkg", j, t


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("common_sh")
    ap.add_argument("--output")
    ap.add_argument("--in_place", action="store_true")
    args = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(args.common_sh)))
    with open(args.common_sh) as f:
        lines = f.read().split("\n")

    # specs[name]: [(order, spec, source)] of every occurrence with a version spec, in install order
    specs = {}
    for i, toks in pip_lines(lines):
        no_deps = any(t == "--no-deps" for _, _, t in toks)
        for kind, j, val in classify(toks):
            if kind == "pkg":
                reqs, src = [val], f"line {i + 1}"
            elif kind == "reqfile":
                reqs, src = read_req_file(os.path.join(root, val)), f"line {i + 1}, {val}"
            elif not no_deps:
                reqs, src = read_project_deps(os.path.join(root, os.path.expanduser(val))), f"line {i + 1}, {val}"
            else:
                continue
            for r in reqs:
                p = parse_req(r)
                if p and p[1]:
                    specs.setdefault(p[0], []).append(((i, j), p[1], src))
    for name, occ in specs.items():
        if len({spec for _, spec, _ in occ}) > 1:
            print(f"dedup: {name} has several specs: " + ", ".join(f"{s} ({src})" for _, s, src in occ)
                  + f"; the last, {occ[-1][1]}, is the one installed", file=sys.stderr)

    seen_bare, replaced = set(), {}
    for i, toks in pip_lines(lines):
        entries = list(classify(toks))
        remove = []
        for kind, j, val in entries:
            if kind != "pkg":
                continue
            name, spec = parse_req(val)
            later = [o for o in specs.get(name, []) if o[0] > (i, j)]
            if spec and later:
                last = later[-1]
            elif not spec and name in specs:
                last = specs[name][-1]
            elif not spec and name in seen_bare:
                last = None
            else:
                if not spec:
                    seen_bare.add(name)
                continue
            why = f"installed as {last[1]} ({last[2]})" if last else "already installed on an earlier line"
            print(f"dedup: line {i + 1}: commented out {val}, {why}", file=sys.stderr)
            remove.append(j)
        if not remove:
            continue
        indent = re.match(r"\s*", lines[i]).group(0)
        commented = indent + "# " + lines[i][len(indent):]
        if len(remove) == len(entries):
            replaced[i] = [commented]
            continue
        line = lines[i]
        for j in sorted(remove, reverse=True):
            s, e, _ = toks[j]
            if e < len(line) and line[e] in " \t":
                while e < len(line) and line[e] in " \t":
                    e += 1
            else:
                while s > 0 and line[s - 1] in " \t":
                    s -= 1
            line = line[:s] + line[e:]
        replaced[i] = [commented, line]

    out = "\n".join(l for i, line in enumerate(lines) for l in replaced.get(i, [line]))
    if args.in_place:
        args.output = args.common_sh
    if args.output:
        with open(args.output, "w") as f:
            f.write(out)
    else:
        sys.stdout.write(out)


if __name__ == "__main__":
    main()
