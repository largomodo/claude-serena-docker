# Building images

Details behind `./build.sh`; the commands are in the [README](../README.md).

## Build steps

Build the image using the host's UID/GID context: `build.sh` bakes the builder's UID and GID into `codeuser` (a UID or GID of 0 becomes 1000), so the builder needs no remap at launch; other users of the same image are remapped at start (see [multi-user-macos.md](multi-user-macos.md)). `build.sh` needs the docker `compose` and `buildx` plugins and refuses to start without them. A single positional is the tag, not a variant: `./build.sh java` builds every variant with tag `java`; use `./build.sh latest java` for the java variant. On macOS only the variants of `darwin-variants.sh` build (`java`, `java-angular`); `build.sh` refuses any other before the first docker call, and without a variant it builds exactly those.

`--harness` defaults to `claude`. The available harnesses are the directories under `harness/` that hold a `Dockerfile`; `./build.sh -h` lists them. The build has three steps:

| Step | Built from | Image | Contents |
| --- | --- | --- | --- |
| 1 | `Dockerfile.base` | `agent-env-common:<tag>` | Shared base, no harness |
| 2 | `Dockerfile.<variant>` through `docker compose build` | `agent-env-<variant>:<tag>` | The variant toolchain, no harness |
| 3 | `harness/<name>/Dockerfile`, stage `install` | `<name>-env-install:<tag>` | The harness CLI installed once on the shared base |
| 3 | `harness/<name>/Dockerfile`, once per variant | `<name>-env-<variant>:<tag>` | The variant plus the harness copied from the install image |

Only `<name>-env-<variant>` is launched. `agent-env-<variant>` has no harness and `init-workspace.sh` refuses to start in it; a `docker compose build` run by hand produces only those images. `<name>-env-install` exists to be copied from. `docker images` lists it at the size of `agent-env-common` plus the payload; only the payload is extra disk. Removing it is safe: the next `./build.sh` restores it from the build cache, or re-runs the installer if the cache is gone.

The harness sits on top so that the variant layers (JDK, Ghidra, Android SDK and so on) are stored once and shared by every harness, and a harness update rebuilds only the harness layers of each variant (the copied payload plus a few small ones), never a variant toolchain layer.

- **Sharing holds per build of a variant.** Two harnesses share a variant's layers while both were built on the same `agent-env-<variant>` image. After a variant is rebuilt, run `./build.sh --harness <name>` again for every harness in use; until then the other harness keeps the old layers. `tests/entrypoint-remap.sh --harness <name>` fails its layout check when `<name>-env-c:latest` no longer sits on the current `agent-env-c:latest` (the c variant only).
- **Disk.** Each harness payload (about 125 MB for pi, 270 for opencode, 330 for claude, 435 for codex) is stored once per built variant plus once in the install image. One harness with many variants therefore uses more disk than a layout with the harness below the variants; several harnesses on the same large variants use less.

## Build cache and refresh

Without a switch every step is served from the build cache when its inputs are unchanged, so a repeated `./build.sh` in the same month rebuilds nothing, as long as the build cache has not been pruned. Unpinned inputs are then not refreshed: apt packages, the Ubuntu base image, the unpinned `uv pip` installs and the Claude Code installer.

| Switch | Effect | Use |
| --- | --- | --- |
| `--refresh` | Step 1 with `--no-cache --pull`, step 2 and the install image with `--no-cache` | Pick up apt and base-image updates for the selected harness; also re-runs the harness install, so Claude Code is updated |
| `--refresh-harness` | The install image with `--no-cache`; steps 1 and 2 stay cached | Update Claude Code, whose installer is unpinned and whose auto-updater is disabled. The other harnesses are pinned: bump the version `ARG` in `harness/<name>/Dockerfile` instead, which rebuilds without a switch; for them the switch reinstalls the same version |

- With several harnesses, run `--refresh` once, then a plain `./build.sh --harness <name>` for every other harness. A second `--refresh` rebuilds the variants again, so the harness refreshed first no longer shares their layers.
- Claude Code is also re-installed by the next build after any `Dockerfile.base` change, because the install stage builds on `agent-env-common`.
- `--refresh` with a single variant still rebuilds `agent-env-common`, which invalidates the cached layers of every other variant; they rebuild on their next build.
- The per-variant harness builds never get `--no-cache`: they copy from the install image and rebuild on their own when it or the variant image changes.
- The trafilatura user-agent step (last in each harness Dockerfile) looks up the current Chrome major. Its cache-buster is the year and month, so it re-runs on the first build of a month. A failed lookup falls back to the hardcoded major and stays cached until the month ends or a layer below it is rebuilt (`--refresh`, a variant rebuild, a changed harness file or install image).
- Every rebuild leaves the replaced images untagged; `docker image prune` removes them.

