<!-- planner-state: state_dir=/tmp/planner-gxp7aiup plan_id=76240215-c439-4585-8db2-cc4eca13d1ee created_at=2026-10-20T19:18:46.548276 -->
# Plan

## Overview

claude-env splits its JDK-bearing variants between Temurin 21.0.10+7 (java, java-docker, java-angular, x86, snes, 68k) and 25.0.3+9 (kicad), pins Eclipse JDT-LS 1.60.0 without checksum verification, and carries stale pins for Serena (v2.0.0), java-angular Node (24.18.0), freerouting (2.2.4), KiCAD-MCP-Server (floating main) and the Pico SDK set (2.2.0). The user asked to move as many containers as possible to Java 25 and the latest JDT-LS, and to bump the other verified-compatible pins, as separately verifiable milestones.

**Approach**: Every JDK-bearing variant moves to Temurin 25.0.4.1+1 through the shared install-jdk.sh, with pins staying in their present homes (x-java-toolchain anchor for the java trio, Dockerfile ARG defaults for x86/snes/68k/kicad). JDT-LS moves to 1.63.0 with a hand-pinned sha256 in the anchor and a third install-jdtls.sh argument. snes, whose SnesLoader v0.1.0 Gradle 8.5 wrapper cannot run on JDK 25, builds the extension on a throwaway JDK 21 installed by install-jdk.sh into /tmp/gradle-jdk (new optional target_dir argument) and deleted in the same RUN. Serena v2.1.0, Node 24.22.0, freerouting 2.5.0, KiCAD-MCP-Server commit 670d2a9c (v2.8.2) and Pico SDK 2.3.1 (with the riscv32-pico-elf toolchain triple) complete the bump. Each milestone is verified by ./build.sh <tag> <variant> and docker run --rm --entrypoint bash smoke checks; docs and indexes sync last.

## Planning Context

### Decision Log

