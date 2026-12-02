#!/bin/bash
# kmod-compdb: compile_commands.json for clangd from an out-of-tree module build.
#
# Usage: kmod-compdb [<kbuild-output-dir>]
#   Run from the project root after `make`. The argument is the directory
#   kbuild compiled in (the M= directory); default `build` when it exists,
#   otherwise the project root.
#
# The kernel headers ship kbuild's own generator, which reads the .cmd files
# an (incremental or full) build left behind, so no build wrapper is needed.
# Three fixes make its output usable here:
#   - a Makefile that stages sources into an output directory before building
#     (sc0710 copies lib/ to build/lib/) yields entries for the copies; each
#     is mapped back to the source of the same relative path when one exists,
#     so clangd answers for the files that are actually edited;
#   - generated files (*.mod.c) and kernel-tree files are dropped;
#   - gcc-only flags that clangd rejects are stripped, which avoids a .clangd
#     file in the project.
# The database is written to the project root: that is the path Serena
# fingerprints to notice a changed database.
set -eu

root=$PWD
out=${1:-}
if [ -z "$out" ]; then
    if [ -d "$root/build" ]; then out=build; else out=.; fi
fi
out=$(cd "$out" && pwd)

rel=$(uname -r)
gen="/lib/modules/$rel/build/scripts/clang-tools/gen_compile_commands.py"
if [ ! -f "$gen" ]; then
    echo "kmod-compdb: $gen not found: are the kernel headers for $rel mounted?" >&2
    exit 1
fi

raw=$(mktemp)
trap 'rm -f "$raw"' EXIT
# /usr/bin/python3 with -I: the system interpreter, not a venv, and no imports
# from the project directory.
/usr/bin/python3 -I "$gen" -d "$out" -o "$raw" "$out"

/usr/bin/python3 -I - "$root" "$out" "$raw" <<'PY'
import json
import os
import re
import sys

root, out, raw = sys.argv[1:4]
# Flags of a gcc-built kernel that clangd 21 reports as unknown arguments.
drop = re.compile(
    r" (?:-mpreferred-stack-boundary=\S+|-mindirect-branch=\S+"
    r"|-mindirect-branch-register|-fno-allow-store-data-races"
    r"|-fzero-init-padding-bits=\S+|-fmin-function-alignment=\S+"
    r"|-fconserve-stack|-fsanitize=bounds-strict|-mrecord-mcount)(?= |$)"
)
entries = []
with open(raw) as fh:
    for entry in json.load(fh):
        path = entry["file"]
        if path.endswith(".mod.c"):
            continue
        if path.startswith(out + os.sep):
            source = os.path.join(root, os.path.relpath(path, out))
            if os.path.isfile(source):
                path = source
                # The command names the source relative to its directory;
                # the same relative path under the root is the real file.
                if entry.get("directory") == out:
                    entry["directory"] = root
        if not path.startswith(root + os.sep):
            continue
        entry["file"] = path
        entry["command"] = drop.sub("", entry["command"])
        entries.append(entry)
if not entries:
    sys.exit("kmod-compdb: no compile commands found under %s: run make first" % out)
with open(os.path.join(root, "compile_commands.json"), "w") as fh:
    json.dump(entries, fh, indent=1)
print("kmod-compdb: %d entries -> %s/compile_commands.json" % (len(entries), root))
PY
