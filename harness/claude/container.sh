#!/bin/bash
# Claude Code hooks for init-workspace.sh and mcp-reregister, staged at
# /usr/local/share/claude-env/harness.sh. Sourced, never executed: functions
# only, nothing runs at source time. Hooks may read WORKSPACE_DIR, PERSIST_DIR,
# TEMPLATE_DIR, HOME_DIR and VARIANT and call warn() (from variant.sh).
#
# Under the callers' set -e, conditionals here use if/then/fi, never a
# trailing `[ ... ] && ...`.

# Config setup and tool-sheet delivery. Called as a plain statement in the
# main shell: it may exit 1 and it arms an EXIT trap.
harness_provision() {
    local CLAUDE_CONFIG_REPO="https://github.com/largomodo/claude-config.git"
    local TMPCLONE

    # Claude Config (Git-based)
    if [ ! -d "$HOME_DIR/.claude/.git" ]; then
        echo "Provisioning .claude config from remote..."
        TMPCLONE=$(mktemp -d)
        if git clone --depth 1 "$CLAUDE_CONFIG_REPO" "$TMPCLONE"; then
            shopt -s dotglob
            if mv "$TMPCLONE"/* "$HOME_DIR/.claude/"; then
                echo "  Successfully cloned claude-config."
            else
                warn "claude-config cloned but some files could not be moved into ~/.claude (pre-populated directory?) -- see errors above"
            fi
            shopt -u dotglob
            rm -rf "$TMPCLONE"
        else
            rm -rf "$TMPCLONE"
            echo "  Error: Failed to clone claude-config."
            exit 1
        fi
    else
        echo "Refreshing .claude config..."
        if (cd "$HOME_DIR/.claude" && git pull --rebase); then
            echo "  Config updated."
        else
            warn "Failed to update .claude config (network issue or conflict)."
        fi
    fi

    # Container tool sheet
    # Runs on every launch, before the binary-variant early exit in the
    # entrypoint, so x86 and snes receive it too. Unconditional cp because the
    # state folder's .claude persists across image rebuilds -- a
    # first-launch-only copy would go stale once the image ships an updated
    # sheet. Missing sheet is fatal: it is a baked artifact every variant
    # Dockerfile must produce via its concat+check RUN, and a silent start
    # without it would defeat deterministic delivery. The file stays untracked
    # in the claude-config checkout, so the `git pull --rebase` above never
    # conflicts with it.
    if [ -f "$TEMPLATE_DIR/claude-env.md" ]; then
        cp "$TEMPLATE_DIR/claude-env.md" "$HOME_DIR/.claude/claude-env.md"
        echo "  Installed container tool sheet."
    else
        echo "  Error: container tool sheet not found in $TEMPLATE_DIR -- image was built without the concat+check step; rebuild with ./build.sh <tag> $VARIANT"
        exit 1
    fi

    # Handle .claude.json
    # launch.sh decides first vs consecutive launch (.claude.json present with
    # hasCompletedOnboarding true) and passes the verdict as CLAUDE_JSON_MOUNTED.
    # This hook never inspects ~/.claude.json itself. launch.sh decides because
    # the onboarding marker guards against a half-written .claude.json: a file
    # present but without hasCompletedOnboarding must not be treated as mounted.
    # An absent variable (bare docker run) means first launch, so the file is still
    # persisted on exit. The rejected alternative is failing fast on an unset
    # variable; persisting is harmless on a consecutive launch and never loses auth.
    if [ "${CLAUDE_JSON_MOUNTED:-false}" = true ]; then
        echo ".claude.json is bind-mounted -- consecutive launch."
    else
        echo ".claude.json not mounted -- first launch. Will persist after session."
        # shellcheck disable=SC2329
        persist_on_exit() {
            if [ -f "$HOME_DIR/.claude.json" ]; then
                cp "$HOME_DIR/.claude.json" "$PERSIST_DIR/.claude.json"
                echo "Persisted .claude.json for next launch."
            fi
        }
        # Armed on first launch only: on later launches the file is bind-mounted,
        # so the host copy is already live. An unset CLAUDE_JSON_MOUNTED lands here
        # too: a container started without launch.sh has no mount, so the trap is
        # what keeps the file from being lost on exit.
        trap persist_on_exit EXIT
    fi
}

# harness_mcp_register <name> <direct|deferred> [K=V ...] -- <cmd...>
# `claude mcp add` refuses with already-exists and keeps the registered
# command, and the registration lives in the persisted .claude.json.
# Remove-then-add converges the command on every launch; the remove fails
# harmlessly when no registration exists, which is the normal first-run case
# and the only `|| true` in the startup path. The exposure argument is ignored:
# Claude Code has no exposure concept.
harness_mcp_register() {
    local name="$1" env_args=()
    shift 2
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        env_args+=(-e "$1")
        shift
    done
    if [ "$#" -gt 0 ]; then
        shift
    fi
    claude mcp remove "$name" >/dev/null 2>&1 || true
    claude mcp add "$name" "${env_args[@]}" -- "$@" >/dev/null 2>&1
}

# harness_mcp_unregister <name>: removes the registration so a server of
# another variant does not stay in the shared state folder; the `|| true`
# covers "no registration".
harness_mcp_unregister() {
    claude mcp remove "$1" >/dev/null 2>&1 || true
}

# harness_install_skill <dir>: copies a bundled skill directory into
# ~/.claude/skills, which here is the claude-config checkout. claude-config's
# .gitignore allowlists skills/**, so the copy shows as untracked in that
# checkout; that is never a conflict for the `git pull --rebase` in
# harness_provision, which touches only tracked paths. A .git/info/exclude
# entry cannot hide it (a .gitignore negation outranks info/exclude), so a
# clean `git status` needs a `skills/<name>/` line in claude-config's own
# .gitignore. Copied on every launch so an image bump replaces the persisted
# copy.
harness_install_skill() {
    local src="$1"
    local dst
    dst="$HOME_DIR/.claude/skills/$(basename "$src")"

    mkdir -p "$(dirname "$dst")"
    rm -rf "$dst"
    if cp -r "$src" "$dst"; then
        echo "  Installed $(basename "$src") skill into ~/.claude/skills."
    else
        warn "skill copy failed -- copy $src to $dst manually"
    fi
}

# harness_uninstall_skill <name>: removes a bundled skill another variant
# copied into ~/.claude/skills, so the shared state folder does not keep a skill
# whose tools this image lacks. An absent skill is success; a name with a slash
# is refused, so only a direct child of the skills directory can go. Under claude the
# directory is the untracked copy inside the claude-config checkout.
harness_uninstall_skill() {
    local name="$1" dst
    case "$name" in
        '' | . | .. | */*) return 1 ;;
    esac
    dst="$HOME_DIR/.claude/skills/$name"
    if [ -e "$dst" ]; then
        if ! rm -rf "$dst"; then
            return 1
        fi
        echo "  Removed $name skill from ~/.claude/skills."
    fi
    return 0
}

# Value for `serena start-mcp-server --context`.
harness_serena_context() {
    echo claude-code
}

# Command that starts a session.
harness_start_hint() {
    echo claude
}
