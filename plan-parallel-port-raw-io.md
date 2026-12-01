<!-- planner-state: state_dir=/tmp/planner-42_ezpnx plan_id=d12788f4-d339-4de7-9f6f-15fb0f2b1a12 created_at=2026-11-15T10:09:05.124359 -->
# Plan

## Overview

Docker drops CAP_SYS_RAWIO by default and it cannot be added to a running container or obtained through sudo inside one, so a parallel-port tool such as uCON64 (port base 0x3010 on a PCI/PCIe parallel card) cannot use ioperm/iopl + inb/outb in any claude-env variant. launch.sh takes positional arguments only and offers no way to grant the capability short of hand-editing the docker run line.

**Approach**: Title: Opt-in --raw-io switch for launch.sh. launch.sh gains an option loop that accepts --raw-io in any position (with -- and unknown-option handling) ahead of the unchanged positional block, a variant-independent enable_raw_io capability function that appends --cap-add SYS_RAWIO to SECURITY_ARGS and warns (never fails) on host kernel lockdown or a rootless/userns daemon, a single guarded call after the variant case/esac, a banner line, and an always-passed -e CLAUDE_ENV_RAW_IO=true|false. README.md and CLAUDE.md document the flag, the sudo requirement and the security consequence. No image, build.sh, docker-compose.yml, Dockerfile or tool-sheet change. The optional base tool-sheet note is excluded because base.md is at its 400-token hard cap (DL-009).

## Planning Context

### Decision Log

