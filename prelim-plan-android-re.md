# Plan: `android` reverse-engineering variant (13th variant)

## Context

The user wants to reverse engineer an Android binary. The x86/68k variants already
bake JDK 25 + Ghidra 12.1.4 + REA 6.7.0 through shared install scripts, and REA 6.7.0
ships Android providers (JADX-backed APK decompilation, adb device tools, Apktool
resource decoding, Flutter provenance, Frida instrumentation, mitmdump capture) that
the current images leave unconfigured (`install-rea.sh` deletes Frida; no JADX JAR,
apktool, adb or mitmdump). Decision (already agreed): **add a new `android` variant**
rather than widen x86, and generalize only the hardcoded REA wiring.

User choices: static **and** dynamic analysis; adb reaches devices through the
**host's adb server** (no USB passthrough, no container privileges); framework tools
for **Flutter (blutter), React Native (hermes-dec), Unity (Cpp2IL + Il2CppDumper)**.

Outcome: `./build.sh <tag> android` builds `claude-env-android:<tag>`, check-tools.sh
passes, and inside `./launch.sh android <dir>` the `rea` MCP server exposes working
Ghidra (ARM/AArch64 `.so`), JADX, Apktool, adb, Frida and mitmdump providers.

## Pins (researched 2026-10-22; all go in the `android` compose service args)

