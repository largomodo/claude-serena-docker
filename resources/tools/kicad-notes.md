# kicad notes

Condensed from README.md Troubleshooting > kicad (each subsection below
has a mirror there; edit both) and from Dockerfile.kicad decision
comments KI-001..KI-011.

## Backend reality

Only the SWIG file-based backend (`import pcbnew`) works headless. KiCad
9's IPC backend (`kipy`) needs a running GUI and has no plot/export, so
`KICAD_BACKEND=swig` is forced.

## Libraries

The global sym-lib-table and fp-lib-table are the stock KiCad templates,
baked into ~/.config/kicad/<major.minor>/. kicad-cli writes fp-lib-table
on first run but never sym-lib-table, and ~/.config is not bind-mounted,
so both tables are baked; the directory name follows `kicad-cli version`,
so a KiCad upgrade keeps them where KiCad reads them. A project-local
footprint library needs a project fp-lib-table with `${KIPRJMOD}` URIs.

## Renders and 3D models

`kicad-cli pcb render` draws a bare board until `kicad-3dmodels <board>`
has fetched the models. Run it explicitly before a render: no kicad-cli
wrapper and no launch-time fetch calls it, because the 361 MB download is
needed only by boards with missing stock models and a launch cannot know
which board will be rendered. kicad-packages3d is 4.77 GB installed and a
baked subset (about 1.1 GB) still misses the next board's connector, so
the helper extracts only the files a board references (kilobytes) into
/usr/share/kicad/3dmodels, persisted per project in
.claudeproject/kicad-3dmodels. The first fetch needs network, downloads
the .deb into /tmp and runs `sudo apt-get update` when no apt lists exist.
`${KIPRJMOD}` and absolute references are skipped as project-local;
`${KISYS3DMOD}` and .wrl references from older boards count as stock. A
model the helper lists as 'unresolved (not in kicad-packages3d <version>)'
is absent from the kicad-packages3d version apt serves (renamed or dropped
upstream between footprint and package versions): that part renders bare;
the fix is a project-local model referenced through `${KIPRJMOD}`.

## JLCPCB parts database

Empty until the MCP tool download_jlcpcb_database runs (download about
436 MB; converted jlcpcb_parts.db measures 436 MB, 607,566 parts). It lives in
~/.local/share/kicad-mcp/jlcpcb_parts.db, bind-mounted per project from
.claudeproject/kicad-mcp. It is never baked and no start-up job refreshes
it: stock figures are as of the catalog date, so a copy frozen at build
time would present old stock as live, which misleads purchasing. Freshness
is your check: run get_jlcpcb_database_stats first and refresh with
force=true when the catalog is older than a week. Web search is the
fallback when the database is absent.

## Autorouting

`kicad-autoroute` exports `.dsn`, routes it with `freeroute` into `.ses`,
imports the result into a `-routed.kicad_pcb` copy; the original file is
never touched. `.dsn`, `.ses` and `-routed.kicad_pcb` land beside the input.
Rules (clearance, track, via) come from the .kicad_pro beside the board, so
set them first. Zones are not refilled; refill in pcbnew afterwards. Call
`kicad_specctra.py export`/`import` directly with the MCP venv interpreter
(/opt/kicad-mcp/.venv/bin/python) for a single stage.

freerouting needs Java 25 and `-Djava.awt.headless=true` (the `freeroute`
wrapper sets this); `FREEROUTING_JAR` overrides the jar path.

## kicad-cli specifics

kicad-cli has no 'update PCB from schematic'; the MCP sync_schematic_to_board
and create_board_from_schematic tools do it and copy custom fields such as
LCSC. Gerber layer names are F.Silkscreen/B.Silkscreen. `--use-drill-file-origin`
is a bare flag.

## pcbnew scripting

Run scripts with /opt/kicad-mcp/.venv/bin/python. Filter the 'Adding
duplicate image handler' and 'swig/python detected a memory leak' lines
with `grep -v`.

After `BOARD.Remove(item)`, a later `pcbnew.LoadBoard()` in the same
process returns an unusable object (no attribute Zones, not iterable, or
exit 139); use `BOARD.RemoveNative(item)` or remove in a separate
process. Edit existing objects in place where possible (SetStart, SetEnd,
Outline().SetPoint).

## MCP registration

If the kicad MCP tools vanish, re-register manually:
```
claude mcp add kicad \
  -e KICAD_PYTHON=/opt/kicad-mcp/.venv/bin/python \
  -e KICAD_BACKEND=swig \
  -e FREEROUTING_JAR=/opt/freerouting/freerouting.jar \
  -- node /opt/kicad-mcp/dist/index.js
```

This file is prose only: check-tools.sh verifies the sheet's `## Tools` and `## Environment` tables, never the content here.
