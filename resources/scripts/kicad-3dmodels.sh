#!/bin/bash
# kicad-3dmodels -- extract the stock 3D models a KiCad board references from the
# kicad-packages3d package into /usr/share/kicad/3dmodels.
#
# The package is 4.77 GB installed and is not baked into the image; this fetches
# the .deb (about 361 MB), unpacks only the referenced files and keeps them in the
# directory launch.sh bind-mounts from .claudeproject/kicad-3dmodels.
set -euo pipefail

DEST=/usr/share/kicad/3dmodels
WORK=/tmp/kicad-3dmodels
PKG_PREFIX=./usr/share/kicad/3dmodels/

usage() {
    cat <<'USAGE'
Usage: kicad-3dmodels [-h|--help] <board.kicad_pcb>...

Extracts the stock 3D models the boards reference from kicad-packages3d into
/usr/share/kicad/3dmodels. Models already present are kept; project-local
(${KIPRJMOD} or absolute) references are listed as skipped.

When a model is missing the first fetch needs network access: it downloads
kicad-packages3d (about 361 MB) into /tmp/kicad-3dmodels/ and runs
`sudo apt-get update` when the apt lists are absent or the download fails.

Exit status: 0 all stock models present, 1 an error or models missing from the
package, 2 no arguments.
USAGE
}

case "${1:-}" in
    -h|--help)
        usage
        exit 0
        ;;
esac

if [ "$#" -lt 1 ]; then
    usage >&2
    exit 2
fi

for board in "$@"; do
    if [ ! -f "$board" ]; then
        echo "kicad-3dmodels: board not found: $board" >&2
        exit 1
    fi
done

if [ ! -d "$DEST" ] || [ ! -w "$DEST" ]; then
    echo "kicad-3dmodels: $DEST is missing or not writable" >&2
    exit 1
fi

# One path per (model ...) reference, quoted or unquoted.
refs=$(grep -hoE '\(model +("[^"]+"|[^[:space:])]+)' "$@" \
    | sed -E 's/^\(model +//; s/^"//; s/"$//' | sort -u) || true

# Only paths under the stock model directory can come from kicad-packages3d. The
# ${KICAD<n>_3DMODEL_DIR} prefix is the current stock directory; ${KISYS3DMOD} and .wrl
# models are what boards from older KiCad versions reference, so they count as stock
# too. ${KIPRJMOD}, absolute and other-variable references live with the project, so
# they are reported as skipped rather than errors; paths containing '..' are skipped so
# a board cannot steer extraction outside $DEST.
wanted=()
skipped=()
while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    # shellcheck disable=SC2016 # literal ${...} variable names as written in boards
    case "$ref" in
        '${KICAD'[0-9]*'_3DMODEL_DIR}/'*|'${KISYS3DMOD}/'*)
            rel="${ref#*/}"
            case "$rel" in
                *..*|/*) skipped+=("$ref") ;;
                *.3dshapes/*) wanted+=("$rel") ;;
                *) skipped+=("$ref") ;;
            esac
            ;;
        *)
            skipped+=("$ref")
            ;;
    esac
done <<<"$refs"

missing=()
present=0
for rel in "${wanted[@]}"; do
    if [ -f "$DEST/$rel" ]; then
        present=$((present + 1))
    else
        missing+=("$rel")
    fi
done

print_skipped() {
    if [ "${#skipped[@]}" -gt 0 ]; then
        echo "skipped (not a stock model path): ${#skipped[@]}"
        printf '  %s\n' "${skipped[@]}"
    fi
}

if [ "${#missing[@]}" -eq 0 ]; then
    echo "all ${#wanted[@]} stock models present"
    print_skipped
    exit 0
fi

# The .deb is cached in $WORK so a second board does not repeat the 361 MB download.
mkdir -p "$WORK"

debs=("$WORK"/kicad-packages3d_*.deb)
if [ ! -f "${debs[0]}" ]; then
    download_deb() { (cd "$WORK" && apt-get download kicad-packages3d); }
    lists=(/var/lib/apt/lists/*_Packages*)
    if [ ! -e "${lists[0]}" ]; then
        sudo apt-get update
    fi
    # Update only when no lists exist (images ship none); a 404 on a superseded .deb gets one update-and-retry.
    if ! download_deb; then
        sudo apt-get update
        if ! download_deb; then
            echo "kicad-3dmodels: download of kicad-packages3d failed" >&2
            exit 1
        fi
    fi
    debs=("$WORK"/kicad-packages3d_*.deb)
fi
deb="${debs[0]}"

# List the archive once and intersect with the wanted paths: the match is an exact set
# difference, not a glob, and only the named members are extracted, which takes seconds
# where unpacking the whole package writes 4.77 GB.
members="$WORK/members.txt"
dpkg-deb --fsys-tarfile "$deb" | tar -t >"$members"

want_list="$WORK/wanted.txt"
found_list="$WORK/found.txt"
printf '%s\n' "${missing[@]/#/$PKG_PREFIX}" >"$want_list"
grep -Fxf "$want_list" "$members" >"$found_list" || true

extracted=0
if [ -s "$found_list" ]; then
    # Members are extracted into a staging directory with --no-same-owner (a rootless
    # user namespace cannot chown to the archive's root owner) and then copied, so tar
    # never applies owner or mode to the directories under /usr/share/kicad.
    stage=$(mktemp -d "$WORK/stage.XXXXXX")
    dpkg-deb --fsys-tarfile "$deb" | tar -x --no-same-owner -C "$stage" -T "$found_list"
    while IFS= read -r member; do
        rel="${member#"$PKG_PREFIX"}"
        mkdir -p "$DEST/$(dirname "$rel")"
        cp "$stage/$member" "$DEST/$rel"
        extracted=$((extracted + 1))
    done <"$found_list"
    rm -rf "$stage"
fi

# Wanted paths absent from the package (a renamed or retired model) fail the run so
# the caller sees which footprints will render without a body.
unresolved=$(grep -Fxvf "$found_list" "$want_list" || true)
unresolved_count=0
if [ -n "$unresolved" ]; then
    unresolved_count=$(printf '%s\n' "$unresolved" | wc -l)
fi

echo "present: $present, extracted: $extracted, skipped: ${#skipped[@]}, unresolved: $unresolved_count"
print_skipped
if [ "$unresolved_count" -gt 0 ]; then
    version=$(basename "$deb" | cut -d_ -f2)
    echo "unresolved (not in kicad-packages3d $version):"
    printf '%s\n' "$unresolved" | sed "s|^$PKG_PREFIX|  |"
    exit 1
fi
