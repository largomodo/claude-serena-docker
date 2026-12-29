# Providers and authentication

Which company receives a session's content is decided by the provider chosen at launch (`--provider`). This page lists the credentials, the routing rules and the per-harness behaviour. Back to the [README](../README.md).

## Credentials

The credential belongs to the selected provider (see `--provider` in [launch.md](launch.md)): `CLAUDE_CODE_OAUTH_TOKEN` for `anthropic`, `OPENROUTER_API_KEY` for `openrouter`.

Create a `.env` file in the project root (it is gitignored):

```bash
# .env
CLAUDE_CODE_OAUTH_TOKEN=your-token-here
```

`launch.sh` sources this file and passes the selected provider's variables into the container. You can also export a variable in your shell — shell-exported values take precedence over `.env`.

If no token is provided, Claude Code will prompt for interactive authentication on first launch.

**Pi** authenticates with an OpenRouter key instead:

```bash
# .env
OPENROUTER_API_KEY=your-key-here
```

`launch.sh --harness pi` forwards the key into the container; a shell-exported value wins over `.env`, as for the Claude token. Never run `/login` inside the container: the key arrives through the environment, and Pi has no permission layer, so every process in the container can read it. Set a spending limit on the key. `launch.sh` warns when the key is empty.

With only `OPENROUTER_API_KEY` set, Pi starts on the `openrouter` provider with the `~anthropic/claude-sonnet-latest` alias as its default model, so the first prompt works without `/model`. Pick another model with `/model` (or `pi --model openrouter/<id>`); a choice saved there persists per project in `.piproject/.pi/agent/settings.json` and is kept on later launches. `OPENROUTER_PI_MODEL` in `.env` names the default instead and is written on every launch, replacing a saved choice.

Variables read from `.env` (or the shell; a shell value wins). `launch.sh` forwards only the variables of the selected provider, by name (`-e NAME`), so no value appears on the `docker run` argument list. `.env.example` lists the same names with empty values; copy it to `.env`.

| Variable | Meaning | Used by |
| --- | --- | --- |
| `CLAUDE_CODE_OAUTH_TOKEN` | Claude subscription token | claude/anthropic |
| `GATEWAY_API_KEY` | The single bearer key of the company LLM gateway | claude/gateway |
| `GATEWAY_BASE_URL` | Gateway root, no trailing slash and no `/v1`; each harness appends its own suffix. Lives in `.env` only and is never printed | claude/gateway |
| `GATEWAY_MODELS` | Comma-separated model IDs served on the Chat Completions route | pi/gateway, opencode/gateway |
| `GATEWAY_MESSAGES_MODELS` | Comma-separated model IDs served on the Messages route | pi/gateway, opencode/gateway |
| `GATEWAY_PI_MODEL` | Default model Pi uses on the gateway, one of the listed IDs, written on every launch; empty keeps the stored default, else the first listed ID | pi/gateway |
| `GATEWAY_CODEX_MODEL` | Model Codex uses on the gateway | codex/gateway |
| `GATEWAY_OPENCODE_MODEL` | Startup model OpenCode uses on the gateway, as `gateway/<id>` or `gateway-messages/<id>`; defaults to the first Messages ID, else the first Chat Completions ID | opencode/gateway |
| `GATEWAY_{FABLE,OPUS,SONNET,HAIKU,SUBAGENT}_MODEL` | Model per Claude Code role | claude/gateway |
| `OPENROUTER_API_KEY` | OpenRouter key | claude/openrouter, pi/openrouter, codex/openrouter, opencode/openrouter (required) |
| `OPENROUTER_{FABLE,OPUS,SONNET,HAIKU,SUBAGENT}_MODEL` | Model per Claude Code role; defaults to the `~anthropic/claude-*-latest[1m]` aliases | claude/openrouter |
| `OPENROUTER_PI_MODEL` | Default model Pi uses on OpenRouter, written on every launch; empty keeps a model saved with `/model`, else seeds the `~anthropic/claude-sonnet-latest` alias | pi/openrouter |
| `OPENROUTER_CODEX_MODEL` | Model Codex uses on OpenRouter; defaults to the `~openai/gpt-sol-latest` alias | codex/openrouter |
| `OPENROUTER_OPENCODE_MODEL` | Startup model OpenCode uses on OpenRouter; defaults to `openrouter/~anthropic/claude-sonnet-latest` | opencode/openrouter |

`--provider` is command-line only and one provider applies per launch: no `.env` line selects it, and a launch never mixes providers.

## Routing invariants

The provider decides which company receives the session's content, so selection is strict and routing is checked at every step:

