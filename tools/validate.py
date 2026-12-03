#!/usr/bin/env python3
"""Check editions and index.json before they are committed.

Usage:
    python tools/validate.py              # latest.json, index.json and every edition
    python tools/validate.py FILE [FILE]  # only the given edition files

Exits with status 1 and prints every problem found if anything is invalid.
"""
from __future__ import annotations

import datetime as dt
import functools
import json
import sys
from pathlib import Path

try:
    from jsonschema import Draft202012Validator
except ImportError:
    sys.exit("jsonschema is missing: run  pip install -r tools/requirements.txt")

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
SCHEMA_PATH = ROOT / "schema" / "edition.schema.json"
NIFTY100_PATH = DATA / "nifty100.json"
LEVEL_RANK = {"high": 0, "medium": 1, "low": 2}

# From this date editions have the market sections (India & Markets, US,
# Forex, Commodities & Crypto, World, Built), chips name the index or pair,
# and any section story may carry a photo.
MARKETS_FROM = dt.date(2026, 12, 4)
SECTION_ORDER = ["indian", "us", "forex", "commodities", "world", "built"]
OLD_SECTION_ORDER = ["india", "world", "currency", "markets", "built"]
SECTION_TITLES = {
    "indian": "India & Markets",
    "us": "US Market",
    "forex": "Forex",
    "commodities": "Commodities & Crypto",
    "world": "World",
    "built": "Built This Week",
    "india": "India",
    "currency": "Currency Desk",
    "markets": "Money & Markets",
}
MAX_STORIES = {
    "indian": 8, "us": 4, "forex": 4, "commodities": 4, "world": 5, "built": 5,
    "india": 5, "currency": 4, "markets": 5,
}
# Broad chips that must name the index or pair instead (from MARKETS_FROM).
RETIRED_CHIPS = {
    "rupee": "use the index chip 'USD/INR' (up = dollar up, rupee weaker)",
    "currency": "use the pair, e.g. 'EUR/USD', 'USD/JPY' or 'DXY'",
}
# Sector details that have their own index chip.
SECTOR_INDEX = {
    "indian_stocks": {
        "IT": "NIFTY IT", "PHARMA": "NIFTY PHARMA", "AUTO": "NIFTY AUTO",
        "FMCG": "NIFTY FMCG", "METAL": "NIFTY METAL", "METALS": "NIFTY METAL",
        "ENERGY": "NIFTY ENERGY", "REALTY": "NIFTY REALTY", "REAL ESTATE": "NIFTY REALTY",
        "BANK": "BANK NIFTY", "BANKS": "BANK NIFTY", "BANKING": "BANK NIFTY",
        "PSU BANK": "PSU BANK", "PSU BANKS": "PSU BANK", "FINANCIALS": "FIN NIFTY",
        "MIDCAP": "NIFTY MIDCAP", "MIDCAPS": "NIFTY MIDCAP",
    },
    "us_stocks": {
        "TECH": "NASDAQ 100", "SMALL CAPS": "RUSSELL 2000", "SMALLCAPS": "RUSSELL 2000",
    },
}
# From this date the Weekend Special comes early Monday (Fri midday to Sun
# night), with a Monday effect and what to watch on every story.
MONDAY_SPECIAL_FROM = dt.date(2026, 11, 9)
IMAGE_EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp")


