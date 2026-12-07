#!/bin/bash
# Re-registers this image's MCP servers with the agent harness: the same
# register_variant_mcps pass init-workspace.sh runs at container start, so the
# manual path and the automatic one cannot drift. Installed as
# /usr/local/bin/mcp-reregister. Names no harness: the harness hook file
# decides how a registration is stored.
set -e

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    echo "Usage: mcp-reregister   (re-registers this image's MCP servers; takes no arguments)"
    exit 0
fi
if [ "$#" -gt 0 ]; then
    echo "Usage: mcp-reregister   (takes no arguments)" >&2
    exit 1
fi

TEMPLATE_DIR="/usr/local/share/claude-env"

# shellcheck source=variant.sh
source "$TEMPLATE_DIR/variant.sh"
require_harness
# shellcheck source=../../harness/claude/container.sh
source "$TEMPLATE_DIR/harness.sh"

register_variant_mcps
echo "MCP servers re-registered. Reload or restart the running agent session to see the changes."
