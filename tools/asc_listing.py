#!/usr/bin/env python3
"""Put CentMemo's listing words and App Review notes in App Store Connect, and say what is
already on file for the answers only the owner may give (age rating, content rights, price,
availability). Those are read here and never set, and nor is the App Privacy label, which
the API cannot reach.

    python3 tools/asc_listing.py --dry-run
    python3 tools/asc_listing.py [--phone-from com.example.app]

The words are docs/store/LISTING.md, the notes docs/store/REVIEW-NOTES.md below its line.
--phone-from copies the review contact phone the owner already gave Apple for another of
their apps. It is never printed: this repository and its run logs are public.
Needs ASC_KEY_ID and ASC_ISSUER_ID (tools/asc_release.py).
"""
import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import asc_release as r  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
LISTING = (REPO / "docs/store/LISTING.md").read_text()
URLS = {"supportUrl": "https://centmemo.com/support/", "marketingUrl": "https://centmemo.com/"}
CONTACT = {"contactFirstName": "Ben", "contactLastName": "Wilkoff", "contactEmail": "hello@centmemo.com", "demoAccountRequired": False}


def section(title):
    """A section's words, without the notes on whose they are (`<- Ben ...`), its wrapped lines joined."""
    body = re.search(rf"^## {re.escape(title)}[^\n]*\n(.*?)(?=^## |\Z)", LISTING, re.S | re.M).group(1)
    body = re.sub(r"\s*<- Ben.*$", "", body, flags=re.M).strip()
    paragraphs = []
    for block in re.split(r"\n\s*\n", body):
        lines = []
        for ln in block.splitlines():
            if ln.startswith("- ") or not lines:
                lines.append(ln.strip())
            else:
                lines[-1] += " " + ln.strip()
        paragraphs.append("\n".join(lines))
    return "\n\n".join(paragraphs)


def words():
    w = {"subtitle": section("Subtitle"), "promotionalText": section("Promotional text"),
         "description": section("Description"), "keywords": section("Keywords"),
         "notes": (REPO / "docs/store/REVIEW-NOTES.md").read_text().split("\n---\n", 1)[1].strip()}
    for k, most in {"subtitle": 30, "promotionalText": 170, "description": 4000, "keywords": 100, "notes": 4000}.items():
        if not 0 < len(w[k]) <= most:
            raise SystemExit(f"FAIL {k} is {len(w[k])} characters; Apple takes 1 to {most}")
    return w


def editable(aid, platform):
    return next((v for v in r.versions(aid, platform) if v["attributes"]["appStoreState"] in r.EDITABLE), None)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--platform", default="IOS")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--words", action="store_true", help="print the words and stop; needs no key")
    ap.add_argument("--phone-from", help="bundle id of another app whose review phone to reuse")
    a = ap.parse_args()
    w = words()
    if a.words:
        for k, v in w.items():
            print(f"== {k} ({len(v)})\n{v}\n")
        return 0
    aid = r.app_id()

    def patch(kind, id_, attrs):
        print(("    would set " if a.dry_run else "    set ") + f"{kind}: {', '.join(sorted(attrs))}")
        if not a.dry_run:
            r.call(f"v1/{kind}/{id_}", "PATCH", {"data": {"type": kind, "id": id_, "attributes": attrs}})

    app = r.call(f"v1/apps/{aid}")["data"]["attributes"]
    infos = r.call(f"v1/apps/{aid}/appInfos")["data"]
    info = next(i for i in infos if i["attributes"].get("appStoreState") in r.EDITABLE or i["attributes"].get("state") == "PREPARE_FOR_SUBMISSION")
    for loc in r.call(f"v1/appInfos/{info['id']}/appInfoLocalizations")["data"]:
        patch("appInfoLocalizations", loc["id"], {"subtitle": w["subtitle"], "privacyPolicyUrl": "https://centmemo.com/privacy/"})
    ver = editable(aid, a.platform) or sys.exit("FAIL no editable version")
    vid = ver["id"]
    patch("appStoreVersions", vid, {"copyright": "2026 Learning is Change, Inc."})
    for loc in r.call(f"v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]:
        patch("appStoreVersionLocalizations", loc["id"], {k: w[k] for k in ("description", "keywords", "promotionalText")} | URLS)

    detail = r.call(f"v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    attrs = CONTACT | {"notes": w["notes"]}
    if a.phone_from:
        other = r.call(f"v1/apps?filter[bundleId]={a.phone_from}")["data"]
        phone = None
        for p in ("IOS", "TV_OS", "MAC_OS"):
            for v in r.versions(other[0]["id"], p) if other else []:
                d = r.call(f"v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
                phone = phone or (d and d["attributes"].get("contactPhone"))
        if not phone:
            sys.exit(f"FAIL {a.phone_from} has no review phone on file")
        attrs["contactPhone"] = phone
    if detail:
        patch("appStoreReviewDetails", detail["id"], attrs)
    elif "contactPhone" not in attrs:
        print("    LEFT the review contact and notes: Apple refuses them without a phone")
    else:
        print(("    would set " if a.dry_run else "    set ") + "appStoreReviewDetails: contact and notes")
        if not a.dry_run:
            r.call("v1/appStoreReviewDetails", "POST", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
                   "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})

    print("on file, the owner's to answer (read only)")
    def ask(what, path, show):
        try:
            print(f"    {what}: {show(r.call(path))}")
        except Exception as e:  # each is a separate question: one refusal must not hide the rest
            print(f"    {what}: not on file or not readable ({str(e)[:90]})")
    print(f"    content rights: {app.get('contentRightsDeclaration') or 'NOT ANSWERED'}")
    ask("age rating", f"v1/appInfos/{info['id']}/ageRatingDeclaration",
        lambda d: "unanswered: " + (", ".join(k for k, v in d["data"]["attributes"].items() if v is None) or "nothing"))
    ask("availability", f"v2/appAvailabilities/{aid}?include=territoryAvailabilities&limit[territoryAvailabilities]=50", lambda d: f"set, new countries {d['data']['attributes'].get('availableInNewTerritories')}")
    ask("price", f"v1/appPriceSchedules/{aid}/manualPrices?include=appPricePoint&limit=1", lambda d: ", ".join(i["attributes"].get("customerPrice", "?") for i in d.get("included", [])) or "NOT SET")
    ask("category", f"v1/appInfos/{info['id']}/primaryCategory", lambda d: d["data"]["id"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