| ID | Decision | Reasoning Chain |
|---|---|---|
| DL-001 | Raw port I/O is enabled only by a launch.sh command-line flag; no environment-variable or .env equivalent exists | launch.sh:16 sources $SCRIPT_DIR/.env on every launch -> a switch placed there stays on for every later launch without appearing on the command line -> CAP_SYS_RAWIO lets container root disturb host hardware, so it must be visible per launch -> a flag typed on each invocation is the only form that cannot be left on by accident |
| DL-002 | The flag is named --raw-io after the capability it grants, not after the parallel-port use case | --cap-add SYS_RAWIO grants port I/O to every port plus the other operations CAP_SYS_RAWIO gates -> a name such as --parallel-port understates the grant and implies a /dev/parport device passthrough that does not happen -> naming the capability keeps the security consequence legible at the call site |
| DL-003 | Options are parsed by a while/case loop that accepts --raw-io in any position, collects positionals in order into POSITIONAL, treats -- as end of options, routes -h/--help to usage, rejects any other -* argument with an error plus usage, and then resets $@ to the positionals so the $# -lt 2 / VARIANT=$1 / HOST_PATH=$2 / $# -eq 3 block runs unchanged | the positional block at launch.sh:33-42 is the contract every documented invocation relies on -> rewriting it risks changing behaviour for existing calls -> filtering options out first and handing the untouched block positionals only keeps every pre-flag invocation whose arguments do not begin with - identical in effect -> getopts cannot parse long options and a first-argument-only check would reject the natural `launch.sh snes . --raw-io` form, so a plain loop is the smallest construct that meets the any-position requirement. Exceptions to 'behave as before', both confined to arguments beginning with -: (a) the user-agreed rule that any other -* argument is an error means a host path beginning with - now needs a leading -- (R-004); image tags cannot begin with - and variant names never do, so only that rare host path is affected. (b) -h/--help are routed to usage() because once -* is an error, rejecting the conventional help flags with 'unknown option' would be hostile; previously `launch.sh -h` already reached usage via $# -lt 2 and `launch.sh -h <path>` reached it via the unknown-variant arm, so the visible change is only that the error line disappears. Help exits 1 because usage() is the single shared exit path that every misuse branch calls and it hard-codes exit 1; previous -h invocations also exited 1, so keeping 1 preserves the exit status and avoids a second usage variant whose text would have to stay in sync with the four hand-copied usage lines. Do not 'fix' help to exit 0 without splitting usage() deliberately. |
| DL-004 | enable_raw_io is a variant-independent capability function placed after enable_host_adb that appends --cap-add SYS_RAWIO to SECURITY_ARGS and runs the warn-only host preflight; it is called exactly once, guarded by RAW_IO=true, directly after the variant case/esac and never from a variant arm | launch.sh defines one function per capability with a why-comment and all privilege options flow through SECURITY_ARGS into the single docker run line (launch.sh:313) -> following that convention makes the flag work for all 13 variants with no per-arm edits -> calling it after esac lets the *) arm reject an unknown variant before any preflight output or docker info call -> keeping it out of every arm guarantees no variant ever acquires the capability by default |
| DL-005 | --raw-io adds only --cap-add SYS_RAWIO: no seccomp option, no AppArmor option, no --privileged, no --device | moby/profiles seccomp/default.json (fetched 2026-11-15) contains {names:[iopl,ioperm], action:SCMP_ACT_ALLOW, includes:{caps:[CAP_SYS_RAWIO]}} -> Docker's default seccomp profile admits ioperm/iopl once the capability is present -> port I/O uses no /dev node -> the capability alone is sufficient and every further relaxation would widen the grant for no gain; V3 remains only as a host-side check in case the host's Docker ships an older or patched profile |
| DL-006 | launch.sh always passes -e CLAUDE_ENV_RAW_IO=$RAW_IO (true or false) on the docker run line, next to -e VARIANT | capabilities are fixed at container creation and cannot be acquired later -> a person or agent inside who hits EPERM needs to know whether the container was launched with the flag -> an always-present variable answers that without probing /proc and lets them name the exact relaunch command -> same pattern as CLAUDE_JSON_MOUNTED, which launch.sh also always sets |
| DL-007 | Host preflight inside enable_raw_io is warn-only: a warning on stderr when /sys/kernel/security/lockdown is readable and does not contain [none], and a warning when docker info --format {{.SecurityOptions}} contains rootless or userns; the launch proceeds in both cases | kernel lockdown refuses port I/O to every process and a rootless or userns-remapped daemon cannot confer the capability on host ports -> both make --raw-io ineffective and deserve a visible warning -> DOCKER_HOST may name a different machine than the one whose /sys and environment launch.sh inspects, so either probe can be wrong about the actual target -> failing hard on a possibly-wrong probe would block valid launches, so the checks only warn; the rootless token is confirmed by this environment's own daemon reporting [name=seccomp,profile=builtin name=rootless name=cgroupns] |
| DL-008 | Raw-I/O tools are run through sudo inside the container; no setcap or ambient-capability handling is added | --cap-add places SYS_RAWIO in the bounding set while codeuser runs with no effective capabilities -> only a root process can raise it -> codeuser already has passwordless sudo (Dockerfile.base:62) -> documenting `sudo ucon64 ...` reaches the capability with zero image changes, whereas setcap/ambient handling would need per-binary image work that is out of scope |
| DL-009 | The optional base tool-sheet note (prelim M3) is excluded from this plan; agent-facing awareness of CLAUDE_ENV_RAW_IO is left as a follow-up that needs a token-budget decision | resources/tools/README.md sets a hard cap of 400 tokens for base.md and 800 for each concatenated claude-env.md -> measured with cl100k_base on 2026-11-15, base.md is exactly 400 tokens and base+variant is already 790-800 for 68k/android/arduino/kicad/snes/x86 -> even the shortest usable bullet (39 tokens) breaks the base cap and six concatenations -> project docs (tier 2) outrank an item the request itself marks optional, and M1/M2 are fully functional without it -> excluding it avoids silently breaking a documented budget; the banner, README and CLAUDE_ENV_RAW_IO still cover humans |
| DL-010 | Documentation lands in README.md section 3 Launch (usage line plus a paragraph that states the security consequence plainly), a new generic Troubleshooting entry directly after 'Agents do not mention container tools' and before the variant-prefixed entries, and CLAUDE.md (launch.sh index row and Build & Run line); README Architecture is left unchanged | the usage line is hand-copied in four places (launch.sh header, usage(), README.md, CLAUDE.md) -> all four change together or they drift -> the Troubleshooting entry is variant-independent so it belongs with the generic entries, which end at 'Agents do not mention container tools' (README.md:211) -> README Architecture (Container Lifecycle, Persistence Implementation) does not enumerate the env vars launch.sh passes, it only explains CLAUDE_JSON_MOUNTED for the .claude.json mechanism -> adding CLAUDE_ENV_RAW_IO there would start an enumeration that does not exist, so the prelim plan's conditional resolves to no Architecture edit |
| DL-011 | The docker info rootless/userns probe in enable_raw_io runs without a timeout; a hung daemon is explicitly accepted rather than bounded | enable_raw_io runs immediately before the single docker run line, which talks to the same daemon (same DOCKER_HOST) -> if docker info hangs, the docker run that follows would hang identically, so a timeout only moves where the launch blocks and cannot make it succeed -> wrapping it in `timeout` adds a coreutils dependency and a magic number for no user-visible gain, and a timed-out probe would silently skip the warning -> accept the hang; the user interrupts with Ctrl-C exactly as for a hung docker run today, and the probe runs only when --raw-io is given |

### Rejected Alternatives

| Alternative | Why Rejected |
|---|---|
| A new variant or an image change carrying the capability | The capability is a docker run concern; it must apply to all 13 variants and the user already agreed on no image change (ref: DL-004) |
| An environment variable or .env switch (e.g. RAW_IO=1) | launch.sh sources .env on every launch, so the switch could stay on unnoticed for every later launch (ref: DL-001) |
| Naming the flag --parallel-port | Understates what CAP_SYS_RAWIO grants and implies a device passthrough that does not happen (ref: DL-002) |
| --privileged, seccomp=unconfined or AppArmor relaxation | The moby default seccomp profile already allows iopl/ioperm with CAP_SYS_RAWIO; any further relaxation widens the grant for no gain (ref: DL-005) |
| ppdev passthrough (--device /dev/parport0 with a ppdev-built uCON64) | Out of scope; only needed on locked-down hosts and would be a separate plan (ref: DL-005) |
| setcap or ambient capabilities so codeuser can use port I/O without sudo | Needs per-binary image work; passwordless sudo already reaches the bounding-set capability (ref: DL-008) |
| Hard-failing host preflight | DOCKER_HOST may point at another machine than the one whose /sys launch.sh reads, so a wrong probe would block valid launches (ref: DL-007) |
| Calling enable_raw_io from variant arms | The function is variant-independent and an unknown variant must fail before any preflight (ref: DL-004) |
| Minimal parsing that only accepts --raw-io as the first argument, or getopts | First-argument-only rejects `launch.sh snes . --raw-io`; getopts cannot parse long options (ref: DL-003) |
| Adding the base.md Notes bullet anyway (or listing CLAUDE_ENV_RAW_IO in the base.md Environment table) | Notes bullet breaks the 400/800 token hard caps; an Environment-table row fails check-tools.sh because the variable is unset at build time (ref: DL-009) |

