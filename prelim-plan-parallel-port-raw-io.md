# Plan: opt-in raw port I/O switch (`--raw-io`) for `launch.sh`

## Context

The user wants to drive a parallel-port device (uCON64, port base `0x3010`, i.e. a
PCI/PCIe parallel card) from inside a claude-env container. uCON64 talks to the port
with direct port I/O (`ioperm`/`iopl` + `inb`/`outb`), which the kernel only permits to
a process holding `CAP_SYS_RAWIO`. Docker drops that capability by default, and it
cannot be added to a running container or obtained through `sudo` inside one.

Decision (already agreed): **no new variant and no image change for the capability
itself**. `launch.sh` gets an opt-in switch, off by default, that works for all 13
variants and adds `--cap-add SYS_RAWIO` to the `docker run` line. The user expects to
use it repeatedly, so it must be a first-class, documented flag rather than a
hand-edited `docker run`.

Outcome: `./launch.sh --raw-io <variant> <host_path> [tag]` starts the same image as
before with raw port I/O available to root in the container (`sudo ucon64 ...`);
without the flag, the `docker run` line is identical to today's.

Out of scope: installing uCON64 into any image (no image ships it today), ppdev
(`/dev/parport*`) passthrough, and any change to `build.sh`, `docker-compose.yml` or
the variant Dockerfiles.

## Facts the design rests on

| Fact | Source |
|---|---|
| Every variant expands `SECURITY_ARGS` into the one `docker run` line | `launch.sh:313` |
| Only `enable_rootless_dind` (image-dev, java-docker) writes `SECURITY_ARGS` today | `launch.sh:131` |
| `launch.sh` takes positional args only: `<variant> <host_path> [image_tag]` | `launch.sh:33-42` |
| `launch.sh` sources `.env`, so an env-var switch placed there would stay on for every launch | `launch.sh:16` |
| `codeuser` has passwordless sudo, so root (and with it the bounding-set capability) is reachable | `Dockerfile.base:62` |
| `check-tools.sh` requires every variable in a sheet's `## Environment` table to be non-empty at build time | `resources/scripts/check-tools.sh:32,81` |
| No automated tests exist for `launch.sh` | repo search |
| Docker's default seccomp profile permits `ioperm`/`iopl` when `CAP_SYS_RAWIO` is granted | from memory of the moby default profile; **not verified in this session** (see Verification V3) |
| Raw I/O cannot be exercised in the image-dev container this plan was written in (rootless inner Docker, no parallel port) | environment |

## Design decisions

1. **Command-line flag, not an environment variable.** `--raw-io` is visible on each
   launch and cannot be left on by accident through `.env`. No `.env`/shell-variable
   equivalent is added.
2. **Named for the capability, not the device.** `--raw-io` grants port I/O in general
   (and the other things `CAP_SYS_RAWIO` gates); calling it `--parallel-port` would
   understate what is granted and imply device passthrough that does not happen.
3. **Flag accepted in any position.** `./launch.sh --raw-io snes .` and
   `./launch.sh snes . --raw-io` both work; positionals keep their order. `--` ends
   option parsing for a host path that begins with `-`. Any other `-*` argument is an
   error followed by usage. Existing invocations behave exactly as before.
4. **Variant-independent capability function.** `enable_raw_io` follows the existing
   "one function per capability" convention and appends to `SECURITY_ARGS`. It is
   called once after the variant `case` block (so an unknown variant still fails
   first), not from any variant arm.
5. **Capability only; no seccomp/AppArmor relaxation, no `--privileged`, no device
   node.** Port I/O needs no `/dev` entry. For image-dev and java-docker the extra
   capability is simply added next to the rootless-DinD set.
6. **The container is told.** `launch.sh` always passes `-e CLAUDE_ENV_RAW_IO=true|false`
   (same pattern as `CLAUDE_JSON_MOUNTED`), so a person or agent inside can tell how the
   container was started without probing, and can name the exact relaunch command.
7. **Host preflight is warn-only.** With `--raw-io`, `launch.sh` warns (and still
   launches) when the host kernel is in lockdown or the Docker daemon is rootless /
   userns-remapped, because the capability is ineffective in both cases. Warn-only
   because `DOCKER_HOST` may point at a different machine than the one `launch.sh`
   reads `/sys` on.
8. **Use through sudo.** `--cap-add` puts the capability in the bounding set; the
   non-root `codeuser` gets no effective capabilities. Documentation says
   `sudo ucon64 ...`. No setcap/ambient-capability handling is added.

## Implementation steps

### M1 — `launch.sh` (the functional change; no image rebuild)

1. **Header comment (lines 2-7):** change the usage line to
   `./launch.sh [--raw-io] <variant> <host_path> [image_tag]` and add one line:
   `--raw-io: adds CAP_SYS_RAWIO for direct port I/O (parallel port); off by default`.
2. **`usage()` (lines 25-31):** same usage line plus an option line, e.g.
   `  --raw-io:  Grant CAP_SYS_RAWIO (direct port I/O, e.g. a parallel port); off by default`.