- I1: only the selected provider's variables are named on `docker run`; a credential of another provider never reaches the container, whether it sits in `.env` (with or without `export`) or in the host shell.
- I2: no secret value appears on the `docker run` argument list; forwarding is `-e NAME` with the value exported.
- I3: the configuration the image writes selects the chosen provider. `provider_container_provision` is fatal on failure, so a launch whose provider configuration cannot be written stops instead of starting unrouted; a container with no resolvable provider exits (codex has no default provider).
- I4: the gateway URL appears in no tracked file and in no script output. State folders may contain it; each has its own `*` `.gitignore`.
- I5 (best effort): stored credentials or settings in the state folder that could outrank the forwarded ones are refused where the marker is reliable and the precedence is known, otherwise warned about.
- I6 (best effort): project files under `/workspace` that redirect the harness (`.claude/settings*.json` with `env.ANTHROPIC_*` or `apiKeyHelper`, `.pi/settings.json` with `defaultProvider`, a trusted `.codex/config.toml` with `model`, `/workspace/opencode.json`, `opencode.jsonc` and `.opencode/`) produce a warning for every provider, including the default. They are the user's files and are never refused or edited.
- I7: a launch without `--provider` never switches a project away from the provider it last used.

Accepted tradeoffs: an unknown variant is rejected only after the state folder has been created, so a mistyped variant leaves an empty `.<harness>project/` behind; the `/model` choice and resumable sessions persist across providers ([troubleshooting.md](troubleshooting.md)); traffic that carries no session content is out of scope and listed per harness below.

## Network contact outside the selected provider

| Harness / provider | Switched off | Remains |
| --- | --- | --- |
| claude / anthropic | nothing | Anthropic's own update, telemetry and onboarding traffic |
| pi / gateway | `PI_OFFLINE=1`: Pi's own startup network operations | Nothing outside the gateway |
| pi / openrouter | nothing: Pi keeps network access for the model catalogue refresh | Pi's own update and package checks |
| codex / gateway, openrouter | `check_for_update_on_startup = false` and `[feedback] enabled = false` in the requirements file, `[analytics] enabled = false` in the seeded `config.toml` | Traffic carrying no session content that those switches do not cover |
| opencode / gateway | `OPENCODE_DISABLE_MODELS_FETCH=1` (catalogue fetch), `OPENCODE_DISABLE_AUTOUPDATE=1` and `update: disable` (update check), `share: disabled` | Web search, which goes to the third-party search provider OpenCode selects |
| opencode / openrouter | `OPENCODE_DISABLE_AUTOUPDATE=1` and `update: disable` (update check), `share: disabled` | The `models.opencode.ai` catalogue fetch (model metadata) and web search |
| claude / gateway, openrouter | `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`: telemetry and other non-essential requests. `tests/cell-request-shape.sh` checks that the session still reaches the endpoint with the flag set | Traffic carrying no session content that the flag does not cover; under openrouter, gateway model discovery stays on (`CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1`) |

## Provider matrix

| Harness | anthropic | gateway | openrouter |
| --- | --- | --- | --- |
| claude | default | yes | yes |
| pi | - | yes | default |
| codex | - | yes (`--provider` required) | yes (`--provider` required) |
| opencode | - | yes | default |

The claude/gateway cell applies the OpenRouter guide's variables to the company gateway. That is an inference, validated by the request shape the stub gateway records and by the user's real-key session.

## Pi harness notes