| Arg | Value | Source / verification |
|---|---|---|
| `JADX_MCP_VERSION` / `_SHA256` | `0.7.1` / `6e5eacf5…ff75` | github.com/1013503897/jadx-headless-mcp release `jadx-headless-mcp-0.7.1-all.jar`; REA rejects any other version and hard-codes this digest |
| `JADX_VERSION` / `_SHA256` | `1.5.6` / `545ea2be…8974` | skylot/jadx `jadx-1.5.6.zip` (human CLI; same JADX REA's JAR bundles) |
| `APKTOOL_VERSION` / `_SHA256` / `APKTOOL_WRAPPER_SHA256` | `3.0.3` / `dbf930b0…9423` / `493a9c98…0e77` | iBotPeaches jar + `scripts/linux/apktool` at tag (apt 2.7.0 trips REA's CVE warning) |
| `SMALI_VERSION` + per-jar sha256s | `3.0.10` | dl.google.com/android/maven2 smali, smali-baksmali, smali-dexlib2, smali-util + deps guava 31.1-android, jcommander 1.85, antlr/antlr-runtime 3.5.2, stringtemplate 3.2.1 (dep hashes still to compute) |
| `PLATFORM_TOOLS_VERSION` / `_SHA256` | `37.0.1` / `d230f138…13f1` | dl.google.com `platform-tools_r37.0.1-linux.zip` (sha1 cross-checked vs repository2-3.xml) |
| `BUILD_TOOLS_VERSION` / `_SHA256` | `37.0.0` (file `build-tools_r37_linux.zip`) / `01af1793…6060` | aapt2, apksigner, zipalign, dexdump, d8 |
| `FRIDA_VERSION` | `17.23.2` | must equal REA's optional npm `frida` dep; drives pip `frida==`, frida-server assets |
| `FRIDA_SERVER_ARM64_SHA256` / `_X86_64_SHA256` | `6ec50a2d…ad5b` / `05e05fe9…f02b` | frida/frida release `frida-server-17.23.2-android-{arm64,x86_64}.xz` |
| `FRIDA_TOOLS_VERSION`, `OBJECTION_VERSION` | `14.11.0`, `1.12.5` | PyPI |
| `MITMPROXY_VERSION` | `12.2.3` | REA's capture bridge refuses any other version |
| `ANDROGUARD_VERSION`, `LIEF_VERSION`, `HERMES_DEC_VERSION` | `4.1.4`, `1.0.0`, `0.1.8` | PyPI |
| `BLUTTER_COMMIT` / `_SHA256` | `4a60ac648bf448c5a7596437243bcd0b9376fdf0` / compute | worawit/blutter archive tarball (no releases) |
| `CPP2IL_VERSION` / `_SHA256` | `2022.1.0-pre-release.21` / `526998e5…0349` | SamboyCoding/Cpp2IL `Cpp2IL-<v>-Linux` (self-contained) |
| `IL2CPPDUMPER_VERSION` / `_SHA256` | `6.7.46` / `c7f36534…aba2` | Perfare `Il2CppDumper-net7-v6.7.46.zip` |

Full 64-hex digests are in the research output; the executor re-downloads each artifact
into an empty `/tmp/<name>` dir, recomputes, and writes the full value with a provenance
comment (URL, size, date verified, bump procedure), following the kicad Freerouting block
(`docker-compose.yml` kicad service; `Dockerfile.kicad` ARG guard + `sha256sum -c`).
JDK pins stay as ARG defaults (same as Dockerfile.x86); Ghidra/REA via the existing
`*ghidra-toolchain`, `*rea-toolchain` anchors.

## Design decisions

1. **Host adb server via an in-container relay.** `adb` (and Frida's Python/Node adb
   client, which ignores `ADB_SERVER_SOCKET` and dials `127.0.0.1:5037`) all reach the
   host server if the container's loopback 5037 is relayed: `socat
   TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr TCP:${ADB_HOST_SERVER}` started by
   init-workspace.sh. `launch.sh` adds `--add-host=host.docker.internal:host-gateway`
   and nothing else (no devices, no caps). Host side (documented): `adb kill-server;
   adb -L tcp:<docker0-ip>:5037 server nodaemon &` (binds only the bridge, not the LAN;
   `adb -a` as fallback with a firewall warning). `ADB_HOST_SERVER` defaults to
   `host.docker.internal:5037` (image ENV, overridable with `-e`).
2. **mitmproxy reachability:** `publish_ports 8080` for android; device traffic goes
   `adb reverse tcp:8080 tcp:8080` → host:8080 → container `mitmdump -p 8080`.
   Same fixed-port tradeoff as java-docker/java-angular.
3. **REA env wiring is image ENV + a per-variant name list.** Absolute-path vars
   (`REA_JADX_MCP_JAR`, `REA_APKTOOL_COMMAND`, `REA_ADB_PATH`, `REA_MITMDUMP_COMMAND`)
   are Dockerfile `ENV`, listed in the sheet's Environment table so check-tools.sh
   verifies them. `register_rea_mcp` gains a case-table array `REA_MCP_ENV_VARS`
   (names); it builds the `-e NAME=${!NAME}` list from it, so x86/68k pass
   `GHIDRA_INSTALL_DIR` only (unchanged behaviour) and android passes the extra four.
   The warn() re-register hint is built from the same array.
4. **Frida kept only for android.** `install-rea.sh` gets an optional second positional
   arg `keep-frida` (anything else → exit 2); default behaviour unchanged for x86/68k.
   Dockerfile.android then asserts `node_modules/frida/package.json` version equals
   `FRIDA_VERSION`, failing the build when a REA bump moves Frida.
5. **Python layout.** cli-tools venv gets `frida==FRIDA_VERSION frida-tools objection
   androguard lief hermes-dec capstone pyelftools requests` (followed by `uv pip check`).
   mitmproxy gets its own venv `/opt/mitmproxy/.venv` (strict upper bounds would fight
   cli-tools deps); `mitmdump` symlinked to /usr/local/bin.
6. **blutter.** Archive extracted to `/opt/blutter`, deps via apt (`cmake ninja-build
   pkg-config libicu-dev libcapstone-dev git`) + venv (`pyelftools requests`). It
   builds a Dart SDK per target version inside its own dir, so `bin/ build/ dartsdk/
   packages/` are symlinks to `/home/codeuser/.cache/blutter/*`, and launch.sh's new
   `enable_blutter_cache` bind-mounts `$PERSIST_DIR/blutter` there (persists multi-GB
   Dart builds across `--rm` launches). Wrapper `/usr/local/bin/blutter` runs
   `/opt/cli-tools/.venv/bin/python /opt/blutter/blutter.py "$@"`. Verify g++ ≥ 13.
7. **Unity: both tools.** Cpp2IL binary → `/opt/cpp2il/Cpp2IL`, symlink `cpp2il`;
   needs `libicu` (from blutter's apt line). Il2CppDumper zip → `/opt/il2cppdumper`,
   apt `dotnet-runtime-10.0`, wrapper `il2cppdumper` that sets
   `DOTNET_ROLL_FORWARD=Major` and runs `dotnet Il2CppDumper.dll "$@"`; build patches
   `config.json` `RequireAnyKey` → false. Build-time smoke: both print usage. If
   Il2CppDumper fails under roll-forward, drop it and record that in the README (Cpp2IL
   remains).
8. **Android SDK tools** unpacked to `/opt/android-sdk/{platform-tools,build-tools/37.0.0}`;
   `ANDROID_HOME=/opt/android-sdk`; PATH gains platform-tools and build-tools. Images are
   built locally from Google's URLs (same as sdkmanager); README notes the Android SDK
   License applies and images must not be pushed to a public registry.
9. **frida-server binaries** unxz'd to `/opt/frida-server/frida-server-<v>-android-{arm64,x86_64}`
   for `adb push` to rooted devices/emulators; documented in android-notes.md.
10. **No Ghidra project dir, no Serena project** (binary variant like x86):
    `BINARY_EXTENSIONS=("apk" "aab" "apks" "xapk" "dex" "so")`, `REGISTER_REA_MCP=true`.

## Implementation steps

### M1 — Shared-script generalization (no behaviour change for x86/68k)
- `resources/snippets/shared/install-rea.sh`: accept `[keep-frida]` as optional 2nd arg;
  skip the `rm -rf .../node_modules/frida` when given; update header comment (callers
  x86, 68k, android) and usage line.
- `resources/scripts/init-workspace.sh`:
  - defaults: `REA_MCP_ENV_VARS=()`, `START_ADB_RELAY=false`.
  - x86 and 68k arms: `REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR)`.
  - new `android)` arm: extensions above, `REGISTER_REA_MCP=true`,
    `REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND)`,
    `START_ADB_RELAY=true`.
  - `register_rea_mcp`: build `env_args` from the array (`-e "$n=${!n}"`, warn on an
    unset name), keep `REA_MCP_INPUT_SCHEMA_PROFILE=compact`; consider raising
    `REA_JADX_OPERATION_TIMEOUT_MS` only if verification shows timeouts.
  - new `start_adb_relay` (gated by the flag, called in the binary-variant branch before
    MCP registration): `command -v socat`, skip with a note if 127.0.0.1:5037 already
    bound, `socat … &` with output to `$PERSIST_DIR/adb-relay.log`; failures warn() only.
  - update comments at :299/:389 listing variants.

### M2 — Image
- New `Dockerfile.android`, structured like `Dockerfile.x86` (FROM claude-env-base,
  ARG blocks with guard RUN for unset pins, install-jdk/ghidra/rea via shared scripts):
  1. apt: `socat cmake ninja-build pkg-config libicu-dev libcapstone-dev radare2
     dotnet-runtime-10.0` (+ `procps` if `ps` missing from base — REA needs it on Linux;
     check in base image first).
  2. JDK → Ghidra → REA (`install-rea.sh "${REA_VERSION}" keep-frida`) → assert frida
     npm version == `FRIDA_VERSION`.
  3. One RUN per downloaded tool: curl -fL → `sha256sum -c` → unpack under `/opt/<tool>`
     → `chmod -R a+rX` → symlink to /usr/local/bin (jadx, apktool, smali/baksmali
     wrappers using `java -cp /opt/smali/lib/*`, cpp2il, il2cppdumper, blutter, mitmdump).
  4. cli-tools venv pip line + `uv pip check`; mitmproxy venv.
  5. blutter symlinks into `/home/codeuser/.cache/blutter` (dir created, chowned codeuser).
  6. Serena auto config copy (as x86); COPY sheet `android.md`, `android-notes.md`,
     `rea-notes.md`.
  7. `USER codeuser`; ENV `VARIANT=android`, `GHIDRA_INSTALL_DIR`, `ANDROID_HOME`, PATH
     additions, `REA_*` four, `ADB_HOST_SERVER=host.docker.internal:5037`.
  8. Last RUN: cat base.md + android.md → claude-env.md → check-tools.sh.
  9. HEALTHCHECK: `rea --version && adb version && apktool --version && jadx --version
     && test -f /opt/ghidra/Ghidra/Processors/AARCH64/data/languages/AARCH64.sla`.
- `docker-compose.yml`: `android` service after `arduino` with `<<: [*ghidra-toolchain,
  *rea-toolchain]`, the pin table above under a provenance comment block, image
  `claude-env-android:${BASE_TAG:-latest}`; extend the anchor comments' user lists and
  the "apt Node in the other ten variants" count.
- `launch.sh`: add `NETWORK_ARGS=()` (expanded in the docker run line, header comment
  updated); `enable_host_adb` (adds `--add-host=host.docker.internal:host-gateway`);
  `enable_blutter_cache` (mkdir `$PERSIST_DIR/blutter`, mount at
  `/home/codeuser/.cache/blutter`); `android)` arm: `enable_host_adb; enable_blutter_cache;
  publish_ports 8080`; add `android` to header :4 and usage :90.

### M3 — Tool sheet and notes
- `resources/tools/android.md` (≤400 tokens, combined ≤800 — measure with tiktoken
  cl100k_base as tools/README.md describes). Tools rows (backticked first cell, all on
  PATH): `rea` `analyzeHeadless` `r2`; `jadx` `apktool` `smali` `baksmali`; `adb`
  `aapt2` `apksigner` `zipalign` `dexdump` `d8`; `frida` `frida-ps` `objection`;
  `mitmdump`; `blutter` `hbc-decompiler` `cpp2il` `il2cppdumper` `socat`. Environment:
  `VARIANT JAVA_HOME GHIDRA_INSTALL_DIR ANDROID_HOME REA_JADX_MCP_JAR REA_APKTOOL_COMMAND
  REA_ADB_PATH REA_MITMDUMP_COMMAND ADB_HOST_SERVER`. MCP servers: `rea` (Ghidra + JADX
  + adb + Apktool + Frida + mitmdump). Notes: pointer to android-notes.md / rea-notes.md;
  python libs (androguard, lief, capstone, frida) as prose.
- `resources/tools/android-notes.md` (mirrors new README Troubleshooting `android:`
  entries; "edit both" header): host adb server setup and relay check, frida-server push
  (`/opt/frida-server`, version must be 17.23.2), mitmproxy via `adb reverse` + port 8080
  + CA install caveat (user CA ignored on API 24+ without root/patching), blutter first
  run (network + minutes, cache under .claudeproject/blutter), Il2CppDumper/Cpp2IL usage,
  REA Android tool names (`inspect_android_package`, `search_android_classes`,
  `inspect_android_method`, `trace_android_references`, `decode_android_resources`,
  adb/frida tools), JADX timeouts (`REA_JADX_OPERATION_TIMEOUT_MS`, `REA_JADX_HEAP_MIB`).
- `resources/tools/rea-notes.md`: heading → `(x86, 68k, android)`; replace "Hopper, IDA,
  JADX, Frida … not installed" with per-variant wording; re-register command now
  variant-specific (point to `claude mcp get rea` / android-notes for the env list).

### M4 — Documentation
- `README.md`: counts 12→13 (:3, :62); variant table row
  (`| `android` | Android app reverse engineering | Binary (apk/dex/so) — no Serena project | Ghidra 12.1.4, REA (JADX, adb, Apktool, Frida, mitmdump), JADX, Apktool, smali, SDK build-tools, blutter, hermes-dec, Cpp2IL, Il2CppDumper |`);
  JDK list :16; pins note :77; binary variants :120; persistence bullet for
  `.claudeproject/blutter`; Key Directories (`/opt/android-sdk`, `/opt/frida-server`,
  `/opt/blutter`, ghidra/rea lines gain android); :395/:403/:405 lists; REA
  Troubleshooting headings `x86 / 68k / android:`; new `android:` Troubleshooting entries
  (mirrored); Android SDK License / no-public-push note; host adb-server instructions.
- `CLAUDE.md`: 12→13 and variant lists (:3, :10, :14, :33), notes-file count 7→8 (:19),
  new index row for `Dockerfile.android` (like gowin/arduino rows).
- `resources/tools/CLAUDE.md` rows for `android.md`, `android-notes.md`, rea-notes "staged
  by x86, 68k and android"; `resources/tools/README.md` counts (:61, :76) and source map
  (:118-128); `resources/snippets/shared/CLAUDE.md`, `resources/snippets/CLAUDE.md`,
  `resources/snippets/README.md`, script header comments (install-jdk/ghidra/rea "used
  by"); `resources/config/CLAUDE.md` auto.yml list; `resources/scripts/CLAUDE.md`
  register_rea_mcp/start_adb_relay description.

## Verification

1. `shellcheck resources/scripts/init-workspace.sh resources/snippets/shared/install-rea.sh launch.sh`.
2. Regression: `./build.sh accept1 x86` and `./build.sh accept1 68k` still build; in a
   launched x86 container `claude mcp get rea` shows only `GHIDRA_INSTALL_DIR` +
   compact profile, and `node_modules/frida` is absent.
3. `./build.sh accept1 android` — passes guards, sha checks, check-tools.sh; report image
   size over base.
4. `docker run --rm --entrypoint bash claude-env-android:accept1 -c '…'`:
   `rea doctor --provider ghidra --json`; `rea mcp doctor --json` lists Android, adb,
   apktool, frida, mitmproxy tools as available; each sheet tool prints a version
   (`cpp2il --help`, `il2cppdumper` usage, `blutter --help`, `hbc-decompiler -h`,
   `mitmdump --version` = 12.2.3, `python -c "import frida; print(frida.__version__)"` via
   cli-tools python = 17.23.2); `ps` exists.
5. Static end-to-end (no device): download F-Droid's own APK (pinned sha) into an empty
   dir, then via REA CLI/MCP run `inspect_android_package`, `search_android_classes`,
   `inspect_android_method` (JADX path), `decode_android_resources` (Apktool), and Ghidra
   `open_binary` on an arm64 `.so` from an APK containing native code.
6. Dynamic (host emulator, manual): start host adb server bound to docker0, launch
   `./launch.sh android <dir>`; `adb devices` lists the emulator; push frida-server
   (x86_64 for emulator), `frida-ps -U` and REA `list_frida_devices` see it; `adb
   reverse tcp:8080 tcp:8080` + `mitmdump -p 8080` captures a device request.
7. blutter: run on a small Flutter APK; confirm the Dart build lands in
   `.claudeproject/blutter` and the second run reuses it.
8. Token budget measurement of android.md and combined claude-env.md.

## Risks / open items for the executor
- Android SDK and Frida downloads are large; npm's Frida install fetches a prebuilt
  binding from GitHub (unverified by sha, same as today before deletion) — note in README.
- androguard on Python 3.14 untested; if it fails, pin a compatible version or move it to
  its own venv.
- Il2CppDumper on .NET 10 roll-forward untested (fallback in decision 7).
- frida's adb client through the socat relay is reasoned, not yet verified (step 6).
- smali dependency closure must be computed and pinned; if too brittle, ship only
  Apktool's embedded smali and drop the `smali`/`baksmali` rows.
