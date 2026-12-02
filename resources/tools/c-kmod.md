# claude-env container toolchain: c-kmod

## Tools (c-kmod)

| Tool | What | Use when |
| --- | --- | --- |
| `insmod` `rmmod` `modprobe` `modinfo` `lsmod` | apt kmod; loading needs `sudo` and a `--kmod` launch | Loading a built `.ko` (`make load`), checking `srcversion` |
| `v4l2-ctl` `v4l2-compliance` | apt v4l-utils | Inspecting or conformance-testing `/dev/video*` |
| `arecord` `lspci` `fuser` | apt alsa-utils, pciutils, psmisc | Listing capture cards, PCI IDs, node holders (container processes only) |
| `clangd` | apt clangd; Serena's C/C++ language server | Checking a translation unit (`clangd --check`) |
| `kmod-nodes` `kmod-compdb` | Recreate the card's `/dev` nodes; write `compile_commands.json` | After every module reload; after `make` |

## Environment (c-kmod)

| Variable | What |
| --- | --- |
| `VARIANT` | Container variant name (`c-kmod`) |

## Notes (c-kmod)

- Host kernel headers are bind-mounted read-only. Read `/usr/local/share/claude-env/tools/c-kmod-notes.md` before loading anything: reload loop, host-only steps, risks.
- `CLAUDE_ENV_KMOD` (`true|false`) and `CLAUDE_ENV_PCI_DEVICE` (BDF or empty) are set at launch. A faulty module can hang the host.
- `gcc`/`make` come from the base image.
