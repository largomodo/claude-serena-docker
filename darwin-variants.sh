# shellcheck shell=bash
# The macOS (Apple Silicon) allowlist, sourced by launch.sh and build.sh so the
# two cannot disagree. java and java-angular build and run on arm64; every other
# variant is Linux- and amd64-only (Ghidra, device passthrough, kernel headers).
# A variant name is edited in two places: the case in darwin_variant_allowed
# (launch.sh's gate) and the echo list in darwin_variants (build.sh's default
# build set); editing one leaves launch.sh and build.sh disagreeing.
# image-dev and java-docker are added here by hand, and only after their macOS
# run works: a small fix is made, a complex rework is left out of the list.
# Bash 3.2 compatible: sourced by the host-side scripts.

# darwin_variant_allowed <variant>: status 0 for an allowed variant.
darwin_variant_allowed() {
    case "$1" in
        java|java-angular)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# darwin_variants: the allowed names, space-separated, in one line.
darwin_variants() {
    echo "java java-angular"
}
