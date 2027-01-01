"""Compile every chunk with Lua 5.1 and exercise the addon without Source."""

from pathlib import Path
import re
from lupa.lua51 import LuaRuntime

lua = LuaRuntime()
for path in sorted(Path("lua").rglob("*.lua")):
    source = path.read_text(encoding="utf-8")
    lua.compile(source, name="@" + path.as_posix())
    for module in re.findall(r'(?:include|AddCSLuaFile)\("([^"]+)"\)', source):
        if not (Path("lua") / module).is_file():
            raise SystemExit(f"Missing Lua module {module}")

lua.execute('dofile("tests/run.lua")')

for document in [*Path(".").glob("*.md"), *Path("docs").rglob("*.md")]:
    for link in re.findall(r'\]\(([^)]+)\)', document.read_text(encoding="utf-8")):
        if not link.startswith(("https://", "#")) and not (document.parent / link.split("#")[0]).is_file():
            raise SystemExit(f"Broken local link in {document}: {link}")
print("Lua 5.1 compilation, includes and documentation links passed.")