- Pi reaches models through `gateway` or `openrouter` (default); see Credentials above for the variables and `/model`.
- The `gateway` entry in `~/.pi/agent/models.json` is image-owned and regenerated on every launch, so edits there are overwritten. Tune models in `~/.pi/agent/gateway-model-overrides.json` instead: an object keyed by model ID, merged over each generated entry. Pi's defaults are conservative: 128k context and no reasoning until an override sets them. Example: `{"model-id": {"contextWindow": 400000, "maxTokens": 64000, "reasoning": true}}`.
- The key is never written to the state folder: `models.json` holds the literal string `$GATEWAY_API_KEY`. A broken `models.json` stops a gateway launch and only warns under openrouter; a model ID listed in both `GATEWAY_MODELS` and `GATEWAY_MESSAGES_MODELS` is an error.
- On a provider switch Pi's `settings.json` `defaultProvider`/`defaultModel` are handled so a stale default does not point at a provider the session is not using: the default model becomes `GATEWAY_PI_MODEL` or the first listed ID under gateway, and `OPENROUTER_PI_MODEL` or the alias under openrouter. A default set to a provider of your own is left alone under openrouter, and `OPENROUTER_PI_MODEL` is then ignored with a warning.
- A5 result (stub gateway): the anthropic-messages base URL is the gateway root without `/v1` and Pi then POSTs `/v1/messages`; `authHeader` is true for both routes. The Chat Completions route sends only `Authorization`; the Messages route also sends `x-api-key` (Pi's Anthropic client sets it from the same gateway key). The gateway receives the key in both headers, so `tests/cell-request-shape.sh --model <messages ID> pi gateway` requires `Authorization` on that route and allows `x-api-key`; every other cell still requires its absence.
- Pi has no permission layer: it runs every tool call without confirmation, and the OpenRouter key is readable by every process in the container. Use a key with a spending limit.
- A trusted project's own `.pi/APPEND_SYSTEM.md` replaces the image's tool sheet, and a `serena` entry in the project's `.pi/mcp.json` replaces the registered one; `init-workspace.sh` warns at launch when either exists.
- Pi also reads a project's `CLAUDE.md` and `AGENTS.md` as context files.
- REA (x86, 68k, android) and the kicad MCP server register under Pi, but their skills and workflows were written against Claude Code; treat them as best-effort.
- The x86, 68k, android and java-angular variants put `/opt/node` (Node 24) first on PATH, so Pi runs on Node 24 there and on the apt Node 22 elsewhere. One `.piproject` shared across variants therefore sees mixed Node majors; Pi tolerates this, but native npm dependencies in its state would not.
- Serena runs with `harness/pi/serena-context.yml` (Serena ships no Pi context) and registers with direct tool exposure.

## Codex harness notes

- Start with `./launch.sh --harness codex --provider gateway <variant> /path/to/your/project` (or `--provider openrouter`); the harness has no default provider, so `--provider` is required and the image sets no `CLAUDE_ENV_DEFAULT_PROVIDER`.
- **Requirements file routing.** Verified against `CODEX_VERSION` 0.179.0 with a stub gateway in a throwaway container: Codex reads `/etc/codex/requirements.toml` on Linux, and `model_provider` and `[model_providers.*]` there are honoured by `codex exec`, `codex exec resume --last` and `env -i HOME=$HOME PATH=$PATH GATEWAY_API_KEY=x codex exec ...`, each recording `POST /v1/responses` with an `Authorization` header; with the file moved away the same command fails with "Not logged in" instead, so the file is what routes. The image makes `/etc/codex` owned by codeuser and `codex_write_provider` rewrites the file on every launch (temp file and rename), so every way of starting Codex is routed without a wrapper, `cli_auth_credentials_store = "ephemeral"` keeps a stored login out, and the gateway URL stays out of the state folder. Because the requirements file reaches every invocation, no profile file or `codex` wrapper is shipped. Every provider value written into the file passes `codex_toml_string`, which refuses a double quote, a backslash or a newline (the message names the field, never the value), so a `.env` value cannot break out of its TOML string.
- **Model default.** Codex 0.179.0 ignores a model placed in the requirements file (`[models.new_thread]` or a top-level `model`) and falls back to its built-in default, so `codex_write_provider` writes `model = "<id>"` to the system `/etc/codex/config.toml` on every launch. That layer sits below the user's `~/.codex/config.toml`, so a `model` set there, or `codex -m <id>`, wins; the provider stays enforced either way.
- **OpenRouter.** `--provider openrouter` needs `OPENROUTER_API_KEY` and uses OpenRouter's Responses route (`https://openrouter.ai/api/v1`) with the `~openai/gpt-sol-latest` alias unless `OPENROUTER_CODEX_MODEL` names another model. Checked with a real key against 0.179.0: `codex exec` answers, runs a shell tool call and `codex exec resume --last` continues the session. Codex has no metadata for alias IDs and prints "Model metadata ... not found. Defaulting to fallback metadata"; a versioned ID in `OPENROUTER_CODEX_MODEL` that Codex knows avoids it. OpenRouter answers 402 when the key's balance cannot cover the output tokens a request may use; a key limited to 1 USD hit that on an expensive model (65,536 tokens requested) and not on the default alias. There is no stub request-shape test for this cell because its URL is fixed.
- Codex runs with no sandbox of its own: the container is the sandbox. `config.toml` is seeded once with approval policy `never`, sandbox `danger-full-access` and `[analytics] enabled = false`, and is the user's afterwards; provider keys and URLs never go into it. Sandbox check: inside the unprivileged container `codex sandbox linux -- <cmd>` fails with `bwrap: No permissions to create a new namespace`, so Codex's own `workspace-write` sandbox cannot run there; a user who wants it sets `sandbox_mode` in their own `config.toml` on a host that allows user namespaces.
- Behaviour of 0.179.0 the harness relies on: `codex mcp add` replaces an existing entry (`harness/codex/container.sh` runs `codex mcp remove`, which returns 0 when nothing is registered, then `codex mcp add`) and works before any login; the global instructions file is `~/.codex/AGENTS.md` (its content reaches the request body); user skills in `~/.codex/skills` are listed to the model; `npm install -g --ignore-scripts @openai/codex` yields a working `codex --version`; `codex exec` outside a git repository refuses to run without `--skip-git-repo-check`, which `tests/cell-request-shape.sh` passes.
- Serena registers with `codex mcp add` (written into the user's `config.toml` as an `mcp_servers` table); the exposure argument has no Codex equivalent and is ignored. Bundled skills are copied to `~/.codex/skills` on every launch.
- A project's `.codex/config.toml` that sets `model` overrides the model chosen for the provider; `container.sh` warns about it.


## OpenCode harness notes

- Start with `./launch.sh --harness opencode <variant> /path/to/your/project` (provider `openrouter`, which needs `OPENROUTER_API_KEY`) or `--provider gateway`.
- **System file.** Routing, the provider policy, permissions and MCP registrations live in the container-local `/etc/opencode/opencode.json`, which OpenCode merges over the user and project layers with the highest precedence. It is owned by codeuser and rewritten on every launch, so it protects against accidents, not against the user (codeuser has sudo), the same stance as Codex's requirements file. The user's `~/.config/opencode` is never edited: the gateway URL stays out of the state folder and no provider state goes stale across a provider switch. Provision, provider and MCP steps all write through one merge helper, so each keeps the others' keys.
- **Provider policy.** The provider step denies `provider.use` for every provider and allows exactly the IDs it wrote (`gateway` and `gateway-messages` under gateway, `openrouter` under openrouter). Saved accounts of other providers in `opencode.db` become unusable without the host inspecting the database. The openrouter entry pins `https://openrouter.ai/api/v1` and `{env:OPENROUTER_API_KEY}`; the system file holds only `{env:NAME}` substitutions, never a key value.
- **Gateway routes.** `gateway` uses the OpenAI-compatible package on `GATEWAY_BASE_URL` + `/v1` for `GATEWAY_MODELS`; `gateway-messages` uses the Anthropic-compatible package for `GATEWAY_MESSAGES_MODELS`. An OpenCode provider has one package, so each route is its own provider, and the model selector prefix picks the route. An ID in both lists is an error, as for pi. Gateway models carry no context or output limits.
- **Model.** The model in the system file is the startup default; a resumed session's model wins. An explicit `GATEWAY_OPENCODE_MODEL` or `OPENROUTER_OPENCODE_MODEL` whose prefix is not an allowed provider ID stops the launch, naming the variable.
- **Shared server.** `opencode service set disabled true` runs on every launch and a failure stops it: a shared per-user server would not inherit the shell's environment, so the forwarded key would be invisible.
- **Project configuration.** A project's `opencode.json`, `opencode.jsonc` and `.opencode/` are read, and `container.sh` warns when one exists. The policy and the provider-level `settings.baseURL` and `package` keep routing intact (verified against v2.6.7). On an allowed provider a project file can still set provider-level and model-level `headers`, and a model-level `settings.baseURL` or `package`, which redirects that model's requests, key included. This is an accepted limit.
- **Permissions and search.** Every tool runs without asking, including reads of `.env` files, and web search is allowed. Unlike claude, where WebFetch is denied, search contacts a third-party provider; the container is the boundary.
- **Serena.** Serena starts with `harness/pi/serena-context.yml` and is registered with Code Mode off, so its tools are on the native tool list; the first message may go out before Serena's tools are listed.
- **Terminal.** `TERM=xterm` gives an approximate theme.
- **Verified behaviour (v2.6.7, linux release tarball, checked against `tests/stub-gateway.py`).**
  - `opencode --version` prints `opencode v2.6.7` offline and creates `~/.cache/opencode` plus files under the three mounted leaf directories; the Dockerfile removes the cache directory and empties only those leaves.
  - `opencode service set disabled true` writes `~/.config/opencode/service.json`; the TUI then starts a private child server that exits with it, and `{env:...}` keys reach that server.
  - `policies` is an array of `{action, resource, effect}` rules, the last match wins; `permissions` and `policies` in the system file append after the defaults, which overrides the default `ask` rules for `.env` reads. The built-in browser tool stays denied.
  - The `gateway-messages` provider authenticates with an `authorization` header only, at `<base>/v1/messages`.
  - A fresh state folder shows no trust, theme or onboarding prompt. Without a `model` key the TUI preselects a free catalogue model, so the system file always sets one.
  - `opencode mcp list` does not show servers defined only in the system file; use `opencode debug config` to inspect them.