## Migrating from the older layout

Earlier versions built `agent-env-common` -> `<name>-env-base` -> `<name>-env-<variant>`. The final image names are unchanged, so `launch.sh` and the state folders need nothing. To free the old layers:

1. Rebuild every harness in use with `./build.sh --harness <name> [tag] [variant]`. A harness that is not rebuilt keeps working on its old images.
2. `docker image rm <name>-env-base:<tag>` for each harness.
3. `docker image prune` removes the replaced, now untagged variant images.
4. `docker builder prune` drops unused build cache. The next `./build.sh` may then re-run steps that would otherwise be cached (for claude, including a fresh installer run).

Peak disk during the migration is about old plus new.

## Version pins

> **Note:** Java/JDT-LS versions are pinned once in `docker-compose.yml` (the `x-java-toolchain` anchor) for the three Java-bearing variants (`java`, `java-docker`, `java-angular`). Building `Dockerfile.java`, `Dockerfile.java-docker` or `Dockerfile.java-angular` directly with `docker build` fails the toolchain guard; use `./build.sh` (compose-driven), which supplies the required values. JDT-LS carries a pinned sha256 in the anchor, like Lombok, because the `.sha256` file on download.eclipse.org sits on the same origin as the tarball. The other JDK-bearing variants (`x86`, `snes`, `68k`, `kicad`) keep their Temurin pins as Dockerfile ARG defaults at the same JDK 25 build: the anchor is scoped to the three variants that also pin JDT-LS and Lombok, and extending it to all seven would remove the ARG defaults that let those four Dockerfiles build with a bare `docker build`. A JDK bump therefore edits the anchor and the ARG defaults in those four Dockerfiles. apt Maven on JDK 25 prints `sun.misc.Unsafe` WARNING lines from its bundled guava; they are cosmetic. apt Maven also pulls `openjdk-25-jre-headless` into `/usr/lib/jvm`; the Temurin JDK at `/opt/java/openjdk` stays the only javac JDK because `ENV PATH` puts its `bin` first, so `java` resolves to Temurin.

> **Note:** The java-angular variant also pins `NODE_VERSION` and `ANGULAR_CLI_VERSION` in its own service args (outside the shared anchor); a bare `docker build` on `Dockerfile.java-angular` fails those guards too.

> **Note:** The arduino variant pins `ARDUINO_AVR_CORE_VERSION` in its own service args; a bare `docker build` on `Dockerfile.arduino` fails that guard too. Its `arduino-cli` comes from apt and trails the upstream release train (Ubuntu update tracking, no checksum/ARG plumbing), and the image is roughly 775 MB larger than base (pinned core with its bundled avr-gcc/avrdude plus package + library indexes ~335 MB, apt AVR toolchain/avrdude/simavr/minicom ~440 MB) so sketch compilation works offline (also stated in the Dockerfile.arduino header; edit both).

> **Note:** Version pins and digests live in `docker-compose.yml` (or a variant Dockerfile ARG default). The shared install scripts in `resources/snippets/shared/` receive them as positional arguments and own the URL templates, so a bump edits one pin and the procedure exists once. Every remote artifact a variant Dockerfile installs is sha256-verified unconditionally; an empty digest fails the build at a guard `RUN` before any download.

> **Note:** The kicad variant pins `FREEROUTING_VERSION` and `FREEROUTING_SHA256` in its own service args; a bare `docker build` on `Dockerfile.kicad` fails that guard too. Likewise the Ghidra pins (`x-ghidra-toolchain`: version, date, sha256) for x86, snes, 68k and android, the REA pins (`x-rea-toolchain`: `REA_VERSION` and `REA_NODE_VERSION`, the Node REA runs on) for x86, 68k and android, and the SNES module tags (`SNES_LOADER_REF`, `GHIDRA_65816_REF`) in the snes service args: the install scripts exit 2 on an empty argument, so a bare `docker build` on those Dockerfiles fails before any download.

> **Note:** The android variant keeps its Temurin pins as Dockerfile ARG defaults like x86 (the five ARG-default Dockerfiles are x86, snes, 68k, kicad and android; eight variants bake a JDK). Its Android pins (JADX, Apktool, SDK zips, Frida, mitmproxy, blutter, Cpp2IL, Il2CppDumper, each with a sha256 where downloaded) live in the android service args of docker-compose.yml, and a bare `docker build` on `Dockerfile.android` fails its guard. **Licensing:** the SDK zips come from dl.google.com under the Android SDK License, so `agent-env-android` and every `<harness>-env-android` image are for local use and are never pushed to a public registry. REA's Frida module is fetched by npm as a prebuilt native binding from GitHub without sha verification (pre-existing in x86/68k before its deletion, kept in android).