3. **Option parsing:** insert after `usage()` and before the `$# -lt 2` check:

   ```bash
   # Options may appear anywhere; positionals keep their order. `--` ends option
   # parsing so a host path beginning with `-` stays expressible.
   RAW_IO=false
   POSITIONAL=()
   while [ $# -gt 0 ]; do
       case "$1" in
           --raw-io) RAW_IO=true ;;
           -h|--help) usage ;;
           --) shift; POSITIONAL+=("$@"); break ;;
           -*) echo "Error: unknown option '$1'" >&2; usage ;;
           *) POSITIONAL+=("$1") ;;
       esac
       shift
   done
   set -- "${POSITIONAL[@]}"
   ```

   The existing `$# -lt 2`, `VARIANT="$1"`, `HOST_PATH="$2"`, `$# -eq 3` logic stays
   untouched and now sees positionals only.
4. **Capability function:** add next to the other capability functions (after
   `enable_host_adb`), with a comment in the house style explaining why:

   ```bash
   # Raw port I/O for every variant, opt-in through --raw-io. SYS_RAWIO lets root
   # in the container call ioperm/iopl (direct inb/outb, e.g. uCON64 on a
   # parallel port); the default seccomp profile admits both once the capability
   # is granted, so nothing else is relaxed. The capability lands in the bounding
   # set only: codeuser reaches it through sudo. It also lets container root
   # disturb host hardware, which is why no variant arm calls this.
   # Two host conditions defeat it and are only warned about, because DOCKER_HOST
   # may name a machine other than the one this script inspects: kernel lockdown
   # (Secure Boot) refuses port I/O to any process, and a rootless or
   # userns-remapped daemon cannot confer the capability on the host's ports.
   enable_raw_io() {
       SECURITY_ARGS+=(--cap-add SYS_RAWIO)
       if [ -r /sys/kernel/security/lockdown ] \
           && ! grep -q '\[none\]' /sys/kernel/security/lockdown; then
           echo "Warning: host kernel lockdown is active ($(cat /sys/kernel/security/lockdown)); raw port I/O will be refused despite --raw-io" >&2
       fi
       if docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -Eq 'rootless|userns'; then
           echo "Warning: Docker daemon is rootless or userns-remapped; --raw-io cannot grant host port I/O" >&2
       fi
   }
   ```

5. **Call site:** directly after the variant `esac` (line 275):

   ```bash
   if [ "$RAW_IO" = true ]; then
       enable_raw_io
   fi
   ```

6. **Launch banner (lines 277-279):** when on, add
   `echo "Raw port I/O: enabled (CAP_SYS_RAWIO) -- use sudo inside the container"`.
   Print nothing extra when off.
7. **`docker run` line:** add `-e "CLAUDE_ENV_RAW_IO=$RAW_IO" \` next to
   `-e "VARIANT=$VARIANT"`.
8. Run `shellcheck launch.sh`; it must stay clean.

### M2 — Documentation (no image rebuild)

1. **`README.md` §3 Launch (line ~84):** usage line becomes
   `./launch.sh [--raw-io] <variant> /path/to/your/project [tag]`, followed by a short
   paragraph: what the switch grants, that it is off by default and applies to every
   variant, that tools must run through `sudo`, and that it requires a rootful Docker
   daemon and a host without kernel lockdown.
2. **`README.md` Troubleshooting:** new entry
   **`--raw-io: port I/O still fails with "Operation not permitted"`**, placed after the
   generic entries and before the variant-prefixed ones (after "Agents do not mention
   container tools", line ~211). Content, in order of likelihood:
   - not run through `sudo`;
   - container launched without `--raw-io` (`echo $CLAUDE_ENV_RAW_IO`; capabilities are
     fixed at container creation, so exit and relaunch);
   - host kernel lockdown (`cat /sys/kernel/security/lockdown` on the host; Secure Boot
     must be off or lockdown set to `none`);
   - rootless / userns-remapped Docker on the host;
   - host `lp`/`parport_pc` activity on the same port interfering with the transfer.
   Include the one-line probe from Verification V2 as the diagnostic.
3. **`README.md` Architecture:** if the "Container Lifecycle" / "Configuration" prose
   enumerates what `launch.sh` passes to the container, add `CLAUDE_ENV_RAW_IO` there;
   otherwise leave it.
4. **`/workspace/CLAUDE.md`:** extend the `launch.sh` index row ("... optional `--raw-io`
   switch adding CAP_SYS_RAWIO for any variant, passed to the container as
   `CLAUDE_ENV_RAW_IO`") and change the Build & Run launch line to
   `./launch.sh [--raw-io] <variant> /path/to/your/project [tag]`.

### M3 — In-container tool sheet note (optional; needs a base + variant rebuild to appear)

1. **`resources/tools/base.md`, `## Notes (all variants)`:** add one bullet:
   `Raw port I/O (ioperm/iopl, e.g. a parallel port) works only when launched with
   ./launch.sh --raw-io: CLAUDE_ENV_RAW_IO is then "true"; run the tool through sudo.
   Otherwise it cannot be enabled from inside -- ask for a relaunch.`
   It goes under Notes, **not** in the `## Environment` table: `check-tools.sh` fails
   the build for any table variable that is empty at build time, and this one is set
   only at launch.
