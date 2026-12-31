# CLAUDE.md

Reference documentation for users and maintainers. `README.md` at the repository root is the entry point and links here; pages hold the detail it leaves out.

## Index

| File | Contents (WHAT) | Read When (WHEN) |
| --- | --- | --- |
| `providers.md` | Credential variables per provider, routing invariants, network contact outside the provider, provider matrix, Pi / Codex / OpenCode harness notes | Adding or changing a provider or harness, debugging which endpoint a session reaches |
| `launch.md` | `launch.sh` command, `--harness` and `--provider` rules, startup sequence, Serena dashboard, one-container rule, published ports and their variables | Changing launch behaviour, ports or the startup sequence |
| `hardware-access.md` | `--raw-io`, `--kmod` with `--pci-device` (c-kmod), `--usb-disk` (fnirsi1013d): what is granted, refusals, security consequences; mirrored in resources/tools/c-kmod-notes.md and fnirsi1013d-notes.md (edit both) | Changing a hardware switch, reviewing its risks |
| `building.md` | Build steps and image order (harness on top of the variant), build cache and the `--refresh` / `--refresh-harness` switches, migration from the older layout, builder UID/GID bake, version pins and digest rules per variant | Bumping a pin, a build failing at a guard, updating Claude Code or apt packages in built images, freeing disk after the layout change |
| `variants.md` | Language detection per variant, arduino FQBN note, java-docker ports, java-angular caveats (mirrored in resources/tools/java-angular-notes.md; edit both) | Changing detection order or a variant caveat |
| `persistence.md` | State folder contents per harness and variant, what is not persisted, `.claude.json` two-mode persistence | Adding a mount or a persisted path |
| `multi-user-macos.md` | Entrypoint branches (unchanged, remap, root mode), remap mechanics, security stance, macOS support and limits, bash 3.2 rule for host scripts | Debugging a remap or root-mode start, macOS work, editing host-side scripts |
| `troubleshooting.md` | Symptom-and-fix entries, general first and then per variant; the java-docker, gowin, kicad, arduino, c-kmod, REA, android and fnirsi1013d entries are mirrored in resources/tools notes files (edit both) | A launch, build or session problem; editing a mirrored entry |
| `architecture.md` | Key directories, harness layout and hook list, adding a harness or provider, container lifecycle, configuration sources, CLI tool tiers, tool sheets | Understanding how the images and scripts fit together, adding a harness |
