"""Relevance check: every metric must state the decision it serves.

Reads dbt's manifest (default: target/manifest.json, written by `dbt parse`) and checks
that every mart model (models/marts/) has a non-empty description and meta with an
owner, a decision and a grain. A mart that cannot say who owns it, which decision it
supports and what one row means has no reason to exist.

Usage:
    python scripts/check_relevance.py [path/to/manifest.json]

Exit code 0 if every mart passes; 1 if any mart is missing something, or no marts are found.
"""
import json
import sys
from pathlib import Path

REQUIRED_META = ("owner", "decision", "grain")
DEFAULT_MANIFEST = Path(__file__).resolve().parent.parent / "target" / "manifest.json"


def is_blank(value):
    return value is None or not str(value).strip()


def mart_nodes(manifest):
    """Model nodes of this package whose file is under models/marts/, sorted by name."""
    project = manifest.get("metadata", {}).get("project_name")
    marts = []
    for node in manifest.get("nodes", {}).values():
        if node.get("resource_type") != "model":
            continue
        if project and node.get("package_name") != project:
            continue
        path = (node.get("original_file_path") or "").replace("\\", "/")
        if path.startswith("models/marts/"):
            marts.append(node)
    return sorted(marts, key=lambda n: n.get("name", ""))


def missing_fields(node):
    meta = (node.get("config") or {}).get("meta") or node.get("meta") or {}
    missing = []
    if is_blank(node.get("description")):
        missing.append("description")
    missing.extend(field for field in REQUIRED_META if is_blank(meta.get(field)))
    return missing


def main(argv):
    manifest_path = Path(argv[1]) if len(argv) > 1 else DEFAULT_MANIFEST
    try:
        with open(manifest_path, encoding="utf-8") as f:
            manifest = json.load(f)
    except (OSError, json.JSONDecodeError) as err:
        print(f"Cannot read manifest {manifest_path}: {err}", file=sys.stderr)
        print("Run `dbt parse` first, or pass the path to a manifest.json.", file=sys.stderr)
        return 1

    marts = mart_nodes(manifest)
    failed = 0
    for node in marts:
        missing = missing_fields(node)
        if missing:
            failed += 1
            print(f"{node['name']}: MISSING: {', '.join(missing)}")
        else:
            print(f"{node['name']}: OK")

    print(f"Relevance check: {len(marts)} marts, {failed} missing")
    return 1 if failed or not marts else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