def load_json(path: Path, errors: list[str]):
    try:
        with path.open(encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        errors.append(f"{path}: file not found")
    except json.JSONDecodeError as e:
        errors.append(f"{path}: not valid JSON ({e})")
    return None


@functools.cache
def nifty100() -> set[str]:
    with NIFTY100_PATH.open(encoding="utf-8") as f:
        return {c["symbol"] for c in json.load(f)["companies"]}


def check_companies(st: dict, bad) -> None:
    """The "Most affected" lists on a story's impact chips."""
    allowed = nifty100()
    for chip in st.get("impact", []):
        sym = chip.get("symbol")
        if sym is not None:
            if chip.get("on") != "company":
                bad(f"story '{st.get('id')}': only a company chip has a symbol")
            elif sym not in allowed:
                bad(f"story '{st.get('id')}': company chip symbol '{sym}' is not in data/nifty100.json")
        hits = chip.get("companies") or []
        if not hits:
            continue
        where = f"story '{st.get('id')}' chip '{chip.get('on')}'"
        if chip.get("on") == "company":
            bad(f"{where}: a company chip doesn't list other companies")
        symbols = [h.get("symbol") for h in hits]
        if len(symbols) != len(set(symbols)):
            bad(f"{where}: the same company is listed twice")
        for sym in symbols:
            if sym not in allowed:
                bad(f"{where}: '{sym}' is not in data/nifty100.json")
        levels = [LEVEL_RANK.get(h.get("level"), 3) for h in hits]
        if levels != sorted(levels):
            bad(f"{where}: most affected companies must be listed strongest first")


def check_market_chips(st: dict, bad) -> None:
    """From MARKETS_FROM: chips name the index or pair, not the broad market."""
    for chip in st.get("impact", []):
        on, detail = chip.get("on"), chip.get("detail")
        where = f"story '{st.get('id')}' chip '{on}'"
        if on in RETIRED_CHIPS:
            bad(f"{where}: {RETIRED_CHIPS[on]}")
        elif on in SECTOR_INDEX:
            if detail is None:
                name = "NIFTY 50' or 'SENSEX" if on == "indian_stocks" else "S&P 500"
                bad(f"{where}: name the index instead ('{name}')")
            elif (idx := SECTOR_INDEX[on].get(detail.strip().upper())) is not None:
                bad(f"{where}: '{detail}' has its own index chip, use '{idx}'")


def schema_errors(validator: Draft202012Validator, doc, label: str) -> list[str]:
    out = []
    for err in sorted(validator.iter_errors(doc), key=lambda e: list(e.absolute_path)):
        where = "/".join(str(p) for p in err.absolute_path) or "(root)"
        out.append(f"{label}: {where}: {err.message}")
    return out


def rule_errors(ed: dict, label: str) -> list[str]:
    """Rules JSON Schema can't express."""
    out = []

    def bad(msg: str):
        out.append(f"{label}: {msg}")

    date = ed.get("date", "")
    slot = ed.get("slot", "")
    if ed.get("edition_id") != f"{date}-{slot}":
        bad(f"edition_id must be '{date}-{slot}'")
    if not ed.get("generated_at", "").startswith(date):
        bad("generated_at must be on the edition's date (IST)")

    try:
        day = dt.date.fromisoformat(date)
    except ValueError:
        bad(f"date '{date}' is not a real date")
        day = None

    # Weekend Special only early Monday (Sunday morning before the switch).
    monday_special = bool(day and day >= MONDAY_SPECIAL_FROM)
    if slot == "weekend":
        if day and day.weekday() != (0 if monday_special else 6):
            bad("slot 'weekend' is only for Monday")
        if ed.get("weekend_special") is None:
            bad("a weekend edition must fill weekend_special")
    elif ed.get("weekend_special") is not None:
        bad("weekend_special must be null except in the weekend slot")

    markets = bool(day and day >= MARKETS_FROM)
    order = SECTION_ORDER if markets else OLD_SECTION_ORDER
    sections = ed.get("sections", [])
    ids = [s.get("id") for s in sections]
    if ids != order:
        bad(f"sections must be {order} in that order, got {ids}")

    seen_story_ids = set()
    leads = []
    for sec in sections:
        sid = sec.get("id")
        if sid in SECTION_TITLES and sec.get("title") != SECTION_TITLES[sid]:
            bad(f"section '{sid}' must be titled '{SECTION_TITLES[sid]}'")
        stories = sec.get("stories", [])
        if sid in MAX_STORIES and len(stories) > MAX_STORIES[sid]:
            bad(f"section '{sid}' has {len(stories)} stories, max {MAX_STORIES[sid]}")
        importances = [s.get("importance", 0) for s in stories]
        if importances != sorted(importances, reverse=True):
            bad(f"section '{sid}' stories must be sorted by importance, highest first")
        for i, st in enumerate(stories):
            stid = st.get("id", "")
            if not stid.startswith(f"{sid}-"):
                bad(f"story '{stid}' is in section '{sid}' but its id doesn't start with '{sid}-'")
            if stid in seen_story_ids:
                bad(f"story id '{stid}' appears twice")
            seen_story_ids.add(stid)
            if st.get("lead"):
                leads.append(stid)
            if st.get("verified") is False and not st.get("note"):
                bad(f"story '{stid}' is unverified, so it needs a note")
            targets = [(i.get("on"), i.get("detail")) for i in st.get("impact", [])]
            if len(targets) != len(set(targets)):
                bad(f"story '{stid}' lists the same impact target twice")
            check_companies(st, bad)
            if markets:
                check_market_chips(st, bad)
            source_names = {s.get("name") for s in st.get("sources", [])}
            if st.get("verified") is True and len(source_names) < 2:
                bad(f"story '{stid}' is verified, so it needs at least 2 different sources")
            img = st.get("image")
            if img is not None:
                if i != 0 and not st.get("lead") and not markets:
                    bad(f"story '{stid}': photos are only allowed on the lead and the first story of a section")
                path = img.get("url", "").split("?")[0].lower()
                if path.endswith(".gif"):
                    bad(f"story '{stid}': animated/GIF images are not allowed")
                elif not path.endswith(IMAGE_EXTENSIONS):
                    # Many CDNs serve photos without an extension; warn only.
                    print(f"note: {label}: story '{stid}' photo url has no jpg/png/webp extension", file=sys.stderr)
    if len(leads) != 1:
        bad(f"exactly one story must have lead=true, found {len(leads)}: {leads}")

    ws = ed.get("weekend_special")
    if ws:
        ranks = [s.get("rank") for s in ws.get("stories", [])]
        if ranks != list(range(1, len(ranks) + 1)):
            bad(f"weekend_special ranks must be 1..{len(ranks)} in order, got {ranks}")
        for st in ws.get("stories", []):
            if st.get("lead"):
                bad("weekend_special stories must have lead=false (the lead lives in sections)")
            if st.get("image") is not None:
                bad("weekend_special stories carry no photo")
            check_companies(st, bad)
            if markets:
                check_market_chips(st, bad)
            if monday_special:
                for field in ("monday_effect", "watch_next"):
                    if not st.get(field):
                        bad(f"weekend_special story '{st.get('id')}' needs {field}")

    snap_ids = [s.get("id") for s in ed.get("snapshot", [])]
    if len(snap_ids) != len(set(snap_ids)):
        bad("snapshot ids must be unique")

    if markets:
        for d in ed.get("week_ahead", []):
            for ev in d.get("events", []):
                if ev.get("section") not in SECTION_ORDER:
                    bad(f"week_ahead event '{ev.get('text')}': section must be one of {SECTION_ORDER}")

    days = [d.get("date") for d in ed.get("week_ahead", [])]
    if days != sorted(days):
        bad("week_ahead days must be in date order")
    return out


def story_count(ed: dict) -> int:
    return sum(len(s.get("stories", [])) for s in ed.get("sections", []))


def check_edition(validator, path: Path, errors: list[str]):
    ed = load_json(path, errors)
    if ed is None:
        return None
    label = str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path)
    errs = schema_errors(validator, ed, label)
    if not errs:  # rule checks assume the shape is right
        errs = rule_errors(ed, label)
    errors.extend(errs)
    return ed


