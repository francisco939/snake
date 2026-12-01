# Local Blender tooling (downloaded 2026-11-29)

These are local, unmodified checkouts kept for reuse by later Blender tasks.
The model in this workspace was produced with the installed **Blender 5.2.5 LTS**
(`D:\Apps\blender\blender.exe`) through its headless Python API.

## Skills

| Folder | Upstream | License | Notes |
| --- | --- | --- | --- |
| `skills/blender-skills/` | https://github.com/arjun988/blender-skills | MIT | 95 skills under `.claude/skills/`; `blender-director`, `blender-modeler`, `stylized-style`, `rendering` were used as reference. |
| `skills/cc-blender-skill/` | https://github.com/RobLe3/cc-blender-skill | MIT | CC plugin with modelling, lookdev, QA and export skills. |

Each skill is a folder with `SKILL.md` and optional references. To use one with a
Claude-compatible client, copy or symlink its folder into the client's skills
directory (for example `~/.claude/skills/`). For DSH, a skill has to be in the
session catalog/plugin bundle; these checkouts are reference material.

## MCP for Blender

`blender-mcp/` is the upstream **ahujasid/blender-mcp** repository
(https://github.com/ahujasid/blender-mcp, GPL-3.0; PyPI package now
`mcp-for-blender`). The addon is `addon.py`; the server is launched with
`uvx mcp-for-blender`.

This was **not wired into DSH** for this job: the scene is generated in one
headless pass, where a GUI socket would add a failure point without adding
capability. Setup if you want interactive control later:

1. Install the addon: Blender → *Edit → Preferences → Add-ons → Install from
   Disk…* → select `tools/blender-mcp/addon.py`; enable **Interface: MCP for
   Blender**.
2. Start the server: open the 3D viewport sidebar (`N`) → **MCP for Blender** →
   **Start MCP Server** (default port 9876).
3. Register the stdio MCP server with your client, e.g. command `uvx`, args
   `mcp-for-blender` (requires `uv`; see the upstream README for the one-line
   installer).
4. In DSH, add the corresponding MCP connection in the profile configuration,
   then start a new session so the tools are registered.

Do not run more than one MCP server instance against the same Blender session.

## Blender version

`D:\Apps\blender\blender.exe` — Blender 5.2.5 LTS (Windows x64, Cycles CPU).
No Blender download was necessary. Python bundled with Blender:
`D:\Apps\blender\5.2\python\bin\python.exe`.
