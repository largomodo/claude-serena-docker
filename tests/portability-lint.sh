#!/usr/bin/env bash
# Portability lint for the host-side scripts (launch.sh, build.sh,
# darwin-variants.sh, harness/*/host.sh, harness/*/providers/*.sh): they run on
# macOS, whose /bin/bash is 3.2 with BSD userland. `bash -n` accepts every
# bash-4 construct, and BSD userland is unavailable before the Mac, so this
# grep-level lint is the only guard until a run on the Mac or under bash 3.2
# (docker run --rm -v "$PWD":/repo:ro bash:3.2 bash /repo/tests/launch-providers.sh).
# Flags: the case-conversion expansions ${x,} ${x,,} ${x^} ${x^^} (with or
# without a pattern), associative arrays and namerefs (declare, local or
# typeset with -A or -n, flags in one cluster or split as -g -A), mapfile, readarray, sed -i in any flag spelling
# and position (-i, -Ei, -n -i, -e script -i, --in-place), sha256sum, timeout as a command (also after
# if, while, until, !, sudo, command, env, exec, time, nohup, nice, xargs), xargs -r and --no-run-if-empty,
# case anywhere inside a $( ) (found by paren-depth tracking across lines),
# and readlink -f outside enable_kernel_headers and enable_usb_disk (the
# Linux-only device functions).
# It also requires the first line of launch.sh and build.sh to be
# #!/usr/bin/env bash: macOS ships bash 3.2 as /bin/bash while a newer bash
# (Homebrew) lives elsewhere, and env picks the first bash on PATH, the one the
# user's shell and the bash:3.2 test run use. tests/ is not linted: it runs on Linux and in the bash:3.2
# image. Comments are dropped with a heuristic (a # after whitespace outside
# quotes), so a hit in a string literal is a false positive to fix by rewording.
# PORTABILITY_LINT_ROOT lints another tree (the test's scratch copy).
# Usage: tests/portability-lint.sh; exit 0 clean, 1 with every hit as file:line: construct.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT="${PORTABILITY_LINT_ROOT:-$(dirname "$HERE")}"
HITS=0

# scan <file>: the awk program prints "<name>:<line>: <construct>" per hit.
# Constructs that need a state machine (case inside $( ) by paren depth and
# quote state, readlink -f by function) are tracked across lines; the rest are
# one regex each. The quote char comes in as -v sq because the program itself
# sits in single quotes.
scan() {
    awk -v name="$1" -v sq="'" '
    function strip(s,   i, c, q, out, prev) {
        q = ""
        out = ""
        prev = " "
        for (i = 1; i <= length(s); i++) {
            c = substr(s, i, 1)
            if (q == "") {
                if (c == sq || c == "\"") {
                    q = c
                } else if (c == "#" && prev ~ /[[:space:]]/) {
                    break
                } else if (c == "\\") {
                    out = out c substr(s, i + 1, 1)
                    i++
                    prev = "x"
                    continue
                }
            } else if (c == q) {
                q = ""
            }
            out = out c
            prev = c
        }
        return out
    }
    function incase(s,   i, n, c, nx, p) {
        n = length(s)
        p = " "
        for (i = 1; i <= n; i++) {
            c = substr(s, i, 1)
            nx = substr(s, i + 1, 1)
            if (q == sq) {
                if (c == sq) { q = "" }
            } else if (c == "\\") {
                i++
            } else if (q == "\"") {
                if (c == "\"") {
                    q = ""
                } else if (c == "$" && nx == "(") {
                    qs[++depth] = q
                    q = ""
                    i++
                }
            } else if (c == sq || c == "\"") {
                q = c
            } else if (c == "#" && p ~ /[[:space:]]/) {
                break
            } else if (c == "$" && nx == "(") {
                qs[++depth] = q
                i++
            } else if (depth > 0 && c == "(") {
                qs[++depth] = q
            } else if (depth > 0 && c == ")") {
                q = qs[depth--]
            } else if (depth > 0 && p !~ /[A-Za-z0-9_]/ && substr(s, i, 4) == "case" && substr(s, i + 4, 1) ~ /[[:space:]]/) {
                depth = 0
                q = ""
                return 1
            }
            p = c
        }
        return 0
    }
    # hit(what): reports one finding for the current input line as
    # <file>:<line>: <construct>.
    function hit(what) {
        print name ":" NR ": " what
    }
    BEGIN { fn = ""; depth = 0; q = "" }
    {
        line = $0
        if (line ~ /^[[:space:]]*#/) { next }
        l = strip(line)
        if (l ~ /^[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{/) {
            fn = l
            sub(/\(\).*/, "", fn)
        } else if (l ~ /^\}[[:space:]]*$/) {
            fn = ""
        }
        if (l ~ /[$][{]!?[A-Za-z_0-9@*][A-Za-z0-9_]*(\[[^]]*\])?(,|\^)/) { hit("case-conversion expansion") }
        if (l ~ /(declare|local|typeset)([[:space:]]+-[A-Za-z]+)*[[:space:]]+-[A-Za-z]*[An]/) { hit("associative array or nameref (declare/local/typeset -A, -n)") }
        if (l ~ /(^|[^A-Za-z0-9_])(mapfile|readarray)([^A-Za-z0-9_]|$)/) { hit("mapfile/readarray") }
        if (match(l, /(^|[^A-Za-z0-9_-])sed[[:space:]]/)) {
            rest = substr(l, RSTART + RLENGTH)
            sub(/[|;&].*/, "", rest)
            if (rest ~ /(^|[[:space:]])(-[A-Za-z]*i[A-Za-z]*|--in-place)([[:space:]=]|$)/) { hit("sed -i") }
        }
        if (l ~ /sha256sum/) { hit("sha256sum") }
        if (l ~ /(^|[;&|({!]|(^|[[:space:]])(then|do|else|if|elif|while|until|sudo|command|env|exec|time|nohup|nice|xargs))[[:space:]]*timeout[[:space:]]/) { hit("timeout") }
        if (l ~ /xargs[[:space:]]+(-[^[:space:]]+[[:space:]]+)*(-[A-Za-z0-9]*r|--no-run-if-empty)/) { hit("xargs -r") }
        if (l ~ /readlink[[:space:]]+-f/ && fn != "enable_kernel_headers" && fn != "enable_usb_disk") {
            hit("readlink -f outside enable_kernel_headers and enable_usb_disk")
        }
        if (incase(line)) { hit("case inside $( )") }
    }
    ' "$2"
}

FILES=("$ROOT/launch.sh" "$ROOT/build.sh" "$ROOT/darwin-variants.sh")
for f in "$ROOT"/harness/*/host.sh "$ROOT"/harness/*/providers/*.sh; do
    if [ -f "$f" ]; then
        FILES+=("$f")
    fi
done

for f in "${FILES[@]}"; do
    if [ ! -f "$f" ]; then
        echo "${f#"$ROOT"/}:0: file missing" >&2
        HITS=$((HITS + 1))
        continue
    fi
    out=$(scan "${f#"$ROOT"/}" "$f")
    if [ -n "$out" ]; then
        echo "$out"
        HITS=$((HITS + $(printf '%s\n' "$out" | wc -l)))
    fi
done

for f in launch.sh build.sh; do
    if [ "$(head -n 1 "$ROOT/$f")" != "#!/usr/bin/env bash" ]; then
        echo "$f:1: first line is not #!/usr/bin/env bash"
        HITS=$((HITS + 1))
    fi
done

echo "portability-lint: $HITS hit(s)"
[ "$HITS" -eq 0 ]