### Constraints

- No new variant and no image change for the capability; no edits to build.sh, docker-compose.yml or any Dockerfile (user-specified)
- No edits to resources/tools (base.md tool-sheet note excluded): base.md is at its 400-token cap and six base+variant concatenations are within 10 tokens of the 800-token cap (doc-derived, resources/tools/README.md; DL-009)
- Switch off by default; works for all 13 variants; first-class documented flag named --raw-io, never an environment variable (user-specified)
- Flag accepted in any position; positionals keep their order; -- ends options; other -* is an error plus usage; pre-flag invocations behave as before (user-specified), with the two logged exceptions in DL-003/R-004: -h/--help print usage instead of reaching the variant check, and a host path beginning with - must follow --
- No seccomp/AppArmor relaxation, --privileged or device node (user-specified)
- -e CLAUDE_ENV_RAW_IO=true|false always passed; host preflight warn-only (user-specified)
- Usage line updated together in launch.sh header, usage(), README.md and CLAUDE.md (doc-derived)
- shellcheck launch.sh stays clean (user-specified)
- base.md 400-token and claude-env.md 800-token hard caps (resources/tools/README.md, doc-derived)
- Commit excludes the unrelated modified Dockerfile.68k and untracked plan files (user-specified)
- V1/shellcheck results reported separately from host-only V2-V5; end-to-end success is never claimed from V1 (user-specified)

### Known Risks

