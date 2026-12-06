# claude-env container toolchain

Describes the container image, not /workspace. Every listed binary is
checked on PATH at build.

## Tools (all variants)

| Tool | What | Use when |
| --- | --- | --- |
| `git` `gcc` `g++` `make` `python3` `uv` `node` `npm` `curl` `shellcheck` | Standard toolchain | Build, compile, manage deps, lint shell |
| `rg` `fdfind` `jq` `yq` | Search + JSON/YAML query (`fd`=`fdfind`) | Search code/text, filter data |
| `web-fetch.sh` `http` | trafilatura fetch; HTTPie | Read a page (WebFetch denied); raw HTTP |
| `pandoc` `pdftotext` `tesseract` | Doc/PDF/image text extraction | Convert formats, extract PDF text, OCR |
| `sqlite3` `litecli` `psql` `pgcli` `csvlook` `csvsql` | DB/CSV clients | Query sqlite/Postgres, inspect CSV |
| `magick` `ffmpeg` `dot` `rsvg-convert` | Image/media/graph rendering | Convert media/SVG, render Graphviz |

## Environment (all variants)

| Variable | What |
| --- | --- |
| `SERENA_HOME` | Serena data dir |

## Notes (all variants)

- MCP `serena` (LSP navigation) is registered for /workspace.
- `python` is Serena's venv, `pip` the cli-tools venv's; install into neither: use `uv venv`/`uvx`, or `sudo apt-get update && sudo apt-get install` (no apt lists ship).
- Runtime state: /workspace/.claudeproject.
- `VARIANT` is listed in each variant sheet, not here.
