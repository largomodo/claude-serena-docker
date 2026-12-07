#!/bin/bash
# REA (rea-agents, https://github.com/morluto/rea) install shared by
# Dockerfile.x86, Dockerfile.68k (frida removed) and Dockerfile.android (frida
# kept) (pin from the x-rea-toolchain anchor in docker-compose.yml). REA is
# the MCP server and CLI that drives the baked Ghidra; init-workspace.sh
# registers it through the harness hook at launch
# (register_rea_mcp) and installs the bundled skill into the harness's skill
# directory.
#
# A global npm install into its own prefix keeps REA's node_modules out of
# the base image's /usr/lib/node_modules, and the pinned version makes the
# image reproducible: `rea update` is deliberately unsupported (the prefix is
# root-owned, like Serena's clone); bump REA_VERSION and rebuild instead.
# The npm cache is cleared because the ~400 MB of tarballs would otherwise
# stay in the layer. Node and npm are the ones install-node.sh put at
# /opt/node: the calling Dockerfile runs that script and prepends
# /opt/node/bin to PATH before this one, because REA's launcher exits on a
# Node outside its engines.node range and the base image's apt Node is older.
#
# Usage: install-rea.sh <rea_version> [keep-frida]
#   e.g. install-rea.sh 7.0.0
#        install-rea.sh 7.0.0 keep-frida
set -eux

if [ $# -lt 1 ] || [ $# -gt 2 ] || [ -z "$1" ] \
    || { [ $# -eq 2 ] && [ "$2" != "keep-frida" ]; }; then
    echo "Usage: $0 <rea_version> [keep-frida]" >&2
    exit 2
fi

REA_VERSION="$1"
# keep-frida is opt-in so the one-argument form used by x86 and 68k keeps
# deleting the module; any other second argument is a usage error rather
# than a silent default.
KEEP_FRIDA=false
if [ $# -eq 2 ]; then
    KEEP_FRIDA=true
fi
REA_PREFIX=/opt/rea
REA_PACKAGE="${REA_PREFIX}/lib/node_modules/rea-agents"

# `frida` is REA's only optional dependency: a 110 MB native agent for
# dynamic instrumentation that the x86 and 68k images do not use.
# --omit=optional asks npm to skip it, and the module is removed afterwards
# as well because npm has ignored that flag for global installs (seen with
# npm 9.2); REA treats a missing optional dependency as "frida unavailable"
# and every Ghidra-backed command still works. The android image passes
# keep-frida because REA's Frida provider needs the module, so that install
# runs without the flag and then checks the module is present.
if [ "${KEEP_FRIDA}" = true ]; then
    npm install -g --prefix "${REA_PREFIX}" "rea-agents@${REA_VERSION}"
else
    npm install -g --prefix "${REA_PREFIX}" --omit=optional "rea-agents@${REA_VERSION}"
fi
if [ "${KEEP_FRIDA}" = true ]; then
    test -f "${REA_PACKAGE}/node_modules/frida/package.json"
else
    rm -rf "${REA_PACKAGE}/node_modules/frida"
fi
npm cache clean --force
rm -rf /root/.npm

# /usr/local/bin/rea is a wrapper, not a symlink: REA's entry script starts
# through `#!/usr/bin/env node`, so a caller whose PATH lacks /opt/node/bin
# (sudo's secure_path, an MCP client with a reduced environment) would run it
# on the apt Node and hit the engine check. The wrapper puts /opt/node/bin
# first for REA and everything it spawns.
cat > /usr/local/bin/rea <<EOF
#!/bin/sh
PATH="/opt/node/bin:\${PATH}" exec "${REA_PREFIX}/bin/rea" "\$@"
EOF
chmod 0755 /usr/local/bin/rea

# The version check catches a dist-tag or range sneaking in through the
# pin, and runs with the apt Node first on PATH so it also proves the wrapper
# selects /opt/node; the skill check guards the path register_rea_mcp copies from.
test "$(PATH="/usr/bin:/bin" /usr/local/bin/rea --version)" = "${REA_VERSION}"
test -f "${REA_PACKAGE}/skills/reverse-engineer-anything/SKILL.md"
test -f "${REA_PACKAGE}/bridge/ghidra/ReaGhidraBridge.java"