2. Check whether `resources/tools/CLAUDE.md` or `resources/tools/README.md` describes
   the base sheet's notes in a way this bullet contradicts; update if so.
3. M1 and M2 are fully functional without M3. M3 only changes what agents inside the
   container read in `~/.claude/claude-env.md`, and takes effect at the next
   `./build.sh`.

## Verification

**V1 — argument handling, runnable anywhere (including this container).** Put a stub
`docker` first on `PATH` that prints its arguments one per line (and prints nothing for
`docker info`), then run against a scratch directory (the script creates
`.claudeproject/` in it):

| Invocation | Expected |
|---|---|
| `launch.sh c /tmp/p` | no `--cap-add SYS_RAWIO`; `CLAUDE_ENV_RAW_IO=false`; all other arguments identical to the pre-change script's (diff against `git stash` output) |
| `launch.sh --raw-io c /tmp/p` | `--cap-add`, `SYS_RAWIO` present; `CLAUDE_ENV_RAW_IO=true`; banner line printed |
| `launch.sh c /tmp/p --raw-io` and `launch.sh c --raw-io /tmp/p mytag` | same as above; image `claude-env-c:latest` / `:mytag` |
| `launch.sh --raw-io image-dev /tmp/p` | both `SYS_ADMIN` and `SYS_RAWIO` present |
| `launch.sh --bogus c /tmp/p` | "unknown option", usage, exit 1, stub never called |
| `launch.sh --raw-io nosuch /tmp/p` | "unknown variant", usage, exit 1 |
| `launch.sh --raw-io c` | usage, exit 1 |
| `shellcheck launch.sh` | clean |

**V2 — capability reaches the container (on the real host, any variant):**

```bash
# inside a container launched with --raw-io
echo "$CLAUDE_ENV_RAW_IO"                                   # true
echo $(( (0x$(awk '/CapBnd/{print $2}' /proc/self/status) >> 17) & 1 ))   # 1 (bit 17 = CAP_SYS_RAWIO)
sudo python3 -c 'import ctypes,os; l=ctypes.CDLL(None,use_errno=True); r=l.ioperm(0x3010,3,1); print(r, os.strerror(ctypes.get_errno()) if r else "ok")'   # 0 ok
```

The same three commands in a container launched without the flag must give `false`,
`0`, and `-1 Operation not permitted`.

**V3 — seccomp assumption.** If V2 shows the capability bit set but `ioperm` still
returns EPERM, and the host has no lockdown and a rootful daemon, relaunch once by hand
with `--security-opt seccomp=unconfined` added. If that fixes it, the seccomp
assumption in "Facts" is wrong for this Docker version and `enable_raw_io` must also
carry a seccomp option (prefer a small custom profile over `unconfined`); record the
finding in the function comment.

**V4 — end to end:** `sudo ucon64 --port=0x3010 ...` against the real device, matching
the behaviour the user saw in their earlier tests.

**V5 — preflight warnings:** on a host with Secure Boot lockdown, or with a rootless
daemon, `--raw-io` prints the corresponding warning and still launches. Where no such
host is available, exercise the lockdown branch by temporarily pointing the path at a
fixture file during development, and the rootless branch with the V1 stub returning
`[name=rootless]` for `docker info`.

**V6 (only if M3 is done):** `./build.sh <tag> c` passes `check-tools.sh`, and
`~/.claude/claude-env.md` in the launched container contains the new note.

## Risks / open items for the executor

- **Unverified here:** V2-V5 need the user's host (rootful Docker, the parallel card).
  Only V1 and shellcheck can be run in the image-dev container. Report them
  separately; do not claim the end-to-end path works on the strength of V1.
- **Security while enabled:** with `--raw-io`, anything in the container that can use
  sudo (including an agent) can write host I/O ports and use the other operations
  `CAP_SYS_RAWIO` gates, which can hang or compromise the host. The README paragraph
  must say so plainly; the default stays off.
- **Lockdown has no container-side workaround.** If the user's host runs with Secure
  Boot, the switch cannot help; the fallback is the kernel `ppdev` route
  (`--device /dev/parport0`, uCON64 built with ppdev support), which would be a
  separate plan.
- **Option parsing changes one edge case:** a host path or tag beginning with `-` is
  now rejected unless it follows `--`. Docker tags cannot start with `-`, so only
  unusual paths are affected.
- **Pre-existing behaviour kept:** more than three positionals are still silently
  tolerated (the tag is then ignored); not tightened here.
- **Working tree:** `Dockerfile.68k` is modified and several plan files are untracked
  for unrelated reasons; keep them out of this change's commit.
- **Doc consistency:** the variant list and usage line are hand-copied in the
  `launch.sh` header, `usage()`, `README.md` and `CLAUDE.md`; update all four together.