def check_index(errors: list[str], editions: dict[str, dict]):
    index = load_json(DATA / "index.json", errors)
    if index is None:
        return
    if not isinstance(index.get("editions"), list) or "updated_at" not in index:
        errors.append("data/index.json: needs 'updated_at' and an 'editions' list")
        return
    listed = []
    for entry in index["editions"]:
        p = entry.get("path", "")
        listed.append(p)
        ed = editions.get(p)
        if ed is None:
            errors.append(f"data/index.json: lists '{p}' but that file is missing")
            continue
        if entry.get("edition_id") != ed.get("edition_id"):
            errors.append(f"data/index.json: '{p}' has edition_id {ed.get('edition_id')}, index says {entry.get('edition_id')}")
        if entry.get("story_count") != story_count(ed):
            errors.append(f"data/index.json: '{p}' story_count should be {story_count(ed)}")
    for p in editions:
        if p not in listed:
            errors.append(f"data/index.json: '{p}' exists but isn't listed (run tools/prune.py)")
    return index


def main(argv: list[str]) -> int:
    errors: list[str] = []
    schema = load_json(SCHEMA_PATH, errors)
    if schema is None:
        print("\n".join(errors))
        return 1
    validator = Draft202012Validator(schema)

    if argv:
        for f in argv:
            check_edition(validator, Path(f).resolve(), errors)
    else:
        editions = {}
        for p in sorted((DATA / "editions").rglob("*.json")):
            ed = check_edition(validator, p, errors)
            if ed is not None:
                editions[p.relative_to(DATA).as_posix()] = ed
        latest = check_edition(validator, DATA / "latest.json", errors)
        index = check_index(errors, editions)
        if latest is not None and index and index.get("editions"):
            newest = editions.get(index["editions"][0].get("path"))
            if newest is not None and newest != latest:
                errors.append("data/latest.json must be an exact copy of the newest edition in index.json")

    if errors:
        print(f"INVALID ({len(errors)} problem{'s' if len(errors) != 1 else ''}):")
        for e in errors:
            print(f"  - {e}")
        return 1
    print("OK: all checked files are valid")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
