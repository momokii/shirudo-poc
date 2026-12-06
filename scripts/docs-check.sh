#!/usr/bin/env bash
# Local Markdown checks: links, anchors, balanced fences, required pages.
# No network access; external URLs are intentionally not fetched here.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

python3 - "$ROOT" <<'PY'
from pathlib import Path
import re
import sys
import urllib.parse

root = Path(sys.argv[1])
files = [root / "README.md"]
files += sorted((root / "docs").glob("*.md"))
files += sorted((root / "examples").glob("*.md"))
files += sorted((root / "lab").glob("*.md"))

def slug(text: str) -> str:
    text = text.strip().lower()
    text = re.sub(r"`", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    text = re.sub(r"[^\w\s-]", "", text)
    return re.sub(r"\s+", "-", text)

def anchors(path: Path) -> set[str]:
    return {
        slug(m.group(2))
        for m in re.finditer(r"^(#{1,6})\s+(.*)$", path.read_text(), re.M)
    }

bad_links = []
bad_anchors = []
bad_fences = []
for path in files:
    text = path.read_text()
    fences = sum(1 for line in text.splitlines() if line.strip().startswith("```"))
    if fences % 2:
        bad_fences.append((path, fences))
    for match in re.finditer(r"\]\(([^)]+)\)", text):
        target = match.group(1).strip()
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        local = urllib.parse.unquote(target.split("#", 1)[0])
        if not local:
            continue
        resolved = (path.parent / local).resolve()
        if not resolved.exists():
            bad_links.append((path, target))
        elif "#" in target:
            fragment = target.split("#", 1)[1]
            if resolved.suffix == ".md" and fragment not in anchors(resolved):
                bad_anchors.append((path, target))

required = [
    root / "docs/start-here.md",
    root / "docs/choose-your-path.md",
    root / "docs/signed-index.md",
    root / "docs/registry-index.md",
    root / "docs/expectations.md",
    root / "docs/post-quantum-keys.md",
    root / "docs/reading-the-e2e-log.md",
    root / "docs/verification.md",
    root / "docs/cli.md",
    root / "docs/registry-negative.md",
    root / "docs/registry-tls.md",
]
missing = [path for path in required if not path.is_file() or not path.read_text().strip()]

for path, target in bad_links:
    print(f"docs-check: broken link in {path.relative_to(root)}: {target}", file=sys.stderr)
for path, target in bad_anchors:
    print(f"docs-check: broken anchor in {path.relative_to(root)}: {target}", file=sys.stderr)
for path, count in bad_fences:
    print(f"docs-check: unbalanced code fences in {path.relative_to(root)}: {count}", file=sys.stderr)
for path in missing:
    print(f"docs-check: missing or empty {path.relative_to(root)}", file=sys.stderr)

if bad_links or bad_anchors or bad_fences or missing:
    print("docs-check: FAIL", file=sys.stderr)
    raise SystemExit(1)

print(f"docs-check: PASS ({len(files)} Markdown files)")
PY