- **With --raw-io anything in the container that can sudo, including an agent, can write host I/O ports and hang or compromise the host**: Off by default; per-launch flag; banner line; README states the consequence plainly; never called from a variant arm
- **Host Docker ships a seccomp profile without the iopl/ioperm CAP_SYS_RAWIO rule**: V3 on the host: capability bit set but EPERM on a rootful unlocked host -> relaunch by hand with seccomp=unconfined; if that fixes it, a follow-up adds a small custom profile and records it in the enable_raw_io comment
- **Host runs Secure Boot lockdown, which no container option can bypass**: Preflight warning plus Troubleshooting entry; ppdev passthrough is the separate fallback plan
- **Arguments beginning with - change meaning: a host path beginning with - is now rejected as an unknown option unless it follows --, and -h/--help print usage directly instead of being taken as a variant, host path or tag**: -- keeps such a host path expressible and is documented in the parsing comment; image tags cannot start with - so no valid tag is affected; -h/--help already exited 1 with usage before (as the variant via the unknown-variant arm, or via the $# -lt 2 check), so their exit status is unchanged
- **docker info adds latency, fails, or hangs when the daemon is slow or unresponsive during a --raw-io launch**: Failure: runs only when --raw-io is set, stderr discarded, and the check sits in an if-condition so an error cannot abort the launch. Hang: explicitly accepted without a timeout (DL-011) because the docker run that follows talks to the same daemon and would hang identically, so a timeout would only move the hang; the user still interrupts with Ctrl-C exactly as for a hung docker run today
- **Agents inside the container are not told about CLAUDE_ENV_RAW_IO because the base tool-sheet note is excluded**: Follow-up needs the user's token-budget decision (trim base.md or raise the cap); README Troubleshooting covers humans
- **More than three positionals are still silently tolerated (tag ignored)**: Accepted, not mitigated: tightening is explicitly out of scope for this change. The change does not widen it: the option loop removes --raw-io and -- before the unchanged positional block, so a flag can never become the silently ignored extra positional

## Invisible Knowledge

### System

launch.sh builds one docker run line from arrays filled by per-capability functions; variant arms choose which functions run. --raw-io is the first launch-time option and the first capability enabled independently of the variant. CAP_SYS_RAWIO lands in the bounding set only, so codeuser reaches it through passwordless sudo. CLAUDE_ENV_RAW_IO tells whoever is inside how the container was launched, because capabilities are fixed at container creation.

### Invariants

- enable_raw_io is called only from the RAW_IO guard after the variant esac, never from a variant arm
- Without --raw-io the docker run arguments differ from the pre-flag script only by -e CLAUDE_ENV_RAW_IO=false
- The host preflight never stops a launch
- CLAUDE_ENV_RAW_IO never appears in a tool-sheet ## Environment table (unset at build time, check-tools.sh would fail)
- The usage line exists in four hand-copied places: launch.sh header, usage(), README.md, CLAUDE.md

### Tradeoffs

- Warn-only preflight accepts a possibly useless launch in exchange for never blocking a valid remote-DOCKER_HOST launch
- Capability-only grant relies on the moby default seccomp rule (verified upstream) instead of pre-emptively relaxing seccomp
- Excluding the base tool-sheet note keeps the documented token caps intact at the cost of agents not learning CLAUDE_ENV_RAW_IO from the sheet

## Milestones

### Milestone 1: launch.sh --raw-io switch

**Files**: launch.sh

**Flags**: needs-rationale, security

**Requirements**:

- ./launch.sh [--raw-io] <variant> <host_path> [image_tag] accepts --raw-io before, between or after the positionals
- -- ends option parsing
- -h and --help print usage and exit 1 (same status as every other usage path; see DL-003)
- any other argument starting with - prints "Error: unknown option '<arg>'" and usage and exits 1 before docker is invoked
- with --raw-io the docker run line carries --cap-add SYS_RAWIO for every one of the 13 variants (image-dev and java-docker keep their SYS_ADMIN set alongside it)
- without --raw-io the docker run arguments equal the pre-change arguments plus -e CLAUDE_ENV_RAW_IO=false
- -e CLAUDE_ENV_RAW_IO=true|false is always passed
- an unknown variant still fails with the unknown-variant error before any raw-io preflight
- preflight warnings for kernel lockdown and rootless/userns daemons go to stderr and never stop the launch
- the launch banner prints a raw I/O line only when the flag is set
- shellcheck launch.sh reports nothing

**Acceptance Criteria**:

- V1 table passes with a stub docker first on PATH (prints argv one per line, prints nothing for `docker info`) against a scratch dir: `c /tmp/p` has no SYS_RAWIO and has CLAUDE_ENV_RAW_IO=false and diffs clean against the stashed pre-change script apart from that one -e pair
- `--raw-io c /tmp/p` and `c /tmp/p --raw-io` and `c --raw-io /tmp/p mytag` all carry --cap-add SYS_RAWIO and CLAUDE_ENV_RAW_IO=true and the banner line with image claude-env-c:latest or claude-env-c:mytag
- `--raw-io image-dev /tmp/p` carries both SYS_ADMIN and SYS_RAWIO
- `--bogus c /tmp/p` prints unknown option and usage and exits 1 and the stub records no run call
- `--raw-io nosuch /tmp/p` prints unknown variant and usage and exits 1
- `--raw-io c` prints usage and exits 1
- `-- c /tmp/p` behaves as `c /tmp/p`
- V5 dev check: stub returning [name=rootless] for docker info yields the rootless warning and still reaches docker run
- V5 dev check: the lockdown branch, exercised against a temporary fixture path that is reverted afterwards, prints the lockdown warning and still reaches docker run
- shellcheck launch.sh exits 0
- `-h c /tmp/p` and `--help` each print usage and exit 1 and the stub records no run call

**Tests**:

- No automated test files: launch.sh has no test harness and the repo adds none (doc-derived). Manual V1 stub-docker argument table plus shellcheck run in the image-dev container; V5 preflight branches exercised with the stub and a temporary lockdown fixture; V2/V3/V4 are host-only and reported separately by the user - never claimed from V1

#### Code Intent

- **CI-M-001-001** `launch.sh::header comment`: Header usage line reads `# Usage: ./launch.sh [--raw-io] <variant> <host_path> [image_tag]`; one added line in the same indented style: `#   --raw-io:  adds CAP_SYS_RAWIO for direct port I/O (e.g. a parallel port); off by default`. Variant list and android line unchanged. (refs: DL-001, DL-002, DL-010)
- **CI-M-001-002** `launch.sh::usage`: usage() prints `Usage: $0 [--raw-io] <variant> <host_path> [image_tag]` and, after the image_tag line, `  --raw-io:  Grant CAP_SYS_RAWIO (direct port I/O, e.g. a parallel port); off by default`; all lines still go to stderr and the function still exits 1. (refs: DL-002, DL-010)
- **CI-M-001-003** `launch.sh::option parsing (top level, between usage() and the $# -lt 2 check)`: A comment explains that options may appear anywhere, positionals keep their order and `--` keeps a host path beginning with - expressible. RAW_IO=false and POSITIONAL=() are initialised; a `while [ $# -gt 0 ]` loop with `case "$1"` handles: --raw-io -> RAW_IO=true; -h|--help -> usage; -- -> shift then POSITIONAL+=("$@") then break; -* -> echo "Error: unknown option '$1'" >&2 then usage; * -> POSITIONAL+=("$1"); each iteration ends with shift. After the loop `set -- "${POSITIONAL[@]}"`. The $# -lt 2 / VARIANT / HOST_PATH / $# -eq 3 block that follows is not edited. The script uses set -e without set -u and runs under bash 5, so the empty-array expansion is safe. (refs: DL-001, DL-003)
- **CI-M-001-004** `launch.sh::enable_raw_io`: New capability function directly after enable_host_adb, preceded by a why-comment in the house style covering: opt-in through --raw-io for every variant; SYS_RAWIO lets root in the container call ioperm/iopl for direct inb/outb (e.g. uCON64 on a parallel port); Docker's default seccomp profile admits iopl/ioperm once the capability is granted so nothing else is relaxed; the capability lands in the bounding set only so codeuser reaches it through sudo; it also lets container root disturb host hardware, which is why no variant arm calls it; kernel lockdown (Secure Boot) refuses port I/O to every process and a rootless or userns-remapped daemon cannot confer the capability on host ports, and both are only warned about because DOCKER_HOST may name a machine other than the one this script inspects. Body: SECURITY_ARGS+=(--cap-add SYS_RAWIO); if /sys/kernel/security/lockdown is readable and grep -q '\[none\]' does not match it, echo to stderr `Warning: host kernel lockdown is active (<file contents>); raw port I/O will be refused despite --raw-io`; if `docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'` succeeds, echo to stderr `Warning: Docker daemon is rootless or userns-remapped; --raw-io cannot grant host port I/O`. Both checks sit in if-conditions so set -e cannot abort the launch when docker info fails. (refs: DL-004, DL-005, DL-007, DL-008, DL-011)
- **CI-M-001-005** `launch.sh::call site after variant case/esac`: Immediately after the esac that closes the variant case block: `if [ "$RAW_IO" = true ]; then enable_raw_io; fi`. No variant arm calls enable_raw_io, so the *) arm rejects an unknown variant before the preflight runs. (refs: DL-004)
- **CI-M-001-006** `launch.sh::launch banner`: After the `Image: ${IMAGE_NAME}:${TAG}` echo, when RAW_IO is true print `Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container`; print nothing extra when RAW_IO is false. (refs: DL-001, DL-008)
- **CI-M-001-007** `launch.sh::docker run line`: Adds `-e "CLAUDE_ENV_RAW_IO=$RAW_IO" \` on its own line directly after `-e "VARIANT=$VARIANT" \`; SECURITY_ARGS expansion and every other argument stay as they are. (refs: DL-006)

#### Code Changes

**CC-M-001-001** (launch.sh) - implements CI-M-001-001

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -1,7 +1,8 @@
 #!/bin/bash
 # Container launch script for all claude-env variants.
-# Usage: ./launch.sh <variant> <host_path> [image_tag]
+# Usage: ./launch.sh [--raw-io] <variant> <host_path> [image_tag]
 #   variant:   java | c | c-pico | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android
 #   host_path: host directory mounted to /workspace in the container
 #   image_tag: image tag (default: latest)
+#   --raw-io:  adds CAP_SYS_RAWIO for direct port I/O (e.g. a parallel port); off by default
 #   android: devices are reached only through the host's adb server (no device passthrough)

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -3,5 +3,6 @@
 # Usage: ./launch.sh [--raw-io] <variant> <host_path> [image_tag]
 #   variant:   java | c | c-pico | x86 | snes | 68k | image-dev | java-docker | java-angular | gowin | kicad | arduino | android
 #   host_path: host directory mounted to /workspace in the container
 #   image_tag: image tag (default: latest)
 #   --raw-io:  adds CAP_SYS_RAWIO for direct port I/O (e.g. a parallel port); off by default
+#              accepted in any position; `--` ends options. Command-line only: .env is sourced, so an env switch could stay on unnoticed

```


**CC-M-001-002** (launch.sh) - implements CI-M-001-002

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -25,7 +25,9 @@ TAG="latest"
 usage() {
-    echo "Usage: $0 <variant> <host_path> [image_tag]" >&2
+    echo "Usage: $0 [--raw-io] <variant> <host_path> [image_tag]" >&2
     echo "  variant:   One of: java, c, c-pico, x86, snes, 68k, image-dev, java-docker, java-angular, gowin, kicad, arduino, android" >&2
     echo "  host_path: Path on host to mount to /workspace in container" >&2
     echo "  image_tag: Optional image tag (default: latest)" >&2
+    echo "  --raw-io:  Grant CAP_SYS_RAWIO (direct port I/O, e.g. a parallel port); off by default" >&2
     exit 1
 }
 
 if [ $# -lt 2 ]; then

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -22,4 +22,8 @@
-# The variant list below is a hand-maintained copy of the docker-compose.yml
-# service names (also hand-listed in CLAUDE.md and README.md); generating it
-# from the compose file is deferred (issue-5).
+# usage() is the single exit path for every misuse branch (too few arguments,
+# unknown option, unknown variant) and for -h/--help; exiting 1 keeps the exit
+# status stable. The usage line is hand-copied in four places that change
+# together: the launch.sh header, usage() below, README.md and CLAUDE.md. The
+# variant list is a hand-maintained copy of the docker-compose.yml service
+# names (also hand-listed in CLAUDE.md and README.md); generating it from the
+# compose file is deferred (issue-5).
 usage() {

```


**CC-M-001-003** (launch.sh) - implements CI-M-001-003

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -30,6 +30,28 @@ usage() {
     exit 1
 }
 
+# Options may appear anywhere on the command line; positionals keep their
+# order. `--` ends option parsing so a host path beginning with - stays
+# expressible.
+RAW_IO=false
+POSITIONAL=()
+while [ $# -gt 0 ]; do
+    case "$1" in
+        --raw-io)
+            RAW_IO=true
+            ;;
+        -h|--help)
+            usage
+            ;;
+        --)
+            shift
+            POSITIONAL+=("$@")
+            break
+            ;;
+        -*)
+            echo "Error: unknown option '$1'" >&2
+            usage
+            ;;
+        *)
+            POSITIONAL+=("$1")
+            ;;
+    esac
+    shift
+done
+set -- "${POSITIONAL[@]}"
+
 if [ $# -lt 2 ]; then
     usage
 fi

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -38,6 +38,7 @@
         --raw-io)
             RAW_IO=true
             ;;
+        # Help is routed to usage(); see the exit-status note above usage().
         -h|--help)
             usage
             ;;

```


**CC-M-001-004** (launch.sh) - implements CI-M-001-004

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -203,6 +203,38 @@ enable_host_adb() {
     NETWORK_ARGS+=(--add-host=host.docker.internal:host-gateway)
     if [ -n "${ADB_HOST_SERVER:-}" ]; then
         NETWORK_ARGS+=(-e "ADB_HOST_SERVER=$ADB_HOST_SERVER")
     fi
 }
 
+# Opt-in through --raw-io, for every variant. SYS_RAWIO lets root in the
+# container call ioperm/iopl for direct inb/outb port access (e.g. uCON64 on a
+# parallel port). Docker's default seccomp profile admits iopl/ioperm once the
+# capability is granted, so nothing else is relaxed. The capability lands in
+# the bounding set only: codeuser reaches it through sudo, not directly.
+# It also lets container root disturb host hardware, which is why no variant
+# arm calls this function.
+# Kernel lockdown (Secure Boot) refuses port I/O to every process, and a
+# rootless or userns-remapped daemon cannot confer the capability on host
+# ports. Both are only warned about, because DOCKER_HOST may name a machine
+# other than the one this script inspects.
+enable_raw_io() {
+    SECURITY_ARGS+=(--cap-add SYS_RAWIO)
+    if [ -r /sys/kernel/security/lockdown ] \
+        && ! grep -q '\[none\]' /sys/kernel/security/lockdown; then
+        echo "Warning: host kernel lockdown is active ($(cat /sys/kernel/security/lockdown)); raw port I/O will be refused despite --raw-io" >&2
+    fi
+    if docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'; then
+        echo "Warning: Docker daemon is rootless or userns-remapped; --raw-io cannot grant host port I/O" >&2
+    fi
+}
+
 case "$VARIANT" in
     java)
         enable_maven_cache

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -222,4 +222,8 @@
         echo "Warning: host kernel lockdown is active ($(cat /sys/kernel/security/lockdown)); raw port I/O will be refused despite --raw-io" >&2
     fi
+    # Warn-only: DOCKER_HOST may name a different machine than the one whose
+    # /sys and daemon are inspected here, so failing could block a valid launch.
+    # No timeout: the docker run that follows talks to the same daemon, so a
+    # hung daemon would block that call identically.
     if docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'; then
         echo "Warning: Docker daemon is rootless or userns-remapped; --raw-io cannot grant host port I/O" >&2

```


**CC-M-001-005** (launch.sh) - implements CI-M-001-005

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -269,10 +269,14 @@ case "$VARIANT" in
     c|x86|snes|68k|kicad)
         ;;
     *)
         echo "Error: unknown variant '$VARIANT'" >&2
         usage
         ;;
 esac
 
+if [ "$RAW_IO" = true ]; then
+    enable_raw_io
+fi
+
 echo "Launching container with mounted path: $ABSOLUTE_PATH"
 echo "Project name: $PROJECT_NAME"
 echo "Image: ${IMAGE_NAME}:${TAG}"

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -276,4 +276,6 @@
 esac
 
+# After the case, so an unknown variant fails before any preflight output and
+# no variant arm can enable the capability by default.
 if [ "$RAW_IO" = true ]; then
     enable_raw_io

```


**CC-M-001-006** (launch.sh) - implements CI-M-001-006

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -277,5 +277,8 @@ esac
 echo "Launching container with mounted path: $ABSOLUTE_PATH"
 echo "Project name: $PROJECT_NAME"
 echo "Image: ${IMAGE_NAME}:${TAG}"
+if [ "$RAW_IO" = true ]; then
+    echo "Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container"
+fi
 
 # This is the single first-launch decision. The container never re-derives it:

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -281,3 +281,4 @@
 echo "Image: ${IMAGE_NAME}:${TAG}"
+# Printed on every raw-I/O launch so the elevated grant is visible per session.
 if [ "$RAW_IO" = true ]; then
     echo "Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container"

```


**CC-M-001-007** (launch.sh) - implements CI-M-001-007

**Code:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -306,6 +306,7 @@ docker run -it --rm \
     "${OAUTH_TOKEN_ARGS[@]}" \
     -e "PROJECT_NAME=$PROJECT_NAME" \
     -e "VARIANT=$VARIANT" \
+    -e "CLAUDE_ENV_RAW_IO=$RAW_IO" \
     -p 24282:24282 \
     --init \
     "${DEVICE_ARGS[@]}" \

```

**Documentation:**

```diff
--- a/launch.sh
+++ b/launch.sh
@@ -298,3 +298,6 @@
 fi
 
+# CLAUDE_ENV_RAW_IO is always passed (true or false), like CLAUDE_JSON_MOUNTED:
+# capabilities are fixed at container creation, so whoever is inside reads it
+# to learn whether a relaunch with --raw-io is needed.
 docker run -it --rm \

```


### Milestone 2: Documentation of --raw-io

**Files**: README.md, CLAUDE.md

**Flags**: documentation

**Requirements**:

- README.md section 3 Launch usage line reads `./launch.sh [--raw-io] <variant> /path/to/your/project [tag]`
- a following paragraph states what --raw-io grants and that it is off by default and applies to every variant and that tools run through sudo and that it needs a rootful Docker daemon and a host without kernel lockdown and plainly that anything in the container able to sudo (including an agent) can then write host I/O ports and hang or compromise the host
- README.md Troubleshooting gains the entry `--raw-io: port I/O still fails with "Operation not permitted"` right after 'Agents do not mention container tools' with causes in order of likelihood and the V2 probe
- CLAUDE.md launch.sh index row mentions the optional --raw-io switch adding CAP_SYS_RAWIO for any variant and CLAUDE_ENV_RAW_IO
- CLAUDE.md Build & Run launch line matches the README usage line

**Acceptance Criteria**:

- grep -n 'launch.sh \[--raw-io\]' finds the usage line in launch.sh header and usage() and README.md and CLAUDE.md (four places)
- README Launch paragraph contains the words sudo and rootful and lockdown and an explicit host-compromise warning
- Troubleshooting entry sits between 'Agents do not mention container tools' and the first 'gowin:' entry
- README Architecture section is unchanged
- no edits to resources/tools
- Dockerfile.68k and untracked plan files are not staged with this change

**Tests**:

- Documentation-only: verified by grep for the four usage-line copies and by reading the README section placement; no test files

#### Code Intent

- **CI-M-002-001** `README.md::Usage > 3. Launch`: Usage code block line becomes `./launch.sh [--raw-io] <variant> /path/to/your/project [tag]`. Directly after the code block, a short paragraph: `--raw-io` (any argument position) adds CAP_SYS_RAWIO to the container so root can use direct port I/O (ioperm/iopl, e.g. uCON64 on a parallel port at 0x3010); it is off by default and works with every variant; run such tools with sudo because codeuser holds no effective capabilities; it needs a rootful Docker daemon and a host kernel without lockdown (launch.sh warns but still launches otherwise); and a plain security statement that while enabled anything in the container that can sudo, including an agent running with --dangerously-skip-permissions, can write host I/O ports and use the other CAP_SYS_RAWIO operations, which can hang or compromise the host, so enable it only for the session that needs it. Mention that the container sees CLAUDE_ENV_RAW_IO=true|false and that the capability cannot be added to a running container. (refs: DL-001, DL-002, DL-006, DL-007, DL-008, DL-010)
- **CI-M-002-002** `README.md::Troubleshooting`: New bold-titled entry `--raw-io: port I/O still fails with "Operation not permitted"` placed after 'Agents do not mention container tools' and before the first variant-prefixed entry. Causes in order of likelihood: the tool was not run through sudo; the container was launched without --raw-io (`echo $CLAUDE_ENV_RAW_IO` shows false; capabilities are fixed at container creation, so exit and relaunch with the flag); host kernel lockdown (`cat /sys/kernel/security/lockdown` on the host must show [none]; Secure Boot off or lockdown disabled; no container-side workaround - ppdev passthrough would be the alternative and is not provided); a rootless or userns-remapped Docker daemon on the host; host lp/parport_pc activity on the same port interfering with a transfer. Diagnostic block inside the container: `echo "$CLAUDE_ENV_RAW_IO"` (true); `echo $(( (0x$(awk '/CapBnd/{print $2}' /proc/self/status) >> 17) & 1 ))` (1, bit 17 = CAP_SYS_RAWIO); `sudo python3 -c 'import ctypes,os; l=ctypes.CDLL(None,use_errno=True); r=l.ioperm(0x3010,3,1); print(r, os.strerror(ctypes.get_errno()) if r else "ok")'` (0 ok). If the capability bit is 1 and ioperm still returns EPERM on a rootful host without lockdown, note the seccomp check: relaunch once by hand with --security-opt seccomp=unconfined to confirm the host Docker's profile differs. (refs: DL-005, DL-006, DL-007, DL-008, DL-010)
- **CI-M-002-003** `CLAUDE.md::Index table launch.sh row and Build & Run`: launch.sh index row What column: after the capability-function list, add 'an optional --raw-io switch (any position) adding CAP_SYS_RAWIO for any variant, passed to the container as CLAUDE_ENV_RAW_IO' alongside the existing CLAUDE_JSON_MOUNTED mention. Build & Run launch command becomes `./launch.sh [--raw-io] <variant> /path/to/your/project [tag]`. (refs: DL-010)

#### Code Changes

**CC-M-002-001** (README.md)

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -82,8 +82,10 @@
 ### 3. Launch
 Mount a local project directory to the container's workspace:
 ```bash
-./launch.sh <variant> /path/to/your/project [tag]
+./launch.sh [--raw-io] <variant> /path/to/your/project [tag]
 ```
+
+`--raw-io` adds `CAP_SYS_RAWIO` to the container (`--cap-add SYS_RAWIO`) so tools can use `ioperm`/`iopl` and `inb`/`outb` on host I/O ports, for example uCON64 on a PCI/PCIe parallel card. It is named for the capability, not the device: `--parallel-port` would understate what `CAP_SYS_RAWIO` grants and imply `/dev/parport*` passthrough, which does not happen. It is off by default, applies to every variant, and is accepted in any position (`--` ends option parsing; a host path beginning with `-` needs it). It is a command-line flag only, with no `.env` or environment equivalent, because `launch.sh` sources `.env` and a switch there could stay on unnoticed. The capability sits in the bounding set only, so run the tool through `sudo` (`sudo ucon64 ...`); `codeuser` itself has no effective capability. Port I/O needs no `/dev` node, and Docker's default seccomp profile admits `ioperm`/`iopl` once `CAP_SYS_RAWIO` is present, so no seccomp, AppArmor or `--privileged` relaxation is added. It requires a rootful Docker daemon on the host and a host kernel without lockdown; `launch.sh` warns about either condition and still launches, because `DOCKER_HOST` may name a different machine than the one it inspects. **Security consequence:** anything in the container that can use `sudo`, including an agent, can then write host I/O ports and hang or compromise the host. Launch with the flag only for sessions that need it. The container receives `CLAUDE_ENV_RAW_IO=true|false`; capabilities are fixed at container creation, so enabling it later means relaunching.
 
 On startup, the container:
 1. Pulls Claude Code configuration from GitHub

```


**CC-M-002-002** (README.md)

**Documentation:**

```diff
--- a/README.md
+++ b/README.md
@@ -211,5 +211,19 @@
 **Agents do not mention container tools**
 Check `/memory` for the `@claude-env.md` import. Run `check-tools.sh ~/.claude/claude-env.md` in the container to verify the sheet is self-consistent. A missing import usually means the `~/.claude` checkout predates the claude-config hook commit — run `git pull`.
 
+**--raw-io: port I/O still fails with "Operation not permitted"**
+Check in this order:
+- The tool is not run through `sudo`. The capability is in the bounding set only; `codeuser` cannot use it directly.
+- The container was launched without `--raw-io`. Run `echo $CLAUDE_ENV_RAW_IO`; if it prints `false`, exit and relaunch with `./launch.sh --raw-io <variant> <path>`, since capabilities cannot be added to a running container.
+- Host kernel lockdown (Secure Boot) refuses port I/O to every process regardless of capability. Run `cat /sys/kernel/security/lockdown` on the host; the active mode is in brackets and must be `[none]`. There is no container-side workaround.
+- The host Docker daemon is rootless or userns-remapped, which cannot confer the capability over host ports. `docker info --format '{{.SecurityOptions}}'` shows `rootless` or `userns`.
+- Host `lp`/`parport_pc` drivers using the same port and interfering with the transfer. Run `lsmod | grep -E 'lp|parport_pc'` on the host; unload them (`sudo rmmod lp parport_pc`) or blacklist them while the tool runs.
+- If the diagnostic below prints `1` and the other causes are ruled out, the host's seccomp profile may be stricter than Docker's default, which admits `ioperm`/`iopl` once `CAP_SYS_RAWIO` is present. The fallback is a small custom seccomp profile allowing those two syscalls; `--privileged` and `seccomp=unconfined` are not needed.
+
+Diagnostic inside the container (prints `1` when `CAP_SYS_RAWIO`, bit 17, is in the bounding set; the startup warnings from `launch.sh` cover the lockdown and rootless cases):
+```bash
+echo $(( (0x$(awk '/CapBnd/{print $2}' /proc/self/status) >> 17) & 1 ))
+```
+
 **gowin: pragma protect / encrypted IP cores fail in OSS flow**
 The `fifo_hs.v` and other IP cores using `pragma protect` (encrypted IP) only work with the proprietary Gowin EDA (`gw_sh` or IDE). The OSS Yosys/Apicula flow cannot decrypt these cores. Use Gowin EDA for designs that require encrypted IP.

```


**CC-M-002-003** (CLAUDE.md)

**Documentation:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -14,1 +14,1 @@
-| `launch.sh`               | Variant-aware launcher: accepts variant as first arg, per-variant capability functions (mounts, serial/USB devices, rootless DinD, ports, the android host-adb mapping and blutter cache), usage-and-exit on an unknown variant, passes the first-launch verdict to the container as CLAUDE_JSON_MOUNTED | Changing startup behavior, bind mount configuration                      |
+| `launch.sh`               | Variant-aware launcher: accepts the variant as first positional (`--raw-io` may sit in any position), per-variant capability functions (mounts, serial/USB devices, rootless DinD, ports, the android host-adb mapping and blutter cache), usage-and-exit on an unknown variant, optional `--raw-io` switch adding CAP_SYS_RAWIO for any variant (variant-independent, called after the variant case), passes the first-launch verdict to the container as CLAUDE_JSON_MOUNTED and the switch state as CLAUDE_ENV_RAW_IO | Changing startup behavior, bind mount configuration, raw port I/O                      |

```


**CC-M-002-004** (CLAUDE.md)

**Documentation:**

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -30,3 +30,3 @@
 # Launch a variant container with a host project mounted at /workspace
-./launch.sh <variant> /path/to/your/project [tag]
+./launch.sh [--raw-io] <variant> /path/to/your/project [tag]
 ```

```


## Execution Waves

- W-001: M-001, M-002
