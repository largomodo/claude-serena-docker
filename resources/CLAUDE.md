# CLAUDE.md

Config templates and shell scripts copied into the Docker image at build time.

## Index

| Directory    | Contents (WHAT)                                                                                         | Read When (WHEN)                                                                          |
| ------------ | ------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| `config/`    | Variant Serena configs (java/cpp/auto); project data goes under the harness state folder                                           | Changing Serena behavior, dashboard address                       |
| `scripts/`   | Container ENTRYPOINTs (claude-env-entrypoint with the UID remap and root mode, then variant-aware init with harness hooks), the sourced variant table (variant.sh), mcp-reregister, build-time guards, runtime helpers, KiCad autoroute and 3D-model tools              | Debugging container startup, changing init sequence                       |
| `snippets/`  | Variant-specific Dockerfile resources (snes/; android/ Apktool, blutter and Il2CppDumper wrappers; c-kmod/ device-node and compile-database helpers) and scripts shared by several variant Dockerfiles (shared/: binary helpers, Java/Ghidra/Node/REA install scripts)                        | Adding variant-specific resources, changing Dockerfile COPY paths for variants             |
| `tools/`     | Per-variant tool sheets (base.md + <variant>.md) and notes files that are concatenated into the image and delivered to every agent session by the harness hook; format contract in tools/README.md | Adding or removing a tool or env var in any Dockerfile, changing what agents know about the container, a build failing at check-tools.sh |
| `udev/`      | Host-side udev rules for USB hardware access (Tang Nano 4K VID:PID pairs) and the no-automount rule for the fnirsi1013d variant's `--usb-disk` device | Modifying USB device permissions, adding support for new Tang Nano board revisions, changing the USB ID the automount rule covers |

`resources/scripts/start-dockerd.sh` runs in the final container user's context after the remap of `entrypoint.sh`, which itself starts as the image user and as root; paths either script creates must not depend on the image UID (the DinD socket lives under UID-independent `/run/claude-env`).
