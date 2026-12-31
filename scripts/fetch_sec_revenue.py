#!/usr/bin/env python3
"""Download a company's XBRL facts from the SEC companyfacts API and export
its revenue facts as a dbt seed.

    python scripts/fetch_sec_revenue.py --discover
    python scripts/fetch_sec_revenue.py --concepts A,B --out seeds/sec/salesforce_revenue_facts.csv

Set SEC_USER_AGENT first (the SEC wants every request to say who sent it).
The JSON is cached in _reference/sec/ (git-ignored); --refresh downloads it again.
"""
from __future__ import annotations

import argparse
import csv
import gzip
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

API_URL = "https://data.sec.gov/api/xbrl/companyfacts/CIK{cik}.json"
DEFAULT_CIK = 1108524  # Salesforce
ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / "_reference" / "sec"
FORMS = {"10-Q", "10-K", "10-Q/A", "10-K/A"}
COLUMNS = [
    "concept", "period_start", "period_end", "value_usd",
    "fy", "fp", "form", "filed", "accn", "frame",
]
# CSV column -> key in the SEC fact, where the names differ
FACT_KEY = {"period_start": "start", "period_end": "end", "value_usd": "val"}


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(1)


def user_agent() -> str:
    value = os.environ.get("SEC_USER_AGENT", "").strip()
    if not value:
        fail(
            "SEC_USER_AGENT is not set. The SEC requires every request to say who is\n"
            "making it. Set it to your name and a contact email, then run this again:\n"
            '  PowerShell:  $env:SEC_USER_AGENT = "<your name> <your contact email>"\n'
            '  bash:        export SEC_USER_AGENT="<your name> <your contact email>"'
        )
    return value


def download(cik: str) -> bytes:
    request = urllib.request.Request(
        API_URL.format(cik=cik),
        headers={"User-Agent": user_agent(), "Accept-Encoding": "gzip"},
    )
    print(f"Downloading CIK{cik} from the SEC ...", file=sys.stderr)
    time.sleep(0.2)  # SEC fair access allows 10 requests/second; we make one
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            body = response.read()
    except urllib.error.HTTPError as err:
        if err.code == 403:
            hint = " Check SEC_USER_AGENT: the SEC blocks requests it cannot identify."
        elif err.code == 404:
            hint = " No such CIK, or it has no XBRL facts."
        else:
            hint = ""
        fail(f"SEC returned HTTP {err.code} for CIK{cik}.{hint}")
    except urllib.error.URLError as err:
        fail(f"Could not reach the SEC: {err.reason}")
    if body[:2] == b"\x1f\x8b":  # urllib does not unzip for us
        body = gzip.decompress(body)
    return body


def load_facts(cik: str, refresh: bool) -> dict:
    cache = CACHE_DIR / f"companyfacts_CIK{cik}.json"
    shown = cache.relative_to(ROOT).as_posix()
    downloaded = refresh or not cache.exists()
    if downloaded:
        raw = download(cik)
    else:
        print(f"Using cached {shown} (--refresh to download again)", file=sys.stderr)
        raw = cache.read_bytes()
    try:
        data = json.loads(raw)
    except ValueError:
        fail(
            f"{'The download' if downloaded else shown} is not valid JSON."
            + ("" if downloaded else " Run again with --refresh.")
        )
    if downloaded:  # only cache what parsed
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        tmp = cache.with_suffix(".tmp")
        tmp.write_bytes(raw)
        tmp.replace(cache)
        print(f"Cached {shown}", file=sys.stderr)
    return data


def usd_concepts(data: dict) -> dict[str, list[dict]]:
    """us-gaap concept name -> its USD facts (concepts without USD facts are left out)."""
    gaap = data.get("facts", {}).get("us-gaap", {})
    return {
        name: concept["units"]["USD"]
        for name, concept in gaap.items()
        if concept.get("units", {}).get("USD")
    }


def discover(data: dict) -> None:
    print(data.get("entityName", "(no entityName in the file)"))
    rows = []
    for name, facts in usd_concepts(data).items():
        if "Revenue" not in name:
            continue
        starts = [f["start"] for f in facts if f.get("start")]
        ends = [f["end"] for f in facts if f.get("end")]
        rows.append({
            "name": name,
            "count": len(facts),
            "first_start": min(starts) if starts else "-",
            "last_end": max(ends) if ends else "-",
            "forms": sorted({f["form"] for f in facts if f.get("form")}),
            "fys": sorted({f["fy"] for f in facts if f.get("fy") is not None}, key=str),
        })
    if not rows:
        print("No us-gaap concept with 'Revenue' in its name has USD facts.")
        return
    rows.sort(key=lambda r: r["name"])
    rows.sort(key=lambda r: r["last_end"], reverse=True)  # newest first; ties stay A-Z
    width = max(len(r["name"]) for r in rows)
    for r in rows:
        print(
            f"{r['name']:<{width}}  facts={r['count']:<5}  "
            f"{r['first_start']} -> {r['last_end']}  "
            f"forms={','.join(r['forms'])}  fy={','.join(map(str, r['fys']))}"
        )


def cell(value) -> str:
    if value is None:
        return ""
    if isinstance(value, float) and value.is_integer():
        value = int(value)  # keeps 1.0E10 out of the seed
    return str(value)


def export(data: dict, concepts: list[str], out: Path) -> None:
    available = usd_concepts(data)
    missing = [c for c in concepts if c not in available]
    if missing:
        fail(
            f"Not found in us-gaap with USD facts: {', '.join(missing)}\n"
            "Run --discover to list the revenue concepts."
        )
    rows = []
    for concept in concepts:
        kept = [f for f in available[concept] if f.get("form") in FORMS]
        print(f"  {concept}: {len(kept)} rows")
        for fact in kept:
            row = {"concept": concept}
            for column in COLUMNS[1:]:
                row[column] = cell(fact.get(FACT_KEY.get(column, column)))
            rows.append(row)
    if not rows:
        fail(f"No facts from forms {', '.join(sorted(FORMS))} for those concepts; nothing written.")
    # fixed order so a refreshed seed only differs where the data does
    rows.sort(key=lambda r: (r["concept"], r["period_end"], r["period_start"], r["filed"], r["accn"]))
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=COLUMNS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {out.as_posix()}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--cik", type=int, default=DEFAULT_CIK,
                        help="company CIK, padded to 10 digits (default: %(default)s, Salesforce)")
    parser.add_argument("--refresh", action="store_true",
                        help="download again even if a cached copy exists")
    parser.add_argument("--discover", action="store_true",
                        help="list the us-gaap concepts with 'Revenue' in the name that have USD facts")
    parser.add_argument("--concepts",
                        help="comma-separated us-gaap concept names to export")
    parser.add_argument("--out",
                        help="CSV file to write with --concepts, e.g. seeds/sec/salesforce_revenue_facts.csv")
    args = parser.parse_args(argv)

    if not 0 < args.cik < 10**10:
        parser.error("--cik must be a number of at most 10 digits")
    concepts = list(dict.fromkeys(
        c.strip() for c in (args.concepts or "").split(",") if c.strip()
    ))
    if (args.concepts is None) != (args.out is None):
        parser.error("--concepts and --out go together")
    if args.concepts is not None and not concepts:
        parser.error("--concepts is empty")
    if not args.discover and not concepts:
        parser.error("nothing to do: use --discover, or --concepts with --out")

    data = load_facts(f"{args.cik:010d}", args.refresh)
    if args.discover:
        discover(data)
    if concepts:
        export(data, concepts, Path(args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
