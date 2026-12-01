<!-- planner-state: state_dir=/tmp/planner-ve3wvjpg plan_id=cfa6b2e5-9c38-4a51-9023-c75b7df3c3d3 created_at=2026-10-22T11:03:19.073175 -->
# Plan

## Overview

claude-env has no image for Android reverse engineering. x86/68k bake JDK 25 + Ghidra 12.1.4 + REA 6.7.0, but REA's Android providers (JADX, Apktool, adb, Frida, mitmdump) stay unconfigured: install-rea.sh deletes Frida, register_rea_mcp hard-codes only GHIDRA_INSTALL_DIR, and no JADX MCP JAR, apktool, adb or mitmdump exists. Users need static and dynamic analysis of APK/AAB/DEX/.so files, devices reached through the host adb server without container privileges, and Flutter/React Native/Unity framework tools.

**Approach**: Add a 13th variant `android` (Dockerfile.android, compose service with every downloaded artifact pinned by version + sha256) built on the shared install-jdk/ghidra/rea scripts. Generalize only the REA wiring: install-rea.sh gets an opt-in keep-frida flag, register_rea_mcp reads a per-variant REA_MCP_ENV_VARS name list (x86/68k registration argv unchanged), and init-workspace.sh starts a loopback socat relay to the host adb server for android. launch.sh adds host-gateway mapping, a persisted blutter cache and port 8080 for mitmdump. A 400-token tool sheet, a mirrored android-notes.md, and README/CLAUDE.md index updates complete the variant. Milestones: M-001 shared scripts, M-002 launch.sh, M-003 sheet/notes/README in parallel; M-004 image after M-001 and M-003; M-005 index docs last.

### android variant device and provider paths

[Diagram pending Technical Writer rendering: DIAG-001]

## Planning Context

### Decision Log