| ID | Decision | Reasoning Chain |
|---|---|---|
| DL-001 | All seven JDK-bearing variants (java, java-docker, java-angular, x86, snes, 68k, kicad) run Temurin 25.0.4.1+1: JAVA_LANG_VERSION 25, ADOPTIUM_VERSION 25.0.4.1, ADOPTIUM_BUILD 1 | User asked for Java 25 wherever possible -> Ghidra 12.1.4 declares application.java.min=21 with an empty max and its maintainer confirms build+run on Java 25 (issue #9495), REA 6.7.0 accepts any JDK inside Ghidra's range, JDT-LS needs only 21+, kicad already runs 25 for freerouting -> no variant has a hard blocker at runtime -> one JDK across seven variants removes the 21/25 split; 25.0.4.1+1 is the newest Temurin 25 respin and its sidecar resolves (HTTP 200, sha256 dbb69839...) with the unchanged install-jdk.sh URL template, so kicad moves from 25.0.3+9 to the same build |
| DL-002 | JDK pins stay where they live: the x-java-toolchain anchor for java/java-docker/java-angular, Dockerfile ARG defaults for x86, snes, 68k and kicad; no cross-variant JDK anchor | The anchor header scopes it to the three java variants and README/CLAUDE.md document that split -> a new seven-variant anchor would change bare-docker-build behavior of x86/snes/68k/kicad (ARG defaults would disappear) and is an image-architecture change the task scope excludes -> keep the split and record all four ARG-default sites in the install-jdk.sh header so a future bump finds them |
| DL-003 | snes builds SnesLoader with a throwaway Temurin 21.0.12.1+1 installed by install-jdk.sh into /tmp/gradle-jdk inside the same RUN as ./gradlew buildExtension and deleted in that RUN; the image JDK is 25 | ghidra-snes-loader v0.1.0 ships a Gradle 8.5 wrapper and Gradle runs on JDK 25 only from 9.1 -> no newer SnesLoader tag exists and Ghidra 12.1.4 buildExtension.gradle is unverified under Gradle 9 -> run only the Gradle daemon on JDK 21 (Ghidra compiler level is 21, so the extension bytecode loads on the JDK 25 runtime) -> installing through install-jdk.sh keeps the sidecar checksum procedure in one place, and same-layer deletion keeps the JDK out of the image. Version choice: 21.0.12.1+1 is the newest Temurin 21 (the old 21.0.10+7 pin was two quarterly updates stale); the build JVM executes downloaded Gradle code, so it should carry current security fixes, and a throwaway JDK has no compatibility history to preserve; like 25.0.4.1+1 it is a 4-component respin and its sidecar resolves through the unchanged URL template (HTTP 200, sha256 ce79869e1307ed8ee1e2baa86a412b1eb5b75d10a01006d788a6f968bcfaee94, verified 2026-10-20). Size, one metric per figure: the tarball is ~200 MB to download (207473347 bytes) and ~300 MB once unpacked; the download is per-build network cost, the unpacked size is what a leak into a layer would add to the image |
| DL-004 | install-jdk.sh takes an optional fourth positional argument <target_dir> (default /opt/java/openjdk); three or four non-empty arguments are accepted, anything else exits 2 | DL-003 needs a JDK outside /opt/java/openjdk -> an inline curl+sha256 in Dockerfile.snes would duplicate the URL template and checksum procedure the shared-script rule assigns to install-jdk.sh -> an optional trailing argument keeps every three-argument caller byte-identical and the exit-2 contract intact |
| DL-005 | Eclipse JDT-LS 1.63.0 milestone, timestamp 202610191322, downloaded over https and verified against a hand-pinned JDTLS_SHA256 (b1f2abe0b3cccb462cf64fb4a5587c7d09df60cf8be7748b152cbd89d018bdc4) in the x-java-toolchain anchor, passed as a third argument to install-jdtls.sh. Fallback chain if 1.63.0 misbehaves (R-009): 1.62.0 / 202610131109 / f587dafd8410633c2c2bf005e853a2bbb03cddee88933d49bfe6d9cb1cf09342, then 1.60.0 / 202606262232 / e94c303d8198f977930803582738771fd18c52c5492878410bf222b1aa81ef1d | User asked for the latest JDT-LS -> 1.63.0 (2026-10-19) is newest and fixes the Lombok flexible-constructor-bodies false error (#3930) relevant on Java 25 -> install-jdtls.sh is the only download in the java trio with no checksum, against the mandatory-checksums convention of commit 18cae0b -> Eclipse's .sha256 sidecar is same-origin, so pinning the digest beside version and timestamp (Lombok precedent) also makes an upstream re-publish fail the build and makes the digest reviewable in the compose diff; plain http (301 redirect) becomes https. Fallback order: 1.63.0 is one day old, so a regression is plausible -> 1.62.0 is first fallback because it is the newest prior milestone, already compiles Java 25 sources, and lies on the same JDK 21+ runtime floor, so a revert changes only three anchor values -> 1.60.0 is the second fallback because it is the last version this repo has built and run under Serena (current anchor), so it is known-good on the image layout but predates two milestones of fixes. Both fallback triples (version, timestamp, digest) were read from download.eclipse.org milestones/<ver>/ listings and .sha256 sidecars on 2026-10-20 so a revert needs no lookup; the developer re-confirms the digest with sha256sum of the tarball when applying one |
| DL-006 | Lombok 1.18.48, Ghidra 12.1.4, REA 6.7.0, arduino:avr 1.8.8, apt Maven 3.9.12 and the Gowin EDA URL stay unchanged | Each is already the latest release (Lombok, Ghidra, REA, arduino core) or has no verifiable upgrade (Gowin CDN 403/404) or no GA successor (Maven 4 rc) -> changing them adds risk with no gain -> apt Maven on JDK 25 prints four cosmetic sun.misc.Unsafe warnings from its bundled guava, which the java sheets document instead of suppressing |
| DL-007 | Serena SERENA_VERSION v2.1.0 with no serena_config.*.yml change; the init-workspace.sh indexing-log provenance comment cites v2.1.0 | v2.1.0 eclipse_jdtls.py is byte-identical to v2.0.0 and its only breaking change renames the REPL tool parameter session_id to session -> grep finds no session_id in resources/ or claude-config -> no config or script change; cli.py at v2.1.0 still hard-codes <root>/.serena/logs/indexing.txt, so relocate_serena_index_logs stays and its comment names the newer verified version |
| DL-008 | java-angular NODE_VERSION 24.22.0; ANGULAR_CLI_VERSION stays the major "22" | 24.22.0 is the newest v24 LTS and lies inside Angular 22's ^24.15.0 range -> the Dockerfile fetches SHASUMS256.txt per release, so the bump is one compose value -> the CLI pin is a deliberate major pin (DL-004 of the angular plan) that already resolves 22.2.3 at build, so changing it to a full version would alter that design for no gain |
| DL-009 | kicad: freerouting 2.5.0 (sha256 f6f51bb02245e8e717f9359bd260cc9c5c0b1bc0acc8b7cb2cd5b8ffeb5de3c7, 64599107 bytes, re-verified 2026-10-20) in the compose kicad args; KICAD_MCP_REF ARG default in Dockerfile.kicad pinned to commit 670d2a9c48e1588f2e07edaf656b5e301fc55a50 (tag v2.8.2) | freerouting 2.5.0 is class 69 (Java 25) and its documented CLI keeps -de/-do/-mp that freeroute.sh and the MCP's freerouting.py pass -> only version, digest and provenance change -> KICAD_MCP_REF=main floats so two builds can differ silently; the annotated tag v2.8.2 peels to 670d2a9c, and a commit sha is immutable where a tag is not -> keeping the pin as a Dockerfile ARG default (its present home) leaves docker-compose.yml with only a comment change for the MCP, and v2.8.2 still exposes dist/index.js via tsc, requirements.txt and the FREEROUTING_JAR env override the image relies on |
| DL-010 | c-pico: PICO_SDK_TAG 2.3.1, PICOTOOL_TAG 2.3.1, OPENOCD_TAG sdk-2.3.0, RISCV_TOOLCHAIN_RELEASE v2.3.1-0, RISCV_TOOLCHAIN_ASSET riscv-toolchain-16-x86_64-lin.tar.gz; the RISC-V gcc guard and tool-sheet row name riscv32-pico-elf-gcc | pico-sdk/picotool 2.3.1 are newest and raspberrypi/openocd has no sdk-2.3.1 tag (sdk-2.3.0 is newest) -> the toolchain-16 tarball was listed: it ships bin/riscv32-pico-elf-gcc and no riscv32-unknown-elf-gcc -> the Dockerfile guard and the check-tools.sh row would otherwise fail the build -> pico-sdk 2.3.1 pico_riscv_gcc.cmake lists riscv32-pico-elf first in PICO_DEFAULT_GCC_TRIPLE, so PICO_RISCV_TOOLCHAIN_PATH needs no change |
| DL-011 | Milestones split by variant group with docker-compose.yml, install-jdk.sh and install-jdtls.sh in the java-trio milestone; verification per milestone is ./build.sh <tag> <variant> with a milestone-specific tag plus docker run --rm --entrypoint bash smoke checks | The planner allows each file in one milestone and the java Dockerfiles, compose anchor and install-jdtls.sh argument count must change atomically or the java builds fail -> compose therefore carries the kicad and Node pin values too; those are inert until their own milestones build them, and the unchanged Dockerfile.kicad already runs freerouting 2.5.0 on its JDK 25.0.3 -> the repo has no unit test suite, so image builds and in-image commands (memory claude-env-image-acceptance-pitfalls: --entrypoint bash) are the test layer; distinct tags keep parallel milestones from overwriting each other's images |
| DL-012 | Waves: W-001 = M-001 alone; W-002 = M-002, M-003, M-004, M-006 in parallel; W-003 = M-005 alone; W-004 = M-007. Each wave starts only after the previous wave's edits are complete and its acceptance builds passed | All milestones share one working tree and every ./build.sh invocation rebuilds claude-env-base from Dockerfile.base and COPYs resources/snippets/shared into variant builds -> a build reads whatever is on disk at that moment, so a milestone whose acceptance build reads a file another milestone is still editing can observe a half-edited tree; distinct image tags (DL-011) prevent tag overwrites but not this race -> file dependencies: M-002 (x86/68k) and M-003 (snes) build through install-jdk.sh, which M-001 rewrites, and M-003 needs M-001's new target_dir argument; M-004 (kicad) needs M-001's kicad compose args (freerouting 2.5.0); M-005 builds the java variant whose Dockerfile.java, x-java-toolchain anchor and install-jdtls.sh M-001 changes atomically (new JDTLS_SHA256 arg) -> so M-001 runs alone first -> M-002, M-003, M-004, M-006 each edit only their own Dockerfile (plus c-pico.md for M-006) and read only files M-001 has finished, so they can run in parallel -> M-005 edits Dockerfile.base, which every variant build reads, so it runs alone after W-002 has finished building -> M-007 documents the final pins of all milestones (incl. Serena) and runs a repo-wide stale-pin grep, so it runs last |
| DL-013 | M-003 leak check compares the size of the SnesLoader/gradlew RUN layer between a baseline image claude-env-snes:m003base (built with ./build.sh m003base snes from the tree after W-001, before Dockerfile.snes is edited) and claude-env-snes:m003; the layer may grow by at most 50 MB | The JDK 21->25 swap changes the /opt/java/openjdk layer, so whole-image size against an older snes tag would mix the swap with a possible leak -> comparing only the RUN layer that runs gradlew isolates the change M-003 makes to that RUN -> the tree after W-001 still has Dockerfile.snes on its JDK 21 ARG defaults and an unchanged gradlew RUN, so building it under its own tag (m003base) yields a same-day baseline with identical Gradle caches and network inputs -> a leaked throwaway JDK adds ~300 MB unpacked (DL-003), six times the threshold, while 50 MB absorbs legitimate drift (Gradle wrapper cache contents, sleigh output, CDS files) -> the direct check `test ! -e /tmp/gradle-jdk` remains the primary assertion; the layer comparison catches a JDK copied to an unexpected path |
| DL-014 | resources/tools/kicad.md, resources/tools/kicad-notes.md, resources/tools/CLAUDE.md, resources/config/CLAUDE.md and resources/CLAUDE.md need no edit and belong to no milestone; tool-sheet prose accuracy is enforced by an M-007 repo-wide stale-pin grep | task_spec names these files conditionally (where they name versions or describe pins) -> grep on 2026-10-20: kicad.md says 'JDK 25 for freerouting' and kicad-notes.md says 'freerouting needs Java 25' with no patch-level JDK or freerouting version, both still true after DL-001/DL-009; resources/tools/CLAUDE.md describes kicad.md by content ('kicad-cli/freeroute rows plus the kicad MCP server') with no version; resources/config/CLAUDE.md says 'Serena v2' (major only, true for v2.1.0) and DL-007 leaves serena_config.*.yml unchanged; resources/CLAUDE.md describes snippets/shared as 'Java/Ghidra/REA install scripts' with no argument counts -> editing them would add churn without correcting anything -> reading resources/scripts/check-tools.sh confirms it checks only command -v presence of Tools tokens and non-empty Environment vars, so stale version prose cannot fail a build; M-007 therefore greps README.md, CLAUDE.md, docker-compose.yml, Dockerfile.* and resources/ for every replaced pin string so no prose survives the bump |

### Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| Keep x86/snes/68k on JDK 21 | Ghidra 12.1.4 has no application.java.max and runs on 25 (issue #9495); REA accepts any JDK in Ghidra's range; staying on 21 contradicts the user's Java 25 goal with no blocker (ref: DL-001) |
| Temurin 25.0.3+9 everywhere (match kicad) | 25.0.4.1+1 is the newest 25 respin and resolves with the unchanged URL template; no reason to pin an older patch level (ref: DL-001) |
| New cross-variant x-jdk anchor for all seven JDK variants | Changes bare docker build behavior of x86/snes/68k/kicad and the documented pin layout; image-architecture change is out of scope (ref: DL-002) |
| snes: run the SnesLoader build on Gradle 9.x (override wrapper distributionUrl or download pinned Gradle) | Ghidra 12.1.4 support/buildExtension.gradle compatibility with Gradle 9 is unverified and adds a second pinned download (ref: DL-003) |
| snes: Gradle toolchains to compile with JDK 21 | The Gradle 8.5 daemon itself must run on a supported JVM (max 21), so a toolchain setting cannot avoid a JDK 21 on the build host (ref: DL-003) |
| snes: inline curl + sha256sum of JDK 21 in Dockerfile.snes | Duplicates the Adoptium URL template and sidecar procedure that the shared-script rule assigns to install-jdk.sh (ref: DL-004) |
| JDT-LS: verify against the downloaded .sha256 sidecar instead of a pinned digest | Same-origin sidecar only proves transport integrity; a pinned digest also catches a re-published tarball and is reviewable in the compose diff (Lombok precedent) (ref: DL-005) |
| JDT-LS 1.62.0 | 1.63.0 is a bug-fix milestone including the Lombok flexible-constructor-bodies false error fix (#3930) relevant on Java 25; 1.62.0 (202610131109, sha256 f587dafd...) is the first fallback and 1.60.0 (the last repo-built version) the second, per DL-005 and R-009 (ref: DL-005) |
| Replace apt Maven 3.9.12 with upstream Maven 3.9.16 tarball | Not needed for correctness; Unsafe warnings are cosmetic; deferred as an optional cleanup (ref: DL-006) |
| Maven 4 | Only 4.0.0-rc-7 exists; not GA (ref: DL-006) |
| Node 26 for java-angular | Current, not LTS (ref: DL-008) |
| Pin ANGULAR_CLI_VERSION to full 22.2.3 | The major pin is a deliberate design (global CLI delegates to project-local CLI) and already resolves 22.2.3 (ref: DL-008) |
| KICAD_MCP_REF as tag v2.8.2 or moved into compose args | Tags are mutable; a commit sha is not. Moving it to compose would change its documented home for no reproducibility gain (ref: DL-009) |
| Bump the Gowin EDA URL | Latest version unverifiable (CDN 403/404 from this host) (ref: DL-006) |
| Keep riscv32-unknown-elf-gcc guard by symlinking riscv32-pico-elf-* names | Masks the real toolchain triple; pico-sdk 2.3.1 already detects riscv32-pico-elf first (ref: DL-010) |

### Constraints

- User: move as many containers as possible to Java 25 and to the latest Eclipse JDT-LS; all steps as milestones
- x-java-toolchain in docker-compose.yml stays the single source of truth for java/java-docker/java-angular Java, JDT-LS and Lombok pins
- Every download stays checksum-verified (commit 18cae0b mandatory checksums)
- Shared install scripts own procedure and URL templates; callers own pins and pass them positionally; wrong count or empty arg exits 2
- Tool sheets in resources/tools must match the Dockerfiles or check-tools.sh fails the build
- Seven resources/tools notes files mirror README prose; any mirrored text edit happens on both sides
- Dockerfile.snes keeps the 65816.cspec type="unknown" sed patch and grep guard
- install-jdtls.sh keeps tar --no-same-owner (rootless DinD)
- In-image checks use docker run --rm --entrypoint bash <image> -c '...'; never pipe arduino-cli into grep -q
- Edits only under /workspace; never live ~/.claude
- Out of scope: Ghidra, REA, arduino core, Lombok version bumps; Node 26; Maven 4; Gowin URL; pinning curl|sh installers (claude.ai/install.sh, astral uv, get.docker.com) is a separate supply-chain gap

### Known Risks

- **Ghidra 12.1.4 analyzeHeadless or sleigh misbehaves on JDK 25 (upstream-tested only on 25.0.3+9)**: snes sleigh compile runs at build time on JDK 25; M-002/M-003 acceptance runs analyzeHeadless imports; fallback is reverting that Dockerfile's JDK ARG defaults to 21 21.0.12.1 1
- **REA's ReaGhidraBridge.java compile or doctor probe fails on JDK 25 (upstream verified on 21 only)**: M-002 acceptance runs `rea doctor --provider ghidra --json` and an MCP doctor; fallback is JDK 21 ARG defaults for x86/68k only
- **SnesLoader Gradle build picks up the image JDK 25 instead of /tmp/gradle-jdk**: JAVA_HOME=/tmp/gradle-jdk set on the gradlew command line; Gradle 8.5 fails loudly with its unsupported-JVM error if it starts on JDK 25; acceptance checks /tmp/gradle-jdk absent from the image. Fallback: additionally prefix PATH=/tmp/gradle-jdk/bin:$PATH and pass -Dorg.gradle.java.home=/tmp/gradle-jdk to gradlew in the same RUN; if the build still fails, revert Dockerfile.snes JDK ARG defaults to 21 21.0.12.1 1 and drop the throwaway install (snes alone stays on JDK 21)
- **freerouting 2.5.0 output or CLI differs from 2.2.4 in ways freeroute.sh/kicad-autoroute.sh do not handle**: Documented flags -de/-do/-mp unchanged; M-004 acceptance runs kicad-autoroute end to end; fallback restores 2.2.4 version/digest/provenance in the kicad compose args (a docker-compose.yml edit, M-001's file)
- **KiCAD-MCP-Server v2.8.2 npm build or requirements change breaks the image**: Build RUN asserts dist/index.js and import pcbnew; M-004 acceptance starts node dist/index.js. Fallback: KICAD_MCP_REF ARG default cbb59a6203997f5e916be7e0480d63fe5519134a (main HEAD 2026-10-01, 4 commits after v2.8.2; what the current unpinned main build resolves to); second fallback b97898ae36fccd0fc322e1ee7edc9369685ed01d (tag v2.8.1 peeled)
- **Pico SDK 2.3.1 / picotool 2.3.1 / openocd sdk-2.3.0 mismatch or RISC-V 16 toolchain build failures**: M-006 acceptance builds an ARM and an rp2350-riscv binary in-image; fallback is reverting the five ARG defaults and the guard/sheet name together
- **Serena v2.1.0 behavior change in JDT-LS upstream mode or MCP registration**: eclipse_jdtls.py byte-identical; M-005 acceptance indexes a one-class Java project and checks no vscode-java bundle download; fallback v2.0.0
- **Parallel milestone builds overwrite each other's images or read a half-edited shared file (install-jdk.sh, compose anchor, Dockerfile.base)**: Each milestone builds with its own tag (m001..m007, m003base); DL-012 waves serialize every shared-file edit (M-001 alone, then per-variant Dockerfile milestones, then M-005's Dockerfile.base alone). Fallback: if a wave-W-002 build still shows a cross-milestone failure, rerun that wave's acceptance builds one variant at a time after all W-002 edits are on disk
- **JDT-LS 1.63.0 (released 2026-10-19, one day before planning) misbehaves under Serena v2.1.0 or JDK 25: launcher glob or config_linux layout changed, indexing errors, or Lombok regressions**: M-001 acceptance checks the launcher jar and config_linux; M-005 acceptance indexes a Java project under Serena v2.1.0. Fallback (bump procedure): in the x-java-toolchain anchor change JDTLS_VERSION, JDTLS_TIMESTAMP and JDTLS_SHA256 together to 1.62.0 / 202610131109 / f587dafd8410633c2c2bf005e853a2bbb03cddee88933d49bfe6d9cb1cf09342, confirm the digest with curl -fsSL <tarball> | sha256sum against the .sha256 sidecar at download.eclipse.org/jdtls/milestones/1.62.0/, rebuild java; if 1.62.0 also fails, use 1.60.0 / 202606262232 / e94c303d8198f977930803582738771fd18c52c5492878410bf222b1aa81ef1d (last version built in this repo)
- **Tool sheets, README or indexes keep stale version prose (e.g. JDK 21, freerouting 2.2.4) because check-tools.sh verifies only binary presence and non-empty env vars, never version text**: Verified by reading resources/scripts/check-tools.sh (command -v and [ -n ] checks only). M-007 acceptance greps README.md, CLAUDE.md, docker-compose.yml, Dockerfile.* and resources/ for every replaced pin string. Fallback: any hit is corrected in M-007 before the plan completes; a hit in a file owned by an earlier milestone is fixed as an M-007 follow-up edit to that file with the owning milestone's decision ref

## Invisible Knowledge

### System

Pin layout: docker-compose.yml anchors (x-java-toolchain for the java trio incl. JDT-LS and Lombok digests, x-ghidra-toolchain, x-rea-toolchain) and per-service args (java-angular Node/Angular, kicad freerouting, snes module refs, arduino core) feed build args; x86, snes, 68k and kicad keep JDK pins as Dockerfile ARG defaults; Dockerfile.base owns SERENA_VERSION; Dockerfile.kicad owns KICAD_MCP_REF; Dockerfile.c-pico owns the Pico set. Shared scripts under resources/snippets/shared own URLs and verification. After this plan all seven JDK variants run Temurin 25.0.4.1+1 at /opt/java/openjdk; snes alone downloads a second JDK (21) during one RUN for the Gradle 8.5 SnesLoader build and removes it in that RUN. Temurin 25.0.4.1+1 is a 4-component out-of-band respin; the install-jdk.sh template yields tag jdk-25.0.4.1%2B1 and asset _25.0.4.1_1.

### Invariants

- Every downloaded artifact is checksum-verified before use: Temurin by sidecar, JDT-LS/Lombok/Ghidra/freerouting by pinned digests
- install-*.sh scripts exit 2 on a wrong argument count or an empty argument; install-jdk.sh accepts 3 or 4
- /opt/java/openjdk is the only JDK (javac-bearing install) in any final image and the only java on PATH; in java, java-docker and java-angular apt maven also installs openjdk-25-jre-headless under /usr/lib/jvm, which ENV PATH shadows
- Tool-sheet Tools/Environment rows name binaries and vars that exist in the image (check-tools.sh)
- kicad's JDK major is at least the class-file level of the pinned freerouting jar (v69 = Java 25); the UnsupportedClassVersionError guard enforces it
- Dockerfile.snes keeps the 65816.cspec type="unknown" patch with its grep guard

### Tradeoffs

- snes downloads two JDKs per build (the throwaway JDK 21 adds ~200 MB download per build; its ~300 MB unpacked size never reaches the image) to avoid patching SnesLoader's Gradle wrapper
- Hand-pinned JDT-LS digest adds one value per bump in exchange for detecting upstream re-publishes
- docker-compose.yml lives in the java-trio milestone, so kicad and Node pin values land with it but are only exercised by their own milestones
- apt Maven stays despite Unsafe warnings on JDK 25 and an unused openjdk-25-jre-headless dependency

## Milestones

### Milestone 1: Java trio: Temurin 25.0.4.1+1, JDT-LS 1.63.0 with pinned digest, compose pin manifest

**Files**: docker-compose.yml, resources/snippets/shared/install-jdk.sh, resources/snippets/shared/install-jdtls.sh, Dockerfile.java, Dockerfile.java-docker, Dockerfile.java-angular, resources/tools/java.md, resources/tools/java-docker.md, resources/tools/java-angular.md

**Flags**: needs-rationale

**Requirements**:

- java, java-docker and java-angular install Temurin 25.0.4.1+1 from the x-java-toolchain anchor
- JDT-LS 1.63.0 (202610191322) downloads over https and passes sha256sum -c against JDTLS_SHA256 before extraction
- install-jdk.sh accepts an optional target_dir; three-argument callers behave identically
- java-angular uses Node 24.22.0; kicad compose args carry freerouting 2.5.0 and its digest/provenance
- java sheets say Temurin JDK 25 and note cosmetic Maven Unsafe warnings

**Acceptance Criteria**:

- `./build.sh m001 java`, `./build.sh m001 java-docker`, `./build.sh m001 java-angular` each exit 0 (check-tools.sh passes)
- `docker run --rm --entrypoint bash claude-env-java:m001 -c 'java -version 2>&1'` contains 25.0.4.1+1; same for java-docker and java-angular
- `docker run --rm --entrypoint bash claude-env-java:m001 -c 'ls /opt/jdtls/plugins | grep -c org.eclipse.equinox.launcher_'` >= 1 and /opt/jdtls/config_linux exists
- Build log of the java build shows `jdtls.tar.gz: OK` from sha256sum
- Replacing JDTLS_SHA256 with 64 zeros (temporary, reverted) makes `./build.sh m001x java` fail at install-jdtls.sh
- `bash resources/snippets/shared/install-jdtls.sh 1.63.0 202610191322` (two args) and `bash resources/snippets/shared/install-jdk.sh 25 25.0.4.1 1 ''` exit 2 on the host
- `docker run --rm --entrypoint bash claude-env-java-angular:m001 -c 'node --version; ng version'` prints v24.22.0 and Angular CLI 22.x
- In claude-env-java:m001, a scratch Maven project (mvn -q archetype:generate -DarchetypeArtifactId=maven-archetype-quickstart -DarchetypeVersion=1.5 -DinteractiveMode=false, maven.compiler.release=25) runs `mvn -q package` to exit 0
- `docker compose config` renders FREEROUTING_VERSION 2.5.0 and NODE_VERSION 24.22.0

**Tests**:

- integration: image build of java, java-docker, java-angular via build.sh (check-tools.sh as built-in assertion)
- smoke: in-image java -version, JDT-LS layout, node/ng versions, Maven package on release 25
- negative: wrong JDT-LS digest and bad argument counts fail with exit 2 / build failure

#### Code Intent

- **CI-M-001-001** `docker-compose.yml::x-java-toolchain`: x-java-toolchain anchor values: JAVA_LANG_VERSION "25", ADOPTIUM_VERSION "25.0.4.1", ADOPTIUM_BUILD "1", JDTLS_VERSION "1.63.0", JDTLS_TIMESTAMP "202610191322", JDTLS_SHA256 "b1f2abe0b3cccb462cf64fb4a5587c7d09df60cf8be7748b152cbd89d018bdc4" (new key, placed after JDTLS_TIMESTAMP), LOMBOK_VERSION and LOMBOK_SHA256 unchanged. Header comment states the anchor holds Java, JDT-LS and Lombok pins and that both downloads without a trusted sidecar policy (Lombok: none published; JDT-LS: same-origin sidecar) carry hand-pinned digests next to their versions, with the bump recipe for JDT-LS: read jdt-language-server-<ver>-<ts>.tar.gz.sha256 from download.eclipse.org/jdtls/milestones/<ver>/ and confirm it with sha256sum of the tarball. (refs: DL-001, DL-005, DL-002)
- **CI-M-001-002** `docker-compose.yml::services.java-angular`: java-angular service args: NODE_VERSION "24.22.0"; ANGULAR_CLI_VERSION stays "22"; surrounding comments unchanged except any text naming 24.18. (refs: DL-008)
- **CI-M-001-003** `docker-compose.yml::services.kicad`: kicad service args: FREEROUTING_VERSION "2.5.0", FREEROUTING_SHA256 "f6f51bb02245e8e717f9359bd260cc9c5c0b1bc0acc8b7cb2cd5b8ffeb5de3c7". Provenance comment names freerouting-2.5.0.jar, 64599107 bytes, URL https://github.com/freerouting/freerouting/releases/download/v2.5.0/freerouting-2.5.0.jar, verified 2026-10-20 (developer re-runs `curl -fsSL <url> | sha256sum` and `wc -c` and records the date of that run; mismatch with the digest above stops the milestone). The KICAD_MCP_REF comment line states the MCP source is pinned to a commit (tag v2.8.2) by the KICAD_MCP_REF ARG default in Dockerfile.kicad and overridable with --build-arg. (refs: DL-009, DL-011)
- **CI-M-001-004** `resources/snippets/shared/install-jdk.sh`: Usage: install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]. Accepts exactly 3 or 4 arguments, each non-empty; otherwise prints the usage line to stderr and exits 2. TARGET_DIR defaults to /opt/java/openjdk; mkdir, tar --strip-components=1 extraction and the -Xshare:dump call use TARGET_DIR (the dump runs ${TARGET_DIR}/bin/java). URL template, sidecar download, sed rewrite and sha256sum -c are unchanged. Header comment: callers are java, java-docker, java-angular (x-java-toolchain anchor) and x86, snes, 68k, kicad (JDK 25 ARG defaults in each Dockerfile); snes additionally installs a JDK 21 into a temporary target_dir for its Gradle 8.5 build and deletes it in the same RUN; the target_dir argument exists for that throwaway install and JAVA_HOME/PATH ENV still belong to callers. Usage examples: `install-jdk.sh 25 25.0.4.1 1` and `install-jdk.sh 21 21.0.12.1 1 /tmp/gradle-jdk`. (refs: DL-004, DL-003, DL-002)
- **CI-M-001-005** `resources/snippets/shared/install-jdtls.sh`: Usage: install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>; exactly 3 non-empty arguments or usage on stderr + exit 2 (usage text says the download is always checksum-verified, matching install-ghidra.sh wording). JDTLS_URL uses https://download.eclipse.org/jdtls/milestones/<ver>/jdt-language-server-<ver>-<ts>.tar.gz. Download with curl -fsSL to jdtls.tar.gz (HTTP errors fail the build, Lombok precedent), then `echo "${JDTLS_SHA256}  jdtls.tar.gz" | sha256sum -c -` before extraction. tar -xzf with --no-same-owner into /opt/jdtls and its rootless-DinD comment are kept verbatim. Header comment: caller owns the pins including the digest (x-java-toolchain anchor) and the chown. (refs: DL-005)
- **CI-M-001-006** `Dockerfile.java`: Java toolchain block: the section comment reads 'Java 25 LTS configuration' (java-docker keeps its '-- same pins and calls as Dockerfile.java' suffix). ARG JDTLS_SHA256 declared after JDTLS_TIMESTAMP. The fail-fast guard RUN tests JDTLS_SHA256 non-empty alongside the other JDT-LS ARGs with the same error message. The install-jdtls.sh call passes "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}". No other line changes. (refs: DL-001, DL-005)
- **CI-M-001-007** `Dockerfile.java-docker`: Java toolchain block: the section comment reads 'Java 25 LTS configuration' (java-docker keeps its '-- same pins and calls as Dockerfile.java' suffix). ARG JDTLS_SHA256 declared after JDTLS_TIMESTAMP. The fail-fast guard RUN tests JDTLS_SHA256 non-empty alongside the other JDT-LS ARGs with the same error message. The install-jdtls.sh call passes "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}". No other line changes. (refs: DL-001, DL-005)
- **CI-M-001-008** `Dockerfile.java-angular`: Java toolchain block: the section comment reads 'Java 25 LTS configuration' (java-docker keeps its '-- same pins and calls as Dockerfile.java' suffix). ARG JDTLS_SHA256 declared after JDTLS_TIMESTAMP. The fail-fast guard RUN tests JDTLS_SHA256 non-empty alongside the other JDT-LS ARGs with the same error message. The install-jdtls.sh call passes "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}". No other line changes. (refs: DL-001, DL-005)
- **CI-M-001-009** `resources/tools/java.md`: The java/javac/jar Tools row reads 'Temurin JDK 25 at /opt/java/openjdk'. The Notes section gains one bullet: apt Maven on JDK 25 prints sun.misc.Unsafe deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure. Table shape stays check-tools.sh conformant (backticked first cells unchanged). (refs: DL-001, DL-006)
- **CI-M-001-010** `resources/tools/java-docker.md`: The java/javac/jar Tools row reads 'Temurin JDK 25 at /opt/java/openjdk'. The Notes section gains one bullet: apt Maven on JDK 25 prints sun.misc.Unsafe deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure. Table shape stays check-tools.sh conformant (backticked first cells unchanged). (refs: DL-001, DL-006)
- **CI-M-001-011** `resources/tools/java-angular.md`: The java/javac/jar Tools row reads 'Temurin JDK 25 at /opt/java/openjdk'. The Notes section gains one bullet: apt Maven on JDK 25 prints sun.misc.Unsafe deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure. Table shape stays check-tools.sh conformant (backticked first cells unchanged). (refs: DL-001, DL-006)

#### Code Changes

**CC-M-001-001** (docker-compose.yml) - implements CI-M-001-001

**Code:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -5,16 +5,22 @@
 # DO deep-merge maps, though, which is why build.args (a map) uses the anchor below.
 #
 # x-java-toolchain is the single source of truth for the java/java-docker/java-angular
-# Java, JDT-LS and Lombok version bumps. Maven Central publishes no .sha256 file
-# for lombok, so its digest is pinned here next to the version.
+# Java, JDT-LS and Lombok version bumps. Two downloads have no trusted checksum
+# sidecar, so their digests are pinned here by hand next to the version: Lombok
+# (Maven Central publishes none) and JDT-LS (the .sha256 file sits on the same
+# origin as the tarball). To bump JDT-LS, read
+# jdt-language-server-<ver>-<ts>.tar.gz.sha256 under
+# download.eclipse.org/jdtls/milestones/<ver>/ and confirm it against
+# `sha256sum` of the downloaded tarball.
 x-java-toolchain: &java-toolchain
-  JAVA_LANG_VERSION: "21"
-  ADOPTIUM_VERSION: "21.0.10"
-  ADOPTIUM_BUILD: "7"
-  JDTLS_VERSION: "1.60.0"
-  JDTLS_TIMESTAMP: "202606262232"
+  JAVA_LANG_VERSION: "25"
+  ADOPTIUM_VERSION: "25.0.4.1"
+  ADOPTIUM_BUILD: "1"
+  JDTLS_VERSION: "1.63.0"
+  JDTLS_TIMESTAMP: "202610191322"
+  JDTLS_SHA256: "b1f2abe0b3cccb462cf64fb4a5587c7d09df60cf8be7748b152cbd89d018bdc4"
   LOMBOK_VERSION: "1.18.48"
   LOMBOK_SHA256: "85477a4655ebb2c074a9099cfb749be454449fee564d4282610df1b85f7c508b"
 
 # x-ghidra-toolchain is the single source of truth for the Ghidra release that
 # x86, snes and 68k bake (resources/snippets/shared/install-ghidra.sh). The NSA

```

**Documentation:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -12,6 +12,13 @@
 # jdt-language-server-<ver>-<ts>.tar.gz.sha256 under
 # download.eclipse.org/jdtls/milestones/<ver>/ and confirm it against
 # `sha256sum` of the downloaded tarball.
+#
+# Temurin 25.0.4.1+1 is the newest 25 build (a 4-component respin; the download
+# URL template still resolves it). JDT-LS 1.63.0 fixes the Lombok false error on
+# flexible constructor bodies that Java 25 sources trigger. Fallback triples
+# (version / timestamp / sha256) if it misbehaves:
+#   1.62.0 / 202610131109 / f587dafd8410633c2c2bf005e853a2bbb03cddee88933d49bfe6d9cb1cf09342
+#   1.60.0 / 202606262232 / e94c303d8198f977930803582738771fd18c52c5492878410bf222b1aa81ef1d
 x-java-toolchain: &java-toolchain
   JAVA_LANG_VERSION: "25"
   ADOPTIUM_VERSION: "25.0.4.1"

```


**CC-M-001-002** (docker-compose.yml) - implements CI-M-001-002

**Code:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -142,7 +142,7 @@
         ANGULAR_CLI_VERSION: "22"
         # Full version (not major): nodejs.org tarball URLs and SHASUMS256.txt
         # are per-release. v24 LTS. Must stay inside the Angular range above.
-        NODE_VERSION: "24.18.0"
+        NODE_VERSION: "24.22.0"
         # Full-version pin means Node security patches require a manual bump
         # here; apt Node in the other ten variants tracks Ubuntu's security
         # updates automatically.

```

**Documentation:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -142,6 +142,7 @@
         ANGULAR_CLI_VERSION: "22"
         # Full version (not major): nodejs.org tarball URLs and SHASUMS256.txt
         # are per-release. v24 LTS. Must stay inside the Angular range above.
+        # 24.22.0 is the newest v24 LTS; Angular 22 accepts Node ^22.22.3 || ^24.15.0 || ^26.0.0.
         NODE_VERSION: "24.22.0"
         # Full-version pin means Node security patches require a manual bump
         # here; apt Node in the other ten variants tracks Ubuntu's security

```


**CC-M-001-003** (docker-compose.yml) - implements CI-M-001-003

**Code:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -154,21 +154,22 @@
     image: claude-env-java-angular:${BASE_TAG:-latest}
 
-  # KICAD_MCP_REF build-arg pins the MCP source commit/tag (default: main). (ref: KI-002)
+  # The KiCAD MCP source is pinned to a commit (tag v2.8.2) by the KICAD_MCP_REF
+  # ARG default in Dockerfile.kicad; override with --build-arg KICAD_MCP_REF=<sha|tag>. (ref: KI-002)
   # FREEROUTING_VERSION and FREEROUTING_SHA256 are pinned here, not in the
   # Dockerfile, so version and digest sit together and a bare docker build
   # fails the guard like the java variants. GitHub publishes no .sha256 for
   # the asset, so the digest is recorded by hand with its provenance:
-  # sha256 of freerouting-2.2.4.jar (57766203 bytes) from
-  # https://github.com/freerouting/freerouting/releases/download/v2.2.4/freerouting-2.2.4.jar,
-  # verified 2026-10-16. When bumping, run `curl -fsSL <release jar url> | sha256sum`
+  # sha256 of freerouting-2.5.0.jar (64599107 bytes) from
+  # https://github.com/freerouting/freerouting/releases/download/v2.5.0/freerouting-2.5.0.jar,
+  # verified 2026-10-20. When bumping, run `curl -fsSL <release jar url> | sha256sum`
   # and update digest, size and date together. Dockerfile.kicad has no default
   # for either value; the digest must match the jar served for the version.
   kicad:
     build:
       context: .
       dockerfile: Dockerfile.kicad
       args:
-        FREEROUTING_VERSION: "2.2.4"
-        FREEROUTING_SHA256: "f5ed374182900ccc78e473518bbb9f6b869f4a07159495f663a76f52bb10523b"
+        FREEROUTING_VERSION: "2.5.0"
+        FREEROUTING_SHA256: "f6f51bb02245e8e717f9359bd260cc9c5c0b1bc0acc8b7cb2cd5b8ffeb5de3c7"
         USER_UID: ${USER_UID:-1000}
         USER_GID: ${USER_GID:-1000}

```

**Documentation:**

```diff
--- a/docker-compose.yml
+++ b/docker-compose.yml
@@ -164,6 +164,7 @@
   # verified 2026-10-20. When bumping, run `curl -fsSL <release jar url> | sha256sum`
   # and update digest, size and date together. Dockerfile.kicad has no default
   # for either value; the digest must match the jar served for the version.
+  # 2.5.0 is class file v69 (Java 25), matching the JDK 25 Dockerfile.kicad installs.
   kicad:
     build:
       context: .

```


**CC-M-001-004** (resources/snippets/shared/install-jdk.sh) - implements CI-M-001-004

**Code:**

```diff
--- a/resources/snippets/shared/install-jdk.sh
+++ b/resources/snippets/shared/install-jdk.sh
@@ -1,25 +1,30 @@
 #!/bin/bash
 # Temurin JDK install shared by Dockerfile.java, java-docker, java-angular
-# (versions from the x-java-toolchain anchor in docker-compose.yml), x86 and
-# snes (JDK 21 ARG defaults) and kicad (JDK 25 ARG defaults). The script owns
-# the procedure; each caller owns its pins and passes them as arguments.
+# (versions from the x-java-toolchain anchor in docker-compose.yml) and by
+# x86, snes, 68k and kicad (JDK 25 ARG defaults in each Dockerfile). snes
+# additionally installs a JDK 21 into a temporary target_dir for its Gradle
+# 8.5 build and deletes it in the same RUN. The script owns the procedure;
+# each caller owns its pins and passes them as arguments.
 # Callers run it as `bash install-jdk.sh ...`, so the build depends neither on
 # the file mode COPY preserves nor on a chmod layer. A RUN process cannot
 # change image ENV, so each Dockerfile sets JAVA_HOME and PATH itself after
-# the call. The same applies to install-jdtls.sh and install-lombok.sh.
+# the call (also for the throwaway install: target_dir is only a location).
+# The same applies to install-jdtls.sh and install-lombok.sh.
 # (ref: DL-001 in plan-refactor-improvement-work-items.md, DL-002 in plan-refactor-improvement-work-items.md)
 #
-# Usage: install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build>
-#   e.g. install-jdk.sh 21 21.0.10 7
+# Usage: install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]
+#   e.g. install-jdk.sh 25 25.0.4.1 1
+#        install-jdk.sh 21 21.0.12.1 1 /tmp/gradle-jdk
 set -eux
 
-if [ $# -ne 3 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
-    echo "Usage: $0 <java_lang_version> <adoptium_version> <adoptium_build>" >&2
+if { [ $# -ne 3 ] && [ $# -ne 4 ]; } || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ] || { [ $# -eq 4 ] && [ -z "$4" ]; }; then
+    echo "Usage: $0 <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]" >&2
     exit 2
 fi
 
 JAVA_LANG_VERSION="$1"
 ADOPTIUM_VERSION="$2"
 ADOPTIUM_BUILD="$3"
+TARGET_DIR="${4:-/opt/java/openjdk}"
 
 JDK_BASE_URL="https://github.com/adoptium/temurin${JAVA_LANG_VERSION}-binaries/releases/download/jdk-${ADOPTIUM_VERSION}%2B${ADOPTIUM_BUILD}"
@@ -30,9 +35,9 @@
 curl -L -o openjdk.tar.gz "${JDK_URL}"
 sha256sum -c openjdk.tar.gz.sha256.txt
-mkdir -p /opt/java/openjdk
+mkdir -p "${TARGET_DIR}"
 # --strip-components=1 drops the archive's versioned top directory so the JDK
-# lands directly in /opt/java/openjdk, the fixed path JAVA_HOME names.
-tar -zxvf openjdk.tar.gz -C /opt/java/openjdk --strip-components=1
+# lands directly in TARGET_DIR (default /opt/java/openjdk, the path JAVA_HOME names).
+tar -zxvf openjdk.tar.gz -C "${TARGET_DIR}" --strip-components=1
 rm openjdk.tar.gz openjdk.tar.gz.sha256.txt
 
 # Class-data-sharing archive for faster JVM start; a failed dump is harmless.
@@ -41,4 +46,4 @@
 # The dump runs in the same layer as the download: it changes only when the
 # JDK does, so a separate layer would never be reused independently. The
 # cost is a re-download when only this step is edited.
-/opt/java/openjdk/bin/java -Xshare:dump 2>/dev/null || true
+"${TARGET_DIR}/bin/java" -Xshare:dump 2>/dev/null || true

```

**Documentation:**

```diff
--- a/resources/snippets/shared/install-jdk.sh
+++ b/resources/snippets/shared/install-jdk.sh
@@ -26,6 +26,7 @@
 ADOPTIUM_VERSION="$2"
 ADOPTIUM_BUILD="$3"
 TARGET_DIR="${4:-/opt/java/openjdk}"
+# Only the throwaway Gradle JDK in Dockerfile.snes passes a target_dir; every other caller takes the default.
 
 JDK_BASE_URL="https://github.com/adoptium/temurin${JAVA_LANG_VERSION}-binaries/releases/download/jdk-${ADOPTIUM_VERSION}%2B${ADOPTIUM_BUILD}"
 JDK_ASSET="OpenJDK${JAVA_LANG_VERSION}U-jdk_x64_linux_hotspot_${ADOPTIUM_VERSION}_${ADOPTIUM_BUILD}.tar.gz"

```


**CC-M-001-005** (resources/snippets/shared/install-jdtls.sh) - implements CI-M-001-005

**Code:**

```diff
--- a/resources/snippets/shared/install-jdtls.sh
+++ b/resources/snippets/shared/install-jdtls.sh
@@ -1,24 +1,28 @@
 #!/bin/bash
 # Eclipse JDT-LS install shared by Dockerfile.java, java-docker and
 # java-angular. The caller owns the version pins (x-java-toolchain anchor in
-# docker-compose.yml) and the chown to codeuser. (ref: DL-001 in plan-refactor-improvement-work-items.md)
+# docker-compose.yml, including the sha256 digest) and the chown to codeuser.
+# (ref: DL-001 in plan-refactor-improvement-work-items.md)
 #
-# Usage: install-jdtls.sh <jdtls_version> <jdtls_timestamp>
+# Usage: install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>
+# The download is always checksum-verified.
 set -eux
 
-if [ $# -ne 2 ] || [ -z "$1" ] || [ -z "$2" ]; then
-    echo "Usage: $0 <jdtls_version> <jdtls_timestamp>" >&2
+if [ $# -ne 3 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
+    echo "Usage: $0 <jdtls_version> <jdtls_timestamp> <jdtls_sha256>" >&2
     exit 2
 fi
 
 JDTLS_VERSION="$1"
 JDTLS_TIMESTAMP="$2"
-JDTLS_URL="http://download.eclipse.org/jdtls/milestones/${JDTLS_VERSION}/jdt-language-server-${JDTLS_VERSION}-${JDTLS_TIMESTAMP}.tar.gz"
+JDTLS_SHA256="$3"
+JDTLS_URL="https://download.eclipse.org/jdtls/milestones/${JDTLS_VERSION}/jdt-language-server-${JDTLS_VERSION}-${JDTLS_TIMESTAMP}.tar.gz"
 # The milestone directory carries the version; the timestamp suffix identifies
 # the build within it and cannot be derived from the version, so both are pins.
 
 mkdir -p /opt/jdtls
-wget -q -O jdtls.tar.gz "${JDTLS_URL}"
+curl -fsSL -o jdtls.tar.gz "${JDTLS_URL}"
+echo "${JDTLS_SHA256}  jdtls.tar.gz" | sha256sum -c -
 # --no-same-owner: the Eclipse tarball carries owner uids around 1001380000,
 # which a user-namespaced (rootless Docker-in-Docker) daemon cannot chown to,
 # so extraction as root fails there without it. The caller chowns /opt/jdtls

```

**Documentation:**

```diff
--- a/resources/snippets/shared/install-jdtls.sh
+++ b/resources/snippets/shared/install-jdtls.sh
@@ -21,6 +21,9 @@
 # the build within it and cannot be derived from the version, so both are pins.
 
 mkdir -p /opt/jdtls
+# The digest is pinned by the caller rather than fetched from the .sha256 file
+# beside the tarball: that file shares the tarball's origin, so it would not
+# detect a tampered download.
 curl -fsSL -o jdtls.tar.gz "${JDTLS_URL}"
 echo "${JDTLS_SHA256}  jdtls.tar.gz" | sha256sum -c -
 # --no-same-owner: the Eclipse tarball carries owner uids around 1001380000,

```


**CC-M-001-006** (Dockerfile.java) - implements CI-M-001-006

**Code:**

```diff
--- a/Dockerfile.java
+++ b/Dockerfile.java
@@ -3,7 +3,7 @@
 
 USER root
 
-# Java 21 LTS configuration
+# Java 25 LTS configuration
 # Values come from the x-java-toolchain anchor in docker-compose.yml (single
 # source of truth across java, java-docker, java-angular). (ref: DL-001)
 # Builds go through
@@ -17,6 +17,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.
 ARG LOMBOK_VERSION
@@ -26,6 +27,6 @@
 # the anchor with a stale default. (ref: DL-002)
 RUN test -n "${JAVA_LANG_VERSION}" && test -n "${ADOPTIUM_VERSION}" && test -n "${ADOPTIUM_BUILD}" \
-    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" \
+    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" && test -n "${JDTLS_SHA256}" \
     && test -n "${LOMBOK_VERSION}" && test -n "${LOMBOK_SHA256}" \
     || { echo "ERROR: Java toolchain ARGs unset -- build via ./build.sh (compose provides them)"; exit 1; }
 
@@ -43,7 +44,7 @@
 ENV JAVA_HOME=/opt/java/openjdk
 ENV PATH="${JAVA_HOME}/bin:${PATH}"
 
-RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}"
+RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}"
 
 # Serena's upstream JDT-LS mode needs jdtls_path and lombok_path together;
 # otherwise it downloads the vscode-java bundle into $SERENA_HOME. Lombok lives

```

**Documentation:**

```diff
--- a/Dockerfile.java
+++ b/Dockerfile.java
@@ -17,6 +17,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+# JDTLS_SHA256 is pinned in the compose anchor: the .sha256 file beside the tarball shares its origin.
 ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.

```


**CC-M-001-007** (Dockerfile.java-docker) - implements CI-M-001-007

**Code:**

```diff
--- a/Dockerfile.java-docker
+++ b/Dockerfile.java-docker
@@ -10,7 +10,7 @@
 
 USER root
 
-# Java 21 LTS configuration -- same pins and calls as Dockerfile.java. Values come from the
+# Java 25 LTS configuration -- same pins and calls as Dockerfile.java. Values come from the
 # x-java-toolchain anchor in docker-compose.yml (single source of truth across
 # java, java-docker, java-angular). (ref: DL-001)
 # Builds go through ./build.sh -- a bare
@@ -22,6 +22,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.
 ARG LOMBOK_VERSION
@@ -30,6 +31,6 @@
 # the anchor with a stale default. (ref: DL-002)
 RUN test -n "${JAVA_LANG_VERSION}" && test -n "${ADOPTIUM_VERSION}" && test -n "${ADOPTIUM_BUILD}" \
-    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" \
+    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" && test -n "${JDTLS_SHA256}" \
     && test -n "${LOMBOK_VERSION}" && test -n "${LOMBOK_SHA256}" \
     || { echo "ERROR: Java toolchain ARGs unset -- build via ./build.sh (compose provides them)"; exit 1; }
 
@@ -48,7 +49,7 @@
 ENV JAVA_HOME=/opt/java/openjdk
 ENV PATH="${JAVA_HOME}/bin:${PATH}"
 
-RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}"
+RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}"
 
 # Serena's upstream JDT-LS mode needs jdtls_path and lombok_path together;
 # otherwise it downloads the vscode-java bundle into $SERENA_HOME. Lombok lives

```

**Documentation:**

```diff
--- a/Dockerfile.java-docker
+++ b/Dockerfile.java-docker
@@ -22,6 +22,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+# JDTLS_SHA256 is pinned in the compose anchor: the .sha256 file beside the tarball shares its origin.
 ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.

```


**CC-M-001-008** (Dockerfile.java-angular) - implements CI-M-001-008

**Code:**

```diff
--- a/Dockerfile.java-angular
+++ b/Dockerfile.java-angular
@@ -15,7 +15,7 @@
 
 USER root
 
-# Java 21 LTS configuration
+# Java 25 LTS configuration
 # Values come from the x-java-toolchain anchor in docker-compose.yml (single
 # source of truth across java, java-docker, java-angular). (ref: DL-001 in plan-docker-angular-implementation.md)
 # Builds go through
@@ -27,6 +27,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.
 ARG LOMBOK_VERSION
@@ -35,6 +36,6 @@
 # the anchor with a stale default. (ref: DL-002 in plan-docker-angular-implementation.md)
 RUN test -n "${JAVA_LANG_VERSION}" && test -n "${ADOPTIUM_VERSION}" && test -n "${ADOPTIUM_BUILD}" \
-    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" \
+    && test -n "${JDTLS_VERSION}" && test -n "${JDTLS_TIMESTAMP}" && test -n "${JDTLS_SHA256}" \
     && test -n "${LOMBOK_VERSION}" && test -n "${LOMBOK_SHA256}" \
     || { echo "ERROR: Java toolchain ARGs unset -- build via ./build.sh (compose provides them)"; exit 1; }
 
@@ -53,7 +54,7 @@
 ENV JAVA_HOME=/opt/java/openjdk
 ENV PATH="${JAVA_HOME}/bin:${PATH}"
 
-RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}"
+RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}"
 
 # Serena's upstream JDT-LS mode needs jdtls_path and lombok_path together;
 # otherwise it downloads the vscode-java bundle into $SERENA_HOME. Lombok lives

```

**Documentation:**

```diff
--- a/Dockerfile.java-angular
+++ b/Dockerfile.java-angular
@@ -27,6 +27,7 @@
 # Eclipse JDT LS configuration
 ARG JDTLS_VERSION
 ARG JDTLS_TIMESTAMP
+# JDTLS_SHA256 is pinned in the compose anchor: the .sha256 file beside the tarball shares its origin.
 ARG JDTLS_SHA256
 
 # Lombok agent for JDT-LS upstream mode; the digest comes from the compose anchor.

```


**CC-M-001-009** (resources/tools/java.md) - implements CI-M-001-009

**Code:**

```diff
--- a/resources/tools/java.md
+++ b/resources/tools/java.md
@@ -7,6 +7,6 @@
 | Tool | What | Use when |
 | --- | --- | --- |
-| `java` `javac` `jar` | Temurin JDK 21 at /opt/java/openjdk | Compiling, running, or packaging Java code |
+| `java` `javac` `jar` | Temurin JDK 25 at /opt/java/openjdk | Compiling, running, or packaging Java code |
 | `mvn` | Maven; `~/.m2` persisted across launches | Building or resolving dependencies for a Maven project |
 
 ## Environment (java)
@@ -20,3 +20,4 @@
 - Serena runs JDT-LS with a cold start that can exceed its 10s timeout on first index; rerun `serena project index` if it warns.
 - No Gradle is baked into the image; use the project's own `gradlew`.
+- apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
 - Presence on PATH is what the build verifies; it does not guarantee a listed tool succeeds for every invocation.

```

**Documentation:**

```diff
--- a/resources/tools/java.md
+++ b/resources/tools/java.md
@@ -20,4 +20,5 @@
 - Serena runs JDT-LS with a cold start that can exceed its 10s timeout on first index; rerun `serena project index` if it warns.
 - No Gradle is baked into the image; use the project's own `gradlew`.
 - apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
+- JDT-LS needs a Java 21 or newer runtime and runs on this JDK 25.
 - Presence on PATH is what the build verifies; it does not guarantee a listed tool succeeds for every invocation.

```


**CC-M-001-010** (resources/tools/java-docker.md) - implements CI-M-001-010

**Code:**

```diff
--- a/resources/tools/java-docker.md
+++ b/resources/tools/java-docker.md
@@ -6,6 +6,6 @@
 | Tool | What | Use when |
 | --- | --- | --- |
-| `java` `javac` `jar` | Temurin JDK 21 at /opt/java/openjdk | Compiling, running, or packaging Java code |
+| `java` `javac` `jar` | Temurin JDK 25 at /opt/java/openjdk | Compiling, running, or packaging Java code |
 | `mvn` | Maven; `~/.m2` persisted across launches | Building or resolving dependencies for a Maven project |
 | `docker` `dockerd-rootless.sh` | Engine CLI with `docker compose` plugin; rootless daemon started by the entrypoint | Building images, running Testcontainers, Quarkus Dev Services |
 
@@ -22,4 +22,5 @@
 - Serena runs JDT-LS from /opt/jdtls in upstream mode (2G heap, Lombok at /opt/lombok/lombok.jar).
 - Testcontainers and Quarkus Dev Services find the daemon through `DOCKER_HOST` with no extra config.
+- apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
 - Host-published ports are 8080 and 5005 only.
 - Inner daemon storage persists in /workspace/.claudeproject/docker.

```

**Documentation:**

```diff
--- a/resources/tools/java-docker.md
+++ b/resources/tools/java-docker.md
@@ -24,6 +24,7 @@
 - Serena runs JDT-LS from /opt/jdtls in upstream mode (2G heap, Lombok at /opt/lombok/lombok.jar).
 - Testcontainers and Quarkus Dev Services find the daemon through `DOCKER_HOST` with no extra config.
 - apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
+- Lombok 1.18.48 supports JDK 25, so annotation processing works under the image JDK.
 - Host-published ports are 8080 and 5005 only.
 - Inner daemon storage persists in /workspace/.claudeproject/docker.
 - Read /usr/local/share/claude-env/tools/java-docker-notes.md when running Quarkus dev mode, Testcontainers, or debugging container-died errors.

```


**CC-M-001-011** (resources/tools/java-angular.md) - implements CI-M-001-011

**Code:**

```diff
--- a/resources/tools/java-angular.md
+++ b/resources/tools/java-angular.md
@@ -8,7 +8,7 @@
 | Tool | What | Use when |
 | --- | --- | --- |
-| `java` `javac` `jar` | Temurin JDK 21 at /opt/java/openjdk | Compiling, running, or packaging Java code |
+| `java` `javac` `jar` | Temurin JDK 25 at /opt/java/openjdk | Compiling, running, or packaging Java code |
 | `mvn` | Maven; `~/.m2` persisted across launches | Building or resolving dependencies for a Maven project |
 | `node` `npm` `npx` | Node 24 at /opt/node, shadows the base image's apt Node | Running the Angular dev server, npm scripts |
 | `ng` | Global Angular CLI pinned to a major; delegates to the project-local CLI inside a project | Scaffolding or running Angular commands |
 
@@ -24,4 +24,5 @@
 - Serena runs JDT-LS from /opt/jdtls (upstream mode, 2G heap, Lombok in /opt/lombok).
 - `ng serve --host 0.0.0.0` is required to reach port 4200 from the host.
+- apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
 - Global installs must use `sudo /opt/node/bin/npm install -g <pkg>`; a bare `sudo npm install -g` resolves the apt npm instead.
 - Angular LS in Serena stays degraded until `npm ci` has run in the project.

```

**Documentation:**

```diff
--- a/resources/tools/java-angular.md
+++ b/resources/tools/java-angular.md
@@ -24,6 +24,7 @@
 - Serena runs JDT-LS from /opt/jdtls (upstream mode, 2G heap, Lombok in /opt/lombok).
 - `ng serve --host 0.0.0.0` is required to reach port 4200 from the host.
 - apt Maven on JDK 25 prints `sun.misc.Unsafe` deprecation WARNING lines from its bundled guava; they are cosmetic and do not indicate a build failure.
+- Lombok 1.18.48 supports JDK 25, so annotation processing works under the image JDK.
 - Global installs must use `sudo /opt/node/bin/npm install -g <pkg>`; a bare `sudo npm install -g` resolves the apt npm instead.
 - Angular LS in Serena stays degraded until `npm ci` has run in the project.
 - Read /usr/local/share/claude-env/tools/java-angular-notes.md when setting up the dev server, proxying /api, choosing a test runner, or scaffolding another Angular major.

```


### Milestone 2: Ghidra+REA variants x86 and 68k on JDK 25

**Files**: Dockerfile.x86, Dockerfile.68k

**Requirements**:

- x86 and 68k run Ghidra 12.1.4 and REA 6.7.0 on Temurin 25.0.4.1+1

**Acceptance Criteria**:

- `./build.sh m002 x86` and `./build.sh m002 68k` exit 0
- `docker run --rm --entrypoint bash claude-env-x86:m002 -c 'java -version 2>&1'` contains 25.0.4.1+1; same for 68k
- `docker run --rm --entrypoint bash claude-env-x86:m002 -c 'rea doctor --provider ghidra --json'` exits 0 and reports Ghidra 12.1.4 usable; same for 68k
- `docker run --rm --entrypoint bash claude-env-x86:m002 -c 'rea mcp doctor --json'` exits 0
- `docker run --rm --entrypoint bash claude-env-x86:m002 -c 'mkdir -p /tmp/p && analyzeHeadless /tmp/p t -import /usr/bin/true -deleteProject'` exits 0 and logs analysis complete
- `docker run --rm --entrypoint bash claude-env-68k:m002 -c 'mkdir -p /tmp/p && head -c 4096 /dev/urandom > /tmp/r.bin && analyzeHeadless /tmp/p t -import /tmp/r.bin -processor 68000:BE:32:default -loader BinaryLoader -deleteProject'` exits 0

**Tests**:

- integration: image builds; smoke: REA doctors and analyzeHeadless imports on JDK 25

#### Code Intent

- **CI-M-002-001** `Dockerfile.x86`: JDK ARG defaults: JAVA_LANG_VERSION=25, ADOPTIUM_VERSION=25.0.4.1, ADOPTIUM_BUILD=1. Comment beside the install-jdk.sh COPY notes Ghidra 12.1.4 declares no maximum Java version and runs on 25 (upstream issue #9495), and REA compiles its Ghidra bridge with this JDK's javac. Nothing else changes. (refs: DL-001, DL-002)
- **CI-M-002-002** `Dockerfile.68k`: JDK ARG defaults: JAVA_LANG_VERSION=25, ADOPTIUM_VERSION=25.0.4.1, ADOPTIUM_BUILD=1; the preceding comment reads 'same values as x86, snes and kicad'. Nothing else changes. (refs: DL-001, DL-002)

#### Code Changes

**CC-M-002-001** (Dockerfile.x86) - implements CI-M-002-001

**Code:**

```diff
--- a/Dockerfile.x86
+++ b/Dockerfile.x86
@@ -3,9 +3,11 @@
 
 USER root
 
-ARG JAVA_LANG_VERSION=21
-ARG ADOPTIUM_VERSION=21.0.10
-ARG ADOPTIUM_BUILD=7
+# Ghidra 12.1.4 declares no maximum Java version and runs on JDK 25 (upstream
+# issue #9495); REA compiles its Ghidra bridge with this JDK's javac.
+ARG JAVA_LANG_VERSION=25
+ARG ADOPTIUM_VERSION=25.0.4.1
+ARG ADOPTIUM_BUILD=1
 
 # Ghidra and REA pins come from the x-ghidra-toolchain and x-rea-toolchain
 # anchors in docker-compose.yml, shared with snes (Ghidra) and 68k (both).

```

**Documentation:**

```diff
--- a/Dockerfile.x86
+++ b/Dockerfile.x86
@@ -5,6 +5,7 @@
 
 # Ghidra 12.1.4 declares no maximum Java version and runs on JDK 25 (upstream
 # issue #9495); REA compiles its Ghidra bridge with this JDK's javac.
+# The full JDK (not a JRE) is required for that javac step.
 ARG JAVA_LANG_VERSION=25
 ARG ADOPTIUM_VERSION=25.0.4.1
 ARG ADOPTIUM_BUILD=1

```


**CC-M-002-002** (Dockerfile.68k) - implements CI-M-002-002

**Code:**

```diff
--- a/Dockerfile.68k
+++ b/Dockerfile.68k
@@ -6,10 +6,10 @@
 ENV VLINK_URL=http://sun.hasenbraten.de/vlink/release/vlink.tar.gz
 
-# JDK pins are ARG defaults (same values as x86 and snes); the JDK exists
+# JDK pins are ARG defaults (same values as x86, snes and kicad); the JDK exists
 # here only for Ghidra, which REA's raw-binary m68k mode drives.
-ARG JAVA_LANG_VERSION=21
-ARG ADOPTIUM_VERSION=21.0.10
-ARG ADOPTIUM_BUILD=7
+ARG JAVA_LANG_VERSION=25
+ARG ADOPTIUM_VERSION=25.0.4.1
+ARG ADOPTIUM_BUILD=1
 
 # Ghidra and REA pins come from the x-ghidra-toolchain and x-rea-toolchain
 # anchors in docker-compose.yml, shared with x86 and snes. No defaults here:

```

**Documentation:**

```diff
--- a/Dockerfile.68k
+++ b/Dockerfile.68k
@@ -7,6 +7,7 @@
 
 # JDK pins are ARG defaults (same values as x86, snes and kicad); the JDK exists
 # here only for Ghidra, which REA's raw-binary m68k mode drives.
+# Ghidra 12.1.4 declares no maximum Java version, so JDK 25 is within its range.
 ARG JAVA_LANG_VERSION=25
 ARG ADOPTIUM_VERSION=25.0.4.1
 ARG ADOPTIUM_BUILD=1

```


### Milestone 3: snes on JDK 25 with throwaway JDK 21 for the SnesLoader Gradle build

**Files**: Dockerfile.snes

**Requirements**:

- snes image JDK is Temurin 25.0.4.1+1; SnesLoader builds on a JDK 21.0.12.1+1 that is absent from the final image
- 65816 cspec patch, grep guard and sleigh compile keep working

**Acceptance Criteria**:

- `./build.sh m003 snes` exits 0 and its log shows the gradle-jdk sidecar `openjdk.tar.gz: OK` and BUILD SUCCESSFUL
- `docker run --rm --entrypoint bash claude-env-snes:m003 -c 'java -version 2>&1; test ! -e /tmp/gradle-jdk'` prints 25.0.4.1+1 and exits 0
- `docker run --rm --entrypoint bash claude-env-snes:m003 -c 'test -f /opt/ghidra/Ghidra/Processors/65816/data/languages/65816.sla && test -f /opt/ghidra/Ghidra/Extensions/SnesLoader/extension.properties'` exits 0
- In claude-env-snes:m003, analyzeHeadless imports a 32 KiB zero-filled file with -processor set to the 65816 language id read from /opt/ghidra/Ghidra/Processors/65816/data/languages/65816.ldefs and -deleteProject, exit 0
- Before editing Dockerfile.snes, `./build.sh m003base snes` builds the baseline from the post-W-001 tree; after the edit, the `docker history --format '{{.Size}}\t{{.CreatedBy}}'` row whose CreatedBy contains gradlew is at most 50 MB larger in claude-env-snes:m003 than in claude-env-snes:m003base (DL-013: a leaked JDK 21 adds ~300 MB unpacked)

**Tests**:

- integration: image build incl. Gradle on JDK 21 and sleigh on JDK 25; smoke: 65816 import

#### Code Intent

- **CI-M-003-001** `Dockerfile.snes::ARG block`: Image JDK ARG defaults: JAVA_LANG_VERSION=25, ADOPTIUM_VERSION=25.0.4.1, ADOPTIUM_BUILD=1. Separate ARG defaults for the build-only JDK: GRADLE_JDK_LANG_VERSION=21, GRADLE_JDK_VERSION=21.0.12.1, GRADLE_JDK_BUILD=1, with a comment: ghidra-snes-loader's Gradle 8.5 wrapper cannot run on JDK 25 (Gradle 9.1+ needed), so the extension builds on a JDK 21 that never reaches the image; drop these ARGs once a SnesLoader release ships a Gradle 9.1+ wrapper. (refs: DL-001, DL-003)
- **CI-M-003-002** `Dockerfile.snes::SNES toolchain RUN`: Toolchain RUN (the one that clones SnesLoader): after the empty-ref guard and before the clone, runs `bash /usr/local/share/claude-env/install/install-jdk.sh "${GRADLE_JDK_LANG_VERSION}" "${GRADLE_JDK_VERSION}" "${GRADLE_JDK_BUILD}" /tmp/gradle-jdk`; the gradlew line runs with JAVA_HOME=/tmp/gradle-jdk and GHIDRA_INSTALL_DIR=/opt/ghidra; the final rm -rf list adds /tmp/gradle-jdk. The 65816.cspec grep guard, sed patch and sleigh call stay unchanged and run on the image JDK 25 (sleigh is the Ghidra 12.1.4-on-25 check at build time). The block comment above the RUN gains one sentence on the throwaway JDK. (refs: DL-003, DL-004)

#### Code Changes

**CC-M-003-001** (Dockerfile.snes) - implements CI-M-003-001

**Code:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -3,9 +3,16 @@
 
 USER root
 
-ARG JAVA_LANG_VERSION=21
-ARG ADOPTIUM_VERSION=21.0.10
-ARG ADOPTIUM_BUILD=7
+ARG JAVA_LANG_VERSION=25
+ARG ADOPTIUM_VERSION=25.0.4.1
+ARG ADOPTIUM_BUILD=1
+
+# ghidra-snes-loader's Gradle 8.5 wrapper cannot run on JDK 25 (Gradle 9.1+
+# needed), so the extension builds on a JDK 21 that never reaches the image.
+# Drop these ARGs once a SnesLoader release ships a Gradle 9.1+ wrapper.
+ARG GRADLE_JDK_LANG_VERSION=21
+ARG GRADLE_JDK_VERSION=21.0.12.1
+ARG GRADLE_JDK_BUILD=1
 
 # Ghidra pins come from the x-ghidra-toolchain anchor in docker-compose.yml,
 # shared with x86 and 68k. No defaults here: a bare `docker build` fails in

```

**Documentation:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -10,6 +10,9 @@
 # ghidra-snes-loader's Gradle 8.5 wrapper cannot run on JDK 25 (Gradle 9.1+
 # needed), so the extension builds on a JDK 21 that never reaches the image.
 # Drop these ARGs once a SnesLoader release ships a Gradle 9.1+ wrapper.
+# 21.0.12.1 is the newest Temurin 21. The build JVM executes downloaded Gradle
+# code, so it carries current security fixes. Like the image JDK it is a
+# 4-component respin that resolves through the same URL template.
 ARG GRADLE_JDK_LANG_VERSION=21
 ARG GRADLE_JDK_VERSION=21.0.12.1
 ARG GRADLE_JDK_BUILD=1

```


**CC-M-003-002** (Dockerfile.snes) - implements CI-M-003-002

**Code:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -50,10 +50,13 @@
 # and every 65816 import fails with 'Compiler spec "default" is not
 # supported'. The grep guard fails the build once upstream drops the
 # attribute, so this patch is removed rather than left matching nothing.
+# The gradlew step runs on a throwaway JDK 21 in /tmp/gradle-jdk, installed
+# and deleted inside this RUN so it never reaches an image layer.
 RUN set -eux; \
     test -n "${SNES_LOADER_REF}" && test -n "${GHIDRA_65816_REF}" || { echo "ERROR: SNES_LOADER_REF / GHIDRA_65816_REF are empty -- pins live in the snes service args of docker-compose.yml"; exit 1; }; \
+    bash /usr/local/share/claude-env/install/install-jdk.sh "${GRADLE_JDK_LANG_VERSION}" "${GRADLE_JDK_VERSION}" "${GRADLE_JDK_BUILD}" /tmp/gradle-jdk; \
     git clone --depth 1 --branch "${SNES_LOADER_REF}" "${SNES_LOADER_REPO}" /tmp/ghidra-snes-loader; \
     cd /tmp/ghidra-snes-loader/SnesLoader; \
-    GHIDRA_INSTALL_DIR=/opt/ghidra ./gradlew buildExtension; \
+    JAVA_HOME=/tmp/gradle-jdk GHIDRA_INSTALL_DIR=/opt/ghidra ./gradlew buildExtension; \
     mkdir -p /opt/ghidra/Ghidra/Extensions/SnesLoader; \
     unzip -q dist/ghidra_*_SnesLoader.zip -d /opt/ghidra/Ghidra/Extensions/SnesLoader; \
@@ -76,5 +79,5 @@
     mkdir -p /opt/ghidra/Ghidra/Scripts; \
-    rm -rf /tmp/ghidra-snes-loader /tmp/ghidra-65816 /root/.gradle \
+    rm -rf /tmp/ghidra-snes-loader /tmp/ghidra-65816 /tmp/gradle-jdk /root/.gradle \
            /opt/ghidra/Ghidra/Processors/65816/.git
 
 RUN chown -R codeuser:codeuser /opt/ghidra

```

**Documentation:**

```diff
--- a/Dockerfile.snes
+++ b/Dockerfile.snes
@@ -52,6 +52,7 @@
 # attribute, so this patch is removed rather than left matching nothing.
 # The gradlew step runs on a throwaway JDK 21 in /tmp/gradle-jdk, installed
 # and deleted inside this RUN so it never reaches an image layer.
+# Ghidra's compiler level is 21, so the built extension loads on the image's JDK 25.
 RUN set -eux; \
     test -n "${SNES_LOADER_REF}" && test -n "${GHIDRA_65816_REF}" || { echo "ERROR: SNES_LOADER_REF / GHIDRA_65816_REF are empty -- pins live in the snes service args of docker-compose.yml"; exit 1; }; \
     bash /usr/local/share/claude-env/install/install-jdk.sh "${GRADLE_JDK_LANG_VERSION}" "${GRADLE_JDK_VERSION}" "${GRADLE_JDK_BUILD}" /tmp/gradle-jdk; \

```


### Milestone 4: kicad: JDK 25.0.4.1+1, freerouting 2.5.0, KiCAD-MCP-Server v2.8.2 commit pin

**Files**: Dockerfile.kicad

**Requirements**:

- kicad runs Temurin 25.0.4.1+1, freerouting 2.5.0 and KiCAD-MCP-Server at commit 670d2a9c

**Acceptance Criteria**:

- `./build.sh m004 kicad` exits 0 (sha256 check, size check, class-version guard, import pcbnew, dist/index.js, check-tools.sh)
- `docker run --rm --entrypoint bash claude-env-kicad:m004 -c 'java -version 2>&1; git -C /opt/kicad-mcp rev-parse HEAD'` prints 25.0.4.1+1 and 670d2a9c48e1588f2e07edaf656b5e301fc55a50
- `docker run --rm --entrypoint bash claude-env-kicad:m004 -c 'java -Djava.awt.headless=true -jar /opt/freerouting/freerouting.jar --version'` reports 2.5.0
- In claude-env-kicad:m004, kicad-autoroute on a copy of a .kicad_pcb from /usr/share/kicad/demos (if the demos package is present) or any small two-net board produces a routed board and exits 0
- `docker run --rm --entrypoint bash claude-env-kicad:m004 -c 'timeout 10 node /opt/kicad-mcp/dist/index.js </dev/null'` starts without a module-resolution error

**Tests**:

- integration: image build; smoke: freerouting version, MCP start, end-to-end autoroute

#### Code Intent

- **CI-M-004-001** `Dockerfile.kicad`: JDK ARG defaults: JAVA_LANG_VERSION=25, ADOPTIUM_VERSION=25.0.4.1, ADOPTIUM_BUILD=1. KI-005 header note and the autorouting-section comment say freerouting 2.x from 2.2 on (2.5.0 pinned) is compiled for Java 25 (class file v69). The 'JDK too old' UnsupportedClassVersionError guard RUN is unchanged. (refs: DL-001, DL-009)
- **CI-M-004-002** `Dockerfile.kicad`: KICAD_MCP_REF ARG default is 670d2a9c48e1588f2e07edaf656b5e301fc55a50; the comment above it says this is the commit tag v2.8.2 points to, pinned as a sha because tags can move, overridable with --build-arg KICAD_MCP_REF=<sha|tag>; the stale '2.1.0-alpha' and 'defaults to main' text is gone. Clone/checkout/npm build RUN unchanged. If the v2.8.2 build fails (R-005), the developer sets the default to cbb59a6203997f5e916be7e0480d63fe5519134a (main HEAD, 4 commits after v2.8.2, the commit an unpinned main build resolves to today) and states that in the comment; second fallback b97898ae36fccd0fc322e1ee7edc9369685ed01d (tag v2.8.1 peeled). (refs: DL-009)

#### Code Changes

**CC-M-004-001** (Dockerfile.kicad) - implements CI-M-004-001

**Code:**

```diff
--- a/Dockerfile.kicad
+++ b/Dockerfile.kicad
@@ -26,6 +26,6 @@
 #            is the de-facto tool. Install Temurin JDK (java-variant pattern) and bake a
 #            pinned, checksum-able freerouting.jar (gowin download pattern). NOTE: the JDK
-#            major MUST match what freerouting was compiled for -- freerouting 2.2.x needs
-#            Java 25, not the "Java 21" some older docs cite (verified at runtime). The
+#            major MUST match what freerouting was compiled for -- freerouting 2.x from 2.2
+#            on (2.5.0 pinned) needs Java 25, not the "Java 21" some older docs cite (verified at runtime). The
 #            Docker-in-Docker option is intentionally NOT used -- JDK + JAR is self-sufficient.
 # ref:KI-006 freerouting is headless-capable (-de in.dsn -do out.ses -mp N), but its AWT
@@ -85,9 +85,9 @@
 # --- Autorouting toolchain (freerouting) --------------------------------------
-# Temurin JDK 25 -- freerouting 2.2.x is compiled for Java 25 (class file v69); a
+# Temurin JDK 25 -- freerouting 2.x from 2.2 on (2.5.0 pinned) is compiled for Java 25 (class file v69); a
 # JDK 21 runtime fails with UnsupportedClassVersionError. Installed by the shared
 # install-jdk.sh. Pin via --build-arg ADOPTIUM_VERSION/ADOPTIUM_BUILD. (ref: KI-005)
 ARG JAVA_LANG_VERSION=25
-ARG ADOPTIUM_VERSION=25.0.3
-ARG ADOPTIUM_BUILD=9
+ARG ADOPTIUM_VERSION=25.0.4.1
+ARG ADOPTIUM_BUILD=1
 
 # The pins above are ARG defaults here; the Java variants run the same

```

**Documentation:**

```diff
--- a/Dockerfile.kicad
+++ b/Dockerfile.kicad
@@ -86,6 +86,7 @@
 # Temurin JDK 25 -- freerouting 2.x from 2.2 on (2.5.0 pinned) is compiled for Java 25 (class file v69); a
 # JDK 21 runtime fails with UnsupportedClassVersionError. Installed by the shared
 # install-jdk.sh. Pin via --build-arg ADOPTIUM_VERSION/ADOPTIUM_BUILD. (ref: KI-005)
+# 25.0.4.1+1 is the Temurin 25 build the other JDK-bearing variants install.
 ARG JAVA_LANG_VERSION=25
 ARG ADOPTIUM_VERSION=25.0.4.1
 ARG ADOPTIUM_BUILD=1

```


**CC-M-004-002** (Dockerfile.kicad) - implements CI-M-004-002

**Code:**

```diff
--- a/Dockerfile.kicad
+++ b/Dockerfile.kicad
@@ -44,8 +44,8 @@
 USER root
 
-# KiCad MCP source. Pin a commit/tag via --build-arg KICAD_MCP_REF=<sha> for
-# reproducible builds; defaults to main (the project ships 2.1.0-alpha).
+# KiCad MCP source. The default is the commit tag v2.8.2 points to, pinned as a
+# sha because tags can move; override with --build-arg KICAD_MCP_REF=<sha|tag>.
 ARG KICAD_MCP_REPO=https://github.com/mixelpixx/KiCAD-MCP-Server.git
-ARG KICAD_MCP_REF=main
+ARG KICAD_MCP_REF=670d2a9c48e1588f2e07edaf656b5e301fc55a50
 
 # KiCad 9 + symbol/footprint libraries (--install-recommends), plus libcairo2 for

```

**Documentation:**

```diff
--- a/Dockerfile.kicad
+++ b/Dockerfile.kicad
@@ -45,6 +45,7 @@
 
 # KiCad MCP source. The default is the commit tag v2.8.2 points to, pinned as a
 # sha because tags can move; override with --build-arg KICAD_MCP_REF=<sha|tag>.
+# A floating ref such as main would change the MCP server source between rebuilds.
 ARG KICAD_MCP_REPO=https://github.com/mixelpixx/KiCAD-MCP-Server.git
 ARG KICAD_MCP_REF=670d2a9c48e1588f2e07edaf656b5e301fc55a50
 

```


### Milestone 5: Serena v2.1.0 in the base image

**Files**: Dockerfile.base, resources/scripts/init-workspace.sh

**Requirements**:

- Base image clones Serena v2.1.0; init-workspace.sh provenance comment cites v2.1.0

**Acceptance Criteria**:

- `./build.sh m005 java` exits 0
- `docker run --rm --entrypoint bash claude-env-java:m005 -c 'git -C /home/codeuser/serena describe --tags'` prints v2.1.0
- In claude-env-java:m005, a one-class Java project under /tmp/demo indexes with `serena project index` and no vscode-java bundle directory appears under $SERENA_HOME
- `grep -rn session_id resources/ claude-config/` prints nothing

**Tests**:

- integration: base + java build; smoke: Serena version and JDT-LS upstream-mode indexing

#### Code Intent

- **CI-M-005-001** `Dockerfile.base`: ARG SERENA_VERSION=v2.1.0; the explanatory comment block above it is unchanged. (refs: DL-007)
- **CI-M-005-002** `resources/scripts/init-workspace.sh::relocate_serena_index_logs`: The comment above relocate_serena_index_logs cites 'serena cli.py `project index` log_file, v2.1.0' (behavior still present at v2.1.0). Function body unchanged. (refs: DL-007)

#### Code Changes

**CC-M-005-001** (Dockerfile.base) - implements CI-M-005-001

**Code:**

```diff
--- a/Dockerfile.base
+++ b/Dockerfile.base
@@ -113,5 +113,5 @@
 # build.sh builds this image with plain docker build, not compose; override it
 # with --build-arg SERENA_VERSION=<tag> for a one-off build. The Serena
 # application is GPL-3.0-or-later (SolidLSP is MIT) and runs unmodified here.
-ARG SERENA_VERSION=v2.0.0
+ARG SERENA_VERSION=v2.1.0
 RUN git clone --branch ${SERENA_VERSION} --depth 1 https://github.com/oraios/serena.git

```

**Documentation:**

```diff
--- a/Dockerfile.base
+++ b/Dockerfile.base
@@ -113,6 +113,7 @@
 # build.sh builds this image with plain docker build, not compose; override it
 # with --build-arg SERENA_VERSION=<tag> for a one-off build. The Serena
 # application is GPL-3.0-or-later (SolidLSP is MIT) and runs unmodified here.
+# The java variants' upstream JDT-LS mode globs the equinox launcher jar and uses config_linux under jdtls_path.
 ARG SERENA_VERSION=v2.1.0
 RUN git clone --branch ${SERENA_VERSION} --depth 1 https://github.com/oraios/serena.git
 

```


**CC-M-005-002** (resources/scripts/init-workspace.sh) - implements CI-M-005-002

**Code:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -272,6 +272,6 @@
 # Serena's `project index` hard-codes <root>/.serena/logs/indexing.txt for
 # failed files, ignoring the configured project folder location (serena
-# cli.py `project index` log_file, v2.0.0). Move those logs under
+# cli.py `project index` log_file, v2.1.0). Move those logs under
 # .claudeproject/serena so no stray .serena is left in the repo. Becomes
 # redundant once upstream derives log_file from the project folder location.
 relocate_serena_index_logs() {

```

**Documentation:**

```diff
--- a/resources/scripts/init-workspace.sh
+++ b/resources/scripts/init-workspace.sh
@@ -275,6 +275,7 @@
 # cli.py `project index` log_file, v2.1.0). Move those logs under
 # .claudeproject/serena so no stray .serena is left in the repo. Becomes
 # redundant once upstream derives log_file from the project folder location.
+# Re-check the log_file hard-coding when SERENA_VERSION changes.
 relocate_serena_index_logs() {
     if [ ! -f .serena/project.yml ] && [ -d .serena/logs ]; then
         mkdir -p .claudeproject/serena

```


### Milestone 6: c-pico: Pico SDK 2.3.1 toolchain set

**Files**: Dockerfile.c-pico, resources/tools/c-pico.md

**Requirements**:

- c-pico builds pico-sdk 2.3.1, picotool 2.3.1, openocd sdk-2.3.0 and the riscv-toolchain-16 (riscv32-pico-elf) toolchain

**Acceptance Criteria**:

- `./build.sh m006 c-pico` exits 0 (riscv32-pico-elf-gcc guard and check-tools.sh pass)
- `docker run --rm --entrypoint bash claude-env-c-pico:m006 -c 'picotool version; openocd --version 2>&1 | head -1; riscv32-pico-elf-gcc --version | head -1'` succeed and picotool reports 2.3.1
- In claude-env-c-pico:m006, a minimal project (CMakeLists including $PICO_SDK_PATH/external/pico_sdk_import.cmake, pico_sdk_init, one add_executable linking pico_stdlib, pico_add_extra_outputs) builds a .uf2 with -DPICO_BOARD=pico (ARM) and with -DPICO_PLATFORM=rp2350-riscv

**Tests**:

- integration: image build; smoke: ARM and RISC-V firmware builds in-image

#### Code Intent

- **CI-M-006-001** `Dockerfile.c-pico`: ARG defaults: PICO_SDK_TAG=2.3.1, PICOTOOL_TAG=2.3.1, OPENOCD_TAG=sdk-2.3.0, RISCV_TOOLCHAIN_RELEASE=v2.3.1-0, RISCV_TOOLCHAIN_ASSET=riscv-toolchain-16-x86_64-lin.tar.gz. The RISC-V install RUN guard tests -x /opt/riscv-toolchain/bin/riscv32-pico-elf-gcc and its error message names riscv32-pico-elf-gcc; a comment notes the pico-sdk-tools 16.x toolchain uses the riscv32-pico-elf triple, which pico-sdk 2.3.x lists first in PICO_DEFAULT_GCC_TRIPLE. A comment on OPENOCD_TAG notes raspberrypi/openocd tags per SDK minor (no sdk-2.3.1 tag). (refs: DL-010)
- **CI-M-006-002** `resources/tools/c-pico.md`: RISC-V Tools row first cell is `riscv32-pico-elf-gcc` (What: RISC-V toolchain at /opt/riscv-toolchain; Use when unchanged). (refs: DL-010)

#### Code Changes

**CC-M-006-001** (Dockerfile.c-pico) - implements CI-M-006-001

**Code:**

```diff
--- a/Dockerfile.c-pico
+++ b/Dockerfile.c-pico
@@ -3,11 +3,13 @@
 
 USER root
 
-ARG PICO_SDK_TAG=2.2.0
-ARG PICOTOOL_TAG=2.2.0
-ARG OPENOCD_TAG=sdk-2.2.0
-ARG RISCV_TOOLCHAIN_RELEASE=v2.2.0-3
-ARG RISCV_TOOLCHAIN_ASSET=riscv-toolchain-15-x86_64-lin.tar.gz
+ARG PICO_SDK_TAG=2.3.1
+ARG PICOTOOL_TAG=2.3.1
+# raspberrypi/openocd tags follow the SDK minor release; there is no sdk-2.3.1 tag.
+ARG OPENOCD_TAG=sdk-2.3.0
+ARG RISCV_TOOLCHAIN_RELEASE=v2.3.1-0
+ARG RISCV_TOOLCHAIN_ASSET=riscv-toolchain-16-x86_64-lin.tar.gz
+ARG RISCV_TOOLCHAIN_SHA256=fc36f1b37f99de54a358115443638023de34e15fe199e718e50cca4d212e7e9f
 
 RUN apt-get update && \
     apt-get install -y --no-install-recommends \
@@ -35,13 +37,16 @@
 ENV PICO_SDK_PATH=/opt/pico-sdk
 
+# The pico-sdk-tools 16.x toolchain uses the riscv32-pico-elf triple, which
+# pico-sdk 2.3.x lists first in PICO_DEFAULT_GCC_TRIPLE.
 RUN mkdir -p /opt/riscv-toolchain && \
     curl -fsSL \
         "https://github.com/raspberrypi/pico-sdk-tools/releases/download/${RISCV_TOOLCHAIN_RELEASE}/${RISCV_TOOLCHAIN_ASSET}" \
         -o /tmp/riscv-toolchain.tar.gz && \
+    echo "${RISCV_TOOLCHAIN_SHA256}  /tmp/riscv-toolchain.tar.gz" | sha256sum -c - && \
     tar -xzf /tmp/riscv-toolchain.tar.gz -C /opt/riscv-toolchain && \
     rm /tmp/riscv-toolchain.tar.gz && \
-    if [ ! -x /opt/riscv-toolchain/bin/riscv32-unknown-elf-gcc ]; then \
-        echo "ERROR: riscv32-unknown-elf-gcc not found in /opt/riscv-toolchain/bin" && \
+    if [ ! -x /opt/riscv-toolchain/bin/riscv32-pico-elf-gcc ]; then \
+        echo "ERROR: riscv32-pico-elf-gcc not found in /opt/riscv-toolchain/bin" && \
         exit 1; \
     fi && \
     chmod -R a+rX /opt/riscv-toolchain

```

**Documentation:**

```diff
--- a/Dockerfile.c-pico
+++ b/Dockerfile.c-pico
@@ -9,6 +9,8 @@
 ARG OPENOCD_TAG=sdk-2.3.0
 ARG RISCV_TOOLCHAIN_RELEASE=v2.3.1-0
 ARG RISCV_TOOLCHAIN_ASSET=riscv-toolchain-16-x86_64-lin.tar.gz
+# sha256 of the release asset named above; GitHub publishes no sidecar, so
+# recompute it with `curl -fsSL <asset url> | sha256sum` when either pin changes.
 ARG RISCV_TOOLCHAIN_SHA256=fc36f1b37f99de54a358115443638023de34e15fe199e718e50cca4d212e7e9f
 
 RUN apt-get update && \
@@ -52,6 +54,9 @@
     fi && \
     chmod -R a+rX /opt/riscv-toolchain
 
+# The toolchain ships riscv32-pico-elf-gcc (not riscv32-unknown-elf-gcc).
+# PICO_RISCV_TOOLCHAIN_PATH names the root only: pico_riscv_gcc.cmake lists
+# riscv32-pico-elf first, so no triple override is needed.
 # PICO_TOOLCHAIN_PATH is intentionally absent: setting it overrides ARM toolchain detection and breaks ARM builds.
 ENV PICO_RISCV_TOOLCHAIN_PATH=/opt/riscv-toolchain
 ENV PATH="/opt/riscv-toolchain/bin:${PATH}"

```


**CC-M-006-002** (resources/tools/c-pico.md) - implements CI-M-006-002

**Code:**

```diff
--- a/resources/tools/c-pico.md
+++ b/resources/tools/c-pico.md
@@ -7,5 +7,5 @@
 | `cmake` | Build system generator | Configuring or building a Pico SDK project |
 | `arm-none-eabi-gcc` | ARM Cortex-M toolchain | Building for the RP2040/RP2350 ARM cores |
-| `riscv32-unknown-elf-gcc` | RISC-V toolchain at /opt/riscv-toolchain | Building for the RP2350 Hazard3 RISC-V cores |
+| `riscv32-pico-elf-gcc` | RISC-V toolchain at /opt/riscv-toolchain | Building for the RP2350 Hazard3 RISC-V cores |
 | `picotool` | Pico device inspection/flashing | Flashing or inspecting a Pico board over USB |
 | `openocd` | Raspberry Pi fork; CMSIS-DAP/picoprobe support | Debugging over SWD/JTAG |

```

**Documentation:**

```diff
--- a/resources/tools/c-pico.md
+++ b/resources/tools/c-pico.md
@@ -25,4 +25,5 @@
 
 - `PICO_TOOLCHAIN_PATH` is intentionally unset; setting it breaks ARM builds.
 - Serial devices appear as /dev/ttyACM* only if connected before launch.
+- The RISC-V compiler is `riscv32-pico-elf-gcc` (not `riscv32-unknown-elf-gcc`); `PICO_RISCV_TOOLCHAIN_PATH` points at the toolchain root and the Pico SDK finds the compiler by its `riscv32-pico-elf` prefix.
 - Presence on PATH is what the build verifies; it does not guarantee a listed tool succeeds for every invocation.

```


### Milestone 7: Documentation and index sync

**Files**: README.md, CLAUDE.md, resources/snippets/README.md, resources/snippets/shared/CLAUDE.md, .serena/memories/docker-env/integration-points-sdk-additions.md

**Requirements**:

- README, CLAUDE.md indexes, snippets README and the docker-env memory describe the final pins and the install-script argument contracts

**Acceptance Criteria**:

- `grep -nE 'JDK 21|OpenJDK 21|Java 21 LTS' README.md resources/tools/*.md Dockerfile.java*` returns nothing except deliberate snes build-only JDK 21 mentions
- resources/snippets/README.md argument contract names install-jdk.sh [target_dir] and install-jdtls.sh <jdtls_sha256>
- No resources/tools/*-notes.md mirror diverges from its README counterpart (diff of mirrored paragraphs unchanged or edited on both sides)
- .serena/memories/docker-env/integration-points-sdk-additions.md no longer recommends apt openjdk-21-jdk
- `grep -rnE '21\.0\.10|1\.60\.0|2\.2\.4|24\.18\.0|25\.0\.3|riscv32-unknown-elf|v2\.0\.0|2\.1\.0-alpha' README.md CLAUDE.md docker-compose.yml Dockerfile.* resources` prints nothing (R-010, DL-014)

**Tests**:

- doc review: grep checks above; no build needed beyond M-001..M-006

#### Code Intent

- **CI-M-007-001** `README.md`: Runtime bullet: Temurin JDK 25 in java, java-docker, java-angular, x86, snes, 68k and kicad variants. Variant table rows java, java-docker, java-angular say JDK 25. The x-java-toolchain note (near the 'Java/JDT-LS versions are pinned once' paragraph) states JDT-LS carries a pinned sha256 like Lombok. snes description or troubleshooting text records that the SnesLoader Gradle 8.5 build runs on a build-only JDK 21 that is not in the image. One Maven note: Unsafe WARNING lines on JDK 25 are cosmetic. No notes-file mirror text changes, so the resources/tools notes files stay in sync. (refs: DL-001, DL-003, DL-005, DL-006)
- **CI-M-007-002** `CLAUDE.md`: Index rows: Dockerfile.<variant> row mentions that snes builds SnesLoader on a throwaway JDK 21 via install-jdk.sh's target_dir argument; the docker-compose.yml row's x-java-toolchain description stays 'Java, JDT-LS and Lombok version+sha256 pins' (now literally true) and its kicad clause is unchanged. (refs: DL-003, DL-004, DL-005)
- **CI-M-007-003** `resources/snippets/README.md`: Argument contract sentence: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default /opt/java/openjdk, used by snes for its build-only JDK) and `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`; the exit-2 rule wording covers the optional argument (an empty fourth argument also exits 2). (refs: DL-004, DL-005)
- **CI-M-007-004** `resources/snippets/shared/CLAUDE.md`: install-jdk.sh row: args lang/version/build plus optional target_dir (snes build-only JDK 21). install-jdtls.sh row: JDT-LS download over https with mandatory sha256, extraction with --no-same-owner; args version/timestamp/digest. (refs: DL-004, DL-005)
- **CI-M-007-005** `.serena/memories/docker-env/integration-points-sdk-additions.md`: Java examples that name openjdk-21-jdk (apt) reflect the real pattern: Temurin JDK via resources/snippets/shared/install-jdk.sh with pins from the x-java-toolchain anchor (JDK 25) instead of an apt openjdk package. Memory write performed by the technical-writer impl-docs pass, not the developer. (refs: DL-001, DL-002)

#### Code Changes

**CC-M-007-001** (README.md)

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -13,7 +13,7 @@
 ## Core Components
 
 *   **Base:** Ubuntu 26.04
-*   **Runtime:** Python 3 (managed via `uv`); OpenJDK 21 (Temurin) in java/x86/snes/68k variants
+*   **Runtime:** Python 3 (managed via `uv`); Temurin JDK 25 in the java, java-docker, java-angular, x86, snes, 68k and kicad variants
 *   **Agent Stack:**
     *   **Claude Code:** CLI interface for Anthropic's models.
     *   **Serena:** Autonomous agent acting as an MCP (Model Context Protocol) server.
@@ -22,15 +22,15 @@
 
 | Variant   | Domain                      | Language Detection Priority          | Extra Toolchain                          |
 | --------- | --------------------------- | ------------------------------------ | ---------------------------------------- |
-| `java`    | Java development            | Java → Python → Go → Rust → TS       | JDK 21, JDT-LS + Lombok, Maven          |
+| `java`    | Java development            | Java → Python → Go → Rust → TS       | JDK 25, JDT-LS + Lombok, Maven          |
 | `c`       | C/C++ development           | C/C++ → Python → Go → Rust → TS      | clangd (apt, used by Serena)            |
 | `c-pico`  | Raspberry Pi Pico firmware  | C/C++ → Python → Go → Rust → TS      | Pico SDK, RISC-V toolchain, picotool, OpenOCD, clangd |
 | `x86`     | x86/DOS binary analysis     | Binary (com/exe/asm) — no Serena project | Ghidra 12.1.4, REA MCP server (DOS MZ/COM, PE, ELF), nasm, radare2, capstone |
 | `snes`    | SNES ROM analysis           | Binary (sfc/smc/asm) — no Serena project | Ghidra 12.1.4 + SNES loader, nasm, radare2 |
 | `68k`     | 68000/Neo Geo development   | Python → Go → Rust → TS (no asm LSP) | MAME, VASM, VLINK, Ghidra 12.1.4, REA MCP server (raw m68k images) |
 | `image-dev` | Variant dev and testing     | Python → Go → Rust → TS              | Docker Engine, docker compose, rootless DinD |
-| `java-docker` | Java development + container workflows | Java → Python → Go → Rust → TS | JDK 21, JDT-LS + Lombok, Maven, Docker Engine, docker compose, rootless DinD |
-| `java-angular` | Fullstack Java + Angular | Java → Angular → TS → Python (polyglot: all detected are indexed) | JDK 21, JDT-LS + Lombok, Maven, Angular CLI (variant-local Node 24 at /opt/node) |
+| `java-docker` | Java development + container workflows | Java → Python → Go → Rust → TS | JDK 25, JDT-LS + Lombok, Maven, Docker Engine, docker compose, rootless DinD |
+| `java-angular` | Fullstack Java + Angular | Java → Angular → TS → Python (polyglot: all detected are indexed) | JDK 25, JDT-LS + Lombok, Maven, Angular CLI (variant-local Node 24 at /opt/node) |
 | `gowin`   | Gowin FPGA development      | Python (no Verilog LSP)              | Gowin EDA, Yosys, nextpnr, Apicula, openFPGALoader, iVerilog, Verilator, GHDL |
 | `kicad`   | KiCad PCB/EDA design        | Python (no KiCad LSP)                | KiCad 9, KiCAD-MCP-Server (headless SWIG backend) |
 | `arduino` | Arduino Nano / AVR firmware | C/C++ → Python → Go → Rust → TS (.ino not detected) | arduino-cli 1.2.2 + arduino:avr 1.8.8 core, gcc-avr, avr-libc, avrdude, simavr, minicom, clangd |
@@ -66,7 +66,7 @@
 ./build.sh [tag] <variant>
 ```
 
-> **Note:** Java/JDT-LS versions are pinned once in `docker-compose.yml` (the `x-java-toolchain` anchor) for all three Java-bearing variants (`java`, `java-docker`, `java-angular`). Building these Dockerfiles directly with `docker build` fails the toolchain guard; use `./build.sh` (compose-driven), which supplies the required values.
+> **Note:** Java/JDT-LS versions are pinned once in `docker-compose.yml` (the `x-java-toolchain` anchor) for the three Java-bearing variants (`java`, `java-docker`, `java-angular`). Building `Dockerfile.java`, `Dockerfile.java-docker` or `Dockerfile.java-angular` directly with `docker build` fails the toolchain guard; use `./build.sh` (compose-driven), which supplies the required values. JDT-LS carries a pinned sha256 in the anchor, like Lombok, because the `.sha256` file on download.eclipse.org sits on the same origin as the tarball. The other JDK-bearing variants (`x86`, `snes`, `68k`, `kicad`) keep their Temurin pins as Dockerfile ARG defaults at the same JDK 25 build: the anchor is scoped to the three variants that also pin JDT-LS and Lombok, and extending it to all seven would remove the ARG defaults that let those four Dockerfiles build with a bare `docker build`. A JDK bump therefore edits the anchor and the ARG defaults in those four Dockerfiles. apt Maven on JDK 25 prints `sun.misc.Unsafe` WARNING lines from its bundled guava; they are cosmetic.
 
 > **Note:** The java-angular variant also pins `NODE_VERSION` and `ANGULAR_CLI_VERSION` in its own service args (outside the shared anchor); a bare `docker build` on `Dockerfile.java-angular` fails those guards too.
 
@@ -262,6 +262,9 @@
 **snes: 65816 import fails with `Compiler spec "default" is not supported`**
 Ghidra 12.1 removed the `type` attribute of `<prototype>` from its compiler-spec schema, and ghidra-65816 v0.1.0 (written for 12.0.3) still carries `type="unknown"` on its `__unknowncall` prototype, so the validator rejects `65816.cspec` at import. `Dockerfile.snes` strips the attribute at build time behind a grep guard that fails the build once an upstream release no longer needs the patch. Seeing this error at runtime means the image was built without that step.
 
+**snes: build fails in the SnesLoader Gradle step (`Could not determine java version` or `Unsupported class file major version`)**
+The image JDK is 25, but ghidra-snes-loader v0.1.0 ships a Gradle 8.5 wrapper, which cannot run on JDK 25 (Gradle 9.1+ is required). `Dockerfile.snes` installs a throwaway Temurin 21 into `/tmp/gradle-jdk` through `install-jdk.sh`'s `target_dir` argument, runs `./gradlew buildExtension` with `JAVA_HOME` pointed at it, and deletes it in the same `RUN`. Ghidra itself runs on the JDK 25. The `GRADLE_JDK_*` ARGs can be dropped once a SnesLoader release ships a Gradle 9.1+ wrapper.
+
 **gowin: ftdi_sio driver conflict (FTDI VID boards only)**
 If your board uses FTDI VID `0x0403`, the host kernel may autobind the `ftdi_sio` driver, which blocks libusb access from inside the container. Unload the driver on the host before running `openFPGALoader`:
 ```bash

```


**CC-M-007-002** (CLAUDE.md)

**Documentation:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -7,7 +7,7 @@
 | File / Directory          | Contents (WHAT)                                                                                | Read When (WHEN)                                                              |
 | ------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
 | `Dockerfile.base`         | Shared base image: Python, Node.js, Claude Code, Serena (pinned tag via SERENA_VERSION), cli-tools, sudoers, codeuser setup, managed Claude Code settings in /etc/claude-code, the check-tools.sh guard and base tool sheet | Modifying shared infrastructure, adding base packages, changing container-wide Claude Code defaults, bumping the Serena version |
-| `Dockerfile.<variant>`    | 12 variant images: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino (each FROM claude-env-base; the JDK-bearing variants java, java-docker, java-angular, x86, snes, 68k and kicad install it through `resources/snippets/shared/install-jdk.sh`, and the three java variants also use `install-jdtls.sh` and `install-lombok.sh`; x86, snes and 68k install Ghidra through `install-ghidra.sh`, x86 and 68k install the REA MCP server through `install-rea.sh`, and snes pins and patches the 65816/SnesLoader modules); each stages its variant tool sheet and ends with a concat+check RUN; c, c-pico and arduino bake apt clangd for Serena | Modifying variant toolchains, changing variant-specific packages, bumping Ghidra or REA, the 65816 cspec patch |
+| `Dockerfile.<variant>`    | 12 variant images: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino (each FROM claude-env-base; the JDK-bearing variants java, java-docker, java-angular, x86, snes, 68k and kicad install it through `resources/snippets/shared/install-jdk.sh`, and the three java variants also use `install-jdtls.sh` and `install-lombok.sh`; x86, snes and 68k install Ghidra through `install-ghidra.sh`, x86 and 68k install the REA MCP server through `install-rea.sh`, and snes pins and patches the 65816/SnesLoader modules, building SnesLoader on a throwaway JDK 21 that `install-jdk.sh` installs into a `target_dir` and the same RUN deletes); each stages its variant tool sheet and ends with a concat+check RUN; c, c-pico and arduino bake apt clangd for Serena | Modifying variant toolchains, changing variant-specific packages, bumping Ghidra or REA, the 65816 cspec patch |
 | `Dockerfile.java-angular` | Fullstack Java + Angular variant: Java toolchain installed by the shared resources/snippets/shared/install-*.sh scripts with the x-java-toolchain pins (same as Dockerfile.java), variant-local Node 24 at /opt/node (PATH-shadows base apt Node), Angular CLI pinned via the java-angular service args in docker-compose.yml | Modifying the Angular CLI version, the Node version, the Java+Angular toolchain, or java-angular build steps |
 | `Dockerfile.gowin`        | Gowin FPGA variant: OSS toolchain + Gowin EDA for Tang Nano 4K development                     | Modifying Gowin toolchain, EDA URL, USB rules                                 |
 | `Dockerfile.arduino`      | Arduino Nano / AVR variant: apt arduino-cli + AVR toolchain + simavr; arduino:avr core pinned via the compose service arg and installed at build into /opt/arduino15 | Modifying the AVR toolchain, the core pin, or the serial access model |

```


**CC-M-007-003** (resources/snippets/README.md)

**Documentation:**

```diff
--- a/resources/snippets/README.md
+++ b/resources/snippets/README.md
@@ -4,5 +4,5 @@
 
 ## Directory Layout
 
-- `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k and kicad; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes and 68k and `install-rea.sh` by x86 and 68k; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build>`, `install-jdtls.sh <jdtls_version> <jdtls_timestamp>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version>`. A wrong count or an empty argument prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
+- `shared/` holds two groups. Binary helpers (dis16.sh, r216.sh, dump16.sh) are used by both `Dockerfile.snes` and `Dockerfile.x86`. Java toolchain install scripts are used by the JDK-bearing variants: `install-jdk.sh` by java, java-docker, java-angular, x86, snes, 68k and kicad; `install-jdtls.sh` and `install-lombok.sh` by the three java variants. `install-ghidra.sh` is used by x86, snes and 68k and `install-rea.sh` by x86 and 68k; their pins are the `x-ghidra-toolchain` and `x-rea-toolchain` anchors in docker-compose.yml. Sharing rule: a Dockerfile step that two or more variants run identically lives here as a script taking its pins as arguments, so pins stay in docker-compose.yml or the variant Dockerfile ARG defaults while the script owns the URL templates and the procedure exists once. Dockerfiles COPY the scripts into the image at `/usr/local/share/claude-env/install/` and run them with bash. Argument contract: arguments are positional, with a fixed count and order per script: `install-jdk.sh <java_lang_version> <adoptium_version> <adoptium_build> [target_dir]` (optional fourth argument, default `/opt/java/openjdk`; `Dockerfile.snes` passes `/tmp/gradle-jdk` for its build-only JDK 21), `install-jdtls.sh <jdtls_version> <jdtls_timestamp> <jdtls_sha256>`, `install-lombok.sh <lombok_version> <lombok_sha256>`, `install-ghidra.sh <ghidra_version> <ghidra_date> <ghidra_sha256>`, `install-rea.sh <rea_version>`. A wrong count or an empty argument (including an empty `target_dir`) prints a usage line to stderr and exits 2, so an unset compose/ARG pin fails the build instead of producing a malformed URL. Dockerfiles invoke `bash <script>` rather than executing the file directly because the executable bit that COPY preserves depends on the checkout and host file mode (it can be lost on some hosts or filesystems), and a chmod layer would add cost for no gain.
 - `snes/` resources are specific to the SNES analysis variant only.

```


**CC-M-007-004** (resources/snippets/shared/CLAUDE.md)

**Documentation:**

```diff
--- a/resources/snippets/shared/CLAUDE.md
+++ b/resources/snippets/shared/CLAUDE.md
@@ -6,10 +6,10 @@
 
 | File                | Contents (WHAT)                                                                                                                                                                       | Read When (WHEN)                                              |
 | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
-| `install-jdk.sh`    | Temurin JDK download, sidecar checksum verification, extraction to /opt/java/openjdk and CDS dump; args lang/version/build; used by java, java-docker, java-angular, x86, snes, 68k, kicad | Bumping the JDK, changing the Adoptium URL shape              |
+| `install-jdk.sh`    | Temurin JDK download, sidecar checksum verification, extraction to /opt/java/openjdk (or the optional target_dir, used by snes for a build-only JDK 21) and CDS dump; args lang/version/build[/target_dir]; used by java, java-docker, java-angular, x86, snes, 68k, kicad | Bumping the JDK, changing the Adoptium URL shape              |
 | `install-ghidra.sh` | Ghidra release zip download with mandatory sha256, extraction to /opt/ghidra, analyzeHeadless symlink, codeuser ownership; args version/date/digest (x-ghidra-toolchain in docker-compose.yml); used by x86, snes, 68k | Bumping Ghidra, changing the release URL shape |
 | `install-rea.sh`    | REA (npm rea-agents) global install into /opt/rea with the optional frida module removed, /usr/local/bin/rea symlink, version and bundled-skill checks; arg version (x-rea-toolchain); used by x86, 68k | Bumping REA, a build failing at the rea version or skill check |
-| `install-jdtls.sh`  | JDT-LS download and extraction with --no-same-owner; args version/timestamp; used by java, java-docker, java-angular                                                                  | Bumping JDT-LS, rootless-DinD build failures at the jdtls tar |
+| `install-jdtls.sh`  | JDT-LS download over https with mandatory sha256 and extraction with --no-same-owner; args version/timestamp/digest; used by java, java-docker, java-angular                                                                  | Bumping JDT-LS, rootless-DinD build failures at the jdtls tar |
 | `install-lombok.sh` | Lombok jar download with mandatory sha256; args version/digest; used by java, java-docker, java-angular                                                                               | Bumping Lombok                                                |
 | `dis16.sh`          | 16-bit x86 real-mode disassembly via ndisasm                                                                                                                                          | Modifying disassembly workflow, changing ndisasm flags        |
 | `dump16.sh`         | 16-bit x86 objdump wrapper (i8086, Intel syntax)                                                                                                                                      | Modifying hex dump or objdump output format                   |

```


**CC-M-007-005** (.serena/memories/docker-env/integration-points-sdk-additions.md)

**Documentation:**

```diff
--- a/.serena/memories/docker-env/integration-points-sdk-additions.md
+++ b/.serena/memories/docker-env/integration-points-sdk-additions.md
@@ -43,8 +43,9 @@
 # For Go (if not using system version manager)
 golang-go \
 
-# For Java
-openjdk-21-jdk \
+# For Java: do not use an apt openjdk package. The java-family variants install a
+# Temurin JDK (25) with resources/snippets/shared/install-jdk.sh, pinned in the
+# x-java-toolchain anchor of docker-compose.yml.
 ```
 
 #### Development Libraries
@@ -217,8 +218,11 @@
 # LSP-specific settings (if adding new language servers)
 ls_specific_settings:
   java:
-    # Example: Java-specific LSP options
-    javaHome: /usr/lib/jvm/java-21-openjdk-amd64
+    # Repo keys (resources/config/serena_config.java.yml): jdtls_path, lombok_path, jdtls_xmx.
+    # java_home is normally omitted because the image sets JAVA_HOME=/opt/java/openjdk.
+    jdtls_path: /opt/jdtls
+    lombok_path: /opt/lombok/lombok.jar
+    jdtls_xmx: "2G"
 
 # Exclude certain tools (if some are problematic)
 excluded_tools:
@@ -315,8 +319,28 @@
 
 ### Scenario 3: Add Java Support
 ```dockerfile
-# 1. Add to Dockerfile apt-get block
-RUN apt-get install -y openjdk-21-jdk maven
+# 1. Declare the pins, copy the scripts, install Temurin, JDT-LS and Lombok, set the ENV the scripts leave to the caller
+#    (pins come from the x-java-toolchain anchor in docker-compose.yml via build args;
+#    JDT-LS and Lombok are the /opt/jdtls and /opt/lombok that the Serena keys above point at)
+ARG JAVA_LANG_VERSION
+ARG ADOPTIUM_VERSION
+ARG ADOPTIUM_BUILD
+ARG JDTLS_VERSION
+ARG JDTLS_TIMESTAMP
+ARG JDTLS_SHA256
+ARG LOMBOK_VERSION
+ARG LOMBOK_SHA256
+COPY resources/snippets/shared/install-jdk.sh resources/snippets/shared/install-jdtls.sh resources/snippets/shared/install-lombok.sh /usr/local/share/claude-env/install/
+RUN bash /usr/local/share/claude-env/install/install-jdk.sh "${JAVA_LANG_VERSION}" "${ADOPTIUM_VERSION}" "${ADOPTIUM_BUILD}"
+RUN bash /usr/local/share/claude-env/install/install-jdtls.sh "${JDTLS_VERSION}" "${JDTLS_TIMESTAMP}" "${JDTLS_SHA256}"
+RUN bash /usr/local/share/claude-env/install/install-lombok.sh "${LOMBOK_VERSION}" "${LOMBOK_SHA256}"
+RUN chown -R codeuser:codeuser /opt/jdtls /opt/lombok
+ENV JAVA_HOME=/opt/java/openjdk
+ENV PATH="${JAVA_HOME}/bin:${PATH}"
+# Maven from apt; the base image removes /var/lib/apt/lists, so update first
+RUN apt-get update && \
+    apt-get install -y --no-install-recommends maven && \
+    rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*
 
 # 2. Add to init-workspace.sh LANG_EXTENSIONS
 LANG_EXTENSIONS=(

```


## Execution Waves

- W-001: M-001
- W-002: M-002, M-003, M-004, M-006
- W-003: M-005
- W-004: M-007
