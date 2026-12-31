# CLAUDE.md

Scripts shared by two or more variant Dockerfiles.

## Index

| File                | Contents (WHAT)                                                                                                                                                                       | Read When (WHEN)                                              |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| `install-jdk.sh`    | Temurin JDK download, sidecar checksum verification, extraction to /opt/java/openjdk and CDS dump; the asset architecture follows `dpkg --print-architecture` (amd64 -> x64, arm64 -> aarch64, else exit 2); args lang/version/build; used by java, java-docker, java-angular, x86, snes, 68k, kicad, android | Bumping the JDK, changing the Adoptium URL shape              |
| `install-ghidra.sh` | Ghidra release zip download with mandatory sha256, extraction to /opt/ghidra, analyzeHeadless symlink, root-owned and world-readable tree (nothing writes there at runtime; a codeuser-owned tree would be copied by every UID remap); args version/date/digest (x-ghidra-toolchain in docker-compose.yml); used by x86, snes, 68k, android | Bumping Ghidra, changing the release URL shape |
| `install-node.sh`   | Node.js tarball download from nodejs.org with SHASUMS256.txt verification, extraction to /opt/node and a version check; the tarball follows `dpkg --print-architecture` (amd64 -> linux-x64, arm64 -> linux-arm64, else exit 2); arg version; the caller prepends /opt/node/bin to PATH before install-rea.sh or the Angular CLI install; used by x86, 68k, android (REA_NODE_VERSION) and java-angular (NODE_VERSION) | Bumping the Node REA or the Angular CLI runs on, REA exiting with a Node version message |
| `install-rea.sh`    | REA (npm rea-agents) global install into /opt/rea, run on the /opt/node Node, with the optional frida module removed (kept when the second argument keep-frida is given), a /usr/local/bin/rea wrapper that puts /opt/node/bin first on PATH, version and bundled-skill checks; args version[, keep-frida] (x-rea-toolchain); used by x86, 68k (frida removed) and android (frida kept) | Bumping REA, a build failing at the rea version or skill check |
| `install-jdtls.sh`  | JDT-LS download over https with mandatory sha256 and extraction with --no-same-owner; /opt/jdtls stays root-owned and world-readable (the callers chmod, not chown); args version/timestamp/digest; used by java, java-docker, java-angular                                                                  | Bumping JDT-LS, rootless-DinD build failures at the jdtls tar |
| `install-lombok.sh` | Lombok jar download with mandatory sha256; args version/digest; used by java, java-docker, java-angular                                                                               | Bumping Lombok                                                |
| `dis16.sh`          | 16-bit x86 real-mode disassembly via ndisasm                                                                                                                                          | Modifying disassembly workflow, changing ndisasm flags        |
| `dump16.sh`         | 16-bit x86 objdump wrapper (i8086, Intel syntax)                                                                                                                                      | Modifying hex dump or objdump output format                   |
| `r216.sh`           | radare2 launcher pre-configured for 16-bit x86                                                                                                                                        | Modifying radare2 default settings for binary analysis        |

The `install-*.sh` scripts take versions and digests as positional arguments and exit 2 on a missing or empty one; the pins stay in docker-compose.yml or the calling Dockerfile. Each script's header comment states which Dockerfiles call it and which compose anchor owns its pins.

`install-rea.sh` keeps REA's frida module only for the android image; x86 and 68k use the default deletion.

`install-jdk.sh` and `install-node.sh` read the architecture from dpkg, not uname, so the asset matches the image being built.