| ID | Decision | Reasoning Chain |
|---|---|---|
| DL-001 | Add a separate 13th variant `android` (Dockerfile.android, claude-env-android:<tag>) rather than widening x86 | x86 is a DOS/PE image whose REA catalog and size must stay unchanged (user decision) -> Android needs JADX, Apktool, SDK tools, Frida, mitmproxy, .NET and blutter deps (~1 GB extra) -> a dedicated image keeps x86/68k byte-for-byte equivalent at runtime and lets android carry its own pins |
| DL-002 | adb and Frida reach devices through the host adb server via an in-container socat relay: TCP-LISTEN 127.0.0.1:5037 -> ${ADB_HOST_SERVER} (default host.docker.internal:5037); launch.sh adds only --add-host=host.docker.internal:host-gateway | user rejected USB passthrough and container privileges -> ADB_SERVER_SOCKET alone covers the adb CLI but Frida's adb client dials 127.0.0.1:5037 unconditionally -> relaying the container loopback port makes adb, REA's adb provider and Frida share one path with zero per-tool config |
| DL-003 | register_rea_mcp builds its -e list from a case-table array REA_MCP_ENV_VARS of variable NAMES; values come from ${!name} (image ENV); x86/68k set (GHIDRA_INSTALL_DIR), android adds REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND; REA_MCP_INPUT_SCHEMA_PROFILE=compact stays a constant; the warn() re-register hint is built from the same array | init-workspace.sh forbids variant names in shared logic -> per-variant data belongs in the case table -> x86/68k image ENV GHIDRA_INSTALL_DIR=/opt/ghidra equals today's literal, so their claude mcp add argv is identical to the pre-change line (constraint: x86/68k unchanged) -> a name list also keeps path values single-sourced in the Dockerfile ENV |
| DL-004 | install-rea.sh gains an optional 2nd positional arg that must be exactly `keep-frida` (any other value -> usage + exit 2); default (1 arg) still deletes node_modules/frida; Dockerfile.android asserts node_modules/frida/package.json version == FRIDA_VERSION | REA 6.7.0's only optional dep is frida 17.23.2 and REA's Frida provider uses it -> android must keep it while x86/68k must keep deleting it -> an opt-in arg preserves the default path exactly -> because a REA bump can silently move the npm frida version, the equality assertion converts that drift into a build failure, keeping pip frida, frida-server and npm frida on one FRIDA_VERSION |
| DL-005 | REA_* provider path variables are image ENV but NOT rows in android.md's Environment table; a dedicated RUN after the last ENV line and before the concat+check RUN asserts each one is set, absolute and exists (test -f for the JAR, test -x for the commands) | a draft sheet including the REA_* row measured 474 tokens (cl100k_base) against the 400 hard cap -> the vars are consumed only by register_rea_mcp, not by agents -> moving their check to an explicit existence test both frees ~45 tokens and is stronger than check-tools.sh's non-empty test |
| DL-006 | android.md uses a two-column Tools table (| Tool | What |) with clustered multi-name rows and three Environment rows (VARIANT; JAVA_HOME GHIDRA_INSTALL_DIR ANDROID_HOME; ADB_HOST_SERVER) | format contract only requires backticked names in the first cell (multi-name cells allowed in both checked sections) -> the three-column draft measured 419 tokens, the two-column draft 401 (combined 801) -> two columns plus wording trims is the only layout that fits 400/800 while still listing every agent-facing tool |
| DL-007 | Do not install standalone smali/baksmali; Apktool 3.0.3 (bundled smali) covers decode/rebuild and jadx covers lone .dex files | smali 3.0.10 needs a hand-resolved closure of 8 Maven jars, each needing its own sha256 pin and bump procedure (prelim plan listed this as the documented fallback) -> the sheet budget has no room for the extra row -> dropping them removes the most brittle pin set at no loss of capability |
| DL-008 | Wrapper scripts live in a new repo dir resources/snippets/android/ (apktool.sh, blutter.sh, il2cppdumper.sh) and are COPY'd to /usr/local/bin; the upstream scripts/linux/apktool is not downloaded | repo convention keeps helper scripts in resources/snippets (dis16.sh) or resources/scripts (freeroute.sh) where shellcheck sees them -> the upstream apktool script only resolves its own dir and runs java with fixed opts -> a repo wrapper carrying the same java opts and -J passthrough drops one pinned download (APKTOOL_WRAPPER_SHA256) and gives REA_APKTOOL_COMMAND a stable absolute path |
| DL-009 | Android SDK zips unpack to /opt/android-sdk/platform-tools and /opt/android-sdk/build-tools/${BUILD_TOOLS_VERSION}; only adb, aapt2, apksigner, zipalign, dexdump and d8 are symlinked into /usr/local/bin; the SDK dirs are NOT added to PATH; the build-tools zip file name is its own pin BUILD_TOOLS_ZIP | platform-tools ships sqlite3 and mke2fs, build-tools ships lld and *-linux-android-ld -> putting those dirs on PATH would shadow base's apt sqlite3 (a base.md row) -> explicit symlinks expose exactly the sheet's tools; Google names the zip build-tools_r37_linux.zip with top dir android-37.0, which is not derivable from 37.0.0, so the file name is pinned and the dir renamed |
| DL-010 | frida, frida-tools, objection, androguard, lief, hermes-dec, capstone, pyelftools, requests install into the cli-tools venv followed by `uv pip check`; mitmproxy==12.2.3 gets its own venv created with `uv venv --python /usr/bin/python3.14 /opt/mitmproxy/.venv` (same base interpreter as the cli-tools venv) with mitmdump symlinked | a 2026-10-22 resolution of the android set on Python 3.14 against the cli-tools freeze changed only sqlalchemy (2.1.5 -> 2.1.6, upgrade) and needs no downgrade -> cli-tools is safe today and `uv pip check` fails the build if a future unpinned cli-tools release conflicts -> mitmproxy pins many deps with strict upper bounds, so isolating it prevents it from dragging cli-tools packages -> a bare `uv venv` picks the first python on PATH (today the cli-tools venv's, base /usr/bin, 3.14.4 per its pyvenv.cfg), so the interpreter is named explicitly to make the choice independent of PATH order -> mitmproxy 12.2.3 declares Requires-Python >=3.12, and a 2026-10-22 `uv pip install --dry-run mitmproxy==12.2.3` into a fresh /usr/bin/python3.14 venv inside claude-env-x86:latest resolved 42 packages with no conflict (aioquic 1.2.0, cryptography 48.0.1, mitmproxy-rs 0.12.15), so the late `mitmdump --version` assertion is a backstop rather than the first signal |
| DL-011 | PyPI packages that agents or REA use directly (frida, frida-tools, objection, androguard, lief, hermes-dec, mitmproxy) are pinned by top-level version only; blutter's import-only libraries capstone, pyelftools and requests stay unpinned; every curl-fetched artifact is pinned by version + full sha256 with sha256sum -c and a provenance comment | the context constraint says every downloaded artifact is sha-pinned, but the user-agreed preliminary plan (/workspace/prelim-plan-android-re.md 'Pins' table: FRIDA_TOOLS_VERSION/OBJECTION_VERSION, MITMPROXY_VERSION, ANDROGUARD/LIEF/HERMES_DEC_VERSION rows carry a version and source 'PyPI' with no digest; its decision 3 lists `capstone pyelftools requests` with no version) already scopes PyPI to version pins, so this narrowing is the user's agreed scope rather than planner policy -> hash-pinning pip would need the ~60-package transitive closure under --require-hashes on every bump, while Dockerfile.base's cli-tools ('Unpinned on purpose') and Dockerfile.x86's `capstone pefile` already trust PyPI over TLS -> version pins give reproducibility where behaviour depends on it (frida must equal frida-server, mitmproxy exactly 12.2.3) -> capstone, pyelftools and requests are libraries blutter imports with stable APIs (requests is already in cli-tools via httpie), so they follow the x86 unpinned precedent and `uv pip check` catches conflicts; non-index downloads (GitHub, dl.google.com) get the kicad Freerouting treatment |
| DL-012 | blutter extracts to /opt/blutter; its bin, build, dartsdk and packages dirs are symlinks into /home/codeuser/.cache/blutter; the /usr/local/bin/blutter wrapper mkdir -p's those four cache subdirs then execs /opt/cli-tools/.venv/bin/python /opt/blutter/blutter.py; launch.sh bind-mounts .claudeproject/blutter onto the cache dir | blutter.py and dartvm_fetch_build.py resolve every output dir from realpath(__file__) (bin, build, dartsdk, packages) and build a multi-GB Dart SDK per target version -> /opt is root-owned and the container is --rm -> symlinking those dirs into a persisted, codeuser-owned cache keeps rebuilds once-per-Dart-version; the wrapper's mkdir makes an empty bind mount or a bare docker run work because a dangling symlink would fail os.makedirs |
| DL-013 | Unity: ship both Cpp2IL (self-contained ELF, /opt/cpp2il/Cpp2IL, symlink cpp2il) and Il2CppDumper (net7 build run by apt dotnet-runtime-10.0 with DOTNET_ROLL_FORWARD=Major via the il2cppdumper wrapper; config.json RequireAnyKey set false with jq) | user chose both tools -> Ubuntu 26.04 apt offers only dotnet-runtime-10.0 (8.0/9.0 absent, verified) -> roll-forward is the only no-download path for a net7 assembly; RequireAnyKey=true would block on stdin in a headless agent shell -> if the build smoke test fails under roll-forward, Il2CppDumper is dropped and README records it (Cpp2IL remains) |
| DL-014 | launch.sh android arm: enable_host_adb, enable_blutter_cache, and a new publish_loopback_ports 8080 that emits -p 127.0.0.1:8080:8080; mitmdump listens on 8080 and devices reach it via `adb reverse tcp:8080 tcp:8080` | device traffic must reach a proxy inside an unprivileged container -> adb reverse makes the host adb server connect to 127.0.0.1:8080 on the host -> publishing 8080 completes host -> container, but publish_ports emits -p 8080:8080 on every host interface, which would make mitmdump an intercepting proxy reachable from the LAN (the exposure RA-008 rejects for adb -a) -> binding the publish to 127.0.0.1 is sufficient for the adb reverse path and exposes nothing beyond local users -> the cost is that a device configured with a Wi-Fi proxy pointing at the host's LAN IP cannot reach mitmdump (documented: use adb reverse); fixed-port collision across concurrent containers remains the same accepted tradeoff as java-docker/java-angular |
| DL-015 | init-workspace.sh gets two case-table variables: START_ADB_RELAY (default false, android true) and BINARY_ANALYSIS_HINT (default 'Ghidra/radare2/ndisasm', android 'REA (Ghidra, JADX), jadx, apktool'); the binary-variant echo prints the hint | the binary branch prints 'Use Ghidra/radare2/ndisasm' which is wrong for android (no ndisasm) -> naming the variant in shared logic is forbidden -> a case-table string keeps x86/snes output identical and android accurate |
| DL-016 | launch.sh gains NETWORK_ARGS=() expanded in the docker run line; enable_host_adb appends --add-host=host.docker.internal:host-gateway and, when ADB_HOST_SERVER is set in the host shell or .env, -e ADB_HOST_SERVER=<value> | existing arrays are named by capability (DEVICE_ARGS, SECURITY_ARGS, PORT_ARGS) -> host-gateway mapping is neither -> a NETWORK_ARGS array keeps the pattern; forwarding ADB_HOST_SERVER lets a user whose host adb listens elsewhere override the image default without editing launch.sh |
| DL-017 | start_adb_relay: skip with warn when socat or ADB_HOST_SERVER is missing; probe 127.0.0.1:5037 with bash /dev/tcp and skip (note, not warn) if already listening; otherwise start socat in the background with stdout/stderr appended to $PERSIST_DIR/adb-relay.log, sleep 0.3, and warn if `kill -0` shows it died; called in the binary-variant branch before MCP registration, which is the only place START_ADB_RELAY is honoured | failure policy puts MCP/relay steps in the warn tier -> static analysis must work without any device -> a /dev/tcp probe needs no extra package and avoids a second socat failing on EADDRINUSE -> the relay binds 127.0.0.1 only so nothing new is exposed, and starting before register_rea_mcp means REA's first adb call already finds the port -> android is a binary variant, so the call sits only in the binary-variant branch; START_ADB_RELAY is therefore honoured only there and the flag's case-table comment says so, so a future non-binary variant that sets it knows it must add the call to its own branch instead of being silently ignored -> because socat accepts locally and only dials upstream per connection, a missing or unreachable host server surfaces as an adb connection/protocol error (not 'daemon not running') plus a connect failure in adb-relay.log; android-notes and README document that symptom and the host bind check |
| DL-018 | frida-server is baked only for android-arm64 and android-x86_64 at /opt/frida-server/frida-server-${FRIDA_VERSION}-android-<arch> (unxz'd, mode 0755) for adb push | physical devices are arm64 and host emulators x86_64 in current Android -> 32-bit arm/x86 builds add ~50 MB for rare targets -> two arches cover the agreed static+dynamic scope; others are a documented manual download |
| DL-019 | Dockerfile.android mirrors Dockerfile.x86's order: ARGs (JDK defaults, Ghidra/REA from anchors, android pins without defaults) -> one guard RUN for unset android pins -> apt -> JDK -> Ghidra -> REA keep-frida + frida assertion -> one RUN per curl artifact (curl -fL, sha256sum -c, unpack under /opt/<tool>, chmod -R a+rX, symlinks) -> Python -> wrappers -> blutter cache symlinks -> Serena auto config -> sheet/notes COPY -> USER codeuser -> ENV -> REA_* verify RUN -> concat+check RUN -> HEALTHCHECK | the concat+check RUN must be last, after USER and every ENV -> heavy stable layers (JDK, Ghidra, REA) first maximise cache reuse when an android pin bumps -> one RUN per artifact localises sha failures to one named step |
| DL-020 | Milestones run x86 and 68k rebuilds as regression gates, compare `claude mcp get rea` output and the absence of node_modules/frida, and leave all work uncommitted | M-001 edits scripts x86/68k execute -> the only proof of 'unchanged behaviour' is rebuilding and inspecting those images -> project memory says executor milestones stay uncommitted and are verified with git status + docker images |
| DL-021 | Pin Cpp2IL to the pre-release 2022.1.0-pre-release.21 (Cpp2IL-<v>-Linux, self-contained) rather than the newest non-pre-release 2022.0.7 | GitHub releases API (checked 2026-10-22) shows the last non-pre-release is 2022.0.7 (2022-09-26); every release since (pre-release.8 through .21, 14 builds, latest 2026-02-22) is a 2022.1.0 pre-release cut from the rewritten development branch, and upstream's README offers otherwise only unversioned nightly.link CI builds -> 2022.0.7 is four years old and predates the Unity releases (2022.3 LTS, Unity 6) that current Android games ship, while nightly links cannot be pinned by version + sha256 -> pre-release.21 is the newest artifact the kicad pin pattern can verify -> acceptable because Cpp2IL output is advisory input for the agent, Il2CppDumper ships alongside as a second Unity dumper (DL-013), and a broken pre-release fails visibly at the `cpp2il --help` build smoke test; android-notes uses the rewrite's CLI (--game-path, --output-as) and the compose comment's bump procedure takes the newest tag regardless of the prerelease flag |
| DL-022 | Install two independent JADX copies: standalone jadx 1.5.6 (/opt/jadx, `jadx` CLI for agents) and jadx-headless-mcp 0.7.1 (/opt/jadx-mcp, REA's JADX provider); JADX_VERSION and JADX_MCP_VERSION are pinned and bumped independently and need not match | REA accepts only the jadx-headless-mcp 0.7.1 all-in-one JAR with its hard-coded digest and drives it as a headless MCP subprocess; it exposes no command-line decompiler -> agents still need `jadx -d out app.apk` to export a whole source tree they can grep and diff outside REA -> the two copies share no project files, caches or config, so a version skew only means slightly different decompiled text between REA answers and the CLI tree -> coupling the pins would block CLI bumps on REA releases; the prelim-plan pins table records 1.5.6 as the jadx REA's JAR bundles, so they agree today, and the compose comment states that a JADX_VERSION bump need not wait for REA (cost ~73 MB) |
| DL-023 | Accept, and document, that a host adb server bound with -L tcp:<docker0-ip>:5037 is reachable from every container on the default docker bridge and from local host processes; android-notes/README tell the user to run it only for dynamic sessions (`adb kill-server` afterwards) and show an optional host firewall rule limiting 5037 on docker0 | the user chose device access through the host adb server with no container privileges (constraint) -> that server must listen where the container can reach it, i.e. on the docker0 gateway, and adb's protocol has no client authentication -> any container on the default bridge can then shell, install and push frida-server to attached devices, the same trust boundary a local user already has against the default loopback adb server -> on a single-user dev host this is acceptable when the exposure is stated and time-limited; a per-container firewall rule cannot be baked in because the container IP is assigned per --rm launch, so it is documented as an optional hardening step rather than automated |
| DL-024 | android case arm sets BINARY_EXTENSIONS=(apk aab apks xapk dex so): the container formats an Android RE target arrives in; jar, smali and Hermes/Dart blobs are not listed | In init-workspace.sh BINARY_EXTENSIONS does two jobs. Being non-empty sends the variant into the binary-variant branch, which skips Serena project creation, registers Serena and REA MCP and (with this plan) starts the adb relay. Its contents are only echoed as the Detected binary extensions line (it never filters files). The non-empty value is what matters, and the list itself is documentation that agents and users read at startup. So it should name exactly the file types a user drops into /workspace for this variant: apk (installable app), aab (Play bundle, opened by apktool/bundletool flows), apks and xapk (split-APK archives from bundletool and third-party stores, which are the usual sideload forms of modern apps), dex (bare bytecode extracted or dumped at runtime, opened by jadx) and so (native libs analysed with Ghidra/REA, including Flutter libapp.so for blutter and Unity libil2cpp.so for Cpp2IL/Il2CppDumper). jar and smali are left out because they overlap the java variant and are intermediate apktool output, not inputs. Hermes index.android.bundle and Dart snapshots are left out because they live inside the APK rather than being standalone inputs. This mirrors x86/snes, whose lists name their input container formats (com/exe/sfc/smc). |

### Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| Widen the x86 variant with Android tooling | Changes x86's REA catalog, size and behaviour, which the user wants unchanged (ref: DL-001) |
| USB passthrough of Android devices into the container (c-pico/gowin style) | User rejected container device access and privileges; the host adb server already owns the devices (ref: DL-002) |
| Set ADB_SERVER_SOCKET only | Frida's adb client ignores it and dials 127.0.0.1:5037, so Frida device listing would fail (ref: DL-002) |
| apt apktool 2.7.0 | REA flags 2.7.0 with a CVE warning; upstream 3.0.3 jar is pinned instead (ref: DL-008) |
| Install mitmproxy into the cli-tools venv | mitmproxy's strict upper bounds would pull cli-tools packages; separate /opt/mitmproxy/.venv (ref: DL-010) |
| Separate venv for all Android Python tools | Resolution against the cli-tools freeze needs no downgrade (only sqlalchemy upgrades), and uv pip check catches future conflicts; a second venv adds PATH symlinks for five console scripts and a second interpreter for blutter (ref: DL-010) |
| Build blutter Dart SDKs at image build time | Builds are per target Dart version and multi-GB; built lazily into a persisted cache (ref: DL-012) |
| Run the host adb server with -a by default | Binds every host interface (LAN exposure); default is -L tcp:<docker0-ip>:5037, -a documented as fallback with a firewall warning (ref: DL-002) |
| Standalone smali/baksmali 3.0.10 with pinned Maven dependency closure | Eight hand-pinned jars for capability Apktool already embeds; no sheet budget for the row (ref: DL-007) |
| List REA_* provider paths in android.md's Environment table | Pushes the sheet to 474 tokens against the 400 cap; agents do not consume them (ref: DL-005) |
| Put platform-tools and build-tools dirs on PATH | Their sqlite3, mke2fs, lld and *-ld binaries would shadow base tools such as apt sqlite3 (ref: DL-009) |
| Download the upstream apktool shell wrapper (APKTOOL_WRAPPER_SHA256) | Adds a pinned download for a script the repo can own and shellcheck (ref: DL-008) |
| publish_ports 8080 (-p 8080:8080 on every host interface) for mitmdump | Makes mitmdump an intercepting proxy reachable from the LAN; adb reverse only needs host loopback, so -p 127.0.0.1:8080:8080 is used (ref: DL-014) |
| Pin Cpp2IL 2022.0.7 (newest non-pre-release) or an unversioned nightly.link CI build | 2022.0.7 is from 2022-09-26 and predates current Unity releases; nightly builds cannot be pinned by version + sha256 (ref: DL-021) |

### Constraints

- x86 and 68k runtime behaviour unchanged: install-rea.sh default still removes node_modules/frida; their rea registration passes only GHIDRA_INSTALL_DIR and REA_MCP_INPUT_SCHEMA_PROFILE=compact (user-specified)
- Every downloaded artifact pinned: curl-fetched ones by version + full sha256 in the android service args, verified with sha256sum -c, with provenance comment (URL, size, date verified, bump procedure) following the kicad Freerouting pattern (repo convention); PyPI packages by top-level version only, as the user-agreed prelim-plan pins table lists them, with blutter's import-only libraries unpinned per DL-011 (user-specified via /workspace/prelim-plan-android-re.md)
- Executor recomputes each sha256 by downloading into its own empty /tmp/<name> directory and never executes code from inside downloaded archives during research (environment rule)
- JADX_MCP_VERSION 0.7.1 with REA's hard-coded digest; MITMPROXY_VERSION exactly 12.2.3; FRIDA_VERSION equals REA 6.7.0's optional npm frida (17.23.2) and the build asserts it (dependency)
- adb reaches devices only through the host adb server via the in-container 127.0.0.1:5037 relay; launch.sh adds no devices or capabilities (user-specified)
- android.md obeys resources/tools/README.md format contract and stays <=400 tokens alone and <=800 concatenated with base.md (cl100k_base) (doc-derived)
- The concat+check RUN is the last RUN in Dockerfile.android, after USER codeuser and all ENV lines (doc-derived)
- Notes files mirroring README Troubleshooting prose carry an 'edit both' header and stay in sync; notes count 7 -> 8 (doc-derived)
- init-workspace.sh keeps variant names out of shared logic; Serena/MCP/relay steps use warn() and never abort (doc-derived)
- Hand-maintained variant lists updated together: docker-compose.yml services, launch.sh header + usage, CLAUDE.md, README.md (doc-derived)
- shellcheck clean: init-workspace.sh, install-rea.sh, launch.sh, resources/snippets/android/*.sh (doc-derived)
- No commit or push; milestones stay uncommitted and are verified with git status + docker images (user-specified / project memory)
- README states the Android SDK License applies to locally built images and they are never pushed to a public registry (user-specified)
- Image size target <5 GB (README CLI Tool Tiers); build reports android size over base (doc-derived)

### Known Risks

- **Frida's adb client through a plain TCP socat relay is reasoned, not yet verified**: Manual dynamic acceptance step on a host emulator (frida-ps -U, REA list_frida_devices); relay failures only warn so static work is unaffected
- **Il2CppDumper (net7) may fail on .NET 10 roll-forward**: Build smoke test in M-004 (`il2cppdumper` prints usage within timeout 30); on failure M-004 applies its conditional intents: remove the Il2CppDumper RUN, ARGs and guard entries from Dockerfile.android (CI-M-004-001), its pins from docker-compose.yml (CI-M-004-002), resources/snippets/android/il2cppdumper.sh and its CLAUDE.md row (CI-M-004-007), the android.md row entry (CI-M-004-008), the android-notes.md Unity line (CI-M-004-009) and the README row/directory/Troubleshooting entries plus a 'not shipped' sentence (CI-M-004-010); all those files are in M-004's file list and M-003 (wave W-001) has already written them; Cpp2IL remains
- **Image may approach the <5 GB target (x86 is 3.74 GB; android adds SDK, .NET, mitmproxy, Frida, JADX, Cpp2IL)**: Report size over base in M-004; clean apt lists, npm cache and /tmp archives in the same RUN that creates them
- **GitHub archive tarballs (blutter) can change bytes across GitHub infrastructure changes**: sha256sum -c fails the build loudly; bump procedure in the compose comment recomputes the digest for the same commit
- **npm's frida install downloads a prebuilt native binding from GitHub without sha verification**: Version equality assertion on node_modules/frida; documented in README as a known unverified fetch
- **Tool sheet budget is tight (draft 401/801)**: Measure with the tiktoken command; trim What wording before dropping any row
- **host.docker.internal:host-gateway resolves differently under rootless Docker or Docker Desktop, so a host adb server bound to docker0 may be unreachable**: ADB_HOST_SERVER override forwarded by launch.sh; android-notes documents checking `getent hosts host.docker.internal` and the -a fallback
- **Future unpinned cli-tools releases may conflict with frida-tools (websockets<14) or objection pins**: uv pip check fails the build; fallback is moving the android set to its own venv (RA-006 reverses)
- **apksigner/d8 build-tools scripts might not resolve their jars through /usr/local/bin symlinks**: Build-time `apksigner --version` and `d8 --version` through the symlinks; the upstream scripts resolve symlinks to their real directory, and a failure here fails the build, so the executor investigates rather than adding wrappers
- **A host adb server bound to -L tcp:<docker0-ip>:5037 is reachable, unauthenticated, from every container on the default docker bridge and from local host processes, so any of them can shell into, install on or push frida-server to attached devices**: Accepted for a single-user dev host (DL-023); android-notes.md and README's host adb entry state the exposure, say to start the server only for dynamic sessions and `adb kill-server` afterwards, and show an optional host firewall rule limiting tcp/5037 on docker0; the -a fallback keeps its LAN firewall warning
- **When the host adb server is down or bound elsewhere, the relay still accepts on 127.0.0.1:5037 and closes after its upstream connect fails, so adb reports a connection/protocol error instead of 'daemon not running' and users may misdiagnose the container**: M-004 no-host-server check records the exact adb error; android-notes.md and README troubleshooting give that text plus the checks (host `ss -ltn` shows <docker0-ip>:5037, ADB_HOST_SERVER, getent hosts host.docker.internal) and point to .claudeproject/adb-relay.log (CI-M-003-002, CI-M-004-009/010)
- **Cpp2IL is pinned to an upstream pre-release (2022.1.0-pre-release.21) that may carry regressions**: `cpp2il --help` build smoke test; Il2CppDumper ships as a second Unity dumper; bump to the next pre-release per the compose comment (DL-021)

## Invisible Knowledge

### System

Android variant data paths: Claude Code spawns `rea mcp` with env built from REA_MCP_ENV_VARS (names; values from image ENV). REA locates JADX (REA_JADX_MCP_JAR, absolute, digest-checked by REA), Apktool (REA_APKTOOL_COMMAND or PATH), adb (REA_ADB_PATH or PATH), mitmdump (REA_MITMDUMP_COMMAND, absolute, exactly 12.2.3) and the JDK through JAVA_HOME or PATH. Device traffic: adb, REA adb tools and Frida dial 127.0.0.1:5037 inside the container; socat relays that to ADB_HOST_SERVER (host.docker.internal:5037 -> docker0 gateway) where the host adb server owns USB/emulator devices. mitmproxy: device -> adb reverse tcp:8080 -> host 8080 -> published container 8080 -> mitmdump.

### Invariants

- One FRIDA_VERSION drives pip frida, frida-server binaries and must equal REA's optional npm frida; the build asserts the npm and pip versions
- REA_MCP_ENV_VARS holds names only; x86/68k is (GHIDRA_INSTALL_DIR) so their registration argv equals the pre-change literal
- REA_* provider paths are image ENV verified by a dedicated RUN (existence), not by check-tools.sh
- The adb relay binds 127.0.0.1 only, is started per launch (container is --rm), skips when 5037 is already listening and never aborts init
- blutter's bin/build/dartsdk/packages under /opt/blutter are symlinks into /home/codeuser/.cache/blutter; the wrapper recreates the four subdirs before every run
- Android SDK dirs are never on PATH; only the six sheet tools are symlinked into /usr/local/bin
- android-notes.md mirrors README Troubleshooting android: entries; rea-notes.md is staged by x86, 68k and android
- START_ADB_RELAY is honoured only in init-workspace.sh's binary-variant branch; a non-binary variant must add the call to its own branch
- Image acceptance checks run via docker run --entrypoint bash and never pipe a tool into grep -q under pipefail (SIGPIPE turns a match into a failure); capture output into a variable and match in bash

### Tradeoffs

- Fixed port 8080 collides across concurrent android/java-docker/java-angular containers (accepted, same as java variants); android publishes it on host 127.0.0.1 only, so devices must use adb reverse and a Wi-Fi proxy to the host's LAN IP is unsupported
- PyPI packages version-pinned only (capstone, pyelftools, requests unpinned), curl artifacts sha-pinned (user-agreed prelim pins table, DL-011)
- User CA certificates are ignored by apps on API 24+ without root or patching: documented, not solved
- Standalone smali/baksmali omitted; Apktool's embedded smali and jadx cover the use cases
- blutter cache grows multi-GB per Dart version in .claudeproject/blutter with no automatic eviction
- Host adb server on the docker0 IP is reachable by every container on the default bridge (accepted for a single-user host, documented, DL-023)
- Cpp2IL pinned to an upstream pre-release because no maintained stable exists (DL-021); jadx CLI and REA's jadx-headless-mcp pinned independently (DL-022)

## Milestones

### Milestone 1: Shared REA wiring and adb relay (no x86/68k behaviour change)

**Files**: resources/snippets/shared/install-rea.sh, resources/scripts/init-workspace.sh

**Requirements**:

- install-rea.sh accepts an optional literal keep-frida second argument; default path unchanged
- register_rea_mcp derives its -e list from REA_MCP_ENV_VARS and warns on unset names
- android case arm sets binary extensions, REA registration, env-var names, relay flag and analysis hint
- start_adb_relay starts a loopback socat relay to ADB_HOST_SERVER and only ever warns

**Acceptance Criteria**:

- shellcheck resources/scripts/init-workspace.sh resources/snippets/shared/install-rea.sh exits 0
- bash install-rea.sh 6.7.0 extra exits 2 with the usage line (run in a throwaway container or by inspection of the argument check)
- ./build.sh accept1 x86 and ./build.sh accept1 68k succeed; in each image /opt/rea/lib/node_modules/rea-agents/node_modules/frida is absent
- In a container from claude-env-x86:accept1 started through init-workspace.sh, `claude mcp get rea` lists exactly GHIDRA_INSTALL_DIR=/opt/ghidra and REA_MCP_INPUT_SCHEMA_PROFILE=compact and the binary-branch output still reads 'Use Ghidra/radare2/ndisasm for analysis'
- 68k launch still creates/updates the Serena project and registers rea with the same two env entries
- Work left uncommitted (git status shows the edits)
- Image checks capture output into a variable and match it in bash (or use grep without -q); no check pipes a tool into grep -q under set -o pipefail (SIGPIPE makes a match look like failure)

**Tests**:

- integration (doc-derived): shellcheck + x86/68k image rebuild regression and claude mcp get rea comparison; no unit-test harness exists for shell scripts in this repo

#### Code Intent

- **CI-M-001-001** `resources/snippets/shared/install-rea.sh`: Accept `install-rea.sh <rea_version> [keep-frida]`: argument count 1 or 2, first non-empty; a second argument other than the literal `keep-frida` prints the usage line to stderr and exits 2 (same contract as the other install-*.sh scripts). Without the flag, behaviour is byte-for-byte the same as before (npm install, rm -rf node_modules/frida, cache clean, symlink, version/skill/bridge checks). With the flag the rm -rf of node_modules/frida is skipped and an extra check `test -f ${REA_PACKAGE}/node_modules/frida/package.json` fails the build if npm did not install it. Header comment names callers x86, 68k (frida removed) and android (frida kept) and the usage line shows the optional arg; the frida comment explains that android keeps it for REA's Frida provider. (refs: DL-004)
- **CI-M-001-002** `resources/scripts/init-workspace.sh::variant case table`: Defaults gain REA_MCP_ENV_VARS=() (names of image ENV vars passed to the rea MCP entry), START_ADB_RELAY=false (its comment states it is honoured only in the binary-variant branch, so a non-binary variant setting it must also add the start_adb_relay call to its own branch) and BINARY_ANALYSIS_HINT='Ghidra/radare2/ndisasm', each with a one-line purpose comment next to the other defaults; the REGISTER_REA_MCP comment lists x86, 68k and android. x86 and 68k arms set REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR). New `android)` arm: BINARY_EXTENSIONS=("apk" "aab" "apks" "xapk" "dex" "so"), REGISTER_REA_MCP=true, REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND), START_ADB_RELAY=true, BINARY_ANALYSIS_HINT='REA (Ghidra, JADX), jadx, apktool'; no CREATE_GHIDRA_PROJECTS_DIR (REA projects are ephemeral) and no LANG_GLOBS. (refs: DL-003, DL-015, DL-001, DL-024)
- **CI-M-001-003** `resources/scripts/init-workspace.sh::register_rea_mcp`: Build a local env_args array: for each name in REA_MCP_ENV_VARS, if ${!name} is non-empty append `-e name=value`, otherwise warn "REA MCP: $name unset in this image -- omitted from the registration" and skip it; then append `-e REA_MCP_INPUT_SCHEMA_PROFILE=compact`. `claude mcp add rea "${env_args[@]}" -- rea mcp` keeps the remove-then-add flow and output suppression. The failure warn() prints a re-register command assembled from the same env_args (printf %q-free: values are plain absolute paths), so the hint always matches what was attempted. For x86/68k the resulting argv equals the former literal line (-e GHIDRA_INSTALL_DIR=/opt/ghidra -e REA_MCP_INPUT_SCHEMA_PROFILE=compact). Header comment: '(x86, 68k, android)', explains names-not-values (values come from image ENV so paths are single-sourced in the Dockerfile) and keeps the 'must not depend on the spawning shell' rationale. Skill copy unchanged. (refs: DL-003)
- **CI-M-001-004** `resources/scripts/init-workspace.sh::start_adb_relay`: New function defined next to register_rea_mcp, with a comment explaining why a relay exists (Frida's adb client ignores ADB_SERVER_SOCKET and dials 127.0.0.1:5037; the host adb server owns devices; no privileges). Behaviour: echo 'Starting adb relay...'; if `command -v socat` fails -> warn and return 0; if ADB_HOST_SERVER empty -> warn and return 0; if `(exec 3<>/dev/tcp/127.0.0.1/5037) 2>/dev/null` succeeds -> echo '  127.0.0.1:5037 already listening -- relay not started' and return 0; else start `socat TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr "TCP:${ADB_HOST_SERVER}" >>"$PERSIST_DIR/adb-relay.log" 2>&1 &`, record $!, sleep 0.3, and if `kill -0` fails warn "adb relay exited -- see .claudeproject/adb-relay.log", else echo '  adb relay 127.0.0.1:5037 -> ${ADB_HOST_SERVER} (pid N)'. Never returns non-zero. Does not probe the host server (a missing host server is normal for static work; adb itself reports it). (refs: DL-002, DL-017)
- **CI-M-001-005** `resources/scripts/init-workspace.sh::binary-variant branch`: Branch comment lists 'x86, snes, android'. The analysis echo becomes "  Use ${BINARY_ANALYSIS_HINT} for analysis. No Serena project will be created." (x86/snes text identical to before via the default). Before register_serena_mcp, `if [ "$START_ADB_RELAY" = true ]; then start_adb_relay; fi`. The 68k-flow comment near the second register_rea_mcp call names x86 and android as the variants registering in the binary branch. (refs: DL-015, DL-017)

#### Code Changes

**CC-M-001-001** (resources/snippets/shared/install-rea.sh) - implements CI-M-001-001

**Code:**

```diff
--- a/resources/snippets/shared/install-rea.sh
+++ b/resources/snippets/shared/install-rea.sh
@@ -1,8 +1,9 @@
 #!/bin/bash
 # REA (rea-agents, https://github.com/morluto/rea) install shared by
-# Dockerfile.x86 and Dockerfile.68k (pin from the x-rea-toolchain anchor in
-# docker-compose.yml). REA is the MCP server and CLI that drives the baked
-# Ghidra; init-workspace.sh registers it with Claude Code at launch
+# Dockerfile.x86, Dockerfile.68k (frida removed) and Dockerfile.android (frida
+# kept) (pin from the x-rea-toolchain anchor in docker-compose.yml). REA is
+# the MCP server and CLI that drives the baked Ghidra; init-workspace.sh
+# registers it with Claude Code at launch
 # (register_rea_mcp) and copies the bundled skill into ~/.claude/skills.
 #
 # A global npm install into its own prefix keeps REA's node_modules out of
@@ -13,34 +14,50 @@
 # stay in the layer. Node and npm come from the base image (Ubuntu apt Node
 # 22, inside REA's declared engine range).
 #
-# Usage: install-rea.sh <rea_version>
-#   e.g. install-rea.sh 6.7.0
+# Usage: install-rea.sh <rea_version> [keep-frida]
+#   e.g. install-rea.sh 6.7.0
+#        install-rea.sh 6.7.0 keep-frida
 set -eux
 
-if [ $# -ne 1 ] || [ -z "$1" ]; then
-    echo "Usage: $0 <rea_version>" >&2
+if [ $# -lt 1 ] || [ $# -gt 2 ] || [ -z "$1" ] \
+    || { [ $# -eq 2 ] && [ "$2" != "keep-frida" ]; }; then
+    echo "Usage: $0 <rea_version> [keep-frida]" >&2
     exit 2
 fi
 
 REA_VERSION="$1"
+KEEP_FRIDA=false
+if [ $# -eq 2 ]; then
+    KEEP_FRIDA=true
+fi
 REA_PREFIX=/opt/rea
 REA_PACKAGE="${REA_PREFIX}/lib/node_modules/rea-agents"
 
 # `frida` is REA's only optional dependency: a 110 MB native agent for
-# dynamic instrumentation that nothing in these images uses. npm 9 ignores
-# --omit=optional for global installs (verified with the base image's npm
-# 9.2), so the module is removed after the install; REA treats a missing
-# optional dependency as "frida unavailable" and every Ghidra-backed command
-# still works (verified: raw m68k and DOS COM analysis after removal).
+# dynamic instrumentation that the x86 and 68k images do not use. npm 9
+# ignores --omit=optional for global installs (verified with the base image's
+# npm 9.2), so the module is removed after the install; REA treats a missing
+# optional dependency as "frida unavailable" and every Ghidra-backed command
+# still works (verified: raw m68k and DOS COM analysis after removal). The
+# android image passes keep-frida because REA's Frida provider needs the
+# module.
 npm install -g --prefix "${REA_PREFIX}" --omit=optional "rea-agents@${REA_VERSION}"
-rm -rf "${REA_PACKAGE}/node_modules/frida"
+if [ "${KEEP_FRIDA}" = true ]; then
+    test -f "${REA_PACKAGE}/node_modules/frida/package.json"
+else
+    rm -rf "${REA_PACKAGE}/node_modules/frida"
+fi
 npm cache clean --force
 rm -rf /root/.npm
 

```

**Documentation:**

```diff
--- a/resources/snippets/shared/install-rea.sh
+++ b/resources/snippets/shared/install-rea.sh
@@ -26,6 +26,9 @@
 fi
 
 REA_VERSION="$1"
+# keep-frida is opt-in so the one-argument form used by x86 and 68k keeps
+# deleting the module; any other second argument is a usage error rather
+# than a silent default.
 KEEP_FRIDA=false
 if [ $# -eq 2 ]; then
     KEEP_FRIDA=true

```


**CC-M-001-002** (resources/scripts/init-workspace.sh) - implements CI-M-001-002

**Code:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -42,9 +42,23 @@
 # REGISTER_KICAD_MCP: the KiCad MCP server exists only in the kicad image, so
 # registration is gated rather than attempted (and failing) elsewhere.
 REGISTER_KICAD_MCP=false
-# REGISTER_REA_MCP: REA (rea-agents) and its Ghidra are baked only into the
-# x86 and 68k images; same gating rule as the KiCad server.
+# REGISTER_REA_MCP: REA (rea-agents) and its Ghidra are baked only into the
+# x86, 68k and android images; same gating rule as the KiCad server.
 REGISTER_REA_MCP=false
+# REA_MCP_ENV_VARS: names of image ENV variables register_rea_mcp passes to
+# the rea MCP entry as -e name=value (values come from the image ENV).
+REA_MCP_ENV_VARS=()
+# START_ADB_RELAY: start the loopback relay to the host adb server. Honoured
+# only in the binary-variant branch below; a non-binary variant that sets it
+# must also call start_adb_relay from its own branch.
+START_ADB_RELAY=false
+# BINARY_ANALYSIS_HINT: tool list printed by the binary-variant branch.
+BINARY_ANALYSIS_HINT='Ghidra/radare2/ndisasm'
 
 # Single variant dispatch point: every per-variant behavior is set here; the
 # shared logic below branches on these variables, never on VARIANT itself.
@@ -106,8 +120,19 @@
         ;;
     x86)
         BINARY_EXTENSIONS=("com" "exe" "asm")
         REGISTER_REA_MCP=true
+        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR)
+        ;;
+    # APK/AAB/DEX/native-library targets: REA drives Ghidra and JADX, so no
+    # Serena project is created. REA projects are ephemeral, hence no
+    # CREATE_GHIDRA_PROJECTS_DIR.
+    android)
+        BINARY_EXTENSIONS=("apk" "aab" "apks" "xapk" "dex" "so")
+        REGISTER_REA_MCP=true
+        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND)
+        START_ADB_RELAY=true
+        BINARY_ANALYSIS_HINT='REA (Ghidra, JADX), jadx, apktool'
         ;;
     snes)
         BINARY_EXTENSIONS=("com" "exe" "asm" "sfc" "smc")
@@ -126,6 +151,7 @@
         # REA's raw-binary m68k mode analyzes built ROMs/P-ROMs next to the
         # source project, so the Serena project and REA coexist here.
         REGISTER_REA_MCP=true
+        REA_MCP_ENV_VARS=(GHIDRA_INSTALL_DIR)
         ;;
     # No Serena-supported Verilog LSP; Python covers helper/testbench scripts. (ref: DL-005)
     # SERENA_MAX_ATTEMPTS=2 matches other variants without cold-start-heavy LSPs.

```

**Documentation:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -128,2 +128,9 @@
     android)
+        # BINARY_EXTENSIONS names the container formats an Android target
+        # arrives in: installable apps (apk), Play bundles (aab), split-APK
+        # archives (apks, xapk), bare bytecode (dex) and native libraries
+        # (so, including Flutter libapp.so and Unity libil2cpp.so). jar and
+        # smali overlap the java variant or are apktool output; Hermes and
+        # Dart blobs live inside the APK. Only non-emptiness selects the
+        # binary-variant branch; the list is printed, never used as a filter.
         BINARY_EXTENSIONS=("apk" "aab" "apks" "xapk" "dex" "so")
+        # BINARY_ANALYSIS_HINT is a case-table string because the shared
+        # binary branch cannot name a variant, and the default hint
+        # (Ghidra/radare2/ndisasm) is wrong here: the image has no ndisasm and
+        # analysis runs through REA, jadx and apktool. START_ADB_RELAY is set
+        # here for the same reason: the shared branch tests the flag, never
+        # the variant name.
+        BINARY_ANALYSIS_HINT='REA (Ghidra, JADX), jadx, apktool'
+        START_ADB_RELAY=true

```


**CC-M-001-003** (resources/scripts/init-workspace.sh) - implements CI-M-001-003

**Code:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -297,11 +297,15 @@
 }
 
-# REA MCP server (x86, 68k): `rea mcp` is the stdio server baked at /opt/rea.
+# REA MCP server (x86, 68k, android): `rea mcp` is the stdio server baked at
+# /opt/rea.
 # Remove-then-add converges the env on every launch, as for Serena, so an
 # image that changes the env block below wins over the persisted
-# .claude.json entry. GHIDRA_INSTALL_DIR is also an image ENV; it is passed
-# explicitly because the MCP entry must not depend on the shell that spawns
-# it. The compact input-schema profile shrinks REA's ~200-tool catalog
+# .claude.json entry. REA_MCP_ENV_VARS holds variable names, not values: each
+# value is read from the image ENV so the paths are single-sourced in the
+# Dockerfile. The variables are passed explicitly because the MCP entry must
+# not depend on the shell that spawns it. The compact input-schema profile
+# shrinks REA's ~200-tool catalog
 # advertisement (REA's own guidance for Claude Code).
 #
 # The bundled skill: REA expects it under ~/.claude/skills, which here is
@@ -320,14 +324,25 @@
 register_rea_mcp() {
     local skill_src=/opt/rea/lib/node_modules/rea-agents/skills/reverse-engineer-anything
     local skill_dst="$HOME_DIR/.claude/skills/reverse-engineer-anything"
+    local env_args=() name
+
+    for name in "${REA_MCP_ENV_VARS[@]}"; do
+        if [ -n "${!name:-}" ]; then
+            env_args+=(-e "$name=${!name}")
+        else
+            warn "REA MCP: $name unset in this image -- omitted from the registration"
+        fi
+    done
+    env_args+=(-e REA_MCP_INPUT_SCHEMA_PROFILE=compact)
 
     echo "Registering REA MCP server..."
     claude mcp remove rea >/dev/null 2>&1 || true
-    claude mcp add rea \
-        -e GHIDRA_INSTALL_DIR=/opt/ghidra \
-        -e REA_MCP_INPUT_SCHEMA_PROFILE=compact \
-        -- rea mcp >/dev/null 2>&1 \
-        || warn "REA MCP registration failed -- re-register with: claude mcp add rea -e GHIDRA_INSTALL_DIR=/opt/ghidra -e REA_MCP_INPUT_SCHEMA_PROFILE=compact -- rea mcp"
+    claude mcp add rea "${env_args[@]}" -- rea mcp >/dev/null 2>&1 \
+        || warn "REA MCP registration failed -- re-register with: claude mcp add rea ${env_args[*]} -- rea mcp"
 
     if [ -d "$skill_src" ]; then
         mkdir -p "$(dirname "$skill_dst")"

```

**Documentation:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -343,6 +343,8 @@
     local skill_dst="$HOME_DIR/.claude/skills/reverse-engineer-anything"
     local env_args=() name
 
+    # A name unset in the image is left out with a warning instead of being
+    # registered with an empty value; registration itself still proceeds.
     for name in "${REA_MCP_ENV_VARS[@]}"; do
         if [ -n "${!name:-}" ]; then
             env_args+=(-e "$name=${!name}")

```


**CC-M-001-004** (resources/scripts/init-workspace.sh) - implements CI-M-001-004

**Code:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -352,6 +352,45 @@
     fi
 }
 
+# adb relay: the host adb server owns the attached devices, and the container
+# has no devices or privileges. adb honours ADB_SERVER_SOCKET, but Frida's adb
+# client ignores it and dials 127.0.0.1:5037, so a loopback relay to
+# ADB_HOST_SERVER (default set in the image ENV) serves adb, REA's adb provider
+# and Frida alike. The relay binds 127.0.0.1 only and accepts locally even when
+# the host server is down; adb then reports a connection error and the cause is
+# in adb-relay.log. A missing host server is normal for static work, so it is
+# not probed. Never returns non-zero.
+start_adb_relay() {
+    local pid
+
+    echo "Starting adb relay..."
+    if ! command -v socat >/dev/null 2>&1; then
+        warn "socat not found -- adb relay not started"
+        return 0
+    fi
+    if [ -z "${ADB_HOST_SERVER:-}" ]; then
+        warn "ADB_HOST_SERVER is empty -- adb relay not started"
+        return 0
+    fi
+    if (exec 3<>/dev/tcp/127.0.0.1/5037) 2>/dev/null; then
+        echo "  127.0.0.1:5037 already listening -- relay not started"
+        return 0
+    fi
+
+    socat TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr "TCP:${ADB_HOST_SERVER}" \
+        >>"$PERSIST_DIR/adb-relay.log" 2>&1 &
+    pid=$!
+    sleep 0.3
+    if kill -0 "$pid" 2>/dev/null; then
+        echo "  adb relay 127.0.0.1:5037 -> ${ADB_HOST_SERVER} (pid $pid)"
+    else
+        warn "adb relay exited -- see .claudeproject/adb-relay.log"
+    fi
+    return 0
+}
+
 # Fills DETECTED_LANGS from LANG_GLOBS (entries "<lang>:<glob>"). Stops at the
 # first match unless MULTI_LANG=true (java-angular), which collects every
 # language so one polyglot project is created. (ref: DL-010, DL-011 in plan-refactor-improvement-work-items.md)

```

**Documentation:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -395,6 +395,10 @@
         return 0
     fi
 
+    # Frida's adb client ignores ADB_SERVER_SOCKET and dials 127.0.0.1:5037, so a
+    # loopback relay (not the variable alone) serves adb, REA and Frida alike.
+    # fork serves each connection in its own child; reuseaddr lets a restarted
+    # relay in the same container rebind the port despite lingering TIME_WAIT.
     # Failure policy: every relay problem is a warn() and returns 0, because
     # static analysis needs no device. The /dev/tcp probe above needs no extra
     # package and keeps a second socat from failing on EADDRINUSE when the port
     # is already served (earlier start in this container, or a host-network
     # setup); an occupied port is a note, not a warning. Running before
     # register_rea_mcp means REA's first adb call finds the port. If the
     # relay dies within 0.3 s the warning points at adb-relay.log.
     socat TCP-LISTEN:5037,bind=127.0.0.1,fork,reuseaddr "TCP:${ADB_HOST_SERVER}" \
         >>"$PERSIST_DIR/adb-relay.log" 2>&1 &
     pid=$!

```


**CC-M-001-005** (resources/scripts/init-workspace.sh) - implements CI-M-001-005

**Code:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -387,7 +387,7 @@
 cd "$WORKSPACE_DIR"
 
-# Binary-analysis variants (x86, snes) work on ROM/binary files; no Serena source project.
+# Binary-analysis variants (x86, snes, android) work on ROM/binary files; no Serena source project.
 if [ ${#BINARY_EXTENSIONS[@]} -gt 0 ]; then
     echo "Binary analysis variant detected (VARIANT=${VARIANT:-unset})."
 
@@ -401,9 +401,13 @@
     echo "  Detected binary extensions: ${BINARY_EXTENSIONS[*]}"
-    echo "  Use Ghidra/radare2/ndisasm for analysis. No Serena project will be created."
+    echo "  Use ${BINARY_ANALYSIS_HINT} for analysis. No Serena project will be created."
 
     # MCP registration still applies for binary variants (Serena provides file tools).
+    if [ "$START_ADB_RELAY" = true ]; then
+        start_adb_relay
+    fi
     register_serena_mcp
     if [ "$REGISTER_REA_MCP" = true ]; then
         register_rea_mcp
@@ -515,7 +519,8 @@
-# REA (68k reaches this flow; x86 registers in the binary-variant branch above).
+# REA (68k reaches this flow; x86 and android register in the binary-variant
+# branch above).
 if [ "$REGISTER_REA_MCP" = true ]; then
     register_rea_mcp
 fi

```

**Documentation:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -469,6 +469,8 @@
     echo "  Use ${BINARY_ANALYSIS_HINT} for analysis. No Serena project will be created."
 
     # MCP registration still applies for binary variants (Serena provides file tools).
+    # The relay starts before MCP registration so REA's first adb call
+    # already finds 127.0.0.1:5037.
     if [ "$START_ADB_RELAY" = true ]; then
         start_adb_relay
     fi

```


### Milestone 2: launch.sh android arm with host-adb and blutter-cache capabilities

**Files**: launch.sh

**Requirements**:

- android appears in launch.sh header and usage lists
- android arm adds host-gateway mapping, optional ADB_HOST_SERVER forwarding, blutter cache mount and port 8080

**Acceptance Criteria**:

- shellcheck launch.sh exits 0
- ./launch.sh foo /tmp prints usage listing android and exits 1
- With docker replaced by an echo shim on PATH, ./launch.sh android <dir> prints a docker run line containing --add-host=host.docker.internal:host-gateway, -v <dir>/.claudeproject/blutter:/home/codeuser/.cache/blutter and -p 127.0.0.1:8080:8080 (no bare -p 8080:8080), and no --device/--cap-add; with ADB_HOST_SERVER=10.0.0.5:5037 exported it also contains -e ADB_HOST_SERVER=10.0.0.5:5037
- The same shim run for x86 shows no NETWORK_ARGS entries (docker run line identical to before apart from nothing added)
- java-docker and java-angular shim runs still emit -p 8080:8080 via publish_ports (publish_ports unchanged)

**Tests**:

- integration (default-derived): shellcheck + docker-shim dry run for android and x86

#### Code Intent

- **CI-M-002-001** `launch.sh::header and usage`: Header variant list and usage() 'One of:' list append `android` (after arduino), matching docker-compose.yml service order. (refs: DL-001)
- **CI-M-002-002** `launch.sh::NETWORK_ARGS / enable_host_adb`: Declare NETWORK_ARGS=() alongside VARIANT_MOUNTS/DEVICE_ARGS/SECURITY_ARGS/PORT_ARGS with a comment (host-name mappings and network-related env for the container), and expand "${NETWORK_ARGS[@]}" in the docker run line next to PORT_ARGS. enable_host_adb appends --add-host=host.docker.internal:host-gateway and, when ADB_HOST_SERVER is non-empty in launch.sh's environment (shell export or .env, which launch.sh already sources), -e "ADB_HOST_SERVER=$ADB_HOST_SERVER". Comment: no devices, no capabilities; the container reaches the host adb server, which must listen on the docker bridge (README android Troubleshooting). (refs: DL-016, DL-002)
- **CI-M-002-003** `launch.sh::enable_blutter_cache`: mkdir -p "$PERSIST_DIR/blutter" and append -v "$PERSIST_DIR/blutter:/home/codeuser/.cache/blutter" to VARIANT_MOUNTS; comment: blutter builds a multi-GB Dart SDK per target Dart version, persisted like .m2/.npm so --rm launches do not rebuild. (refs: DL-012)
- **CI-M-002-004** `launch.sh::case "$VARIANT"`: New `android)` arm (before the empty c|x86|snes|68k|kicad arm) calling enable_host_adb, enable_blutter_cache and publish_loopback_ports 8080, with a comment: 8080 is mitmdump's listener reached by devices through `adb reverse tcp:8080 tcp:8080`, which lands on the host's loopback, so the publish binds 127.0.0.1 and mitmdump is never a LAN-reachable proxy; fixed port collides across concurrent instances (same tradeoff as java-docker). (refs: DL-014, DL-016, DL-012)
- **CI-M-002-005** `launch.sh::publish_loopback_ports`: New capability function defined directly after publish_ports: `publish_loopback_ports <port>...` appends -p "127.0.0.1:$port:$port" to PORT_ARGS for each port. Comment: for listeners that only host-local clients need (android's mitmdump behind adb reverse); unlike publish_ports it does not bind every host interface, so the service is not reachable from the LAN. publish_ports and its existing callers are unchanged. (refs: DL-014)

#### Code Changes

**CC-M-002-001** (launch.sh) - implements CI-M-002-001

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -1,7 +1,7 @@
 #!/bin/bash
 # Container launch script for all claude-env variants.
 # Usage: ./launch.sh <variant> <host_path> [image_tag]
-#   variant:   java | c | c-pico | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino
+#   variant:   java | c | c-pico | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android
 #   host_path: host directory mounted to /workspace in the container
 #   image_tag: image tag (default: latest)
 
@@ -22,5 +22,5 @@
 usage() {
     echo "Usage: $0 <variant> <host_path> [image_tag]" >&2
-    echo "  variant:   One of: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino" >&2
+    echo "  variant:   One of: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino, android" >&2
     echo "  host_path: Path on host to mount to /workspace in container" >&2

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -3,5 +3,6 @@
 # Usage: ./launch.sh <variant> <host_path> [image_tag]
 #   variant:   java | c | c-pico | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android
 #   host_path: host directory mounted to /workspace in the container
-#   image_tag: image tag (default: latest)
+#   image_tag: image tag (default: latest)
+#   android: devices are reached only through the host's adb server (no device passthrough)
 

```


**CC-M-002-002** (launch.sh) - implements CI-M-002-002

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -60,8 +60,11 @@
 VARIANT_MOUNTS=()
 DEVICE_ARGS=()
 SECURITY_ARGS=()
 PORT_ARGS=()
+# NETWORK_ARGS holds host-name mappings and network-related env for the
+# container; the docker run line expands it for every variant.
+NETWORK_ARGS=()
 # DEVICE_ARGS holds device nodes, bus mounts and cgroup rules for USB and serial
 # hardware; the docker run line expands it for every variant.
 
@@ -160,6 +163,19 @@
         DEVICE_ARGS+=("--device-cgroup-rule=c $major:* rmw")
     done
 }
 
+# Host adb server access for the android variant: no devices and no
+# capabilities. The container reaches the host's adb server through
+# host.docker.internal, which must be mapped explicitly on Linux. The host
+# server has to listen on the docker bridge (README android Troubleshooting).
+# ADB_HOST_SERVER (shell export or .env) overrides the image default.
+enable_host_adb() {
+    NETWORK_ARGS+=(--add-host=host.docker.internal:host-gateway)
+    if [ -n "${ADB_HOST_SERVER:-}" ]; then
+        NETWORK_ARGS+=(-e "ADB_HOST_SERVER=$ADB_HOST_SERVER")
+    fi
+}
+
 case "$VARIANT" in
     java)
         enable_maven_cache
@@ -255,4 +271,5 @@
     "${DEVICE_ARGS[@]}" \
     "${SECURITY_ARGS[@]}" \
     "${PORT_ARGS[@]}" \
+    "${NETWORK_ARGS[@]}" \
     "${IMAGE_NAME}:${TAG}"

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -169,3 +169,6 @@
 # host.docker.internal, which must be mapped explicitly on Linux. The host
 # server has to listen on the docker bridge (README android Troubleshooting).
+# A server bound with -L tcp:<docker0-ip>:5037 is reachable from every
+# container on the default bridge and adb has no client authentication, so
+# run it only for dynamic sessions and stop it with `adb kill-server`.
 # ADB_HOST_SERVER (shell export or .env) overrides the image default.
 # ADB_HOST_SERVER (shell export or .env) overrides the image default.
+# The mapping lives in NETWORK_ARGS because it is neither a device, a
+# security option nor a published port, the three things DEVICE_ARGS,
+# SECURITY_ARGS and PORT_ARGS are named for. Forwarding ADB_HOST_SERVER lets
+# a host whose adb server listens elsewhere override the image default
+# without editing this script; unset, the image default applies.

```


**CC-M-002-003** (launch.sh) - implements CI-M-002-003

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -92,6 +92,15 @@
     VARIANT_MOUNTS+=(-v "$PERSIST_DIR/Arduino:/home/codeuser/Arduino")
 }
 
+# blutter builds a multi-GB Dart SDK per target Dart version; persisting its
+# cache like .m2/.npm keeps --rm launches from rebuilding it.
+enable_blutter_cache() {
+    mkdir -p "$PERSIST_DIR/blutter"
+    VARIANT_MOUNTS+=(-v "$PERSIST_DIR/blutter:/home/codeuser/.cache/blutter")
+}
+
 # Pre-created (unlike image-dev's ephemeral storage) so Testcontainers/Dev Services image pulls
 # survive a relaunch, and to avoid a subuid-ownership race where the in-container rootless
 # dockerd's first mkdir/chown into the data-root would otherwise be denied.

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -97,6 +97,8 @@
 
 # blutter builds a multi-GB Dart SDK per target Dart version; persisting its
 # cache like .m2/.npm keeps --rm launches from rebuilding it.
+# The directory is created on the host first so docker does not create it
+# root-owned.
 enable_blutter_cache() {
     mkdir -p "$PERSIST_DIR/blutter"
     VARIANT_MOUNTS+=(-v "$PERSIST_DIR/blutter:/home/codeuser/.cache/blutter")

```


**CC-M-002-004** (launch.sh) - implements CI-M-002-004

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -208,6 +208,16 @@
         publish_ports 4200 8080 5005
         ;;
+    # Android reverse engineering: devices are reached through the host's adb
+    # server, never passed through. 8080 is mitmdump's listener; devices reach
+    # it with `adb reverse tcp:8080 tcp:8080`, which lands on the host's
+    # loopback, so the publish binds 127.0.0.1 and mitmdump is never a
+    # LAN-reachable proxy. The fixed port collides across concurrent instances
+    # (same tradeoff as java-docker).
+    android)
+        enable_host_adb
+        enable_blutter_cache
+        publish_loopback_ports 8080
+        ;;
     c|x86|snes|68k|kicad)
         ;;
     *)

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -246,6 +246,7 @@
     # loopback, so the publish binds 127.0.0.1 and mitmdump is never a
     # LAN-reachable proxy. The fixed port collides across concurrent instances
     # (same tradeoff as java-docker).
+    # Static analysis needs no host adb server; only dynamic sessions do.
     android)
         enable_host_adb
         enable_blutter_cache

```


**CC-M-002-005** (launch.sh) - implements CI-M-002-005

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -128,6 +128,18 @@
         PORT_ARGS+=(-p "$port:$port")
     done
 }
 
+# publish_loopback_ports <port>...: for listeners that only host-local clients
+# need (android's mitmdump behind adb reverse). Unlike publish_ports it does
+# not bind every host interface, so the service is not reachable from the LAN.
+publish_loopback_ports() {
+    local port
+    for port in "$@"; do
+        PORT_ARGS+=(-p "127.0.0.1:$port:$port")
+    done
+}
+
 # 189=USB bus devices. /run/udev:ro provides udev events for openFPGALoader.
 enable_usb_bus() {

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -141,6 +141,8 @@
 # publish_loopback_ports <port>...: for listeners that only host-local clients
 # need (android's mitmdump behind adb reverse). Unlike publish_ports it does
 # not bind every host interface, so the service is not reachable from the LAN.
+# A device Wi-Fi proxy aimed at the host LAN address cannot reach such a
+# port; devices connect through adb reverse.
 publish_loopback_ports() {
     local port
     for port in "$@"; do

```


### Milestone 3: Android tool sheet, notes files and README mirrors

**Files**: resources/tools/android.md, resources/tools/android-notes.md, resources/tools/rea-notes.md, README.md

**Requirements**:

- android.md lists every agent-facing android tool within budget
- android-notes.md and README android: Troubleshooting entries mirror each other
- rea-notes.md and README REA entries cover x86, 68k and android

**Acceptance Criteria**:

- tiktoken cl100k_base count of resources/tools/android.md <= 400 and of base.md+android.md concatenated <= 800 (command from resources/tools/README.md)
- Every backticked token in android.md's Tools/Environment first cells is one that Dockerfile.android installs or sets (cross-checked in M-004 by check-tools.sh)
- Each README 'android:' Troubleshooting entry ends with 'Mirrored in resources/tools/android-notes.md (edit both)' and android-notes.md has the 'edit both' header
- README variant count reads 13 everywhere and the variants table has an android row; README states the Android SDK License / no public push rule

**Tests**:

- doc check (doc-derived): token measurement + grep for mirror pointers; check-tools.sh validates the sheet during the M-004 build

#### Code Intent

- **CI-M-003-001** `resources/tools/android.md`: Sheet in the x86.md shape: title '# claude-env container toolchain: android'; '## Tools (android)' two-column table (| Tool | What |) with rows: `rea` `analyzeHeadless` `r2` (REA CLI, Ghidra 12.1 headless, radare2 for native .so); `jadx` `apktool` (DEX decompiler; resource and smali decode/rebuild); `adb` `aapt2` `apksigner` `zipalign` `d8` (Android SDK platform and build tools); `frida` `frida-ps` `objection` (Frida 17.23.2 clients); `mitmdump` (mitmproxy 12.2.3 capture); `blutter` `hbc-decompiler` `cpp2il` `il2cppdumper` (Flutter, React Native Hermes, Unity IL2CPP). '## Environment (android)': `VARIANT` (android); `JAVA_HOME` `GHIDRA_INSTALL_DIR` `ANDROID_HOME`; `ADB_HOST_SERVER` (host adb server behind the 127.0.0.1:5037 relay). '## MCP servers (android)': `rea` with Ghidra, JADX, Apktool, adb, Frida, mitmdump tools. '## Notes (android)': binary variant, no Serena project; read /usr/local/share/claude-env/tools/android-notes.md before device, proxy or framework work and rea-notes.md before REA; androguard, lief, capstone import from /opt/cli-tools/.venv/bin/python (prose, unchecked); the standard 'Presence on PATH...' line. Hard limits measured with the tiktoken command in resources/tools/README.md: <=400 tokens alone and <=800 concatenated after base.md (a 2026-10-22 draft of this layout measured 401/801, so wording is trimmed until both pass). (refs: DL-005, DL-006, DL-007)
- **CI-M-003-002** `resources/tools/android-notes.md`: Header '# Android notes (android)' then 'Mirrors the `android:` Troubleshooting subsections in README.md; edit both.' Sections, each matching one README entry: (1) Host adb server: on the host `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1), `adb -a` fallback binds all interfaces and needs a firewall rule; inside the container `adb devices` goes through the relay; relay log .claudeproject/adb-relay.log; override with ADB_HOST_SERVER in the host shell or .env. Exposure: a server bound to docker0 is reachable from every container on the default bridge and from local processes, with no authentication, so run it only for dynamic sessions and `adb kill-server` afterwards; optional hardening is a host firewall rule limiting tcp/5037 on docker0. Troubleshooting line: if the host server is not running or not bound to the docker0 IP, socat still accepts on 127.0.0.1:5037 and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of 'daemon not running' (exact text filled in by CI-M-004-009); check `ss -ltn | grep 5037` on the host shows <docker0-ip>:5037, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and the connect errors in .claudeproject/adb-relay.log. (2) Frida: push /opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64} to /data/local/tmp on a rooted device/emulator, chmod 755, run as root; versions of frida-server, pip frida and REA's npm frida all equal 17.23.2; `frida-ps -U`, REA frida tools. (3) mitmproxy: `adb reverse tcp:8080 tcp:8080`, `mitmdump -p 8080 -w flows.mitm`, device proxy 127.0.0.1:8080; launch.sh publishes 8080 on host 127.0.0.1 only, so a device Wi-Fi proxy pointing at the host's LAN IP does not work -- use adb reverse; user CA ignored by apps targeting API 24+ unless rooted or the app is patched (network_security_config); REA's capture tools read the flows via REA_MITMDUMP_COMMAND. (4) blutter: first run per Dart version clones the Dart SDK from GitHub and builds for minutes (network needed), cache in .claudeproject/blutter, `blutter <apk|lib/arm64-v8a dir> <outdir>`. (5) Unity: `cpp2il --game-path <dir>`; `il2cppdumper <libil2cpp.so> <global-metadata.dat> <outdir>` runs on .NET 10 roll-forward. (6) React Native: `hbc-decompiler index.android.bundle out.js`. (7) REA Android tools: inspect_android_package, search_android_classes, inspect_android_method, trace_android_references, decode_android_resources, adb and frida tools; JADX deadline 120 s default (REA_JADX_OPERATION_TIMEOUT_MS, REA_JADX_HEAP_MIB raise it via the registration env). (8) Android SDK License: images are local builds, never pushed to a public registry. (refs: DL-002, DL-012, DL-013, DL-014, DL-017, DL-018, DL-023)
- **CI-M-003-003** `resources/tools/rea-notes.md`: Heading becomes '# REA notes (x86, 68k, android)' and the mirror line names the `x86 / 68k / android:` subsections. The 'Hopper, IDA, JADX, Frida ... not installed' sentence becomes per-variant: x86/68k have only Ghidra (JADX, Frida, Hopper, IDA, browser report unavailable); android adds JADX, Apktool, adb, Frida and mitmdump providers (details in android-notes.md). Raw-binary arch list unchanged. Re-register section: x86/68k command unchanged; android command adds `-e REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar -e REA_APKTOOL_COMMAND=/usr/local/bin/apktool -e REA_ADB_PATH=/opt/android-sdk/platform-tools/adb -e REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump`; `claude mcp get rea` shows what init-workspace.sh registered. (refs: DL-003)
- **CI-M-003-004** `README.md`: Counts 12->13 (intro line, build comment). Variants table row after arduino: | `android` | Android app reverse engineering | Binary (apk/aab/dex/so) — no Serena project | Ghidra 12.1.4, REA MCP server (JADX, Apktool, adb, Frida, mitmdump providers), JADX, Apktool, SDK build-tools, Frida, mitmproxy, blutter, hermes-dec, Cpp2IL, Il2CppDumper |. Core Components JDK list adds android. Build note: JDK-bearing ARG-default list gains android (five Dockerfiles, eight JDK variants), Ghidra/REA anchor user lists gain android, android pins live in the android service args with the same guard. Launch notes: android publishes 127.0.0.1:8080 (mitmdump, host loopback only) and needs a host adb server for devices. Supported Languages: binary variants (x86, snes, android). Persistence: new bullet 'blutter cache (~/.cache/blutter) — Dart SDK builds per target version (android), multi-GB, delete .claudeproject/blutter to reclaim'; REA skill sentence lists x86, 68k, android. Troubleshooting: REA headings become 'x86 / 68k / android:' with the android re-register variant; new 'android:' entries mirrored by android-notes.md (host adb server/relay including the docker-bridge exposure warning and the unreachable-host-server symptom and checks, frida-server, mitmproxy + CA caveat, blutter first run, Il2CppDumper/.NET roll-forward, JADX timeouts), each ending 'Mirrored in resources/tools/android-notes.md (edit both)'. Key Directories: /opt/android-sdk, /opt/frida-server, /opt/blutter, /opt/jadx, /opt/jadx-mcp, /opt/apktool, /opt/mitmproxy, /opt/cpp2il, /opt/il2cppdumper (android); JDK, Ghidra, REA lines gain android. Configuration REA bullet: per-variant env list from REA_MCP_ENV_VARS. A licensing note: Android SDK zips are fetched from dl.google.com under the Android SDK License, so claude-env-android images are for local use and are never pushed to a public registry; npm's frida prebuilt binding download is not sha-verified (pre-existing in x86/68k, now kept in android). (Il2CppDumper drop handling, if R-002's fallback fires, is CI-M-004-010.) (refs: DL-001, DL-002, DL-005, DL-011, DL-012, DL-013, DL-014, DL-017, DL-023)

#### Code Changes

**CC-M-003-001** (resources/tools/android.md) - implements CI-M-003-001

**Code:**

```diff
--- /dev/null
+++ b/resources/tools/android.md
@@ -0,0 +1,33 @@
+# claude-env container toolchain: android
+
+## Tools (android)
+
+| Tool | What |
+| --- | --- |
+| `rea` `analyzeHeadless` `r2` | REA CLI; Ghidra 12.1 headless; radare2 for native .so |
+| `jadx` `apktool` | DEX decompiler; resource and smali decode/rebuild |
+| `adb` `aapt2` `apksigner` `zipalign` `d8` | Android SDK platform and build tools |
+| `frida` `frida-ps` `objection` | Frida 17.23.2 clients |
+| `mitmdump` | mitmproxy 12.2.3 capture |
+| `blutter` `hbc-decompiler` `cpp2il` `il2cppdumper` | Flutter, React Native Hermes, Unity IL2CPP |
+
+## Environment (android)
+
+| Variable | What |
+| --- | --- |
+| `VARIANT` | Container variant name (`android`) |
+| `JAVA_HOME` `GHIDRA_INSTALL_DIR` `ANDROID_HOME` | JDK, Ghidra, SDK roots |
+| `ADB_HOST_SERVER` | Host adb server behind the 127.0.0.1:5037 relay |
+
+## MCP servers (android)
+
+| Server | What |
+| --- | --- |
+| `rea` | Ghidra, JADX, Apktool, adb, Frida, mitmdump tools |
+
+## Notes (android)
+
+- Binary variant: no Serena project.
+- Read /usr/local/share/claude-env/tools/android-notes.md before device, proxy or framework work,, rea-notes.md before REA.
+- `androguard`, `lief`, `capstone` import from /opt/cli-tools/.venv/bin/python.
+- Presence on PATH is what the build verifies, not that a tool succeeds.

```

**Documentation:**

```diff
--- a/resources/tools/android.md
+++ b/resources/tools/android.md
@@ -28,6 +28,6 @@
 ## Notes (android)
 
 - Binary variant: no Serena project.
-- Read /usr/local/share/claude-env/tools/android-notes.md before device, proxy or framework work,, rea-notes.md before REA.
+- Read /usr/local/share/claude-env/tools/android-notes.md before device, proxy or framework work, rea-notes.md before REA.
 - `androguard`, `lief`, `capstone` import from /opt/cli-tools/.venv/bin/python.
 - Presence on PATH is what the build verifies, not that a tool succeeds.

```


**CC-M-003-002** (resources/tools/android-notes.md) - implements CI-M-003-002

**Code:**

```diff
--- /dev/null
+++ b/resources/tools/android-notes.md
@@ -0,0 +1,62 @@
+# Android notes (android)
+
+Mirrors the `android:` Troubleshooting subsections in README.md; edit both.
+
+**Host adb server.** The container has no devices and no privileges; adb and
+Frida reach devices through the host's adb server. init-workspace.sh starts a
+socat relay 127.0.0.1:5037 -> `$ADB_HOST_SERVER` (default
+host.docker.internal:5037; override with `ADB_HOST_SERVER` in the host shell
+or .env, which launch.sh forwards). On the host:
+
+```bash
+adb kill-server
+adb -L tcp:<docker0-ip>:5037 server nodaemon &   # docker0 IP: ip -4 addr show docker0 (usually 172.17.0.1)
+```
+
+`adb -a` also works but binds every host interface and needs a firewall
+rule. A server bound to docker0 is reachable, unauthenticated, from every
+container on the default bridge and from local processes: start it only for
+dynamic sessions and run `adb kill-server` afterwards. Optional hardening: a
+host firewall rule limiting tcp/5037 on docker0. Relay log:
+.claudeproject/adb-relay.log.
+
+If the host server is not running or not bound to the docker0 IP, socat
+still accepts on 127.0.0.1:5037 and closes after its upstream connect fails,
+so `adb devices` shows a connection/protocol error instead of "daemon not
+running": <exact adb devices error text recorded in the no-host-server
+acceptance check>. Check that `ss -ltn | grep 5037` on the host shows
+<docker0-ip>:5037, `echo $ADB_HOST_SERVER` and
+`getent hosts host.docker.internal` in the container, and the connect errors
+in .claudeproject/adb-relay.log.
+
+**Frida.** Push /opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64}
+to /data/local/tmp on a rooted device or emulator, `chmod 755`, run as root.
+frida-server, pip frida and REA's npm frida are all 17.23.2. Then
+`frida-ps -U` or REA's Frida tools.
+
+**mitmproxy.** `adb reverse tcp:8080 tcp:8080`, then
+`mitmdump -p 8080 -w flows.mitm`, device proxy 127.0.0.1:8080. launch.sh
+publishes 8080 on host 127.0.0.1 only, so a device Wi-Fi proxy pointing at
+the host's LAN IP does not work; use adb reverse. Apps targeting API 24+
+ignore user CA certificates unless the device is rooted or the app is
+patched (network_security_config). REA's capture tools read the flows via
+REA_MITMDUMP_COMMAND.
+
+**blutter (Flutter).** `blutter <apk or lib/arm64-v8a dir> <outdir>`. The
+first run per Dart version clones the Dart SDK from GitHub and builds it for
+minutes (network needed); the cache lives in .claudeproject/blutter.
+
+**Unity.** `cpp2il --game-path <dir>`;
+`il2cppdumper <libil2cpp.so> <global-metadata.dat> <outdir>` runs on .NET 10
+roll-forward.
+
+**React Native.** `hbc-decompiler index.android.bundle out.js`.
+
+**REA Android tools.** inspect_android_package, search_android_classes,
+inspect_android_method, trace_android_references, decode_android_resources,
+plus adb and frida tools. The JADX deadline is 120 s by default;
+REA_JADX_OPERATION_TIMEOUT_MS and REA_JADX_HEAP_MIB raise it through the
+registration env.
+
+**Licensing.** The Android SDK zips fall under the Android SDK License:
+images are local builds and are never pushed to a public registry.

```

**Documentation:**

```diff
--- a/resources/tools/android-notes.md
+++ b/resources/tools/android-notes.md
@@ -1,12 +1,16 @@
 # Android notes (android)
 
-Mirrors the `android:` Troubleshooting subsections in README.md; edit both.
+The host adb server, Frida, mitmproxy, blutter and Unity sections mirror the
+`android:` Troubleshooting subsections in README.md; edit both. The React
+Native and REA tool sections are usage notes with no README counterpart.
 
 **Host adb server.** The container has no devices and no privileges; adb and
 Frida reach devices through the host's adb server. init-workspace.sh starts a
 socat relay 127.0.0.1:5037 -> `$ADB_HOST_SERVER` (default
 host.docker.internal:5037; override with `ADB_HOST_SERVER` in the host shell
-or .env, which launch.sh forwards). On the host:
+or .env, which launch.sh forwards). The relay exists because Frida's adb
+client ignores `ADB_SERVER_SOCKET` and dials 127.0.0.1:5037, so setting that
+variable alone would leave Frida without a device path. On the host:
 
 ```bash
 adb kill-server

```


**CC-M-003-003** (resources/tools/rea-notes.md) - implements CI-M-003-003

**Code:**

```diff
--- a/resources/tools/rea-notes.md
+++ b/resources/tools/rea-notes.md
@@ -1,11 +1,14 @@
-# REA notes (x86, 68k)
+# REA notes (x86, 68k, android)
 
-Mirrors the `x86 / 68k:` Troubleshooting subsections in README.md; edit both.
+Mirrors the `x86 / 68k / android:` Troubleshooting subsections in README.md; edit both.
 
 REA (github.com/morluto/rea, npm `rea-agents`) is the MCP server `rea` and
-the `rea` CLI. Its only analysis engine here is the baked Ghidra at
-`$GHIDRA_INSTALL_DIR` (/opt/ghidra); Hopper, IDA, JADX, Frida and browser
-targets are not installed and their tools report unavailable. Every session
+the `rea` CLI. Its native analysis engine is the baked Ghidra at
+`$GHIDRA_INSTALL_DIR` (/opt/ghidra). In x86 and 68k it is the only engine:
+Hopper, IDA, JADX, Frida and browser targets are not installed and their
+tools report unavailable. The android variant adds the JADX, Apktool, adb,
+Frida and mitmdump providers (see android-notes.md); Hopper, IDA and browser
+targets stay unavailable there too. Every session
 imports the target into a private, read-only, ephemeral Ghidra project:
 nothing is written under /workspace or /workspace/.ghidra-projects, name
 and comment edits (`annotate_native_function`) vanish on `close_binary`, so
@@ -40,9 +43,10 @@
 ```bash
 claude mcp remove rea
 claude mcp add rea -e GHIDRA_INSTALL_DIR=/opt/ghidra -e REA_MCP_INPUT_SCHEMA_PROFILE=compact -- rea mcp
+# android: also -e REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar -e REA_APKTOOL_COMMAND=/usr/local/bin/apktool -e REA_ADB_PATH=/opt/android-sdk/platform-tools/adb -e REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump
 ```
 
-The compact profile keeps REA's ~200-tool catalog advertisement small. The
+`claude mcp get rea` shows what init-workspace.sh registered. The compact profile keeps REA's ~200-tool catalog advertisement small. The
 bundled skill `reverse-engineer-anything` is copied from /opt/rea into
 ~/.claude/skills on every launch, next to the claude-config skills; it stays
 untracked there and is never committed to claude-config.

```

**Documentation:**

```diff
--- a/resources/tools/rea-notes.md
+++ b/resources/tools/rea-notes.md
@@ -46,6 +46,10 @@
 # android: also -e REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar -e REA_APKTOOL_COMMAND=/usr/local/bin/apktool -e REA_ADB_PATH=/opt/android-sdk/platform-tools/adb -e REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump
 ```
 
+The android entry lists more -e variables because REA locates its JADX,
+Apktool, adb and mitmdump providers only through them, and the MCP entry
+cannot rely on the environment of the shell that spawns it.
+
 `claude mcp get rea` shows what init-workspace.sh registered. The compact profile keeps REA's ~200-tool catalog advertisement small. The
 bundled skill `reverse-engineer-anything` is copied from /opt/rea into
 ~/.claude/skills on every launch, next to the claude-config skills; it stays

```


**CC-M-003-004** (README.md) - implements CI-M-003-004

**Code:**

```diff
--- a/README.md
+++ b/README.md
@@ -1,6 +1,6 @@
 # Claude Code & Serena Environment
 
-A containerized development environment integrating Anthropic's **Claude Code** CLI with the **Serena** autonomous coding agent, supporting 12 domain-specific variants.
+A containerized development environment integrating Anthropic's **Claude Code** CLI with the **Serena** autonomous coding agent, supporting 13 domain-specific variants.
 
 This project orchestrates an ephemeral runtime that provisions tool configuration, language servers, and authentication persistence automatically, eliminating environment drift between host and agent.
 
@@ -13,7 +13,7 @@
 ## Core Components
 
 *   **Base:** Ubuntu 26.04
-*   **Runtime:** Python 3 (managed via `uv`); Temurin JDK 25 in the java, java-docker, java-angular, x86, snes, 68k and kicad variants
+*   **Runtime:** Python 3 (managed via `uv`); Temurin JDK 25 in the java, java-docker, java-angular, x86, snes, 68k, kicad and android variants
 *   **Agent Stack:**
     *   **Claude Code:** CLI interface for Anthropic's models.
     *   **Serena:** Autonomous agent acting as an MCP (Model Context Protocol) server.
@@ -34,6 +34,7 @@
 | `gowin`   | Gowin FPGA development      | Python (no Verilog LSP)              | Gowin EDA, Yosys, nextpnr, Apicula, openFPGALoader, iVerilog, Verilator, GHDL |
 | `kicad`   | KiCad PCB/EDA design        | Python (no KiCad LSP)                | KiCad 9, KiCAD-MCP-Server (headless SWIG backend) |
 | `arduino` | Arduino Nano / AVR firmware | C/C++ → Python → Go → Rust → TS (.ino not detected) | arduino-cli 1.2.2 + arduino:avr 1.8.8 core, gcc-avr, avr-libc, avrdude, simavr, minicom, clangd |
+| `android` | Android app reverse engineering | Binary (apk/aab/dex/so) — no Serena project | Ghidra 12.1.4, REA MCP server (JADX, Apktool, adb, Frida, mitmdump providers), JADX, Apktool, SDK build-tools, Frida, mitmproxy, blutter, hermes-dec, Cpp2IL, Il2CppDumper |
 
 Default FQBN targets Optiboot-bootloader boards (most genuine Nanos); ATmegaBOOT
 clones need the `cpu=atmega328old` variant -- see Troubleshooting's "arduino:
@@ -59,7 +60,7 @@
 ### 2. Build
 Build the image using the host's UID/GID context:
 ```bash
-# Build base image then all 12 variants
+# Build base image then all 13 variants
 ./build.sh [tag]
 
 # Build base image then a single variant
@@ -74,7 +75,9 @@
 
 > **Note:** Version pins and digests live in `docker-compose.yml` (or a variant Dockerfile ARG default). The shared install scripts in `resources/snippets/shared/` receive them as positional arguments and own the URL templates, so a bump edits one pin and the procedure exists once. Every remote artifact a variant Dockerfile installs is sha256-verified unconditionally; an empty digest fails the build at a guard `RUN` before any download.
 
-> **Note:** The kicad variant pins `FREEROUTING_VERSION` and `FREEROUTING_SHA256` in its own service args; a bare `docker build` on `Dockerfile.kicad` fails that guard too. Likewise the Ghidra pins (`x-ghidra-toolchain`: version, date, sha256) for x86, snes and 68k, the REA pin (`x-rea-toolchain`: `REA_VERSION`) for x86 and 68k, and the SNES module tags (`SNES_LOADER_REF`, `GHIDRA_65816_REF`) in the snes service args: the install scripts exit 2 on an empty argument, so a bare `docker build` on those three Dockerfiles fails before any download.
+> **Note:** The kicad variant pins `FREEROUTING_VERSION` and `FREEROUTING_SHA256` in its own service args; a bare `docker build` on `Dockerfile.kicad` fails that guard too. Likewise the Ghidra pins (`x-ghidra-toolchain`: version, date, sha256) for x86, snes, 68k and android, the REA pin (`x-rea-toolchain`: `REA_VERSION`) for x86, 68k and android, and the SNES module tags (`SNES_LOADER_REF`, `GHIDRA_65816_REF`) in the snes service args: the install scripts exit 2 on an empty argument, so a bare `docker build` on those Dockerfiles fails before any download.
+
+> **Note:** The android variant keeps its Temurin pins as Dockerfile ARG defaults like x86 (the five ARG-default Dockerfiles are x86, snes, 68k, kicad and android; eight variants bake a JDK). Its Android pins (JADX, Apktool, SDK zips, Frida, mitmproxy, blutter, Cpp2IL, Il2CppDumper, each with a sha256 where downloaded) live in the android service args of docker-compose.yml, and a bare `docker build` on `Dockerfile.android` fails its guard. **Licensing:** the SDK zips come from dl.google.com under the Android SDK License, so `claude-env-android` images are for local use and are never pushed to a public registry. REA's Frida module is fetched by npm as a prebuilt native binding from GitHub without sha verification (pre-existing in x86/68k before its deletion, kept in android).
 
 ### 3. Launch
 Mount a local project directory to the container's workspace:
@@ -117,7 +120,7 @@
 
 ## Supported Languages
 
-Each variant auto-detects source files on startup and initializes the Serena project index. Detection uses first-match-wins — in a multi-language project, only the first detected language is indexed. Binary analysis variants (x86, snes) skip Serena project creation. The java-angular variant is an exception: it collects every detected language into one polyglot Serena project instead of stopping at the first match.
+Each variant auto-detects source files on startup and initializes the Serena project index. Detection uses first-match-wins — in a multi-language project, only the first detected language is indexed. Binary analysis variants (x86, snes, android) skip Serena project creation. The java-angular variant is an exception: it collects every detected language into one polyglot Serena project instead of stopping at the first match.
 
 Detection order varies by variant — see the Variants table above.
 
@@ -143,11 +146,12 @@
 - **Maven cache** (`~/.m2/`) — downloaded dependencies (java, java-docker, and java-angular variants)
 - **npm cache** (`~/.npm/`) — downloaded packages (java-angular variant), makes `npm ci` after the first fast and network-independent
 - **Arduino sketchbook** (`~/Arduino/`) — libraries from `arduino-cli lib install` (arduino variant)
+- **blutter cache** (`~/.cache/blutter`) — Dart SDK builds per target Dart version (android variant), multi-GB; delete `.claudeproject/blutter` to reclaim
 - **Docker image storage** (`~/.local/share/docker/`) — inner Docker daemon's data-root (java-docker variant only); persisted so Testcontainers/Dev Services image pulls (postgres, kafka, ryuk, etc.) survive a relaunch, unlike image-dev's ephemeral inner storage
 - **Shell history** (`~/.bash_history`)
 - **Claude Code credentials** (`~/.claude.json`) — API tokens and onboarding state
 
-Not persisted on purpose: the REA skill under `~/.claude/skills/reverse-engineer-anything` (x86, 68k) is re-copied from the image on every launch so it always matches the baked REA version, and REA's own cache/state under `~/.rea` is ephemeral (every analysis session is an ephemeral Ghidra project anyway).
+Not persisted on purpose: the REA skill under `~/.claude/skills/reverse-engineer-anything` (x86, 68k, android) is re-copied from the image on every launch so it always matches the baked REA version, and REA's own cache/state under `~/.rea` is ephemeral (every analysis session is an ephemeral Ghidra project anyway).
 
 ## Troubleshooting
 
@@ -246,16 +250,18 @@
   -- node /opt/kicad-mcp/dist/index.js
 ```
 
-**x86 / 68k: REA tools don't appear in Claude Code**
+**x86 / 68k / android: REA tools don't appear in Claude Code**
 `init-workspace.sh` registers the `rea` MCP server on every launch (remove-then-add, so a changed env block converges after an image upgrade) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The copy is untracked in that checkout (claude-config's allowlist `.gitignore` negates `skills/**`, and a `.gitignore` negation outranks `.git/info/exclude`, so only a `skills/reverse-engineer-anything/` line in claude-config's own `.gitignore` would hide it from `git status`); `git pull --rebase` only touches tracked paths and never conflicts with it. If `/mcp` shows `rea` as failed, re-register manually:
 ```bash
 claude mcp remove rea
 claude mcp add rea -e GHIDRA_INSTALL_DIR=/opt/ghidra -e REA_MCP_INPUT_SCHEMA_PROFILE=compact -- rea mcp
+# android adds the provider paths:
+claude mcp add rea -e GHIDRA_INSTALL_DIR=/opt/ghidra -e REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar -e REA_APKTOOL_COMMAND=/usr/local/bin/apktool -e REA_ADB_PATH=/opt/android-sdk/platform-tools/adb -e REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump -e REA_MCP_INPUT_SCHEMA_PROFILE=compact -- rea mcp
 ```
 `rea doctor --provider ghidra --json` validates the Ghidra 12.1.x + JDK pairing REA admits; `rea mcp doctor --json` starts the stdio server and checks its ~200-tool catalog. The compact input-schema profile is REA's own recommendation for Claude Code. `rea update` is unsupported inside the image (root-owned prefix); bump `REA_VERSION` in docker-compose.yml instead.
 Mirrored in resources/tools/rea-notes.md (edit both)
 
-**x86 / 68k: REA's first Ghidra query times out or a target is refused**
+**x86 / 68k / android: REA's first Ghidra query times out or a target is refused**
 `open_binary` only binds the target; the first analysis call runs the Ghidra import plus auto-analysis under a 330-second deadline (`REA_GHIDRA_STARTUP_TIMEOUT_MS` raises it, `GHIDRA_HEADLESS_MAXMEM` bounds the JVM, default 2G). Change the env on the registration, then close and reopen the binary. REA admits header-detected ELF/PE/Mach-O/DOS MZ; DOS COM needs `format: "dos-com"`, and a headerless image needs `format: "raw-binary"` with `architecture` (x86, x86_64, arm, arm64, 6502, m68k) and `entry_point` (where file offset 0 is mapped, e.g. a Neo Geo P-ROM at `0x000000`). SNES/65816 ROMs are not admitted; use the snes variant's `snes-analyze`. Every session is an ephemeral, read-only Ghidra project: nothing lands in `/workspace` and annotations vanish on close, so export an evidence bundle first.
 Mirrored in resources/tools/rea-notes.md (edit both)
 
@@ -328,6 +334,18 @@
 **arduino: two avr-gcc versions**
 apt's `avr-gcc` (14.2) sits on PATH for bare-metal projects and ELF inspection (`avr-size`, `avr-objdump`); arduino-cli always compiles and flashes with the `arduino:avr` core's own bundled avr-gcc, shown by `arduino-cli compile -v` printing a path under `/opt/arduino15/packages/arduino/tools/avr-gcc/`.
 Mirrored in resources/tools/arduino-notes.md (edit both)
+
+**android: host adb server and relay**
+The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running": <exact adb devices error text recorded in the no-host-server acceptance check>. Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.claudeproject/adb-relay.log`.
+Mirrored in resources/tools/android-notes.md (edit both)
+
+**android: frida-server and mitmproxy**
+Push `/opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64}` to `/data/local/tmp` on a rooted device or emulator, `chmod 755`, run as root; frida-server, pip frida and REA's npm frida are all 17.23.2. For traffic capture run `adb reverse tcp:8080 tcp:8080` and `mitmdump -p 8080 -w flows.mitm` with the device proxy at `127.0.0.1:8080`; launch.sh publishes 8080 on host `127.0.0.1` only, so a Wi-Fi proxy pointing at the host's LAN IP does not work. Apps targeting API 24+ ignore user CA certificates unless the device is rooted or the app is patched.
+Mirrored in resources/tools/android-notes.md (edit both)
+
+**android: blutter first run, Il2CppDumper and JADX timeouts**
+blutter's first run per Dart version clones and builds the Dart SDK (network, several minutes) into `.claudeproject/blutter`; later runs reuse it. `il2cppdumper` runs the net7 release on .NET 10 through `DOTNET_ROLL_FORWARD=Major`. JADX operations have a 120 s deadline by default; `REA_JADX_OPERATION_TIMEOUT_MS` and `REA_JADX_HEAP_MIB` raise it through the registration env.
+Mirrored in resources/tools/android-notes.md (edit both)
 
 ## Architecture
 
@@ -342,10 +360,15 @@
 - `/opt/cli-tools/.venv/` — isolated Python venv for CLI tools (httpie, yq, csvkit, litecli, pgcli, trafilatura); separate from Serena's venv to avoid dependency conflicts
 - `/opt/jdtls/` — Eclipse JDT Language Server installation (java, java-docker and java-angular variants)
 - `/opt/lombok/lombok.jar` — Lombok agent that JDT-LS loads (java, java-docker and java-angular variants)
-- `/opt/java/openjdk/` - JDK installation (`$JAVA_HOME`; java, java-docker, java-angular, x86, snes, 68k and kicad variants), installed by `resources/snippets/shared/install-jdk.sh`
+- `/opt/java/openjdk/` - JDK installation (`$JAVA_HOME`; java, java-docker, java-angular, x86, snes, 68k, kicad and android variants), installed by `resources/snippets/shared/install-jdk.sh`
 - `/opt/node/` — variant-local Node 24 LTS, root-owned, PATH-shadows the base image's apt Node (java-angular variant only)
-- `/opt/ghidra/` — Ghidra installation (`$GHIDRA_INSTALL_DIR` in x86 and 68k; x86, snes and 68k variants), installed by `resources/snippets/shared/install-ghidra.sh` from the `x-ghidra-toolchain` pins in docker-compose.yml
-- `/opt/rea/` — REA (npm `rea-agents`, pinned by `x-rea-toolchain`) MCP server and CLI, root-owned so `rea update` cannot drift from the pin; `/usr/local/bin/rea` links into it (x86, 68k variants)
+- `/opt/ghidra/` — Ghidra installation (`$GHIDRA_INSTALL_DIR` in x86, 68k and android; x86, snes, 68k and android variants), installed by `resources/snippets/shared/install-ghidra.sh` from the `x-ghidra-toolchain` pins in docker-compose.yml
+- `/opt/rea/` — REA (npm `rea-agents`, pinned by `x-rea-toolchain`) MCP server and CLI, root-owned so `rea update` cannot drift from the pin; `/usr/local/bin/rea` links into it (x86, 68k, android variants)
+- `/opt/android-sdk/` — Android platform-tools and build-tools (`$ANDROID_HOME`; android variant); not on PATH, selected tools are symlinked into `/usr/local/bin`
+- `/opt/frida-server/` — frida-server binaries for adb push (android variant)
+- `/opt/jadx/`, `/opt/jadx-mcp/`, `/opt/apktool/` — JADX CLI, REA's JADX MCP JAR and Apktool (android variant)
+- `/opt/mitmproxy/` — mitmproxy venv, separate from cli-tools (android variant)
+- `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools (android variant)
 - `/opt/gowin-eda/` — Gowin EDA installation (gowin variant)
 - `/opt/pico-sdk/` — Raspberry Pi Pico SDK (c-pico variant)
 - `/opt/arduino15/` — arduino-cli data dir with the pinned arduino:avr core (`$ARDUINO_DIRECTORIES_DATA`; arduino variant)
@@ -402,7 +425,7 @@
 
 - **Serena config templates**: `resources/config/serena_config.java.yml` (java, java-docker, java-angular; upstream JDT-LS settings), `serena_config.cpp.yml` (c, c-pico, arduino; clangd via `ls_path`), `serena_config.auto.yml` (every other variant). `init-workspace.sh` copies the variant's template to `~/.serena/serena_config.yml` on every launch, so template changes ship with the image
 - **Claude config**: Pulled from `github.com/largomodo/claude-config` (fork of `solatis/claude-config`)
-- **REA MCP server and skill** (x86, 68k): `init-workspace.sh` registers `rea mcp` with `GHIDRA_INSTALL_DIR=/opt/ghidra` and `REA_MCP_INPUT_SCHEMA_PROFILE=compact` (remove-then-add on every launch, like Serena) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The skill is not added to claude-config: that repository must stay mergeable with upstream and the copy must track the REA version baked into the image, so it is refreshed per launch and left untracked in the checkout (`git pull --rebase` never touches it; claude-config's allowlist `.gitignore` shows it under `git status` until that repository ignores `skills/reverse-engineer-anything/` itself). See Troubleshooting "x86 / 68k: REA tools don't appear"
+- **REA MCP server and skill** (x86, 68k, android): `init-workspace.sh` registers `rea mcp` with the image ENV variables named by `REA_MCP_ENV_VARS` in the variant case table (`GHIDRA_INSTALL_DIR` for x86 and 68k; android adds the four `REA_*` provider paths) and `REA_MCP_INPUT_SCHEMA_PROFILE=compact` (remove-then-add on every launch, like Serena) and copies REA's bundled `reverse-engineer-anything` skill from `/opt/rea` into `~/.claude/skills`, next to the claude-config skills. The skill is not added to claude-config: that repository must stay mergeable with upstream and the copy must track the REA version baked into the image, so it is refreshed per launch and left untracked in the checkout (`git pull --rebase` never touches it; claude-config's allowlist `.gitignore` shows it under `git status` until that repository ignores `skills/reverse-engineer-anything/` itself). See Troubleshooting "x86 / 68k: REA tools don't appear"
 - **Claude managed settings**: `resources/config/managed-settings.json` is copied to `/etc/claude-code/managed-settings.json` in the base image. Claude Code reads this path on every startup and it outranks user/project/local settings, so these defaults apply to every variant and every mounted project regardless of the persisted `~/.claude/settings.json`. Currently: Artifact tool disabled (`enableArtifact: false` plus a `permissions.deny` rule for `Artifact`), the built-in WebFetch tool denied (`permissions.deny` rule for `WebFetch`; page fetching goes through `trafilatura` from the cli-tools venv instead, so the session receives locally extracted page text rather than a summary produced by a second model), the claude.ai session link omitted from commits (`attribution.sessionUrl: false`), and the classic terminal renderer selected (`tui: default`; the fullscreen renderer captures the mouse, which breaks native text selection, and because managed settings win, `/tui fullscreen` inside a session does not stick). WebSearch is unaffected. Verify inside a session with `/status` (the `Setting sources` line names the managed file).
 - **Tool sheets**: `resources/tools/base.md` + `resources/tools/<variant>.md` are concatenated at build time and checked by `check-tools.sh`; `init-workspace.sh` copies the result to `~/.claude/claude-env.md` on every launch, capped at 400/400/800 tokens (base/variant/concatenated, measured with tiktoken cl100k_base). claude-config's root `CLAUDE.md` imports it with `@claude-env.md`, so claude-env owns the tool content and claude-config owns only the import hook.
   The 400/400/800 caps are checked by running the tiktoken command in resources/tools/README.md, not by check-tools.sh or the image build; a sheet that grows past its cap still builds and ships successfully.

```

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -368,7 +368,9 @@
 - `/opt/frida-server/` — frida-server binaries for adb push (android variant)
 - `/opt/jadx/`, `/opt/jadx-mcp/`, `/opt/apktool/` — JADX CLI, REA's JADX MCP JAR and Apktool (android variant)
 - `/opt/mitmproxy/` — mitmproxy venv, separate from cli-tools (android variant)
+- `/usr/local/bin/{apktool,blutter,il2cppdumper}` — wrappers from `resources/snippets/android/`; the repo apktool wrapper stands in for upstream's script so `REA_APKTOOL_COMMAND` has a stable absolute path and the image carries no extra pinned download (android variant)
 - `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools (android variant)
+- `/opt/blutter/{bin,build,dartsdk,packages}` are symlinks into the persisted `~/.cache/blutter`, so Dart SDK builds survive `--rm` launches (android variant)
 - `/opt/gowin-eda/` — Gowin EDA installation (gowin variant)
 - `/opt/pico-sdk/` — Raspberry Pi Pico SDK (c-pico variant)
 - `/opt/arduino15/` — arduino-cli data dir with the pinned arduino:avr core (`$ARDUINO_DIRECTORIES_DATA`; arduino variant)

```


### Milestone 4: Android image: Dockerfile, compose service with pinned artifacts, wrapper scripts

**Files**: Dockerfile.android, docker-compose.yml, resources/snippets/android/apktool.sh, resources/snippets/android/blutter.sh, resources/snippets/android/il2cppdumper.sh, resources/snippets/android/CLAUDE.md, resources/tools/android.md, resources/tools/android-notes.md, README.md

**Requirements**:

- ./build.sh <tag> android builds claude-env-android:<tag>
- all curl artifacts pinned and sha-verified
- frida npm/pip versions asserted equal to FRIDA_VERSION
- REA providers configured for Ghidra, JADX, Apktool, adb, Frida, mitmdump

**Acceptance Criteria**:

- Executor re-downloads every artifact into its own empty /tmp/<name> dir and gets the digests recorded in docker-compose.yml
- ./build.sh accept1 android succeeds (guard, sha256sum -c, frida assertion, REA_* verify RUN, check-tools.sh) and docker images shows claude-env-android:accept1; size over base reported and image < 5 GB
- docker build -f Dockerfile.android . without compose args fails at the android ARG guard
- docker run --rm --entrypoint bash claude-env-android:accept1 -c '...' shows: rea doctor --provider ghidra --json ok; rea mcp doctor --json lists Android/JADX, apktool, adb, frida and mitmproxy tools as available; mitmdump --version contains 12.2.3; /opt/cli-tools/.venv/bin/python -c 'import frida; print(frida.__version__)' prints 17.23.2; apktool --version prints 3.0.3; jadx --version, adb version, apksigner --version, d8 --version, cpp2il --help, il2cppdumper (usage, no hang), blutter --help, hbc-decompiler -h all succeed; command -v sqlite3 resolves to /usr/bin/sqlite3
- Static end-to-end without a device: F-Droid's APK (pinned sha, downloaded into an empty dir) analysed via REA inspect_android_package, search_android_classes, inspect_android_method, decode_android_resources, and Ghidra open_binary on an arm64 .so from an APK with native code
- Launched via ./launch.sh android <dir>: claude mcp get rea shows GHIDRA_INSTALL_DIR plus the four REA_* paths and the compact profile; adb relay pid is reported; .claudeproject/blutter exists; on the host `ss -ltn` shows the 8080 publish on 127.0.0.1 only
- Manual dynamic check (host emulator, host adb server bound to docker0): adb devices lists the emulator, frida-ps -U and REA list_frida_devices see a pushed x86_64 frida-server, adb reverse tcp:8080 tcp:8080 + mitmdump -p 8080 captures a device request
- blutter on a small Flutter APK writes its Dart build under .claudeproject/blutter and a second run reuses it
- shellcheck resources/snippets/android/*.sh exits 0; x86/68k still build (M-001 gate re-run after compose edits)
- No-host-server check: launched with ADB_HOST_SERVER pointing at a closed host port, init still completes (relay pid reported), `adb devices` in the container fails with a connection/protocol error whose exact text is copied into android-notes.md and README (CI-M-004-009/010), and .claudeproject/adb-relay.log shows socat's upstream connect failure
- Conditional work: if the il2cppdumper smoke test fails, CI-M-004-008/009/010 and the Il2CppDumper parts of CI-M-004-001/002/007 are applied and build, token measurement and check-tools.sh re-run green; the untaken Il2CppDumper fallback leaves its files unchanged
- All docker run checks use --entrypoint bash and capture output into variables (or grep without -q); none pipes a tool into grep -q under set -o pipefail

**Tests**:

- integration (doc-derived): image build + docker run probes + static REA end-to-end; manual dynamic device test (user-specified scope: static and dynamic)

#### Code Intent

- **CI-M-004-001** `Dockerfile.android`: Structure per DL-019, modelled on Dockerfile.x86 with comments explaining each non-obvious step. ARG JAVA_LANG_VERSION=25 / ADOPTIUM_VERSION=25.0.4.1 / ADOPTIUM_BUILD=1 defaults; GHIDRA_*/REA_VERSION without defaults; android ARGs without defaults (JADX_MCP_VERSION/_SHA256, JADX_VERSION/_SHA256, APKTOOL_VERSION/_SHA256, PLATFORM_TOOLS_VERSION/_SHA256, BUILD_TOOLS_VERSION, BUILD_TOOLS_ZIP, BUILD_TOOLS_SHA256, FRIDA_VERSION, FRIDA_SERVER_ARM64_SHA256, FRIDA_SERVER_X86_64_SHA256, FRIDA_TOOLS_VERSION, OBJECTION_VERSION, MITMPROXY_VERSION, ANDROGUARD_VERSION, LIEF_VERSION, HERMES_DEC_VERSION, BLUTTER_COMMIT, BLUTTER_SHA256, CPP2IL_VERSION, CPP2IL_SHA256, IL2CPPDUMPER_VERSION, IL2CPPDUMPER_SHA256) followed by one guard RUN that tests each is non-empty and prints 'ERROR: android ARGs unset -- build via ./build.sh (compose provides them)' (kicad pattern). apt: socat cmake ninja-build pkg-config libicu-dev libcapstone-dev radare2 dotnet-runtime-10.0 (git, curl, unzip, xz-utils, build-essential come from base). JDK/Ghidra/REA through the shared scripts; REA call passes keep-frida; next RUN asserts `jq -r .version /opt/rea/lib/node_modules/rea-agents/node_modules/frida/package.json` equals FRIDA_VERSION with an error naming both values. One RUN per artifact, each: curl -fL into the final path or /tmp, `echo "<sha>  <file>" | sha256sum -c -`, unpack, chmod -R a+rX: jadx-headless-mcp-${JADX_MCP_VERSION}-all.jar -> /opt/jadx-mcp/jadx-headless-mcp.jar; jadx-${JADX_VERSION}.zip -> /opt/jadx (symlink /usr/local/bin/jadx -> /opt/jadx/bin/jadx; comment: the agent-facing CLI, independent of REA's jadx-headless-mcp JAR, DL-022); apktool_${APKTOOL_VERSION}.jar -> /opt/apktool/apktool.jar; platform-tools_r${PLATFORM_TOOLS_VERSION}-linux.zip -> /opt/android-sdk/platform-tools; ${BUILD_TOOLS_ZIP} -> unzip to tmp, move its single top dir (android-37.0) to /opt/android-sdk/build-tools/${BUILD_TOOLS_VERSION}; symlinks adb aapt2 apksigner zipalign dexdump d8 into /usr/local/bin and build-time checks `adb version`, `apksigner --version`, `d8 --version` through the symlinks; frida-server-${FRIDA_VERSION}-android-{arm64,x86_64}.xz -> unxz into /opt/frida-server, mode 0755; blutter archive ${BLUTTER_COMMIT}.tar.gz -> /opt/blutter (--strip-components=1), then rm -rf/ln -s bin build dartsdk packages -> /home/codeuser/.cache/blutter/<same>, mkdir -p /home/codeuser/.cache/blutter and chown -R codeuser:codeuser /home/codeuser/.cache; Cpp2IL-${CPP2IL_VERSION}-Linux -> /opt/cpp2il/Cpp2IL mode 0755, symlink cpp2il (comment: upstream ships only pre-releases since 2022.0.7, DL-021); Il2CppDumper-net7-v${IL2CPPDUMPER_VERSION}.zip -> /opt/il2cppdumper, `jq '.RequireAnyKey=false'` rewrite of config.json with a check that the key existed. Python: `uv pip install --python /opt/cli-tools/.venv/bin/python frida==${FRIDA_VERSION} frida-tools==${FRIDA_TOOLS_VERSION} objection==${OBJECTION_VERSION} androguard==${ANDROGUARD_VERSION} lief==${LIEF_VERSION} hermes-dec==${HERMES_DEC_VERSION} capstone pyelftools requests` (comment: capstone, pyelftools, requests are blutter's import-only libraries, unpinned like Dockerfile.x86's capstone/pefile, DL-011) then `uv pip check --python ...`, then assert the imported frida.__version__ equals FRIDA_VERSION; `uv venv --python /usr/bin/python3.14 /opt/mitmproxy/.venv && uv pip install --python /opt/mitmproxy/.venv/bin/python mitmproxy==${MITMPROXY_VERSION}`, symlink mitmdump into /usr/local/bin, assert `mitmdump --version` contains ${MITMPROXY_VERSION}; chmod -R a+rX /opt/mitmproxy. COPY resources/snippets/android/{apktool.sh,blutter.sh,il2cppdumper.sh} to /usr/local/bin/{apktool,blutter,il2cppdumper} + chmod +x; smoke: `apktool --version` = ${APKTOOL_VERSION}, `cpp2il --help` exits, `il2cppdumper` prints its usage without blocking (timeout 30). Serena auto config COPY + chown (as x86). COPY --chown sheets android.md, android-notes.md, rea-notes.md. USER codeuser. ENV VARIANT=android, GHIDRA_INSTALL_DIR=/opt/ghidra, ANDROID_HOME=/opt/android-sdk, REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar, REA_APKTOOL_COMMAND=/usr/local/bin/apktool, REA_ADB_PATH=/opt/android-sdk/platform-tools/adb, REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump, ADB_HOST_SERVER=host.docker.internal:5037 (no SDK dirs on PATH, DL-009). REA_* verify RUN (DL-005): each set, absolute, test -f JAR / test -x commands. Last RUN: cat base.md android.md > claude-env.md && check-tools.sh. HEALTHCHECK: rea --version && adb version && apktool --version && jadx --version && test -f /opt/ghidra/Ghidra/Processors/AARCH64/data/languages/AARCH64.sla. (refs: DL-001, DL-004, DL-005, DL-008, DL-009, DL-010, DL-011, DL-012, DL-013, DL-018, DL-019, DL-021, DL-022)
- **CI-M-004-002** `docker-compose.yml::android service`: Service `android` after arduino: build context ., dockerfile Dockerfile.android, args `<<: [*ghidra-toolchain, *rea-toolchain]` plus the android pins, USER_UID/USER_GID/BASE_TAG as every service, image claude-env-android:${BASE_TAG:-latest}. Pins (values verified 2026-10-22 by downloading each into its own empty /tmp dir; executor re-downloads and must get the same digest): JADX_MCP_VERSION 0.7.1 / JADX_MCP_SHA256 6e5eacf500b64292bfb73c49797c1958f6ee44646e43e868039ae7feb573ff75 (42619858 B, github.com/1013503897/jadx-headless-mcp/releases/download/v0.7.1/jadx-headless-mcp-0.7.1-all.jar; REA 6.7.0 hard-codes this digest in dist/android/JadxRelease.js and rejects any other); JADX_VERSION 1.5.6 / 545ea2be9c242511bc145755cf4bda2485ade42966e096f8b4d3da2a230e8974 (72646741 B, github.com/skylot/jadx/releases/download/v1.5.6/jadx-1.5.6.zip); APKTOOL_VERSION 3.0.3 / dbf930b076c6b9be08d57c449cacefc3bdd6b71ebd59b3066fc0e1f5b14f9423 (15478013 B, github.com/iBotPeaches/Apktool/releases/download/v3.0.3/apktool_3.0.3.jar); PLATFORM_TOOLS_VERSION 37.0.1 / d230f13842f60f782a8645f9c813f8f845bf36089ea7289f28c48f17979313f1 (9054187 B, dl.google.com/android/repository/platform-tools_r37.0.1-linux.zip); BUILD_TOOLS_VERSION 37.0.0, BUILD_TOOLS_ZIP build-tools_r37_linux.zip / 01af179347cbcd9c208b7f8171f7b21f6dd1d2f85bcd15e88caa51d5d7b86060 (66135704 B, dl.google.com/android/repository/); FRIDA_VERSION 17.23.2 with FRIDA_SERVER_ARM64_SHA256 6ec50a2d2361c8510c7aa4736b6540f28bb98a337957ff28949f71c8e362ad5b (17974124 B) and FRIDA_SERVER_X86_64_SHA256 05e05fe9a048c177eab63c9dc96d0d02b4d2294d3fbd98e91f477021601df02b (33763496 B), github.com/frida/frida/releases/download/17.23.2/frida-server-17.23.2-android-<arch>.xz; FRIDA_TOOLS_VERSION 14.11.0; OBJECTION_VERSION 1.12.5; MITMPROXY_VERSION 12.2.3; ANDROGUARD_VERSION 4.1.4; LIEF_VERSION 1.0.0; HERMES_DEC_VERSION 0.1.8; BLUTTER_COMMIT 4a60ac648bf448c5a7596437243bcd0b9376fdf0 / BLUTTER_SHA256 ad7d3b91f7c02f5e25e87c201502aea93535e3dcb2bcca98656aa5588c6aab60 (126142 B, github.com/worawit/blutter/archive/<commit>.tar.gz); CPP2IL_VERSION 2022.1.0-pre-release.21 / 526998e593c52c029c5a6215c5c6c9f9d963706bfc409fc9ff80a95c4c500349 (17257994 B, github.com/SamboyCoding/Cpp2IL/releases/download/<v>/Cpp2IL-<v>-Linux); IL2CPPDUMPER_VERSION 6.7.46 / c7f365347ce6bd816cdf774830e44ac46aea59c391c94f388605667394d6aba2 (408192 B, github.com/Perfare/Il2CppDumper/releases/download/v6.7.46/Il2CppDumper-net7-v6.7.46.zip). A comment block above the service (kicad style) states: provenance URL/size/date per digest, bump procedure (`curl -fsSL <url> | sha256sum` into an empty dir, update version, digest, size, date together), REA constraints (JADX MCP exact version+digest, mitmproxy exactly 12.2.3, FRIDA_VERSION must equal REA's optional npm frida and the build asserts it), that PyPI pins are version-only and capstone/pyelftools/requests are deliberately unpinned (DL-011), that CPP2IL_VERSION is a pre-release because upstream has published only pre-releases since 2022.0.7 and its bump takes the newest tag regardless of the prerelease flag (DL-021), that JADX_VERSION (agent CLI) and JADX_MCP_VERSION (REA provider) are bumped independently and need not match (DL-022), that BUILD_TOOLS_ZIP is Google's file name, and that SDK zips fall under the Android SDK License (local images only). (refs: DL-001, DL-004, DL-009, DL-011, DL-018, DL-021, DL-022)
- **CI-M-004-003** `docker-compose.yml::anchor comments`: x-ghidra-toolchain comment lists x86, snes, 68k and android; its REA sentence and the x-rea-toolchain comment list x86, 68k and android; java-angular's 'apt Node in the other ten variants' becomes 'other eleven variants'. (refs: DL-001)
- **CI-M-004-004** `resources/snippets/android/apktool.sh`: bash wrapper installed as /usr/local/bin/apktool: collects leading -J<opt> args into extra JVM options (upstream wrapper behaviour), then `exec java -Xmx1024M -Dfile.encoding=utf-8 -Djdk.util.zip.disableZip64ExtraFieldValidation=true -Djdk.nio.zipfs.allowDotZipEntry=true <extra> -jar /opt/apktool/apktool.jar "$@"`; header comment explains it replaces upstream scripts/linux/apktool (same opts, no extra pinned download) and that REA_APKTOOL_COMMAND points here. shellcheck clean. (refs: DL-008)
- **CI-M-004-005** `resources/snippets/android/blutter.sh`: bash wrapper installed as /usr/local/bin/blutter: `mkdir -p` the four cache subdirs /home/codeuser/.cache/blutter/{bin,build,dartsdk,packages} (fixed path: the /opt/blutter symlinks are created at build time), then `exec /opt/cli-tools/.venv/bin/python /opt/blutter/blutter.py "$@"`. Header comment: blutter resolves its dirs from realpath(__file__), /opt/blutter's four dirs are symlinks into the cache, the first run per Dart version clones and builds the Dart SDK (network, minutes), launch.sh persists the cache. shellcheck clean. (refs: DL-012)
- **CI-M-004-006** `resources/snippets/android/il2cppdumper.sh`: bash wrapper installed as /usr/local/bin/il2cppdumper: `DOTNET_ROLL_FORWARD=Major exec dotnet /opt/il2cppdumper/Il2CppDumper.dll "$@"`; header comment: the release targets net7, Ubuntu 26.04 apt ships only dotnet-runtime-10.0, roll-forward runs it; config.json RequireAnyKey is false so it never waits on stdin. shellcheck clean. (refs: DL-013)
- **CI-M-004-007** `resources/snippets/android/CLAUDE.md`: Always: index table (File | Contents | Read when) for apktool.sh, blutter.sh, il2cppdumper.sh: what each wraps, where Dockerfile.android installs it, and when to read (changing JVM opts for Apktool, blutter cache layout, .NET roll-forward). The conditional removal of the il2cppdumper row is CI-M-004-011. (refs: DL-008, DL-009, DL-013)
- **CI-M-004-008** `resources/tools/android.md`: Conditional, applied only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward): remove `il2cppdumper` from the Unity row so the row lists `cpp2il` only, then re-run the tiktoken measurement (<=400 / <=800) and check-tools.sh via the rebuild. Otherwise M-004 leaves this file as M-003 wrote it. (refs: DL-013, DL-006)
- **CI-M-004-009** `resources/tools/android-notes.md`: Always: replace the host adb section's placeholder for the unreachable-host-server symptom with the exact `adb devices` error text observed in the M-004 no-host-server check, keeping the rest of the troubleshooting line. The conditional Unity section rewrite is CI-M-004-012. (refs: DL-017, DL-013)
- **CI-M-004-010** `README.md`: Always: mirror the same exact unreachable-host-server `adb devices` error text into the README android: host adb Troubleshooting entry (edit both with android-notes.md). The conditional Il2CppDumper removals are CI-M-004-013. (refs: DL-017, DL-013)
- **CI-M-004-011** `resources/snippets/android/CLAUDE.md`: Conditional, applied only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward): remove the il2cppdumper.sh row from the index table.
- **CI-M-004-012** `resources/tools/android-notes.md`: Conditional, applied only if R-002's fallback fires: the Unity section drops the il2cppdumper usage line and states Il2CppDumper is not shipped (net7 build fails under .NET 10 roll-forward), Cpp2IL only.
- **CI-M-004-013** `README.md`: Conditional, applied only if R-002's fallback fires: remove Il2CppDumper from the android variants-table row, the /opt/il2cppdumper Key Directories entry and the Il2CppDumper/.NET roll-forward Troubleshooting entry text, and add one sentence to the android licensing/notes paragraph: Il2CppDumper is not shipped because its net7 build fails under .NET 10 roll-forward; Cpp2IL covers Unity IL2CPP.

#### Code Changes

**CC-M-004-001** (docker-compose.yml) - implements CI-M-004-002

**Code:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -250,3 +250,70 @@
         BASE_TAG: ${BASE_TAG:-latest}
     image: claude-env-arduino:${BASE_TAG:-latest}
+
+  # Android reverse engineering. Every curl-fetched artifact is pinned by
+  # version and full sha256 below (verified 2026-10-22 by downloading each into
+  # its own empty directory); Dockerfile.android has no defaults and fails its
+  # guard RUN on an out-of-compose build. Provenance (size, URL):
+  #   jadx-headless-mcp-0.7.1-all.jar, 42619858 bytes,
+  #     https://github.com/1013503897/jadx-headless-mcp/releases/download/v0.7.1/jadx-headless-mcp-0.7.1-all.jar
+  #   jadx-1.5.6.zip, 72646741 bytes,
+  #     https://github.com/skylot/jadx/releases/download/v1.5.6/jadx-1.5.6.zip
+  #   apktool_3.0.3.jar, 15478013 bytes,
+  #     https://github.com/iBotPeaches/Apktool/releases/download/v3.0.3/apktool_3.0.3.jar
+  #   platform-tools_r37.0.1-linux.zip, 9054187 bytes,
+  #     https://dl.google.com/android/repository/platform-tools_r37.0.1-linux.zip
+  #   build-tools_r37_linux.zip, 66135704 bytes,
+  #     https://dl.google.com/android/repository/build-tools_r37_linux.zip
+  #   frida-server-17.23.2-android-arm64.xz, 17974124 bytes, and
+  #   frida-server-17.23.2-android-x86_64.xz, 33763496 bytes,
+  #     https://github.com/frida/frida/releases/download/17.23.2/frida-server-17.23.2-android-<arch>.xz
+  #   blutter 4a60ac6 archive, 126142 bytes,
+  #     https://github.com/worawit/blutter/archive/4a60ac648bf448c5a7596437243bcd0b9376fdf0.tar.gz
+  #   Cpp2IL-2022.1.0-pre-release.21-Linux, 17257994 bytes,
+  #     https://github.com/SamboyCoding/Cpp2IL/releases/download/2022.1.0-pre-release.21/Cpp2IL-2022.1.0-pre-release.21-Linux
+  #   Il2CppDumper-net7-v6.7.46.zip, 408192 bytes,
+  #     https://github.com/Perfare/Il2CppDumper/releases/download/v6.7.46/Il2CppDumper-net7-v6.7.46.zip
+  # Bump procedure: run `curl -fsSL <url> | sha256sum` into an empty directory
+  # and update version, digest, size and date together.
+  # REA constraints: REA 6.7.0 hard-codes the JADX MCP JAR digest and rejects
+  # any other release; mitmproxy must be exactly 12.2.3 (REA's capture bridge
+  # rejects others); FRIDA_VERSION must equal REA's optional npm frida, which a
+  # REA bump can move silently, so the build asserts the equality.
+  # JADX_VERSION (agent CLI) and JADX_MCP_VERSION (REA provider) are bumped
+  # independently and need not match. PyPI pins are top-level versions only;
+  # capstone, pyelftools and requests (blutter's import-only libraries) are
+  # deliberately unpinned. CPP2IL_VERSION is a pre-release because upstream has
+  # published only pre-releases since 2022.0.7; a bump takes the newest tag
+  # regardless of the prerelease flag. BUILD_TOOLS_ZIP is Google's file name,
+  # which is not derivable from BUILD_TOOLS_VERSION. The SDK zips fall under
+  # the Android SDK License: build locally, never push the image to a public
+  # registry.
+  android:
+    build:
+      context: .
+      dockerfile: Dockerfile.android
+      args:
+        <<: [*ghidra-toolchain, *rea-toolchain]
+        JADX_MCP_VERSION: "0.7.1"
+        JADX_MCP_SHA256: "6e5eacf500b64292bfb73c49797c1958f6ee44646e43e868039ae7feb573ff75"
+        JADX_VERSION: "1.5.6"
+        JADX_SHA256: "545ea2be9c242511bc145755cf4bda2485ade42966e096f8b4d3da2a230e8974"
+        APKTOOL_VERSION: "3.0.3"
+        APKTOOL_SHA256: "dbf930b076c6b9be08d57c449cacefc3bdd6b71ebd59b3066fc0e1f5b14f9423"
+        PLATFORM_TOOLS_VERSION: "37.0.1"
+        PLATFORM_TOOLS_SHA256: "d230f13842f60f782a8645f9c813f8f845bf36089ea7289f28c48f17979313f1"
+        BUILD_TOOLS_VERSION: "37.0.0"
+        BUILD_TOOLS_ZIP: "build-tools_r37_linux.zip"
+        BUILD_TOOLS_SHA256: "01af179347cbcd9c208b7f8171f7b21f6dd1d2f85bcd15e88caa51d5d7b86060"
+        FRIDA_VERSION: "17.23.2"
+        FRIDA_SERVER_ARM64_SHA256: "6ec50a2d2361c8510c7aa4736b6540f28bb98a337957ff28949f71c8e362ad5b"
+        FRIDA_SERVER_X86_64_SHA256: "05e05fe9a048c177eab63c9dc96d0d02b4d2294d3fbd98e91f477021601df02b"
+        FRIDA_TOOLS_VERSION: "14.11.0"
+        OBJECTION_VERSION: "1.12.5"
+        MITMPROXY_VERSION: "12.2.3"
+        ANDROGUARD_VERSION: "4.1.4"
+        LIEF_VERSION: "1.0.0"
+        HERMES_DEC_VERSION: "0.1.8"
+        BLUTTER_COMMIT: "4a60ac648bf448c5a7596437243bcd0b9376fdf0"
+        BLUTTER_SHA256: "ad7d3b91f7c02f5e25e87c201502aea93535e3dcb2bcca98656aa5588c6aab60"
+        CPP2IL_VERSION: "2022.1.0-pre-release.21"
+        CPP2IL_SHA256: "526998e593c52c029c5a6215c5c6c9f9d963706bfc409fc9ff80a95c4c500349"
+        IL2CPPDUMPER_VERSION: "6.7.46"
+        IL2CPPDUMPER_SHA256: "c7f365347ce6bd816cdf774830e44ac46aea59c391c94f388605667394d6aba2"
+        USER_UID: ${USER_UID:-1000}
+        USER_GID: ${USER_GID:-1000}
+        BASE_TAG: ${BASE_TAG:-latest}
+    image: claude-env-android:${BASE_TAG:-latest}

```

**Documentation:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -264,6 +264,18 @@
   # which is not derivable from BUILD_TOOLS_VERSION. The SDK zips fall under
   # the Android SDK License: build locally, never push the image to a public
   # registry.
+  # ADB_HOST_SERVER is not a build arg: it is a runtime default in the image
+  # ENV that launch.sh overrides from the host environment.
+  # PyPI pins stop at top-level versions: hash-pinning would need the full
+  # transitive closure under --require-hashes on every bump, and
+  # Dockerfile.base's cli-tools and Dockerfile.x86 already trust PyPI over TLS.
+  # Version pins cover packages whose behaviour depends on the version (frida
+  # must equal frida-server; mitmproxy exactly 12.2.3); `uv pip check` catches
+  # conflicts for the unpinned libraries.
+  # frida-server is baked for android-arm64 and android-x86_64 only: current
+  # physical devices are arm64 and host emulators x86_64, while the 32-bit arm
+  # and x86 builds add about 50 MB for rare targets. Other architectures: adb
+  # push the matching release asset.
   android:
     build:
       context: .

```


**CC-M-004-002** (docker-compose.yml) - implements CI-M-004-003

**Code:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -32,15 +32,16 @@
 # x-ghidra-toolchain is the single source of truth for the Ghidra release that
-# x86, snes and 68k bake (resources/snippets/shared/install-ghidra.sh). The NSA
+# x86, snes, 68k and android bake (resources/snippets/shared/install-ghidra.sh). The NSA
 # publishes no checksum sidecar for the release zip, so its digest is pinned
 # here next to the version and date; bump all three together. REA (x86, 68k)
-# admits only the 12.1.x line, so a Ghidra bump outside that line also needs
+# and android admit only the 12.1.x line, so a Ghidra bump outside that line also needs
 # a REA release that verifies against it.
@@ -44,7 +45,7 @@
-# x-rea-toolchain pins the REA MCP server/CLI (npm rea-agents) that x86 and
-# 68k install through resources/snippets/shared/install-rea.sh; `rea update`
+# x-rea-toolchain pins the REA MCP server/CLI (npm rea-agents) that x86, 68k
+# and android install through resources/snippets/shared/install-rea.sh; `rea update`
 # is unsupported inside the image, so this pin is the only upgrade path.
@@ -164,5 +165,5 @@
         # Full-version pin means Node security patches require a manual bump
-        # here; apt Node in the other ten variants tracks Ubuntu's security
+        # here; apt Node in the other eleven variants tracks Ubuntu's security
         # updates automatically.

```

**Documentation:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -44,6 +44,8 @@
 # x-rea-toolchain pins the REA MCP server/CLI (npm rea-agents) that x86, 68k
 # and android install through resources/snippets/shared/install-rea.sh; `rea update`
 # is unsupported inside the image, so this pin is the only upgrade path.
+# android keeps REA's optional frida module, so a REA bump must be matched by
+# FRIDA_VERSION in the android service.
 x-rea-toolchain: &rea-toolchain
   REA_VERSION: "6.7.0"
 

```


**CC-M-004-003** (Dockerfile.android) - implements CI-M-004-001

**Code:**

```diff
--- /dev/null
+++ b/Dockerfile.android
@@ -0,0 +1,321 @@
+ARG BASE_TAG=latest
+FROM claude-env-base:${BASE_TAG}
+
+USER root
+
+# The pinned Ghidra declares no maximum Java version and runs on JDK 25
+# (upstream issue #9495). REA compiles its Ghidra bridge with this JDK's
+# javac, so the full JDK (not a JRE) is required.
+ARG JAVA_LANG_VERSION=25
+ARG ADOPTIUM_VERSION=25.0.4.1
+ARG ADOPTIUM_BUILD=1
+
+# Ghidra and REA pins come from the x-ghidra-toolchain and x-rea-toolchain
+# anchors in docker-compose.yml, shared with x86, snes (Ghidra) and 68k (both).
+# No defaults here: a bare `docker build` fails in the install scripts'
+# argument check instead of fetching an unverified or unpinned download.
+ARG GHIDRA_VERSION
+ARG GHIDRA_DATE
+ARG GHIDRA_SHA256
+ARG REA_VERSION
+
+# Android pins live in the android service args of docker-compose.yml, which
+# records each digest's provenance and the bump procedure. No defaults here.
+ARG JADX_MCP_VERSION
+ARG JADX_MCP_SHA256
+ARG JADX_VERSION
+ARG JADX_SHA256
+ARG APKTOOL_VERSION
+ARG APKTOOL_SHA256
+ARG PLATFORM_TOOLS_VERSION
+ARG PLATFORM_TOOLS_SHA256
+ARG BUILD_TOOLS_VERSION
+ARG BUILD_TOOLS_ZIP
+ARG BUILD_TOOLS_SHA256
+ARG FRIDA_VERSION
+ARG FRIDA_SERVER_ARM64_SHA256
+ARG FRIDA_SERVER_X86_64_SHA256
+ARG FRIDA_TOOLS_VERSION
+ARG OBJECTION_VERSION
+ARG MITMPROXY_VERSION
+ARG ANDROGUARD_VERSION
+ARG LIEF_VERSION
+ARG HERMES_DEC_VERSION
+ARG BLUTTER_COMMIT
+ARG BLUTTER_SHA256
+ARG CPP2IL_VERSION
+ARG CPP2IL_SHA256
+ARG IL2CPPDUMPER_VERSION
+ARG IL2CPPDUMPER_SHA256
+
+# Fails fast on an out-of-compose build rather than installing unverified
+# or unpinned artifacts.
+RUN test -n "${JADX_MCP_VERSION}" && test -n "${JADX_MCP_SHA256}" \
+    && test -n "${JADX_VERSION}" && test -n "${JADX_SHA256}" \
+    && test -n "${APKTOOL_VERSION}" && test -n "${APKTOOL_SHA256}" \
+    && test -n "${PLATFORM_TOOLS_VERSION}" && test -n "${PLATFORM_TOOLS_SHA256}" \
+    && test -n "${BUILD_TOOLS_VERSION}" && test -n "${BUILD_TOOLS_ZIP}" && test -n "${BUILD_TOOLS_SHA256}" \
+    && test -n "${FRIDA_VERSION}" && test -n "${FRIDA_SERVER_ARM64_SHA256}" && test -n "${FRIDA_SERVER_X86_64_SHA256}" \
+    && test -n "${FRIDA_TOOLS_VERSION}" && test -n "${OBJECTION_VERSION}" && test -n "${MITMPROXY_VERSION}" \
+    && test -n "${ANDROGUARD_VERSION}" && test -n "${LIEF_VERSION}" && test -n "${HERMES_DEC_VERSION}" \
+    && test -n "${BLUTTER_COMMIT}" && test -n "${BLUTTER_SHA256}" \
+    && test -n "${CPP2IL_VERSION}" && test -n "${CPP2IL_SHA256}" \
+    && test -n "${IL2CPPDUMPER_VERSION}" && test -n "${IL2CPPDUMPER_SHA256}" \
+    || { echo "ERROR: android ARGs unset -- build via ./build.sh (compose provides them)"; exit 1; }
+
+# socat: adb relay (init-workspace.sh start_adb_relay). cmake, ninja-build,
+# pkg-config, libicu-dev, libcapstone-dev: blutter's native build (git, curl,
+# unzip, xz-utils and build-essential come from the base image).
+# dotnet-runtime-10.0: Il2CppDumper; Ubuntu 26.04 ships no older runtime.
+RUN apt-get update && \
+    apt-get install -y --no-install-recommends \
+    socat \
+    cmake \
+    ninja-build \
+    pkg-config \
+    libicu-dev \
+    libcapstone-dev \
+    radare2 \
+    dotnet-runtime-10.0 \
+    && rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*
+
+# The JDK pins are ARG defaults in this file; the shared scripts own the
+# download and verification procedures.
+COPY resources/snippets/shared/install-jdk.sh /usr/local/share/claude-env/install/install-jdk.sh
+COPY resources/snippets/shared/install-ghidra.sh /usr/local/share/claude-env/install/install-ghidra.sh
+COPY resources/snippets/shared/install-rea.sh /usr/local/share/claude-env/install/install-rea.sh
+
+RUN bash /usr/local/share/claude-env/install/install-jdk.sh "${JAVA_LANG_VERSION}" "${ADOPTIUM_VERSION}" "${ADOPTIUM_BUILD}"
+
+ENV JAVA_HOME=/opt/java/openjdk
+ENV PATH="${JAVA_HOME}/bin:${PATH}"
+
+RUN bash /usr/local/share/claude-env/install/install-ghidra.sh "${GHIDRA_VERSION}" "${GHIDRA_DATE}" "${GHIDRA_SHA256}"
+
+# REA: MCP server + CLI over the Ghidra above. keep-frida retains REA's
+# optional frida module, which its Frida provider needs (x86 and 68k delete it).
+RUN bash /usr/local/share/claude-env/install/install-rea.sh "${REA_VERSION}" keep-frida
+
+# REA's optional npm frida is whatever REA's package.json asks for. The pip
+# frida, the frida-server binaries and this module must share one version, so
+# a REA bump that moves it fails the build here.
+RUN set -eu; \
+    npm_frida=$(jq -r .version /opt/rea/lib/node_modules/rea-agents/node_modules/frida/package.json); \
+    if [ "${npm_frida}" != "${FRIDA_VERSION}" ]; then \
+        echo "ERROR: REA's npm frida is ${npm_frida} but FRIDA_VERSION is ${FRIDA_VERSION}"; \
+        exit 1; \
+    fi
+
+# jadx-headless-mcp: REA's JADX provider. REA accepts only this exact release
+# (digest hard-coded in REA), so the pin is not a free choice.
+RUN set -eux; \
+    mkdir -p /opt/jadx-mcp; \
+    curl -fL -o /opt/jadx-mcp/jadx-headless-mcp.jar \
+        "https://github.com/1013503897/jadx-headless-mcp/releases/download/v${JADX_MCP_VERSION}/jadx-headless-mcp-${JADX_MCP_VERSION}-all.jar"; \
+    echo "${JADX_MCP_SHA256}  /opt/jadx-mcp/jadx-headless-mcp.jar" | sha256sum -c -; \
+    chmod -R a+rX /opt/jadx-mcp
+
+# jadx: the agent-facing CLI for exporting a whole source tree. Independent of
+# the JAR above; the two are pinned and bumped separately.
+RUN set -eux; \
+    mkdir -p /tmp/jadx /opt/jadx; \
+    curl -fL -o /tmp/jadx/jadx.zip \
+        "https://github.com/skylot/jadx/releases/download/v${JADX_VERSION}/jadx-${JADX_VERSION}.zip"; \
+    echo "${JADX_SHA256}  /tmp/jadx/jadx.zip" | sha256sum -c -; \
+    unzip -q /tmp/jadx/jadx.zip -d /opt/jadx; \
+    rm -rf /tmp/jadx; \
+    chmod -R a+rX /opt/jadx; \
+    ln -s /opt/jadx/bin/jadx /usr/local/bin/jadx
+
+# Apktool: upstream jar; the repo wrapper below supplies the java options.
+RUN set -eux; \
+    mkdir -p /opt/apktool; \
+    curl -fL -o /opt/apktool/apktool.jar \
+        "https://github.com/iBotPeaches/Apktool/releases/download/v${APKTOOL_VERSION}/apktool_${APKTOOL_VERSION}.jar"; \
+    echo "${APKTOOL_SHA256}  /opt/apktool/apktool.jar" | sha256sum -c -; \
+    chmod -R a+rX /opt/apktool
+
+# Android SDK pieces (Android SDK License; images stay local). The SDK
+# directories are not put on PATH: platform-tools ships sqlite3 and mke2fs and
+# build-tools ships lld, which would shadow base tools. Only the tools named in
+# the sheet are symlinked.
+RUN set -eux; \
+    mkdir -p /tmp/platform-tools /opt/android-sdk; \
+    curl -fL -o /tmp/platform-tools/platform-tools.zip \
+        "https://dl.google.com/android/repository/platform-tools_r${PLATFORM_TOOLS_VERSION}-linux.zip"; \
+    echo "${PLATFORM_TOOLS_SHA256}  /tmp/platform-tools/platform-tools.zip" | sha256sum -c -; \
+    unzip -q /tmp/platform-tools/platform-tools.zip -d /opt/android-sdk; \
+    rm -rf /tmp/platform-tools; \
+    chmod -R a+rX /opt/android-sdk; \
+    ln -s /opt/android-sdk/platform-tools/adb /usr/local/bin/adb
+
+# Google names the zip build-tools_r37_linux.zip with top directory
+# android-37.0, which cannot be derived from BUILD_TOOLS_VERSION, so the file
+# name is its own pin and the directory is renamed.
+RUN set -eux; \
+    mkdir -p /tmp/build-tools /opt/android-sdk/build-tools; \
+    curl -fL -o "/tmp/build-tools/${BUILD_TOOLS_ZIP}" \
+        "https://dl.google.com/android/repository/${BUILD_TOOLS_ZIP}"; \
+    echo "${BUILD_TOOLS_SHA256}  /tmp/build-tools/${BUILD_TOOLS_ZIP}" | sha256sum -c -; \
+    mkdir /tmp/build-tools/x; \
+    unzip -q "/tmp/build-tools/${BUILD_TOOLS_ZIP}" -d /tmp/build-tools/x; \
+    test "$(ls /tmp/build-tools/x | wc -l)" -eq 1; \
+    mv /tmp/build-tools/x/* "/opt/android-sdk/build-tools/${BUILD_TOOLS_VERSION}"; \
+    rm -rf /tmp/build-tools; \
+    chmod -R a+rX /opt/android-sdk; \
+    for t in aapt2 apksigner zipalign dexdump d8; do \
+        ln -s "/opt/android-sdk/build-tools/${BUILD_TOOLS_VERSION}/${t}" "/usr/local/bin/${t}"; \
+    done; \
+    adb version; \
+    apksigner --version; \
+    d8 --version
+
+# frida-server for adb push: arm64 for physical devices, x86_64 for host
+# emulators. Other architectures are a manual download.
+RUN set -eux; \
+    mkdir -p /tmp/frida-server /opt/frida-server; \
+    for pair in "arm64:${FRIDA_SERVER_ARM64_SHA256}" "x86_64:${FRIDA_SERVER_X86_64_SHA256}"; do \
+        arch="${pair%%:*}"; sha="${pair#*:}"; \
+        f="frida-server-${FRIDA_VERSION}-android-${arch}"; \
+        curl -fL -o "/tmp/frida-server/${f}.xz" \
+            "https://github.com/frida/frida/releases/download/${FRIDA_VERSION}/${f}.xz"; \
+        echo "${sha}  /tmp/frida-server/${f}.xz" | sha256sum -c -; \
+        unxz "/tmp/frida-server/${f}.xz"; \
+        install -m 0755 "/tmp/frida-server/${f}" "/opt/frida-server/${f}"; \
+    done; \
+    rm -rf /tmp/frida-server; \
+    chmod -R a+rX /opt/frida-server
+
+# blutter (Flutter/Dart AOT): GitHub archive of a pinned commit. blutter
+# resolves bin, build, dartsdk and packages from its own real path and builds a
+# multi-GB Dart SDK per target Dart version, so those four directories are
+# symlinks into a codeuser-owned cache that launch.sh persists.
+RUN set -eux; \
+    mkdir -p /tmp/blutter /opt/blutter; \
+    curl -fL -o /tmp/blutter/blutter.tar.gz \
+        "https://github.com/worawit/blutter/archive/${BLUTTER_COMMIT}.tar.gz"; \
+    echo "${BLUTTER_SHA256}  /tmp/blutter/blutter.tar.gz" | sha256sum -c -; \
+    tar -xzf /tmp/blutter/blutter.tar.gz -C /opt/blutter --strip-components=1 --no-same-owner; \
+    rm -rf /tmp/blutter; \
+    mkdir -p /home/codeuser/.cache/blutter; \
+    for d in bin build dartsdk packages; do \
+        rm -rf "/opt/blutter/${d}"; \
+        ln -s "/home/codeuser/.cache/blutter/${d}" "/opt/blutter/${d}"; \
+    done; \
+    chmod -R a+rX /opt/blutter; \
+    chown -R codeuser:codeuser /home/codeuser/.cache
+
+# Cpp2IL: self-contained Linux ELF. Upstream has published only pre-releases
+# since 2022.0.7, so CPP2IL_VERSION is a pre-release tag (see the compose
+# comment).
+RUN set -eux; \
+    mkdir -p /opt/cpp2il; \
+    curl -fL -o /opt/cpp2il/Cpp2IL \
+        "https://github.com/SamboyCoding/Cpp2IL/releases/download/${CPP2IL_VERSION}/Cpp2IL-${CPP2IL_VERSION}-Linux"; \
+    echo "${CPP2IL_SHA256}  /opt/cpp2il/Cpp2IL" | sha256sum -c -; \
+    chmod 0755 /opt/cpp2il/Cpp2IL; \
+    chmod -R a+rX /opt/cpp2il; \
+    ln -s /opt/cpp2il/Cpp2IL /usr/local/bin/cpp2il
+
+# Il2CppDumper: the net7 build, run on the apt .NET 10 runtime by the
+# il2cppdumper wrapper. RequireAnyKey=false stops it from waiting on a key
+# press, which would hang a headless agent shell.
+RUN set -eux; \
+    mkdir -p /tmp/il2cppdumper /opt/il2cppdumper; \
+    curl -fL -o /tmp/il2cppdumper/il2cppdumper.zip \
+        "https://github.com/Perfare/Il2CppDumper/releases/download/v${IL2CPPDUMPER_VERSION}/Il2CppDumper-net7-v${IL2CPPDUMPER_VERSION}.zip"; \
+    echo "${IL2CPPDUMPER_SHA256}  /tmp/il2cppdumper/il2cppdumper.zip" | sha256sum -c -; \
+    unzip -q /tmp/il2cppdumper/il2cppdumper.zip -d /opt/il2cppdumper; \
+    rm -rf /tmp/il2cppdumper; \
+    jq -e 'has("RequireAnyKey")' /opt/il2cppdumper/config.json >/dev/null; \
+    jq '.RequireAnyKey=false' /opt/il2cppdumper/config.json > /opt/il2cppdumper/config.json.new; \
+    mv /opt/il2cppdumper/config.json.new /opt/il2cppdumper/config.json; \
+    chmod -R a+rX /opt/il2cppdumper
+
+# Python tools in the cli-tools venv. capstone, pyelftools and requests are
+# blutter's import-only libraries and stay unpinned like Dockerfile.x86's
+# capstone/pefile; the rest are pinned by top-level version. uv pip check turns
+# a future conflict with cli-tools into a build failure.
+RUN uv pip install --python /opt/cli-tools/.venv/bin/python \
+        frida==${FRIDA_VERSION} \
+        frida-tools==${FRIDA_TOOLS_VERSION} \
+        objection==${OBJECTION_VERSION} \
+        androguard==${ANDROGUARD_VERSION} \
+        lief==${LIEF_VERSION} \
+        hermes-dec==${HERMES_DEC_VERSION} \
+        capstone pyelftools requests && \
+    uv pip check --python /opt/cli-tools/.venv/bin/python && \
+    test "$(/opt/cli-tools/.venv/bin/python -c 'import frida; print(frida.__version__)')" = "${FRIDA_VERSION}"
+
+# mitmproxy has strict upper bounds on many dependencies, so it gets its own
+# venv instead of dragging cli-tools packages. The interpreter is named
+# explicitly so the choice does not depend on PATH order.
+RUN set -eux; \
+    uv venv --python /usr/bin/python3.14 /opt/mitmproxy/.venv; \
+    uv pip install --python /opt/mitmproxy/.venv/bin/python "mitmproxy==${MITMPROXY_VERSION}"; \
+    ln -s /opt/mitmproxy/.venv/bin/mitmdump /usr/local/bin/mitmdump; \
+    chmod -R a+rX /opt/mitmproxy; \
+    out=$(mitmdump --version); \
+    case "${out}" in *"${MITMPROXY_VERSION}"*) ;; *) echo "ERROR: mitmdump reports: ${out}"; exit 1 ;; esac
+
+COPY resources/snippets/android/apktool.sh /usr/local/bin/apktool
+COPY resources/snippets/android/blutter.sh /usr/local/bin/blutter
+COPY resources/snippets/android/il2cppdumper.sh /usr/local/bin/il2cppdumper
+RUN chmod +x /usr/local/bin/apktool /usr/local/bin/blutter /usr/local/bin/il2cppdumper
+
+# Build smoke tests: wrapper paths, versions and non-blocking startup.
+RUN set -eux; \
+    test "$(apktool --version)" = "${APKTOOL_VERSION}"; \
+    cpp2il --help >/dev/null 2>&1 || true; \
+    timeout 30 il2cppdumper </dev/null >/dev/null 2>&1 || test $? -ne 124
+
+# Binary-analysis variants create no Serena project (init-workspace.sh exits
+# early), so the auto template is sufficient.
+COPY resources/config/serena_config.auto.yml /usr/local/share/claude-env/serena_config.yml
+RUN chown codeuser:codeuser /usr/local/share/claude-env/serena_config.yml
+
+# Tool sheet + notes: concatenated with base.md and verified by check-tools.sh.
+COPY --chown=codeuser:codeuser resources/tools/android.md /usr/local/share/claude-env/tools/android.md
+COPY --chown=codeuser:codeuser resources/tools/android-notes.md /usr/local/share/claude-env/tools/android-notes.md
+COPY --chown=codeuser:codeuser resources/tools/rea-notes.md /usr/local/share/claude-env/tools/rea-notes.md
+
+USER codeuser
+
+ENV VARIANT=android
+# REA's Ghidra provider locates the installation through this variable (it
+# otherwise searches PATH for ghidraRun, which this image does not link).
+ENV GHIDRA_INSTALL_DIR=/opt/ghidra
+ENV ANDROID_HOME=/opt/android-sdk
+# Provider locations for REA; register_rea_mcp passes them to the MCP entry
+# by name (REA_MCP_ENV_VARS in init-workspace.sh).
+ENV REA_JADX_MCP_JAR=/opt/jadx-mcp/jadx-headless-mcp.jar
+ENV REA_APKTOOL_COMMAND=/usr/local/bin/apktool
+ENV REA_ADB_PATH=/opt/android-sdk/platform-tools/adb
+ENV REA_MITMDUMP_COMMAND=/opt/mitmproxy/.venv/bin/mitmdump
+# Default host adb server, reached through the in-container relay on
+# 127.0.0.1:5037 (init-workspace.sh start_adb_relay); launch.sh forwards an
+# override from the host environment.
+ENV ADB_HOST_SERVER=host.docker.internal:5037
+
+# The REA_* variables are not rows in android.md (token budget), so check-tools.sh
+# cannot verify them: each must be set, absolute and point at an existing file.
+RUN set -eu; \
+    for v in REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND; do \
+        val=$(printenv "$v") || { echo "ERROR: $v unset"; exit 1; }; \
+        case "$val" in /*) ;; *) echo "ERROR: $v not absolute: $val"; exit 1 ;; esac; \
+    done; \
+    test -f "${REA_JADX_MCP_JAR}"; \
+    test -x "${REA_APKTOOL_COMMAND}"; \
+    test -x "${REA_ADB_PATH}"; \
+    test -x "${REA_MITMDUMP_COMMAND}"
+
+# The sheet is imported into every agent session via ~/.claude/claude-env.md;
+# the check keeps it honest. Must stay the last RUN, after USER codeuser and
+# after every ENV line, so the check sees VARIANT, JAVA_HOME, GHIDRA_INSTALL_DIR,
+# ANDROID_HOME and ADB_HOST_SERVER.
+RUN cat /usr/local/share/claude-env/tools/base.md /usr/local/share/claude-env/tools/android.md > /usr/local/share/claude-env/claude-env.md && \
+    check-tools.sh /usr/local/share/claude-env/claude-env.md
+
+HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
+    CMD rea --version && adb version && apktool --version && jadx --version \
+        && test -f /opt/ghidra/Ghidra/Processors/AARCH64/data/languages/AARCH64.sla || exit 1

```

**Documentation:**

```diff
--- a/Dockerfile.android
+++ b/Dockerfile.android
@@ -1,3 +1,9 @@
+# Android reverse-engineering variant: static analysis (REA over Ghidra and
+# JADX, Apktool, androguard, framework dumpers for Flutter, React Native and
+# Unity) plus dynamic analysis (adb, Frida, mitmdump) against devices that
+# stay on the host. It is a separate image so the x86 and 68k images keep
+# their size and REA catalog. Build with ./build.sh <tag> android; the pins
+# and their provenance live in the android service in docker-compose.yml.
+# Layer order: the stable, heavy layers (apt, JDK, Ghidra, REA) come first so
+# an android pin bump reuses them from cache; each downloaded artifact has its
+# own RUN so a sha256 mismatch names the single failing step; the check-tools
+# concat RUN is last, after USER and every ENV, so it validates the final
+# environment the agent sees.
 ARG BASE_TAG=latest
 FROM claude-env-base:${BASE_TAG}
 
@@ -115,8 +121,10 @@
     echo "${JADX_MCP_SHA256}  /opt/jadx-mcp/jadx-headless-mcp.jar" | sha256sum -c -; \
     chmod -R a+rX /opt/jadx-mcp
 
-# jadx: the agent-facing CLI for exporting a whole source tree. Independent of
-# the JAR above; the two are pinned and bumped separately.
+# jadx: the agent-facing CLI for exporting a whole source tree (`jadx -d out
+# app.apk`). REA drives the JAR above only as a headless MCP subprocess and
+# offers no command-line decompiler, so the image carries both copies.
+# JADX_VERSION and JADX_MCP_VERSION are bumped independently.
 RUN set -eux; \
     mkdir -p /tmp/jadx /opt/jadx; \
     curl -fL -o /tmp/jadx/jadx.zip \
@@ -128,6 +136,9 @@
     ln -s /opt/jadx/bin/jadx /usr/local/bin/jadx
 
 # Apktool: upstream jar; the repo wrapper below supplies the java options.
+# The jar bundles smali, which covers decode and rebuild, and jadx handles a
+# lone .dex, so no standalone smali/baksmali is installed (their dependency
+# closure is a set of Maven jars that would each need a digest pin).
 RUN set -eux; \
     mkdir -p /opt/apktool; \
     curl -fL -o /opt/apktool/apktool.jar \
@@ -137,8 +148,8 @@
 
 # Android SDK pieces (Android SDK License; images stay local). The SDK
 # directories are not put on PATH: platform-tools ships sqlite3 and mke2fs and
-# build-tools ships lld, which would shadow base tools. Only the tools named in
-# the sheet are symlinked.
+# build-tools ships lld, which would shadow base tools. Only adb, aapt2,
+# apksigner, zipalign, dexdump and d8 are symlinked into /usr/local/bin.
 RUN set -eux; \
     mkdir -p /tmp/platform-tools /opt/android-sdk; \
     curl -fL -o /tmp/platform-tools/platform-tools.zip \
@@ -170,8 +181,10 @@
     apksigner --version; \
     d8 --version
 
-# frida-server for adb push: arm64 for physical devices, x86_64 for host
-# emulators. Other architectures are a manual download.
+# frida-server for adb push: arm64 covers current physical devices and x86_64
+# covers host emulators. The 32-bit arm and x86 builds add about 50 MB for
+# rare targets, so they are not baked; for those, download the matching
+# frida-server release asset and adb push it.
 RUN set -eux; \
     mkdir -p /tmp/frida-server /opt/frida-server; \
     for pair in "arm64:${FRIDA_SERVER_ARM64_SHA256}" "x86_64:${FRIDA_SERVER_X86_64_SHA256}"; do \
@@ -206,8 +219,9 @@
     chown -R codeuser:codeuser /home/codeuser/.cache
 
 # Cpp2IL: self-contained Linux ELF. Upstream has published only pre-releases
-# since 2022.0.7, so CPP2IL_VERSION is a pre-release tag (see the compose
-# comment).
+# since 2022.0.7 (2022.1.0-pre-release.8 through .21), so CPP2IL_VERSION is a
+# pre-release tag; a bump takes the newest tag regardless of the pre-release
+# flag.
 RUN set -eux; \
     mkdir -p /opt/cpp2il; \
     curl -fL -o /opt/cpp2il/Cpp2IL \
@@ -232,10 +246,15 @@
     mv /opt/il2cppdumper/config.json.new /opt/il2cppdumper/config.json; \
     chmod -R a+rX /opt/il2cppdumper
 
-# Python tools in the cli-tools venv. capstone, pyelftools and requests are
-# blutter's import-only libraries and stay unpinned like Dockerfile.x86's
-# capstone/pefile; the rest are pinned by top-level version. uv pip check turns
-# a future conflict with cli-tools into a build failure.
+# Python tools in the cli-tools venv. PyPI is trusted over TLS, as in
+# Dockerfile.base's cli-tools and Dockerfile.x86; hash-pinning would need the
+# full transitive closure under --require-hashes on every bump. Version pins
+# cover the packages whose behaviour depends on the version (frida must equal
+# frida-server and REA's npm frida). capstone, pyelftools and requests are
+# import-only libraries of blutter with stable APIs and stay unpinned like
+# Dockerfile.x86's capstone/pefile. Every non-PyPI download above carries a
+# sha256. uv pip check turns a conflict between an unpinned cli-tools release
+# and these packages into a build failure.
 RUN uv pip install --python /opt/cli-tools/.venv/bin/python \
         frida==${FRIDA_VERSION} \
         frida-tools==${FRIDA_TOOLS_VERSION} \
@@ -247,9 +266,10 @@
     uv pip check --python /opt/cli-tools/.venv/bin/python && \
     test "$(/opt/cli-tools/.venv/bin/python -c 'import frida; print(frida.__version__)')" = "${FRIDA_VERSION}"
 
-# mitmproxy has strict upper bounds on many dependencies, so it gets its own
-# venv instead of dragging cli-tools packages. The interpreter is named
-# explicitly so the choice does not depend on PATH order.
+# mitmproxy pins strict upper bounds on many dependencies, which conflict with
+# the cli-tools packages, so it gets its own venv instead of joining that one.
+# The interpreter is named explicitly so the choice does not depend on PATH
+# order.
 RUN set -eux; \
     uv venv --python /usr/bin/python3.14 /opt/mitmproxy/.venv; \
     uv pip install --python /opt/mitmproxy/.venv/bin/python "mitmproxy==${MITMPROXY_VERSION}"; \
@@ -297,8 +317,10 @@
 # override from the host environment.
 ENV ADB_HOST_SERVER=host.docker.internal:5037
 
-# The REA_* variables are not rows in android.md (token budget), so check-tools.sh
-# cannot verify them: each must be set, absolute and point at an existing file.
+# The REA_* variables are not rows in android.md: the sheet is capped at 400
+# tokens and only register_rea_mcp reads these values, never agents.
+# check-tools.sh therefore does not verify them, so this RUN requires each to
+# be set and absolute and its target to exist.
 RUN set -eu; \
     for v in REA_JADX_MCP_JAR REA_APKTOOL_COMMAND REA_ADB_PATH REA_MITMDUMP_COMMAND; do \
         val=$(printenv "$v") || { echo "ERROR: $v unset"; exit 1; }; \

```


**CC-M-004-004** (resources/snippets/android/apktool.sh) - implements CI-M-004-004

**Code:**

```diff
--- /dev/null
+++ b/resources/snippets/android/apktool.sh
@@ -0,0 +1,17 @@
+#!/bin/bash
+# Apktool launcher installed as /usr/local/bin/apktool. Replaces upstream's
+# scripts/linux/apktool (same java options, no extra pinned download); REA
+# finds it through REA_APKTOOL_COMMAND. Leading -J<opt> arguments become JVM
+# options, as in the upstream wrapper.
+set -eu
+
+extra=()
+while [ $# -gt 0 ] && [ "${1#-J}" != "$1" ]; do
+    extra+=("${1#-J}")
+    shift
+done
+
+exec java -Xmx1024M -Dfile.encoding=utf-8 \
+    -Djdk.util.zip.disableZip64ExtraFieldValidation=true \
+    -Djdk.nio.zipfs.allowDotZipEntry=true \
+    "${extra[@]}" -jar /opt/apktool/apktool.jar "$@"

```

**Documentation:**

```diff
--- a/resources/snippets/android/apktool.sh
+++ b/resources/snippets/android/apktool.sh
@@ -11,6 +11,8 @@
     shift
 done
 
+# The -Djdk.* options relax JDK zip validation for APKs with non-standard
+# entries; all options match upstream's wrapper.
 exec java -Xmx1024M -Dfile.encoding=utf-8 \
     -Djdk.util.zip.disableZip64ExtraFieldValidation=true \
     -Djdk.nio.zipfs.allowDotZipEntry=true \

```


**CC-M-004-005** (resources/snippets/android/blutter.sh) - implements CI-M-004-005

**Code:**

```diff
--- /dev/null
+++ b/resources/snippets/android/blutter.sh
@@ -0,0 +1,14 @@
+#!/bin/bash
+# blutter launcher installed as /usr/local/bin/blutter. blutter resolves its
+# bin, build, dartsdk and packages directories from the real path of
+# blutter.py; Dockerfile.android makes those four directories in /opt/blutter
+# symlinks into ~/.cache/blutter, which launch.sh persists. The first run per
+# target Dart version clones and builds the Dart SDK (network, several
+# minutes). The mkdir keeps the symlinks from dangling when the cache mount
+# starts empty.
+set -eu
+
+cache=/home/codeuser/.cache/blutter
+mkdir -p "$cache/bin" "$cache/build" "$cache/dartsdk" "$cache/packages"
+
+exec /opt/cli-tools/.venv/bin/python /opt/blutter/blutter.py "$@"

```

**Documentation:**

```diff
--- a/resources/snippets/android/blutter.sh
+++ b/resources/snippets/android/blutter.sh
@@ -11,4 +11,6 @@
 cache=/home/codeuser/.cache/blutter
 mkdir -p "$cache/bin" "$cache/build" "$cache/dartsdk" "$cache/packages"
 
+# The cli-tools venv supplies the capstone, pyelftools and requests modules
+# that blutter.py imports.
 exec /opt/cli-tools/.venv/bin/python /opt/blutter/blutter.py "$@"

```


**CC-M-004-006** (resources/snippets/android/il2cppdumper.sh) - implements CI-M-004-006

**Code:**

```diff
--- /dev/null
+++ b/resources/snippets/android/il2cppdumper.sh
@@ -0,0 +1,9 @@
+#!/bin/bash
+# Il2CppDumper launcher installed as /usr/local/bin/il2cppdumper. The release
+# targets net7 and Ubuntu 26.04 apt ships only dotnet-runtime-10.0, so the
+# assembly runs through roll-forward. config.json has RequireAnyKey=false, so
+# the dumper never waits on stdin.
+set -eu
+
+export DOTNET_ROLL_FORWARD=Major
+exec dotnet /opt/il2cppdumper/Il2CppDumper.dll "$@"

```

**Documentation:**

```diff
--- a/resources/snippets/android/il2cppdumper.sh
+++ b/resources/snippets/android/il2cppdumper.sh
@@ -5,5 +5,6 @@
 # the dumper never waits on stdin.
 set -eu
 
+# Major lets the net7 assembly start on the only runtime Ubuntu ships.
 export DOTNET_ROLL_FORWARD=Major
 exec dotnet /opt/il2cppdumper/Il2CppDumper.dll "$@"

```


**CC-M-004-017** (resources/snippets/android/CLAUDE.md) - implements CI-M-004-007

**Code:**

```diff
--- /dev/null
+++ b/resources/snippets/android/CLAUDE.md
@@ -0,0 +1,11 @@
+# CLAUDE.md
+
+Wrapper scripts for the android variant, COPY'd to /usr/local/bin by Dockerfile.android.
+
+## Index
+
+| File | Contents (WHAT) | Read When (WHEN) |
+| ---- | --------------- | ---------------- |
+| `apktool.sh` | Apktool launcher (`/usr/local/bin/apktool`): -J passthrough, java options of upstream's wrapper, runs /opt/apktool/apktool.jar; REA_APKTOOL_COMMAND points here | Changing Apktool JVM options or the Apktool pin |
+| `blutter.sh` | blutter launcher (`/usr/local/bin/blutter`): creates the ~/.cache/blutter subdirs the /opt/blutter symlinks target, runs blutter.py with the cli-tools Python | Changing the blutter cache layout, a blutter first-run failure |
+| `il2cppdumper.sh` | Il2CppDumper launcher (`/usr/local/bin/il2cppdumper`): runs the net7 DLL on .NET 10 with DOTNET_ROLL_FORWARD=Major | Changing the .NET roll-forward, Il2CppDumper failures |

```

**Documentation:**

```diff
--- a/resources/snippets/android/CLAUDE.md
+++ b/resources/snippets/android/CLAUDE.md
@@ -2,6 +2,8 @@
 
 Wrapper scripts for the android variant, COPY'd to /usr/local/bin by Dockerfile.android.
 
+The wrappers carry no pins: versions and digests live only in the android service of docker-compose.yml, so a bump edits one file.
+
 ## Index
 
 | File | Contents (WHAT) | Read When (WHEN) |

```


**CC-M-004-018** (resources/tools/android.md) - implements CI-M-004-008

**Code:**

```diff
--- a/resources/tools/android.md
+++ b/resources/tools/android.md
@@ -9,7 +9,7 @@
 | `adb` `aapt2` `apksigner` `zipalign` `d8` | Android SDK platform and build tools |
 | `frida` `frida-ps` `objection` | Frida 17.23.2 clients |
 | `mitmdump` | mitmproxy 12.2.3 capture |
-| `blutter` `hbc-decompiler` `cpp2il` `il2cppdumper` | Flutter, React Native Hermes, Unity IL2CPP |
+| `blutter` `hbc-decompiler` `cpp2il` | Flutter, React Native Hermes, Unity IL2CPP |
 
 ## Environment (android)
 

```

**Documentation:**

```diff
--- a/resources/tools/android.md
+++ b/resources/tools/android.md
@@ -9,7 +9,7 @@
 | `adb` `aapt2` `apksigner` `zipalign` `d8` | Android SDK platform and build tools |
 | `frida` `frida-ps` `objection` | Frida 17.23.2 clients |
 | `mitmdump` | mitmproxy 12.2.3 capture |
-| `blutter` `hbc-decompiler` `cpp2il` | Flutter, React Native Hermes, Unity IL2CPP |
+| `blutter` `hbc-decompiler` `cpp2il` | Flutter, React Native Hermes, Unity Cpp2IL |
 
 ## Environment (android)
 

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip and leave resources/tools/android.md as M-003 wrote it.

**CC-M-004-019** (resources/tools/android-notes.md) - implements CI-M-004-009

**Code:**

```diff
--- a/resources/tools/android-notes.md
+++ b/resources/tools/android-notes.md
@@ -23,8 +23,7 @@
 If the host server is not running or not bound to the docker0 IP, socat
 still accepts on 127.0.0.1:5037 and closes after its upstream connect fails,
 so `adb devices` shows a connection/protocol error instead of "daemon not
-running": <exact adb devices error text recorded in the no-host-server
-acceptance check>. Check that `ss -ltn | grep 5037` on the host shows
+running": `<observed text>`. Check that `ss -ltn | grep 5037` on the host shows
 <docker0-ip>:5037, `echo $ADB_HOST_SERVER` and
 `getent hosts host.docker.internal` in the container, and the connect errors
 in .claudeproject/adb-relay.log.

```

**Documentation:**

```diff
--- a/resources/tools/android-notes.md
+++ b/resources/tools/android-notes.md
@@ -23,11 +23,14 @@
 If the host server is not running or not bound to the docker0 IP, socat
 still accepts on 127.0.0.1:5037 and closes after its upstream connect fails,
 so `adb devices` shows a connection/protocol error instead of "daemon not
-running": `<observed text>`. Check that `ss -ltn | grep 5037` on the host shows
+running". Check that `ss -ltn | grep 5037` on the host shows
 <docker0-ip>:5037, `echo $ADB_HOST_SERVER` and
 `getent hosts host.docker.internal` in the container, and the connect errors
 in .claudeproject/adb-relay.log.
 
+socat dials the host server per connection, so the relay starts cleanly even
+when the host server is down.
+
 **Frida.** Push /opt/frida-server/frida-server-17.23.2-android-{arm64,x86_64}
 to /data/local/tmp on a rooted device or emulator, `chmod 755`, run as root.
 frida-server, pip frida and REA's npm frida are all 17.23.2. Then

```

> **Developer notes**: EXECUTOR-TIME SUBSTITUTION: replace `<observed text>` in the added line with the exact `adb devices` error captured in the no-host-server check before saving; the angle-bracket form must not remain.

**CC-M-004-020** (README.md) - implements CI-M-004-010

**Code:**

```diff
--- a/README.md
+++ b/README.md
@@ -336,7 +336,7 @@
 Mirrored in resources/tools/arduino-notes.md (edit both)
 
 **android: host adb server and relay**
-The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running": <exact adb devices error text recorded in the no-host-server acceptance check>. Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.claudeproject/adb-relay.log`.
+The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running": `<observed text>`. Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.claudeproject/adb-relay.log`.
 Mirrored in resources/tools/android-notes.md (edit both)
 
 **android: frida-server and mitmproxy**

```

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -337,6 +337,7 @@
 
 **android: host adb server and relay**
-The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running": `<observed text>`. Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.claudeproject/adb-relay.log`.
+The container has no devices and no privileges; `adb` and Frida reach devices through the host's adb server via a socat relay `127.0.0.1:5037` -> `$ADB_HOST_SERVER` (default `host.docker.internal:5037`, overridable in the host shell or `.env`) started by `init-workspace.sh`. On the host run `adb kill-server; adb -L tcp:<docker0-ip>:5037 server nodaemon &` (docker0 IP from `ip -4 addr show docker0`, usually 172.17.0.1); `adb -a` also works but binds every interface and needs a firewall rule. A server bound to docker0 is reachable, unauthenticated, from every container on the default bridge and from local processes, so start it only for dynamic sessions and `adb kill-server` afterwards; an optional host firewall rule can limit tcp/5037 on docker0. If the host server is down or not bound to the docker0 IP, socat still accepts locally and closes after its upstream connect fails, so `adb devices` shows a connection/protocol error instead of "daemon not running". Check `ss -ltn | grep 5037` on the host, `echo $ADB_HOST_SERVER` and `getent hosts host.docker.internal` in the container, and `.claudeproject/adb-relay.log`.
+socat dials the host server per connection, so the relay starts cleanly even when the host server is down. The relay exists because Frida's adb client ignores `ADB_SERVER_SOCKET` and dials 127.0.0.1:5037, so setting that variable alone would leave Frida without a device path.
 Mirrored in resources/tools/android-notes.md (edit both)
 
 **android: frida-server and mitmproxy**

```

> **Developer notes**: EXECUTOR-TIME SUBSTITUTION: replace `<observed text>` in the added line with the same exact `adb devices` error text used in android-notes.md; the angle-bracket form must not remain.

**CC-M-004-011** (resources/snippets/android/CLAUDE.md) - implements CI-M-004-011

**Code:**

```diff
--- a/resources/snippets/android/CLAUDE.md
+++ b/resources/snippets/android/CLAUDE.md
@@ -8,4 +8,3 @@
 | `apktool.sh` | Apktool launcher (`/usr/local/bin/apktool`): -J passthrough, java options of upstream's wrapper, runs /opt/apktool/apktool.jar; REA_APKTOOL_COMMAND points here | Changing Apktool JVM options or the Apktool pin |
 | `blutter.sh` | blutter launcher (`/usr/local/bin/blutter`): creates the ~/.cache/blutter subdirs the /opt/blutter symlinks target, runs blutter.py with the cli-tools Python | Changing the blutter cache layout, a blutter first-run failure |
-| `il2cppdumper.sh` | Il2CppDumper launcher (`/usr/local/bin/il2cppdumper`): runs the net7 DLL on .NET 10 with DOTNET_ROLL_FORWARD=Major | Changing the .NET roll-forward, Il2CppDumper failures |

```

**Documentation:**

```diff
--- a/resources/snippets/android/CLAUDE.md
+++ b/resources/snippets/android/CLAUDE.md
@@ -8,2 +8,2 @@
 | `apktool.sh` | Apktool launcher (`/usr/local/bin/apktool`): -J passthrough, java options of upstream's wrapper, runs /opt/apktool/apktool.jar; REA_APKTOOL_COMMAND points here | Changing Apktool JVM options or the Apktool pin |
-| `blutter.sh` | blutter launcher (`/usr/local/bin/blutter`): creates the ~/.cache/blutter subdirs the /opt/blutter symlinks target, runs blutter.py with the cli-tools Python | Changing the blutter cache layout, a blutter first-run failure |
+| `blutter.sh` | blutter launcher (`/usr/local/bin/blutter`): creates the ~/.cache/blutter subdirs the /opt/blutter symlinks target, runs blutter.py with the cli-tools Python; Dart SDK builds land in the cache, not the image | Changing the blutter cache layout, a blutter first-run failure |

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip.

**CC-M-004-012** (resources/tools/android-notes.md) - implements CI-M-004-012

**Code:**

```diff
--- a/resources/tools/android-notes.md
+++ b/resources/tools/android-notes.md
@@ -40,9 +40,8 @@
 minutes (network needed); the cache lives in .claudeproject/blutter.
 
-**Unity.** `cpp2il --game-path <dir>`;
-`il2cppdumper <libil2cpp.so> <global-metadata.dat> <outdir>` runs on .NET 10
-roll-forward.
+**Unity.** `cpp2il --game-path <dir>`. Il2CppDumper is not shipped: its net7
+build fails under .NET 10 roll-forward; Cpp2IL only.
 
 **React Native.** `hbc-decompiler index.android.bundle out.js`.

```

**Documentation:**

```diff
--- a/resources/tools/android-notes.md
+++ b/resources/tools/android-notes.md
@@ -40,9 +40,12 @@
 minutes (network needed); the cache lives in .claudeproject/blutter.
 
-**Unity.** `cpp2il --game-path <dir>`;
-`il2cppdumper <libil2cpp.so> <global-metadata.dat> <outdir>` runs on .NET 10
-roll-forward.
+**Unity.** `cpp2il --game-path <dir>`;
+`il2cppdumper <libil2cpp.so> <global-metadata.dat> <outdir>`. Il2CppDumper is a
+net7 build; Ubuntu 26.04 apt ships only .NET 10, so the wrapper sets
+`DOTNET_ROLL_FORWARD=Major` to start it. Its config.json has
+`RequireAnyKey=false`; with true it waits for a keypress on stdin, which blocks
+a headless shell.
 
 **React Native.** `hbc-decompiler index.android.bundle out.js`.

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip.

**CC-M-004-013** (README.md) - implements CI-M-004-013

**Code:**

```diff
--- a/README.md
+++ b/README.md
@@ -36,3 +36,3 @@
-| `android` | Android app reverse engineering | Binary (apk/aab/dex/so) — no Serena project | Ghidra 12.1.4, REA MCP server (JADX, Apktool, adb, Frida, mitmdump providers), JADX, Apktool, SDK build-tools, Frida, mitmproxy, blutter, hermes-dec, Cpp2IL, Il2CppDumper |
+| `android` | Android app reverse engineering | Binary (apk/aab/dex/so) — no Serena project | Ghidra 12.1.4, REA MCP server (JADX, Apktool, adb, Frida, mitmdump providers), JADX, Apktool, SDK build-tools, Frida, mitmproxy, blutter, hermes-dec, Cpp2IL |
@@ -75,3 +75,3 @@
-> **Note:** The android variant keeps its Temurin pins as Dockerfile ARG defaults like x86 (the five ARG-default Dockerfiles are x86, snes, 68k, kicad and android; eight variants bake a JDK). Its Android pins (JADX, Apktool, SDK zips, Frida, mitmproxy, blutter, Cpp2IL, Il2CppDumper, each with a sha256 where downloaded) live in the android service args of docker-compose.yml, and a bare `docker build` on `Dockerfile.android` fails its guard. **Licensing:** the SDK zips come from dl.google.com under the Android SDK License, so `claude-env-android` images are for local use and are never pushed to a public registry. REA's Frida module is fetched by npm as a prebuilt native binding from GitHub without sha verification (pre-existing in x86/68k before its deletion, kept in android).
+> **Note:** The android variant keeps its Temurin pins as Dockerfile ARG defaults like x86 (the five ARG-default Dockerfiles are x86, snes, 68k, kicad and android; eight variants bake a JDK). Its Android pins (JADX, Apktool, SDK zips, Frida, mitmproxy, blutter, Cpp2IL, each with a sha256 where downloaded) live in the android service args of docker-compose.yml, and a bare `docker build` on `Dockerfile.android` fails its guard. **Licensing:** the SDK zips come from dl.google.com under the Android SDK License, so `claude-env-android` images are for local use and are never pushed to a public registry. REA's Frida module is fetched by npm as a prebuilt native binding from GitHub without sha verification (pre-existing in x86/68k before its deletion, kept in android). Il2CppDumper is not shipped because its net7 build fails under .NET 10 roll-forward; Cpp2IL covers Unity IL2CPP.
@@ -334,3 +334,3 @@
-**android: blutter first run, Il2CppDumper and JADX timeouts**
-blutter's first run per Dart version clones and builds the Dart SDK (network, several minutes) into `.claudeproject/blutter`; later runs reuse it. `il2cppdumper` runs the net7 release on .NET 10 through `DOTNET_ROLL_FORWARD=Major`. JADX operations have a 120 s deadline by default; `REA_JADX_OPERATION_TIMEOUT_MS` and `REA_JADX_HEAP_MIB` raise it through the registration env.
+**android: blutter first run and JADX timeouts**
+blutter's first run per Dart version clones and builds the Dart SDK (network, several minutes) into `.claudeproject/blutter`; later runs reuse it. JADX operations have a 120 s deadline by default; `REA_JADX_OPERATION_TIMEOUT_MS` and `REA_JADX_HEAP_MIB` raise it through the registration env.
@@ -360,1 +360,1 @@
-- `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools (android variant)
+- `/opt/blutter/`, `/opt/cpp2il/` — Flutter, Unity IL2CPP tools (android variant)

```

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -369,5 +369,5 @@
 - `/opt/mitmproxy/` — mitmproxy venv, separate from cli-tools (android variant)
-- `/usr/local/bin/{apktool,blutter,il2cppdumper}` — wrappers from `resources/snippets/android/`; the repo apktool wrapper stands in for upstream's script so `REA_APKTOOL_COMMAND` has a stable absolute path and the image carries no extra pinned download (android variant)
-- `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools (android variant)
+- `/usr/local/bin/{apktool,blutter,il2cppdumper}` — wrappers from `resources/snippets/android/`; the repo apktool wrapper stands in for upstream's script so `REA_APKTOOL_COMMAND` has a stable absolute path and the image carries no extra pinned download; the il2cppdumper wrapper sets `DOTNET_ROLL_FORWARD=Major` because the net7 Il2CppDumper build runs on the only runtime Ubuntu 26.04 apt ships (dotnet-runtime-10.0), and its config.json has `RequireAnyKey=false` so it never waits on stdin in a headless shell (android variant)
+- `/opt/blutter/`, `/opt/cpp2il/`, `/opt/il2cppdumper/` — Flutter, Unity IL2CPP tools; both Unity tools are shipped, Cpp2IL as a self-contained binary and Il2CppDumper on the .NET runtime (android variant)
 - `/opt/blutter/{bin,build,dartsdk,packages}` are symlinks into the persisted `~/.cache/blutter`, so Dart SDK builds survive `--rm` launches (android variant)
 - `/opt/gowin-eda/` — Gowin EDA installation (gowin variant)

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip.

**CC-M-004-014** (CLAUDE.md)

**Documentation:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -11,8 +11,8 @@
 | `Dockerfile.java-angular` | Fullstack Java + Angular variant: Java toolchain installed by the shared resources/snippets/shared/install-*.sh scripts with the x-java-toolchain pins (same as Dockerfile.java), variant-local Node 24 at /opt/node (PATH-shadows base apt Node), Angular CLI pinned via the java-angular service args in docker-compose.yml | Modifying the Angular CLI version, the Node version, the Java+Angular toolchain, or java-angular build steps |
 | `Dockerfile.gowin`        | Gowin FPGA variant: OSS toolchain + Gowin EDA for Tang Nano 4K development                     | Modifying Gowin toolchain, EDA URL, USB rules                                 |
 | `Dockerfile.arduino`      | Arduino Nano / AVR variant: apt arduino-cli + AVR toolchain + simavr; arduino:avr core pinned via the compose service arg and installed at build into /opt/arduino15 | Modifying the AVR toolchain, the core pin, or the serial access model |
-| `Dockerfile.android`      | Android RE variant: JDK/Ghidra/REA via the shared scripts (REA with keep-frida), pinned JADX/Apktool/SDK/Frida/mitmproxy/blutter/Cpp2IL/Il2CppDumper downloads from the android service args, wrappers from resources/snippets/android | Modifying the Android toolchain, bumping an android pin, the frida/REA version assertion |
-| `docker-compose.yml`      | Build orchestration: defines build args and image names for all 13 variants; shared x-java-toolchain version anchor (Java, JDT-LS and Lombok version+sha256 pins for java/java-docker/java-angular), x-ghidra-toolchain anchor (Ghidra version, date and sha256 for x86/snes/68k/android) and x-rea-toolchain anchor (REA_VERSION for x86/68k/android); java-angular-only pins (ANGULAR_CLI_VERSION, NODE_VERSION) live in its own service args, outside the anchor, arduino-only pin (ARDUINO_AVR_CORE_VERSION) likewise in its service args, kicad-only pins (FREEROUTING_VERSION, FREEROUTING_SHA256), android-only pins (JADX, Apktool, SDK, Frida, mitmproxy, blutter, Cpp2IL and Il2CppDumper versions and sha256) and snes-only pins (SNES_LOADER_REF, GHIDRA_65816_REF) in their service args | Building variants, understanding image naming convention, bumping Ghidra, REA or the SNES modules |
+| `Dockerfile.android`      | Android RE variant: JDK/Ghidra/REA via the shared scripts (REA with keep-frida), pinned JADX/Apktool/SDK/Frida/mitmproxy/blutter/Cpp2IL/Il2CppDumper downloads from the android service args, wrappers from resources/snippets/android | Modifying the Android toolchain, bumping an android pin, the frida/REA version assertion |
+| `docker-compose.yml`      | Build orchestration: defines build args and image names for all 13 variants; shared x-java-toolchain version anchor (Java, JDT-LS and Lombok version+sha256 pins for java/java-docker/java-angular), x-ghidra-toolchain anchor (Ghidra version, date and sha256 for x86/snes/68k/android) and x-rea-toolchain anchor (REA_VERSION for x86/68k/android); java-angular-only pins (ANGULAR_CLI_VERSION, NODE_VERSION) live in its own service args, outside the anchor, arduino-only pin (ARDUINO_AVR_CORE_VERSION) likewise in its service args, kicad-only pins (FREEROUTING_VERSION, FREEROUTING_SHA256), android-only pins (JADX, Apktool, SDK, Frida, mitmproxy, blutter, Cpp2IL and Il2CppDumper versions and sha256) and snes-only pins (SNES_LOADER_REF, GHIDRA_65816_REF) in their service args | Building variants, understanding image naming convention, bumping Ghidra, REA or the SNES modules |
 | `build.sh`                | Two-phase build: builds base image then all variants (or a single named variant); fails at check-tools.sh when a tool sheet and its Dockerfile disagree | Rebuilding images, changing build-time args                                    |
 | `launch.sh`               | Variant-aware launcher: accepts variant as first arg, per-variant capability functions (mounts, serial/USB devices, rootless DinD, ports, the android host-adb mapping and blutter cache), usage-and-exit on an unknown variant, passes the first-launch verdict to the container as CLAUDE_JSON_MOUNTED | Changing startup behavior, bind mount configuration                      |
 | `.gitignore`              | Excludes `.claudeproject/` (runtime state), `.ghidra-projects/` (snes), `.idea`, `.serena`, `.claude`, `.env` (the `.serena` pattern covers per-project Serena folders; Serena data lives under `.claudeproject/`) | Adding new gitignored paths                                          |

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip. Removes the Il2CppDumper wording from this file.

**CC-M-004-015** (resources/snippets/CLAUDE.md)

**Documentation:**

```diff
--- a/resources/snippets/CLAUDE.md
+++ b/resources/snippets/CLAUDE.md
@@ -8,5 +8,5 @@
 | ---------------- | -------------------------------------------------------------------------------- | --------------------------------------------------------- |
 | `README.md`      | Design rationale: why snippets are variant-scoped, shared/ deduplication strategy | Understanding directory structure and sharing model       |
 | `snes/`          | SNES analysis scripts: snes-analyze.sh, SetSnesRegisters.java                    | Modifying SNES Ghidra analysis workflow                   |
-| `android/`       | Android wrapper scripts: apktool.sh, blutter.sh, il2cppdumper.sh | Changing Apktool options, blutter cache layout, .NET roll-forward |
+| `android/`       | Android wrapper scripts installed to /usr/local/bin: apktool.sh, blutter.sh, il2cppdumper.sh | Changing Apktool options, blutter cache layout, .NET roll-forward |
 | `shared/`        | Binary analysis helpers used by snes and x86 (dis16.sh, r216.sh, dump16.sh), Java toolchain install scripts (install-jdk.sh, install-jdtls.sh, install-lombok.sh) used by every JDK-bearing variant, install-ghidra.sh (x86, snes, 68k, android) and install-rea.sh (x86, 68k, android) | Modifying disassembly helpers or the JDK/JDT-LS/Lombok/Ghidra/REA install procedures |

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip. Removes the Il2CppDumper wording from this file.

**CC-M-004-016** (resources/snippets/README.md)

**Documentation:**

```diff
--- a/resources/snippets/README.md
+++ b/resources/snippets/README.md
@@ -6,4 +6,4 @@
 
 - `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k, kicad and android; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes, 68k and android and `install-rea.sh` by x86, 68k and android; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default `/opt/java/openjdk`; `Dockerfile.snes` passes `/tmp/gradle-jdk` for its build-only JDK 21), `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version> [keep-frida]` (optional literal second argument keeps REA's frida module; android passes it). A wrong count or an empty argument (including an empty `target_dir`) prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
 - `snes/` resources are specific to the SNES analysis variant only.
-- `android/` holds launcher wrappers COPY'd to /usr/local/bin. Each exists because upstream's launcher is replaced (apktool), a persisted cache directory must exist first (blutter) or a runtime flag is required (il2cppdumper).
+- `android/` holds launcher wrappers COPY'd to /usr/local/bin. Each exists because upstream's launcher is replaced (apktool), a persisted cache directory must exist first (blutter) or a runtime setting is required (il2cppdumper: the net7 build needs `DOTNET_ROLL_FORWARD=Major` to start on Ubuntu 26.04's only .NET runtime, 10.0, and its config.json carries `RequireAnyKey=false` so a headless shell never blocks on a keypress).

```

> **Developer notes**: CONDITIONAL: apply only if R-002's fallback fires (the il2cppdumper build smoke test fails under .NET 10 roll-forward); otherwise skip. Removes the Il2CppDumper wording from this file.

### Milestone 5: Index docs and cross-variant comment lists

**Files**: CLAUDE.md, resources/CLAUDE.md, resources/tools/CLAUDE.md, resources/tools/README.md, resources/snippets/CLAUDE.md, resources/snippets/README.md, resources/snippets/shared/CLAUDE.md, resources/snippets/shared/install-jdk.sh, resources/snippets/shared/install-ghidra.sh, resources/scripts/CLAUDE.md, resources/config/CLAUDE.md, resources/config/serena_config.auto.yml, Dockerfile.x86, Dockerfile.68k, Dockerfile.snes

**Requirements**:

- All hand-maintained variant lists and caller lists include android
- Notes-file count and source map updated

**Acceptance Criteria**:

- grep -rn '12 variants\|twelve\|other ten' over CLAUDE.md README.md resources docker-compose.yml returns nothing stale
- CLAUDE.md lists android in its variant lists and has a Dockerfile.android row; resources/tools/CLAUDE.md has android.md and android-notes.md rows
- Comment-only edits in Dockerfile.x86/68k/snes and install-jdk.sh/install-ghidra.sh change no non-comment line (git diff shows only # lines)
- Work left uncommitted

**Tests**:

- doc check (default-derived): grep for stale counts/lists and git diff inspection

#### Code Intent

- **CI-M-005-001** `CLAUDE.md`: Intro 12->13 variants; Dockerfile.<variant> row: 13 variant images including android, JDK-bearing list adds android, Ghidra users x86/snes/68k/android, REA users x86/68k/android; new index row `Dockerfile.android` (Android RE variant: JDK/Ghidra/REA via shared scripts with keep-frida, pinned JADX/Apktool/SDK/Frida/mitmproxy/blutter/Cpp2IL/Il2CppDumper downloads from the android service args, wrappers from resources/snippets/android) with read-when (modifying the Android toolchain, bumping an android pin, the frida/REA assertion); docker-compose.yml row mentions android-only pins in its service args and the anchors' new user; launch.sh row mentions host-adb and blutter-cache capabilities; README row adds the android Troubleshooting entries; resources/ row notes count 7->8; Build & Run variant list adds android. (refs: DL-001)
- **CI-M-005-002** `resources/CLAUDE.md`: snippets/ row mentions android/ wrappers alongside snes/ and shared/. (refs: DL-008)
- **CI-M-005-003** `resources/tools/CLAUDE.md`: New rows `android.md` (Ghidra/REA/JADX/Apktool/SDK/Frida/mitmdump/framework-tool rows, ANDROID_HOME and ADB_HOST_SERVER, the `rea` MCP server for the android variant) and `android-notes.md` (host adb server, frida-server, mitmproxy, blutter, Unity, REA Android tools; read on demand); rea-notes.md row 'staged by x86, 68k and android'. (refs: DL-006)
- **CI-M-005-004** `resources/tools/README.md`: 'twelve independent copies' -> 'thirteen'; mirror-pointer paragraph count of variants whose sheets carry mirrored notes updated; source map gains `android-notes.md` | README.md Troubleshooting `android:` subsections, and rea-notes row reads `x86 / 68k / android:` (staged by three variants); Design decisions paragraph gains one sentence: android's REA_* provider paths are verified by a Dockerfile RUN instead of the Environment table to fit the 400-token cap (vars consumed by register_rea_mcp, not agents). (refs: DL-005, DL-006)
- **CI-M-005-005** `resources/snippets/CLAUDE.md`: New `android/` row (apktool, blutter, il2cppdumper wrappers for Dockerfile.android); shared/ row lists install-jdk/ghidra/rea users including android. (refs: DL-008)
- **CI-M-005-006** `resources/snippets/README.md`: Directory Layout: shared/ users include android (install-jdk, install-ghidra, install-rea); install-rea.sh argument contract becomes `install-rea.sh <rea_version> [keep-frida]` (optional literal flag, anything else exits 2); new bullet: `android/` holds wrappers specific to the android variant. (refs: DL-004, DL-008)
- **CI-M-005-007** `resources/snippets/shared/CLAUDE.md`: install-jdk.sh users add android; install-ghidra.sh users add android; install-rea.sh row: optional keep-frida arg (android keeps frida, x86/68k remove it), users x86, 68k, android. (refs: DL-004)
- **CI-M-005-008** `resources/snippets/shared/install-jdk.sh`: Header comment caller list: 'x86, snes, 68k, kicad and android (JDK 25 ARG defaults in each Dockerfile)'. Comment-only change. (refs: DL-001)
- **CI-M-005-009** `resources/snippets/shared/install-ghidra.sh`: Header comment caller list: Dockerfile.x86, Dockerfile.snes, Dockerfile.68k and Dockerfile.android; GHIDRA_INSTALL_DIR sentence unchanged. Comment-only change. (refs: DL-001)
- **CI-M-005-010** `resources/scripts/CLAUDE.md`: init-workspace.sh row: case table also owns REA_MCP_ENV_VARS, START_ADB_RELAY and BINARY_ANALYSIS_HINT; register_rea_mcp for x86/68k/android passes the REA_MCP_ENV_VARS names (values from image ENV) plus the compact profile; start_adb_relay (android) runs a 127.0.0.1:5037 socat relay to ADB_HOST_SERVER, warn-only. (refs: DL-003, DL-017)
- **CI-M-005-011** `resources/config/CLAUDE.md`: serena_config.auto.yml row lists android among its variants and among those that create no project (x86/snes/android). (refs: DL-001)
- **CI-M-005-012** `resources/config/serena_config.auto.yml`: Header comment: 'x86, snes and android create no Serena project'. Comment-only change. (refs: DL-001)
- **CI-M-005-013** `Dockerfile.x86`: Comment at the Ghidra/REA ARG block: anchors shared with snes (Ghidra), 68k and android (both). Comment-only change. (refs: DL-001)
- **CI-M-005-014** `Dockerfile.68k`: JDK pin-site comment lists Dockerfile.x86, Dockerfile.snes, Dockerfile.kicad and Dockerfile.android; anchor comment 'shared with x86, snes and android'. Comment-only change. (refs: DL-001)
- **CI-M-005-015** `Dockerfile.snes`: Anchor comment 'shared with x86, 68k and android'. Comment-only change. (refs: DL-001)

#### Code Changes

**CC-M-005-001** (resources/snippets/shared/install-jdk.sh) - implements CI-M-005-008

**Code:**

```diff
--- a/resources/snippets/shared/install-jdk.sh
+++ b/resources/snippets/shared/install-jdk.sh
@@ -1,7 +1,8 @@
 #!/bin/bash
 # Temurin JDK install shared by Dockerfile.java, java-docker, java-angular
 # (versions from the x-java-toolchain anchor in docker-compose.yml) and by
-# x86, snes, 68k and kicad (JDK 25 ARG defaults in each Dockerfile). snes
-# additionally installs a JDK 21 into a temporary target_dir for its Gradle
+# x86, snes, 68k, kicad and android (JDK 25 ARG defaults in each Dockerfile).
+# snes additionally installs a JDK 21 into a temporary target_dir for its Gradle
 # 8.5 build and deletes it in the same RUN. The script owns the procedure;
 # each caller owns its pins and passes them as arguments.

```

**Documentation:**

```diff
--- a/resources/snippets/shared/install-jdk.sh
+++ b/resources/snippets/shared/install-jdk.sh
@@ -5,6 +5,8 @@
 # snes additionally installs a JDK 21 into a temporary target_dir for its Gradle
 # 8.5 build and deletes it in the same RUN. The script owns the procedure;
 # each caller owns its pins and passes them as arguments.
+# Variants that run REA need the full JDK: REA compiles its Ghidra bridge
+# with javac.
 # Callers run it as `bash install-jdk.sh ...`, so the build depends neither on
 # the file mode COPY preserves nor on a chmod layer. A RUN process cannot
 # change image ENV, so each Dockerfile sets JAVA_HOME and PATH itself after

```


**CC-M-005-002** (resources/snippets/shared/install-ghidra.sh) - implements CI-M-005-009

**Code:**

```diff
--- a/resources/snippets/shared/install-ghidra.sh
+++ b/resources/snippets/shared/install-ghidra.sh
@@ -1,5 +1,6 @@
 #!/bin/bash
-# Ghidra install shared by Dockerfile.x86, Dockerfile.snes and Dockerfile.68k
-# (pins from the x-ghidra-toolchain anchor in docker-compose.yml). The script
+# Ghidra install shared by Dockerfile.x86, Dockerfile.snes, Dockerfile.68k and
+# Dockerfile.android (pins from the x-ghidra-toolchain anchor in
+# docker-compose.yml). The script
 # owns the download, checksum verification and layout; each caller passes its
 # pins as arguments, same contract as install-jdk.sh. The NSA publishes no

```

**Documentation:**

```diff
--- a/resources/snippets/shared/install-ghidra.sh
+++ b/resources/snippets/shared/install-ghidra.sh
@@ -10,6 +10,8 @@
 # Result: /opt/ghidra owned by codeuser, analyzeHeadless on PATH. A RUN
 # process cannot change image ENV, so the caller sets GHIDRA_INSTALL_DIR
 # itself (REA's Ghidra provider reads it; nothing else needs it).
+# The pin stays on the 12.1.x line REA admits; a bump outside it needs a
+# matching REA release.
 #
 # Usage: install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>
 #   e.g. install-ghidra.sh 12.1.4 20260921 ddac49f9...

```


**CC-M-005-003** (resources/config/serena_config.auto.yml) - implements CI-M-005-012

**Code:**

```diff
--- a/resources/config/serena_config.auto.yml
+++ b/resources/config/serena_config.auto.yml
@@ -1,6 +1,6 @@
 # claude-env Serena config: auto template.
 # Variants: every variant whose Dockerfile COPYs this file; the index in
-# resources/config/CLAUDE.md lists them. x86 and snes create no Serena
+# resources/config/CLAUDE.md lists them. x86, snes and android create no Serena
 # project, so no language server starts there. 68k uses this template without
 # clangd: it has no asm language server and detects no C sources.
 #

```

**Documentation:**

```diff
--- a/resources/config/serena_config.auto.yml
+++ b/resources/config/serena_config.auto.yml
@@ -1,6 +1,6 @@
 # claude-env Serena config: auto template.
 # Variants: every variant whose Dockerfile COPYs this file; the index in
 # resources/config/CLAUDE.md lists them. x86, snes and android create no Serena
-# project, so no language server starts there. 68k uses this template without
+# project (binary analysis only), so no language server starts there. 68k uses this template without
 # clangd: it has no asm language server and detects no C sources.
 #

```


**CC-M-005-004** (Dockerfile.x86) - implements CI-M-005-013

**Code:**

```diff
--- a/Dockerfile.x86
+++ b/Dockerfile.x86
@@ -11,7 +11,8 @@
 # Ghidra and REA pins come from the x-ghidra-toolchain and x-rea-toolchain
-# anchors in docker-compose.yml, shared with snes (Ghidra) and 68k (both).
+# anchors in docker-compose.yml, shared with snes (Ghidra), 68k and android
+# (both).
 # No defaults here: a bare `docker build` fails in the install scripts'
 # argument check instead of fetching an unverified or unpinned download.
 ARG GHIDRA_VERSION

```

**Documentation:**

```diff
--- a/Dockerfile.x86
+++ b/Dockerfile.x86
@@ -15,6 +15,8 @@
 # (both).
 # No defaults here: a bare `docker build` fails in the install scripts'
 # argument check instead of fetching an unverified or unpinned download.
+# The android variant runs the same install scripts; REA's keep-frida argument
+# is the only divergence, and x86 omits it so Frida stays deleted.
+# These two images are the reference for REA registration: their `rea` MCP
+# entry carries only GHIDRA_INSTALL_DIR and the compact profile, and REA's
+# node_modules/frida is absent. Rebuilding x86 and 68k and comparing
+# `claude mcp get rea` and that path is the check that shared-script edits
+# left them unchanged.
 ARG GHIDRA_VERSION
 ARG GHIDRA_DATE
 ARG GHIDRA_SHA256

```


**CC-M-005-005** (Dockerfile.68k) - implements CI-M-005-014

**Code:**

```diff
--- a/Dockerfile.68k
+++ b/Dockerfile.68k
@@ -7,7 +7,8 @@
 # JDK pins are ARG defaults, kept in step with the other ARG-default JDK pin
-# sites (Dockerfile.x86, Dockerfile.snes, Dockerfile.kicad); a JDK bump edits all of them.
+# sites (Dockerfile.x86, Dockerfile.snes, Dockerfile.kicad, Dockerfile.android);
+# a JDK bump edits all of them.
 # The JDK exists here only for Ghidra, which REA's raw-binary m68k mode drives.
@@ -17,7 +18,7 @@
 # Ghidra and REA pins come from the x-ghidra-toolchain and x-rea-toolchain
-# anchors in docker-compose.yml, shared with x86 and snes. No defaults here:
+# anchors in docker-compose.yml, shared with x86, snes and android. No defaults here:
 # a bare `docker build` fails in the install scripts' argument check instead
 # of fetching an unverified or unpinned download.

```

**Documentation:**

```diff
--- a/Dockerfile.68k
+++ b/Dockerfile.68k
@@ -21,6 +21,8 @@
 # anchors in docker-compose.yml, shared with x86, snes and android. No defaults here:
 # a bare `docker build` fails in the install scripts' argument check instead
 # of fetching an unverified or unpinned download.
+# install-rea.sh runs without keep-frida here, so REA's Frida module is
+# deleted as in x86.
+# These two images are the reference for REA registration: their `rea` MCP
+# entry carries only GHIDRA_INSTALL_DIR and the compact profile, and REA's
+# node_modules/frida is absent. Rebuilding x86 and 68k and comparing
+# `claude mcp get rea` and that path is the check that shared-script edits
+# left them unchanged.
 ARG GHIDRA_VERSION
 ARG GHIDRA_DATE
 ARG GHIDRA_SHA256

```


**CC-M-005-006** (Dockerfile.snes) - implements CI-M-005-015

**Code:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -17,3 +17,3 @@
 # Ghidra pins come from the x-ghidra-toolchain anchor in docker-compose.yml,
-# shared with x86 and 68k. No defaults here: a bare `docker build` fails in
+# shared with x86, 68k and android. No defaults here: a bare `docker build` fails in
 # the install script's argument check instead of fetching an unverified zip.

```

**Documentation:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -20,6 +20,7 @@
 # Ghidra pins come from the x-ghidra-toolchain anchor in docker-compose.yml,
 # shared with x86, 68k and android. No defaults here: a bare `docker build` fails in
 # the install script's argument check instead of fetching an unverified zip.
+# snes runs no REA, so it carries no REA or Frida pins.
 ARG GHIDRA_VERSION
 ARG GHIDRA_DATE
 ARG GHIDRA_SHA256

```


**CC-M-005-013** (CLAUDE.md) - implements CI-M-005-001

**Code:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -1,22 +1,23 @@
 # CLAUDE.md
 
-Containerized dev environment: Claude Code CLI + Serena agent on Ubuntu 26.04, with 12 domain-specific variants.
+Containerized dev environment: Claude Code CLI + Serena agent on Ubuntu 26.04, with 13 domain-specific variants.
 
 ## Index
 
 | File / Directory          | Contents (WHAT)                                                                                | Read When (WHEN)                                                              |
 | ------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
 | `Dockerfile.base`         | Shared base image: Python, Node.js, Claude Code, Serena (pinned tag via SERENA_VERSION), cli-tools, sudoers, codeuser setup, managed Claude Code settings in /etc/claude-code, the check-tools.sh guard and base tool sheet | Modifying shared infrastructure, adding base packages, changing container-wide Claude Code defaults, bumping the Serena version |
-| `Dockerfile.<variant>`    | 12 variant images: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino (each FROM claude-env-base; the JDK-bearing variants java, java-docker, java-angular, x86, snes, 68k and kicad install it through `resources/snippets/shared/install-jdk.sh`, and the three java variants also use `install-jdtls.sh` and `install-lombok.sh`; x86, snes and 68k install Ghidra through `install-ghidra.sh`, x86 and 68k install the REA MCP server through `install-rea.sh`, and snes pins and patches the 65816/SnesLoader modules, building SnesLoader on a throwaway JDK 21 that `install-jdk.sh` installs into a `target_dir` and the same RUN deletes); each stages its variant tool sheet and ends with a concat+check RUN; c, c-pico and arduino bake apt clangd for Serena | Modifying variant toolchains, changing variant-specific packages, bumping Ghidra or REA, the 65816 cspec patch |
+| `Dockerfile.<variant>`    | 13 variant images: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino, android (each FROM claude-env-base; the JDK-bearing variants java, java-docker, java-angular, x86, snes, 68k, kicad and android install it through `resources/snippets/shared/install-jdk.sh`, and the three java variants also use `install-jdtls.sh` and `install-lombok.sh`; x86, snes, 68k and android install Ghidra through `install-ghidra.sh`, x86, 68k and android install the REA MCP server through `install-rea.sh`, and snes pins and patches the 65816/SnesLoader modules, building SnesLoader on a throwaway JDK 21 that `install-jdk.sh` installs into a `target_dir` and the same RUN deletes); each stages its variant tool sheet and ends with a concat+check RUN; c, c-pico and arduino bake apt clangd for Serena | Modifying variant toolchains, changing variant-specific packages, bumping Ghidra or REA, the 65816 cspec patch |
 | `Dockerfile.java-angular` | Fullstack Java + Angular variant: Java toolchain installed by the shared resources/snippets/shared/install-*.sh scripts with the x-java-toolchain pins (same as Dockerfile.java), variant-local Node 24 at /opt/node (PATH-shadows base apt Node), Angular CLI pinned via the java-angular service args in docker-compose.yml | Modifying the Angular CLI version, the Node version, the Java+Angular toolchain, or java-angular build steps |
 | `Dockerfile.gowin`        | Gowin FPGA variant: OSS toolchain + Gowin EDA for Tang Nano 4K development                     | Modifying Gowin toolchain, EDA URL, USB rules                                 |
 | `Dockerfile.arduino`      | Arduino Nano / AVR variant: apt arduino-cli + AVR toolchain + simavr; arduino:avr core pinned via the compose service arg and installed at build into /opt/arduino15 | Modifying the AVR toolchain, the core pin, or the serial access model |
-| `docker-compose.yml`      | Build orchestration: defines build args and image names for all 12 variants; shared x-java-toolchain version anchor (Java, JDT-LS and Lombok version+sha256 pins for java/java-docker/java-angular), x-ghidra-toolchain anchor (Ghidra version, date and sha256 for x86/snes/68k) and x-rea-toolchain anchor (REA_VERSION for x86/68k); java-angular-only pins (ANGULAR_CLI_VERSION, NODE_VERSION) live in its own service args, outside the anchor, arduino-only pin (ARDUINO_AVR_CORE_VERSION) likewise in its service args, kicad-only pins (FREEROUTING_VERSION, FREEROUTING_SHA256) and snes-only pins (SNES_LOADER_REF, GHIDRA_65816_REF) in their service args | Building variants, understanding image naming convention, bumping Ghidra, REA or the SNES modules |
+| `Dockerfile.android`      | Android RE variant: JDK/Ghidra/REA via the shared scripts (REA with keep-frida), pinned JADX/Apktool/SDK/Frida/mitmproxy/blutter/Cpp2IL/Il2CppDumper downloads from the android service args, wrappers from resources/snippets/android | Modifying the Android toolchain, bumping an android pin, the frida/REA version assertion |
+| `docker-compose.yml`      | Build orchestration: defines build args and image names for all 13 variants; shared x-java-toolchain version anchor (Java, JDT-LS and Lombok version+sha256 pins for java/java-docker/java-angular), x-ghidra-toolchain anchor (Ghidra version, date and sha256 for x86/snes/68k/android) and x-rea-toolchain anchor (REA_VERSION for x86/68k/android); java-angular-only pins (ANGULAR_CLI_VERSION, NODE_VERSION) live in its own service args, outside the anchor, arduino-only pin (ARDUINO_AVR_CORE_VERSION) likewise in its service args, kicad-only pins (FREEROUTING_VERSION, FREEROUTING_SHA256), android-only pins (JADX, Apktool, SDK, Frida, mitmproxy, blutter, Cpp2IL and Il2CppDumper versions and sha256) and snes-only pins (SNES_LOADER_REF, GHIDRA_65816_REF) in their service args | Building variants, understanding image naming convention, bumping Ghidra, REA or the SNES modules |
 | `build.sh`                | Two-phase build: builds base image then all variants (or a single named variant); fails at check-tools.sh when a tool sheet and its Dockerfile disagree | Rebuilding images, changing build-time args                                    |
-| `launch.sh`               | Variant-aware launcher: accepts variant as first arg, per-variant capability functions (mounts, serial/USB devices, rootless DinD, ports), usage-and-exit on an unknown variant, passes the first-launch verdict to the container as CLAUDE_JSON_MOUNTED | Changing startup behavior, bind mount configuration                      |
+| `launch.sh`               | Variant-aware launcher: accepts variant as first arg, per-variant capability functions (mounts, serial/USB devices, rootless DinD, ports, the android host-adb mapping and blutter cache), usage-and-exit on an unknown variant, passes the first-launch verdict to the container as CLAUDE_JSON_MOUNTED | Changing startup behavior, bind mount configuration                      |
 | `.gitignore`              | Excludes `.claudeproject/` (runtime state), `.ghidra-projects/` (snes), `.idea`, `.serena`, `.claude`, `.env` (the `.serena` pattern covers per-project Serena folders; Serena data lives under `.claudeproject/`) | Adding new gitignored paths                                          |
-| `README.md`               | Architecture, design decisions, persistence model, authentication, variant reference           | Understanding architecture, design decisions, component relationships; editing the java-docker/gowin/kicad/arduino/x86-68k (REA) Troubleshooting entries or the java-angular launch caveats (mirrored in resources/tools notes) |
-| `resources/`              | Config templates, shell scripts, variant-specific snippets and shared install scripts under snippets/shared, host-side udev rules, and `tools/` sheets and notes files baked into the image (seven notes files mirror prose in README.md or resources/snippets/snes; edit both) | Modifying Serena config, init sequence, variant Dockerfile resources, or USB device rules |
+| `README.md`               | Architecture, design decisions, persistence model, authentication, variant reference           | Understanding architecture, design decisions, component relationships; editing the java-docker/gowin/kicad/arduino/x86-68k-android (REA, host adb) Troubleshooting entries or the java-angular launch caveats (mirrored in resources/tools notes) |
+| `resources/`              | Config templates, shell scripts, variant-specific snippets and shared install scripts under snippets/shared, host-side udev rules, and `tools/` sheets and notes files baked into the image (eight notes files mirror prose in README.md or resources/snippets/snes; edit both) | Modifying Serena config, init sequence, variant Dockerfile resources, or USB device rules |
 
 ## Build & Run
 
@@ -31,6 +32,6 @@
 ./launch.sh <variant> /path/to/your/project [tag]
 ```
 
-Available variants: `java`, `c`, `c-pico`, `x86`, `snes`, `68k`, `image-dev`, `java-docker`, `java-angular`, `gowin`, `kicad`, `arduino`
+Available variants: `java`, `c`, `c-pico`, `x86`, `snes`, `68k`, `image-dev`, `java-docker`, `java-angular`, `gowin`, `kicad`, `arduino`, `android`
 
 Inside the container, `claude` starts a session with Serena pre-registered as an MCP tool. The Serena web dashboard is available at `http://localhost:24282/dashboard/`.

```

**Documentation:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -35,3 +35,5 @@
 Available variants: `java`, `c`, `c-pico`, `x86`, `snes`, `68k`, `image-dev`, `java-docker`, `java-angular`, `gowin`, `kicad`, `arduino`, `android`
 
 Inside the container, `claude` starts a session with Serena pre-registered as an MCP tool. The Serena web dashboard is available at `http://localhost:24282/dashboard/`.
+
+The android variant reaches devices through the host adb server: start it with `-L tcp:<docker0-ip>:5037` before a dynamic session (README android Troubleshooting).

```


**CC-M-005-014** (resources/CLAUDE.md) - implements CI-M-005-002

**Code:**

```diff
--- a/resources/CLAUDE.md
+++ b/resources/CLAUDE.md
@@ -8,6 +8,6 @@
 | ------------ | ------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
 | `config/`    | Variant Serena configs (java/cpp/auto) and shell aliases                                           | Changing Serena behavior, dashboard address, modifying shell aliases                       |
 | `scripts/`   | Container ENTRYPOINTs (variant-aware), build-time guards, runtime helpers, KiCad autoroute tools              | Debugging container startup, changing init sequence                       |
-| `snippets/`  | Variant-specific Dockerfile resources (snes/) and scripts shared by several variant Dockerfiles (shared/: binary helpers, Java/Ghidra/REA install scripts)                        | Adding variant-specific resources, changing Dockerfile COPY paths for variants             |
+| `snippets/`  | Variant-specific Dockerfile resources (snes/, android/ wrappers) and scripts shared by several variant Dockerfiles (shared/: binary helpers, Java/Ghidra/REA install scripts)                        | Adding variant-specific resources, changing Dockerfile COPY paths for variants             |
 | `tools/`     | Per-variant tool sheets (base.md + <variant>.md) and notes files that are concatenated into the image and imported into every Claude Code session as ~/.claude/claude-env.md; format contract in tools/README.md | Adding or removing a tool or env var in any Dockerfile, changing what agents know about the container, a build failing at check-tools.sh |
 | `udev/`      | Host-side udev rules for USB hardware access (Tang Nano 4K VID:PID pairs)                              | Modifying USB device permissions, adding support for new Tang Nano board revisions         |

```

**Documentation:**

```diff
--- a/resources/CLAUDE.md
+++ b/resources/CLAUDE.md
@@ -8,6 +8,6 @@
 | ------------ | ------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
 | `config/`    | Variant Serena configs (java/cpp/auto) and shell aliases                                           | Changing Serena behavior, dashboard address, modifying shell aliases                       |
 | `scripts/`   | Container ENTRYPOINTs (variant-aware), build-time guards, runtime helpers, KiCad autoroute tools              | Debugging container startup, changing init sequence                       |
-| `snippets/`  | Variant-specific Dockerfile resources (snes/, android/ wrappers) and scripts shared by several variant Dockerfiles (shared/: binary helpers, Java/Ghidra/REA install scripts)                        | Adding variant-specific resources, changing Dockerfile COPY paths for variants             |
+| `snippets/`  | Variant-specific Dockerfile resources (snes/; android/ Apktool and blutter wrappers) and scripts shared by several variant Dockerfiles (shared/: binary helpers, Java/Ghidra/REA install scripts)                        | Adding variant-specific resources, changing Dockerfile COPY paths for variants             |
 | `tools/`     | Per-variant tool sheets (base.md + <variant>.md) and notes files that are concatenated into the image and imported into every Claude Code session as ~/.claude/claude-env.md; format contract in tools/README.md | Adding or removing a tool or env var in any Dockerfile, changing what agents know about the container, a build failing at check-tools.sh |
 | `udev/`      | Host-side udev rules for USB hardware access (Tang Nano 4K VID:PID pairs)                              | Modifying USB device permissions, adding support for new Tang Nano board revisions         |

```


**CC-M-005-015** (resources/tools/CLAUDE.md) - implements CI-M-005-003

**Code:**

```diff
--- a/resources/tools/CLAUDE.md
+++ b/resources/tools/CLAUDE.md
@@ -20,11 +20,13 @@
 | `gowin.md` | Yosys/nextpnr/Apicula/openFPGALoader rows | Changing the gowin toolchain |
 | `kicad.md` | kicad-cli/freeroute rows plus the kicad MCP server | Changing the kicad toolchain |
 | `arduino.md` | arduino-cli/avr-gcc/avrdude/simavr/clangd rows plus ARDUINO_DIRECTORIES_* variables for the arduino variant | Changing the arduino toolchain |
+| `android.md` | Ghidra/REA/JADX/Apktool/SDK/Frida/mitmdump/blutter/Cpp2IL rows, GHIDRA/ANDROID/ADB_HOST_SERVER variables and the `rea` MCP server for the android variant | Changing the android toolchain |
 | `image-dev.md` | `docker` rows for the image-dev variant | Changing the image-dev toolchain |
 | `java-docker-notes.md` | Quarkus/Testcontainers/memory detail (read on demand) | Debugging java-docker container-died errors, dev mode connectivity |
 | `java-angular-notes.md` | Dev server/proxy/test-runner detail (read on demand) | Setting up the Angular dev server, proxying /api, scaffolding a major |
 | `snes-notes.md` | snes-analyze pipeline and Ghidra script detail (read on demand) | Analyzing a ROM, re-seeding vectors, exporting disassembly |
-| `rea-notes.md` | REA admission rules (COM, raw m68k), first-query deadline, doctor commands, re-registration and skill placement (read on demand; staged by x86 and 68k) | Opening a headerless or COM target with REA, a REA timeout, `rea` missing from /mcp |
+| `rea-notes.md` | REA admission rules (COM, raw m68k), first-query deadline, doctor commands, re-registration and skill placement (read on demand; staged by x86, 68k and android) | Opening a headerless or COM target with REA, a REA timeout, `rea` missing from /mcp |
 | `gowin-notes.md` | OSS vs Gowin EDA flow, USB/JTAG detail (read on demand) | Choosing a synthesis flow, flashing, debugging USB access |
 | `kicad-notes.md` | Autoroute pipeline, MCP backend detail (read on demand) | Autorouting, scripting pcbnew, fixing a missing pcbnew module |
 | `arduino-notes.md` | FQBN/bootloader, serial, compile-database and simavr recipes (read on demand) | Uploading to a Nano, a sync error, an .ino sketch Serena does not index, running firmware without a board |
+| `android-notes.md` | Host adb server and relay, frida-server, mitmproxy, blutter, Unity and REA Android tool detail (read on demand; mirrors README android Troubleshooting) | Connecting a device, capturing traffic, running blutter or Cpp2IL |

```

**Documentation:**

```diff
--- a/resources/tools/CLAUDE.md
+++ b/resources/tools/CLAUDE.md
@@ -20,7 +20,7 @@
 | `gowin.md` | Yosys/nextpnr/Apicula/openFPGALoader rows | Changing the gowin toolchain |
 | `kicad.md` | kicad-cli/freeroute rows plus the kicad MCP server | Changing the kicad toolchain |
 | `arduino.md` | arduino-cli/avr-gcc/avrdude/simavr/clangd rows plus ARDUINO_DIRECTORIES_* variables for the arduino variant | Changing the arduino toolchain |
-| `android.md` | Ghidra/REA/JADX/Apktool/SDK/Frida/mitmdump/blutter/Cpp2IL rows, GHIDRA/ANDROID/ADB_HOST_SERVER variables and the `rea` MCP server for the android variant | Changing the android toolchain |
+| `android.md` | Ghidra/REA/JADX/Apktool/SDK/Frida/mitmdump/blutter/Cpp2IL rows, GHIDRA/ANDROID/ADB_HOST_SERVER variables and the `rea` MCP server for the android variant; two-column Tools table to fit the token cap | Changing the android toolchain |
 | `image-dev.md` | `docker` rows for the image-dev variant | Changing the image-dev toolchain |
 | `java-docker-notes.md` | Quarkus/Testcontainers/memory detail (read on demand) | Debugging java-docker container-died errors, dev mode connectivity |
 | `java-angular-notes.md` | Dev server/proxy/test-runner detail (read on demand) | Setting up the Angular dev server, proxying /api, scaffolding a major |

```


**CC-M-005-016** (resources/tools/README.md) - implements CI-M-005-004

**Code:**

```diff
--- a/resources/tools/README.md
+++ b/resources/tools/README.md
@@ -58,7 +58,7 @@
 Ownership split: claude-env owns sheet content, claude-config owns only
 the import hook line -- claude-config is also used on plain hosts and must
 stay mergeable with upstream. Two-layer concat: `base.md` plus one
-`<variant>.md` avoids twelve independent copies of the shared toolchain.
+`<variant>.md` avoids thirteen independent copies of the shared toolchain.
 `check-tools.sh` has no skip flag: a mismatch always means either the
 Dockerfile dropped a tool or the sheet names a phantom, and the fix is a
 one-line edit either way. It also stays in the final image so it doubles
@@ -73,7 +73,7 @@
 
 A visible mirror pointer (each notes file names its source; each mirrored
 source location names the notes file) is the cheapest edit-time guard for
-prose that is not machine-checked: six variants' sheets are imported into
+prose that is not machine-checked: seven variants' sheets are imported into
 every session while their source directories (README.md, resources/snippets)
 are not, so an editor of either side needs a pointer to the other to keep
 them in sync.

```

**Documentation:**

```diff
--- a/resources/tools/README.md
+++ b/resources/tools/README.md
@@ -78,6 +78,10 @@
 are not, so an editor of either side needs a pointer to the other to keep
 them in sync.
 
+`android-notes.md` is a member of the mirrored set; its README counterparts are the `android:` Troubleshooting subsections.
+
+`android.md` uses a two-column Tools table with clustered multi-name rows: the format contract only requires backticked names in the first cell, and a third column pushes the sheet past the 400-token cap (800 combined with `base.md`) while two columns fit.
+
 ## Why delivery works this way
 
 The sheet is delivered by an `@claude-env.md` import in claude-config's

```


**CC-M-005-017** (resources/snippets/CLAUDE.md) - implements CI-M-005-005

**Code:**

```diff
--- a/resources/snippets/CLAUDE.md
+++ b/resources/snippets/CLAUDE.md
@@ -8,4 +8,5 @@
 | ---------------- | -------------------------------------------------------------------------------- | --------------------------------------------------------- |
 | `README.md`      | Design rationale: why snippets are variant-scoped, shared/ deduplication strategy | Understanding directory structure and sharing model       |
 | `snes/`          | SNES analysis scripts: snes-analyze.sh, SetSnesRegisters.java                    | Modifying SNES Ghidra analysis workflow                   |
-| `shared/`        | Binary analysis helpers used by snes and x86 (dis16.sh, r216.sh, dump16.sh), Java toolchain install scripts (install-jdk.sh, install-jdtls.sh, install-lombok.sh) used by every JDK-bearing variant, install-ghidra.sh (x86, snes, 68k) and install-rea.sh (x86, 68k) | Modifying disassembly helpers or the JDK/JDT-LS/Lombok/Ghidra/REA install procedures |
+| `android/`       | Android wrapper scripts: apktool.sh, blutter.sh, il2cppdumper.sh | Changing Apktool options, blutter cache layout, .NET roll-forward |
+| `shared/`        | Binary analysis helpers used by snes and x86 (dis16.sh, r216.sh, dump16.sh), Java toolchain install scripts (install-jdk.sh, install-jdtls.sh, install-lombok.sh) used by every JDK-bearing variant, install-ghidra.sh (x86, snes, 68k, android) and install-rea.sh (x86, 68k, android) | Modifying disassembly helpers or the JDK/JDT-LS/Lombok/Ghidra/REA install procedures |

```

**Documentation:**

```diff
--- a/resources/snippets/CLAUDE.md
+++ b/resources/snippets/CLAUDE.md
@@ -8,5 +8,5 @@
 | ---------------- | -------------------------------------------------------------------------------- | --------------------------------------------------------- |
 | `README.md`      | Design rationale: why snippets are variant-scoped, shared/ deduplication strategy | Understanding directory structure and sharing model       |
 | `snes/`          | SNES analysis scripts: snes-analyze.sh, SetSnesRegisters.java                    | Modifying SNES Ghidra analysis workflow                   |
-| `android/`       | Android wrapper scripts: apktool.sh, blutter.sh, il2cppdumper.sh | Changing Apktool options, blutter cache layout, .NET roll-forward |
+| `android/`       | Android wrapper scripts installed to /usr/local/bin: apktool.sh, blutter.sh, il2cppdumper.sh | Changing Apktool options, blutter cache layout, .NET roll-forward |
 | `shared/`        | Binary analysis helpers used by snes and x86 (dis16.sh, r216.sh, dump16.sh), Java toolchain install scripts (install-jdk.sh, install-jdtls.sh, install-lombok.sh) used by every JDK-bearing variant, install-ghidra.sh (x86, snes, 68k, android) and install-rea.sh (x86, 68k, android) | Modifying disassembly helpers or the JDK/JDT-LS/Lombok/Ghidra/REA install procedures |

```


**CC-M-005-018** (resources/snippets/README.md) - implements CI-M-005-006

**Code:**

```diff
--- a/resources/snippets/README.md
+++ b/resources/snippets/README.md
@@ -4,5 +4,5 @@
 
 ## Directory Layout
 
-- `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k and kicad; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes and 68k and `install-rea.sh` by x86 and 68k; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default `/opt/java/openjdk`; `Dockerfile.snes` passes `/tmp/gradle-jdk` for its build-only JDK 21), `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version>`. A wrong count or an empty argument (including an empty `target_dir`) prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
+- `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k, kicad and android; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes, 68k and android and `install-rea.sh` by x86, 68k and android; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default `/opt/java/openjdk`; `Dockerfile.snes` passes `/tmp/gradle-jdk` for its build-only JDK 21), `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version> [keep-frida]` (optional literal second argument keeps REA's frida module; android passes it). A wrong count or an empty argument (including an empty `target_dir`) prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
 - `snes/` resources are specific to the SNES analysis variant only.

```

**Documentation:**

```diff
--- a/resources/snippets/README.md
+++ b/resources/snippets/README.md
@@ -6,3 +6,4 @@
 
 - `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k, kicad and android; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes, 68k and android and `install-rea.sh` by x86, 68k and android; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default `/opt/java/openjdk`; `Dockerfile.snes` passes `/tmp/gradle-jdk` for its build-only JDK 21), `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version> [keep-frida]` (optional literal second argument keeps REA's frida module; android passes it). A wrong count or an empty argument (including an empty `target_dir`) prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
 - `snes/` resources are specific to the SNES analysis variant only.
+- `android/` holds launcher wrappers COPY'd to /usr/local/bin. Each exists because upstream's launcher is replaced (apktool), a persisted cache directory must exist first (blutter) or a runtime flag is required (il2cppdumper).

```


**CC-M-005-019** (resources/snippets/shared/CLAUDE.md) - implements CI-M-005-007

**Code:**

```diff
--- a/resources/snippets/shared/CLAUDE.md
+++ b/resources/snippets/shared/CLAUDE.md
@@ -6,9 +6,9 @@
 
 | File                | Contents (WHAT)                                                                                                                                                                       | Read When (WHEN)                                              |
 | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
-| `install-jdk.sh`    | Temurin JDK download, sidecar checksum verification, extraction to /opt/java/openjdk (or the optional target_dir, used by snes for a build-only JDK 21) and CDS dump; args lang/version/build[/target_dir]; used by java, java-docker, java-angular, x86, snes, 68k, kicad | Bumping the JDK, changing the Adoptium URL shape              |
-| `install-ghidra.sh` | Ghidra release zip download with mandatory sha256, extraction to /opt/ghidra, analyzeHeadless symlink, codeuser ownership; args version/date/digest (x-ghidra-toolchain in docker-compose.yml); used by x86, snes, 68k | Bumping Ghidra, changing the release URL shape |
-| `install-rea.sh`    | REA (npm rea-agents) global install into /opt/rea with the optional frida module removed, /usr/local/bin/rea symlink, version and bundled-skill checks; arg version (x-rea-toolchain); used by x86, 68k | Bumping REA, a build failing at the rea version or skill check |
+| `install-jdk.sh`    | Temurin JDK download, sidecar checksum verification, extraction to /opt/java/openjdk (or the optional target_dir, used by snes for a build-only JDK 21) and CDS dump; args lang/version/build[/target_dir]; used by java, java-docker, java-angular, x86, snes, 68k, kicad, android | Bumping the JDK, changing the Adoptium URL shape              |
+| `install-ghidra.sh` | Ghidra release zip download with mandatory sha256, extraction to /opt/ghidra, analyzeHeadless symlink, codeuser ownership; args version/date/digest (x-ghidra-toolchain in docker-compose.yml); used by x86, snes, 68k, android | Bumping Ghidra, changing the release URL shape |
+| `install-rea.sh`    | REA (npm rea-agents) global install into /opt/rea with the optional frida module removed (kept when the second argument keep-frida is given), /usr/local/bin/rea symlink, version and bundled-skill checks; args version[, keep-frida] (x-rea-toolchain); used by x86, 68k (frida removed) and android (frida kept) | Bumping REA, a build failing at the rea version or skill check |
 | `install-jdtls.sh`  | JDT-LS download over https with mandatory sha256 and extraction with --no-same-owner; args version/timestamp/digest; used by java, java-docker, java-angular                                                                  | Bumping JDT-LS, rootless-DinD build failures at the jdtls tar |
 | `install-lombok.sh` | Lombok jar download with mandatory sha256; args version/digest; used by java, java-docker, java-angular                                                                               | Bumping Lombok                                                |
 | `dis16.sh`          | 16-bit x86 real-mode disassembly via ndisasm                                                                                                                                          | Modifying disassembly workflow, changing ndisasm flags        |

```

**Documentation:**

```diff
--- a/resources/snippets/shared/CLAUDE.md
+++ b/resources/snippets/shared/CLAUDE.md
@@ -16,3 +16,5 @@
 | `r216.sh`           | radare2 launcher pre-configured for 16-bit x86                                                                                                                                        | Modifying radare2 default settings for binary analysis        |
 
 The `install-*.sh` scripts take versions and digests as positional arguments and exit 2 on a missing or empty one; the pins stay in docker-compose.yml or the calling Dockerfile. Each script's header comment states which Dockerfiles call it and which compose anchor owns its pins.
+
+`install-rea.sh` keeps REA's frida module only for the android image; x86 and 68k use the default deletion.

```


**CC-M-005-020** (resources/scripts/CLAUDE.md) - implements CI-M-005-010

**Code:**

```diff
--- a/resources/scripts/CLAUDE.md
+++ b/resources/scripts/CLAUDE.md
@@ -6,7 +6,7 @@
 
 | File                | Contents (WHAT)                                                                                                                                     | Read When (WHEN)                                              |
 | ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
-| `init-workspace.sh` | ENTRYPOINT: variant-aware init via VARIANT env var; the variant case table owns LANG_GLOBS, BINARY_EXTENSIONS, SERENA_MAX_ATTEMPTS, MULTI_LANG, CREATE_GHIDRA_PROJECTS_DIR, REGISTER_KICAD_MCP and REGISTER_REA_MCP; populates bind-mounted dirs; two-tier failure policy (template copies and the first claude-config clone are fatal, Serena/MCP steps warn via `warn()`); first-launch `.claude.json` persistence armed from the `CLAUDE_JSON_MOUNTED` variable launch.sh sets; Serena indexing, MCP registration (`register_serena_mcp`: remove-then-add, `--context claude-code`; `register_rea_mcp` for x86/68k: remove-then-add `rea mcp` with GHIDRA_INSTALL_DIR and the compact schema profile, plus a per-launch copy of REA's bundled skill into ~/.claude/skills, left untracked in the claude-config checkout), `.claudeproject/.gitignore` written when missing, `relocate_serena_index_logs` moving Serena's hard-coded `<root>/.serena/logs` under `.claudeproject/serena` when no legacy `.serena/project.yml` exists; one `detect_languages` loop (first match, or collect-all under MULTI_LANG for java-angular with the angular-subsumes-typescript rule) | Debugging container startup, changing init sequence, modifying variant-specific language detection, modifying multi-language detection, changing the failure policy or the first-launch handoff |
+| `init-workspace.sh` | ENTRYPOINT: variant-aware init via VARIANT env var; the variant case table owns LANG_GLOBS, BINARY_EXTENSIONS, SERENA_MAX_ATTEMPTS, MULTI_LANG, CREATE_GHIDRA_PROJECTS_DIR, REGISTER_KICAD_MCP, REGISTER_REA_MCP, REA_MCP_ENV_VARS (names of image ENV variables passed to the rea MCP entry), START_ADB_RELAY and BINARY_ANALYSIS_HINT; populates bind-mounted dirs; two-tier failure policy (template copies and the first claude-config clone are fatal, Serena/MCP steps warn via `warn()`); first-launch `.claude.json` persistence armed from the `CLAUDE_JSON_MOUNTED` variable launch.sh sets; Serena indexing, MCP registration (`register_serena_mcp`: remove-then-add, `--context claude-code`; `register_rea_mcp` for x86/68k/android: remove-then-add `rea mcp` with the REA_MCP_ENV_VARS values and the compact schema profile, plus a per-launch copy of REA's bundled skill into ~/.claude/skills, left untracked in the claude-config checkout), `start_adb_relay` (android: loopback socat relay 127.0.0.1:5037 to ADB_HOST_SERVER, warn-only on failure), `.claudeproject/.gitignore` written when missing, `relocate_serena_index_logs` moving Serena's hard-coded `<root>/.serena/logs` under `.claudeproject/serena` when no legacy `.serena/project.yml` exists; one `detect_languages` loop (first match, or collect-all under MULTI_LANG for java-angular with the angular-subsumes-typescript rule) | Debugging container startup, changing init sequence, modifying variant-specific language detection, modifying multi-language detection, changing the failure policy or the first-launch handoff |
 | `start-dockerd.sh`  | ENTRYPOINT for the image-dev and java-docker variants; starts rootless `dockerd`, exports `DOCKER_HOST` derived from the runtime UID, polls for daemon readiness, then execs `init-workspace.sh`. Shared by both variants. | Debugging rootless Docker daemon startup, changing DinD readiness polling, modifying `DOCKER_HOST` resolution |
 | `trafilatura-ua.sh` | Build-time step in Dockerfile.base: looks up the current Chrome stable major from Google's Chrome for Testing endpoint and rewrites one line of the installed trafilatura (`DEFAULT_HEADERS["User-Agent"]` in downloads.py) plus `USER_AGENTS` in its settings.cfg, so plain `trafilatura -u`, the Python API, and feed/sitemap discovery pass UA-based bot blocks without flags. Falls back to a pinned Chrome major if the lookup fails; fails the build with a diagnostic if the target line is gone or the effective header is wrong (`TRAFILATURA_UA_PATCH=skip` overrides). `--check <venv-python>` prints the effective UA at runtime | Debugging 403s from trafilatura, a base build failing at the user-agent step, changing the UA string or version source |
 | `web-fetch.sh`      | Runtime front end for the web-fetch skill, installed to /usr/local/bin: `web-fetch.sh <url> [trafilatura flags]` walks a fallback ladder (trafilatura live, curl with the same Chrome UA piped into trafilatura, newest Internet Archive `id_` snapshot fetched with `--compressed`), drops the URL fragment, recognises Cloudflare/JavaScript challenge pages by signature, prints markdown to stdout and one `web-fetch:` status line to stderr naming the winning stage and archive snapshot date; exit 1 with reasons and the buffered trafilatura log when every stage fails. `MIN_BYTES` (default 200) sets the success threshold | Debugging a page fetch that fails or silently comes from the archive, changing the fallback order, adding a challenge-page signature, modifying the web-fetch skill |

```

**Documentation:**

```diff
--- a/resources/scripts/CLAUDE.md
+++ b/resources/scripts/CLAUDE.md
@@ -14,3 +14,5 @@
 | `freeroute.sh`      | Headless freerouting wrapper: `freeroute <input.dsn> <output.ses> [max_passes] [extra args]` runs /opt/freerouting/freerouting.jar with `-Djava.awt.headless=true` | Debugging autorouting runs, changing freerouting arguments |
 | `kicad-autoroute.sh` | One-command board autoroute: `kicad-autoroute <board.kicad_pcb> [max_passes]` exports DSN, runs freerouting, imports SES, saves `<board>-routed.kicad_pcb` beside the input; the original board is never modified | Debugging the KiCad autoroute pipeline, changing output naming |
 | `kicad_specctra.py` | pcbnew SWIG helper run with the MCP venv Python: `export <board> <out.dsn>` and `import <board> <in.ses> [out]`, since kicad-cli has no Specctra subcommand | Changing DSN export or SES import behavior |
+
+`REA_MCP_ENV_VARS` in the case table lists variable names, not values, so the registered REA env stays single-sourced in each Dockerfile's ENV.

```


**CC-M-005-021** (resources/config/CLAUDE.md) - implements CI-M-005-011

**Code:**

```diff
--- a/resources/config/CLAUDE.md
+++ b/resources/config/CLAUDE.md
@@ -8,6 +8,6 @@
 | ----------------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
 | `serena_config.java.yml`      | Serena v2 config for java, java-docker and java-angular; v2 keys only: REPL interface, dashboard on 0.0.0.0 without auto-open, /workspace trusted, ls_specific_settings.java (upstream JDTLS at /opt/jdtls, Lombok /opt/lombok/lombok.jar, 2G heap); project data placed under .claudeproject/serena (project_serena_folder_location), plus java-angular comments on the SolidLSP-managed angular LS and its subsumption/npm-install caveats | Changing dashboard, trust or interface settings for the Java variants, changing java-angular LSP behavior or polyglot project caveats |
 | `serena_config.cpp.yml`       | Serena v2 config for c, c-pico and arduino; auto keys plus ls_specific_settings.cpp.ls_path /usr/bin/clangd (apt clangd); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing the C/C++ language-server path for the C variants               |
-| `serena_config.auto.yml`      | Serena v2 config for every other variant (68k, gowin, kicad, image-dev, x86, snes; x86/snes create no project); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing dashboard, trust or interface settings for the remaining variants |
+| `serena_config.auto.yml`      | Serena v2 config for every other variant (68k, gowin, kicad, image-dev, x86, snes, android; x86/snes/android create no project); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing dashboard, trust or interface settings for the remaining variants |
 | `.bash_aliases`               | Shell alias: runs Claude Code with `--dangerously-skip-permissions`                                     | Modifying default Claude CLI flags, understanding container shell setup  |
 | `managed-settings.json`       | Claude Code managed settings baked into `/etc/claude-code/` by Dockerfile.base: disables the Artifact tool (`enableArtifact: false` + `permissions.deny: ["Artifact"]`), denies WebFetch (`permissions.deny: ["WebFetch"]`, trafilatura in the cli-tools venv is the replacement) and the session-URL commit trailer (`attribution.sessionUrl: false`); outranks the persisted user settings.json | Adding container-wide Claude Code defaults that must survive the per-project `.claudeproject/.claude` mount and `/config` toggles |

```

**Documentation:**

```diff
--- a/resources/config/CLAUDE.md
+++ b/resources/config/CLAUDE.md
@@ -8,6 +8,6 @@
 | ----------------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
 | `serena_config.java.yml`      | Serena v2 config for java, java-docker and java-angular; v2 keys only: REPL interface, dashboard on 0.0.0.0 without auto-open, /workspace trusted, ls_specific_settings.java (upstream JDTLS at /opt/jdtls, Lombok /opt/lombok/lombok.jar, 2G heap); project data placed under .claudeproject/serena (project_serena_folder_location), plus java-angular comments on the SolidLSP-managed angular LS and its subsumption/npm-install caveats | Changing dashboard, trust or interface settings for the Java variants, changing java-angular LSP behavior or polyglot project caveats |
 | `serena_config.cpp.yml`       | Serena v2 config for c, c-pico and arduino; auto keys plus ls_specific_settings.cpp.ls_path /usr/bin/clangd (apt clangd); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing the C/C++ language-server path for the C variants               |
-| `serena_config.auto.yml`      | Serena v2 config for every other variant (68k, gowin, kicad, image-dev, x86, snes, android; x86/snes/android create no project); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing dashboard, trust or interface settings for the remaining variants |
+| `serena_config.auto.yml`      | Serena v2 config for every other variant (68k, gowin, kicad, image-dev, x86, snes, android; x86/snes/android create no project, so no language server starts); project data placed under .claudeproject/serena (project_serena_folder_location) | Changing dashboard, trust or interface settings for the remaining variants |
 | `.bash_aliases`               | Shell alias: runs Claude Code with `--dangerously-skip-permissions`                                     | Modifying default Claude CLI flags, understanding container shell setup  |
 | `managed-settings.json`       | Claude Code managed settings baked into `/etc/claude-code/` by Dockerfile.base: disables the Artifact tool (`enableArtifact: false` + `permissions.deny: ["Artifact"]`), denies WebFetch (`permissions.deny: ["WebFetch"]`, trafilatura in the cli-tools venv is the replacement) and the session-URL commit trailer (`attribution.sessionUrl: false`); outranks the persisted user settings.json | Adding container-wide Claude Code defaults that must survive the per-project `.claudeproject/.claude` mount and `/config` toggles |

```


## Execution Waves

- W-001: M-001, M-002, M-003
- W-002: M-004
- W-003: M-005
