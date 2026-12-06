# claude-env container toolchain: kicad

## Tools (kicad)

| Tool | What | Use when |
| --- | --- | --- |
| `kicad-cli` | Export/DRC/ERC/plot/render | Check, export or render a design |
| `kicad-3dmodels` | Fetches a board's missing 3D models | Before `kicad-cli pcb render` |
| `freeroute` `java` | Headless freerouting on JDK 25 | Autorouting one DSN/SES pair |
| `kicad-autoroute` | Export, freeroute, reimport | Autorouting a .kicad_pcb |

## Environment (kicad)

| Variable | What |
| --- | --- |
| `VARIANT` | Container variant name (`kicad`) |
| `JAVA_HOME` | JDK root |
| `KICAD_BACKEND` | Forces the SWIG backend |
| `FREEROUTING_JAR` | Baked freerouting jar |
| `QT_QPA_PLATFORM` | Offscreen Qt |

## MCP servers (kicad)

| Server | What |
| --- | --- |
| `kicad` | /opt/kicad-mcp on the SWIG backend |

## Notes (kicad)

- `pcbnew` imports only in /opt/kicad-mcp/.venv/bin/python, not `python`.
- No display: SWIG backend only. kicad-cli 9 has no Specctra subcommand.
- Renders are bare until `kicad-3dmodels <board>` has run.
- JLCPCB parts DB persists per project; check its age before trusting stock.
- Read /usr/local/share/claude-env/tools/kicad-notes.md for autorouting, renders, JLCPCB, kicad-cli or pcbnew detail.
