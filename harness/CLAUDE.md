# CLAUDE.md

Agent harness definitions: one directory per agent CLI that runs in the container.

## Index

| Path | What | Read when |
| --- | --- | --- |
| `claude/Dockerfile` | Builds `claude-env-base` FROM `agent-env-common`: Claude Code install, managed settings, shell aliases, `container.sh` staged as `harness.sh`, `ENV HARNESS=claude HARNESS_CMD=claude`, version check, trafilatura step last | Changing the Claude Code install or its image-level defaults |
| `claude/container.sh` | Container hooks: claude-config clone/refresh, tool-sheet copy to `~/.claude/claude-env.md`, `.claude.json` first-launch handoff, `claude mcp` registration (remove-then-add), skill copy, Serena context `claude-code` | Changing claude startup, MCP registration or tool-sheet delivery |
| `claude/host.sh` | Host hooks: forwards `CLAUDE_CODE_OAUTH_TOKEN`, pre-creates `.claudeproject/.claude`, mounts `.claude` and the `.claude.json` first/consecutive decision (`CLAUDE_JSON_MOUNTED`) | Changing claude mounts or the credential handoff |
| `claude/managed-settings.json` | Claude Code managed settings baked into `/etc/claude-code/`: Artifact and WebFetch denied, session-URL trailer off, classic renderer; outranks the persisted user settings | Adding container-wide Claude Code defaults |
| `claude/.bash_aliases` | Alias running Claude Code with `--dangerously-skip-permissions` | Changing default Claude CLI flags |
| `pi/Dockerfile` | Builds `pi-env-base` FROM `agent-env-common`: Pi install pinned by `PI_VERSION` (npm, `--ignore-scripts`), `container.sh` and `serena-context.yml` staged, `ENV HARNESS=pi HARNESS_CMD=pi`, version check, trafilatura step last | Bumping Pi, changing the Pi install |
| `pi/container.sh` | Container hooks: `~/.pi/agent` creation, tool-sheet copy to `~/.pi/agent/APPEND_SYSTEM.md`, warnings for project `.pi` overrides, `pi mcp add` registration with explicit exposure, skill copy to `~/.pi/agent/skills`, Serena context file path | Changing Pi startup, MCP registration or tool-sheet delivery |
| `pi/host.sh` | Host hooks: forwards `OPENROUTER_API_KEY` (warns when empty), pre-creates `.piproject/.pi`, mounts `.pi` | Changing Pi mounts or credentials |
| `pi/serena-context.yml` | Serena context for Pi (derived from Serena's claude-code context, without Claude-specific prompt text) | Bumping Serena, changing how Serena presents itself to Pi |
| `README.md` | Hook contracts, identity rules, ordering rules, Adding a harness | Writing or reviewing a harness |
