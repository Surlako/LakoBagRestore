"""Build the installable Forever ZIP; never ship repository/dev files."""
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "LakoBagRestore"
toc = (ADDON / "LakoBagRestore.toc").read_text()
version_match = re.search(r"^## Version: ([0-9]+\.[0-9]+\.[0-9]+)$", toc, re.MULTILINE)
if not version_match:
    raise SystemExit("TOC must have a stable semantic version, e.g. 1.0.0")
version = version_match[1]
if not re.search(r"^## Interface: 16001$", toc, re.MULTILINE):
    raise SystemExit("Package must target the Forever client")
files = sorted(p for p in ADDON.iterdir() if p.is_file())
expected = {"Core.lua", "Layouts.lua", "Style.lua", "BankButton.lua", "LakoBagRestore.lua", "LakoBagRestore.toc", "README.txt", "LICENSE.txt"}
if {p.name for p in files} != expected:
    raise SystemExit("Unexpected/missing file in addon package")
for line in toc.splitlines():
    if line and not line.startswith("#") and not (ADDON / line).is_file():
        raise SystemExit(f"Missing TOC file: {line}")
dist = ROOT / "dist"
dist.mkdir(exist_ok=True)
archive = dist / f"LakoBagRestore-v{version}-forever.zip"
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
    for path in files:
        output.write(path, f"LakoBagRestore/{path.name}")
with zipfile.ZipFile(archive) as output:
    if output.testzip() is not None:
        raise SystemExit("Archive failed validation")
print(archive.name)
