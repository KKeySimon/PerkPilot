"""
Monarch Snapshot Sync Engine:
1. Maps Monarch credit card accounts to catalog cards.
2. Imports credit card transactions & estimates points earned per card/category.
3. Automatically detects statement credits & perk redemptions across monthly/semi-annual/annual windows.
4. Tracks live Sign-Up Bonus (SUB) net eligible spend (automatically excluding annual fees & merchant refunds).
"""

import json
import os
import re
from datetime import datetime, date, timedelta
from db import get_conn, set_setting, now_iso
from catalog import CARD_CATALOG, POINTS_PROGRAMS

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SNAPSHOT_PATH = os.path.join(BASE_DIR, "data", "monarch_snapshot.json")

# Reference current date (Nov 30, 2026)
TODAY = date(2026, 11, 30)


def match_account_to_catalog(account_name: str, institution: str) -> tuple[str, str]:
    name_l = account_name.lower()
    m = re.search(r"\(\.\.\.(\d{4})\)", account_name)
    last4 = m.group(1) if m else ""

    if "venture x" in name_l:
        return "cap1_venture_x", last4
    if "strata premier" in name_l:
        return "citi_strata_premier", last4
    if "prime visa" in name_l:
        return "chase_prime_visa", last4
    if "freedom unlimited" in name_l:
        return "chase_freedom_unlimited", last4
    if "sapphire preferred" in name_l:
        return "chase_sapphire_preferred", last4
    if "sapphire reserve" in name_l:
        return "chase_sapphire_reserve", last4
    if "gold card" in name_l and ("american express" in name_l or "amex" in institution.lower()):
        return "amex_gold", last4
    if "platinum" in name_l and ("american express" in name_l or "amex" in institution.lower()):
        return "amex_platinum", last4
    if "apple card" in name_l:
        return "apple_card", last4 or "APPL"
    if "discover" in name_l:
        return "discover_it", last4
    if "bilt" in name_l:
        return "wf_bilt", last4
    if "autograph" in name_l or "wells fargo" in name_l:
        return "wf_autograph", last4
    if "active cash" in name_l:
        return "wf_active_cash", last4
    return "chase_freedom_unlimited", last4


def classify_tx_spend_category(merchant: str, category: str) -> str:
    m = (merchant or "").lower()
    c = (category or "").lower()

    if "costco" in m:
        return "costco_wholesale"
    if any(x in m for x in ["amazon", "whole foods", "audible", "aws"]):
        return "amazon"
    if any(x in m for x in ["capital one travel", "cititravel", "citi travel", "chase travel"]):
        return "portal_travel"
    if any(x in m for x in ["uber eats", "doordash", "grubhub", "shake shack", "dunkin", "coffee", "cafe", "han", "wine"]):
        return "dining"
    if c in ("restaurants", "cafes", "alcohol", "fast food", "bars"):
        return "dining"
    if c == "groceries" or any(x in m for x in ["trader joe", "hmart", "h mart", "safeway", "wegmans", "kroger"]):
        return "groceries"
    if any(x in m for x in ["uber", "lyft", "citi bike", "fastrak", "jrc smart ex", "mta", "bart"]):
        return "transit_rideshare"
    if "taxi" in c or "transit" in c:
        return "transit_rideshare"
    if any(x in m for x in ["cathay", "united", "delta", "american air", "ana", "jal", "airlines", "jetblue"]):
        return "flights_direct"
    if any(x in m for x in ["airbnb", "hotel", "hyatt", "marriott", "hilton", "trip.com"]):
        return "hotels_direct"
    if "travel" in c:
        return "hotels_direct"
    if "phone" in c or any(x in m for x in ["us mobile", "at&t", "verizon", "t-mobile"]):
        return "phone_plan"
    if "gas" in c or any(x in m for x in ["shell", "chevron", "exxon", "supercharger"]):
        return "gas_ev"
    if any(x in m for x in ["cvs", "walgreens", "duane reade", "rite aid"]):
        return "drugstores"
    if "subscription" in c or any(x in m for x in ["apple", "spotify", "netflix", "youtube"]):
        return "streaming"
    return "other"


def is_annual_fee_tx(catalog_id: str, merchant: str, amount: float, category: str) -> bool:
    if amount >= 0:
        return False
    abs_amt = round(abs(amount), 2)
    m = (merchant or "").lower()
    if catalog_id == "amex_gold" and abs_amt == 325.0 and "american express" in m:
        return True
    if catalog_id == "cap1_venture_x" and abs_amt == 395.0 and "capital one" in m:
        return True
    if catalog_id == "chase_sapphire_preferred" and abs_amt == 95.0 and "chase" in m:
        return True
    if catalog_id == "citi_strata_premier" and abs_amt == 95.0 and "citi" in m:
        return True
    return False


def is_statement_credit_not_refund(catalog_id: str, merchant: str, amount: float, category: str) -> bool:
    """Distinguishes issuer perk/offer credits from merchant return refunds."""
    if amount <= 0:
        return False
    m = (merchant or "").lower()
    if catalog_id == "amex_gold":
        if "dunkin" in m and amount <= 7.01:
            return True
        if "american express" in m and amount <= 50.01:
            return True
        if "resy" in m and amount <= 50.01:
            return True
    if catalog_id in ("chase_sapphire_preferred", "chase_prime_visa", "chase_freedom_unlimited"):
        if m == "chase":
            return True
    return False


def current_period_key(cadence: str, ref_date: date = TODAY) -> str:
    y = ref_date.year
    m = ref_date.month
    if cadence == "monthly":
        return f"{y}-{m:02d}"
    if cadence == "quarterly":
        q = (m - 1) // 3 + 1
        return f"{y}-Q{q}"
    if cadence == "semi_annual":
        h = 1 if m <= 6 else 2
        return f"{y}-H{h}"
    if cadence == "quadrennial":
        return "2026-2029"
    return f"{y}"


def tx_period_key(tx_date_str: str, cadence: str) -> str:
    d = date.fromisoformat(tx_date_str)
    return current_period_key(cadence, d)


def sync_from_snapshot(snapshot_path: str = SNAPSHOT_PATH) -> dict:
    if not os.path.exists(snapshot_path):
        return {"ok": False, "error": "Snapshot file not found"}

    with open(snapshot_path, "r") as f:
        snap = json.load(f)

    conn = get_conn()
    cur = conn.cursor()
    ts = now_iso()

    # 1. Seed points_programs if missing
    existing_progs = {
        r["program_key"]: dict(r)
        for r in cur.execute("SELECT * FROM points_programs").fetchall()
    }
    first_seed = len(existing_progs) == 0

    for pkey, pmeta in POINTS_PROGRAMS.items():
        if pkey not in existing_progs:
            cur.execute(
                """
                INSERT INTO points_programs
                (program_key, name, short_name, currency_type, auto_earned_2026, manual_adjustment, cpp_valuation, color, updated_at)
                VALUES (?, ?, ?, ?, 0, 0, ?, ?, ?)
                """,
                (
                    pkey,
                    pmeta["name"],
                    pmeta["short_name"],
                    pmeta["currency_type"],
                    pmeta["default_cpp"],
                    pmeta["color"],
                    ts,
                ),
            )

    # 2. Upsert user_cards from Monarch accounts
    txs = snap.get("transactions", [])
    txs_by_acct = {}
    for t in txs:
        txs_by_acct.setdefault(t["account_id"], []).append(t)

    acct_to_card_id = {}
    acct_to_cat_id = {}

    for acct in snap.get("accounts", []):
        cat_id, last4 = match_account_to_catalog(acct["name"], acct.get("institution", ""))
        cat = CARD_CATALOG[cat_id]
        acct_txs = txs_by_acct.get(acct["id"], [])
        dates = sorted(x["date"] for x in acct_txs) if acct_txs else []

        # Infer annual fee date & renewal date from real fee transactions
        fee_dates = [
            x["date"]
            for x in acct_txs
            if is_annual_fee_tx(cat_id, x.get("merchant", ""), x["amount"], x.get("category", ""))
        ]

        opened_date = dates[0] if dates else "2026-01-01"
        renewal_date = ""
        if fee_dates:
            latest_fee = sorted(fee_dates)[-1]
            fd = date.fromisoformat(latest_fee)
            renewal_date = date(fd.year + 1, fd.month, fd.day).isoformat()
        elif cat["annual_fee"] > 0 and dates:
            od = date.fromisoformat(opened_date)
            next_y = TODAY.year if date(TODAY.year, od.month, od.day) >= TODAY else TODAY.year + 1
            renewal_date = date(next_y, od.month, od.day).isoformat()

        # Sapphire Preferred existed before Nov 2025 window
        if cat_id == "chase_sapphire_preferred":
            opened_date = "2025-06-01"

        existing_card = cur.execute(
            "SELECT id FROM user_cards WHERE monarch_account_id = ?", (acct["id"],)
        ).fetchone()

        if existing_card:
            card_id = existing_card["id"]
            cur.execute(
                "UPDATE user_cards SET current_balance = ? WHERE id = ?",
                (acct.get("balance", 0.0), card_id),
            )
        else:
            cur.execute(
                """
                INSERT INTO user_cards
                (catalog_id, nickname, last4, issuer, network, annual_fee, opened_date, renewal_date,
                 monarch_account_id, current_balance, points_program, card_theme, active)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """,
                (
                    cat_id,
                    cat["name"],
                    last4,
                    cat["issuer"],
                    cat["network"],
                    cat["annual_fee"],
                    opened_date,
                    renewal_date,
                    acct["id"],
                    acct.get("balance", 0.0),
                    cat["points_program"],
                    cat["card_theme"],
                ),
            )
            card_id = cur.lastrowid

        acct_to_card_id[acct["id"]] = card_id
        acct_to_cat_id[acct["id"]] = cat_id

    # 3. Process transactions -> calculate estimated points earned in 2026
    points_2026_by_prog = {k: 0.0 for k in POINTS_PROGRAMS}

    for t in txs:
        acct_id = t.get("account_id", "")
        card_id = acct_to_card_id.get(acct_id)
        cat_id = acct_to_cat_id.get(acct_id)
        if not card_id or not cat_id:
            continue

        cat = CARD_CATALOG[cat_id]
        merchant = t.get("merchant") or ""
        category = t.get("category") or ""
        amt = float(t.get("amount", 0.0))

        # Skip payments/transfers
        if category == "Transfer" or "payment" in merchant.lower():
            continue

        spend_cat = classify_tx_spend_category(merchant, category)
        mult = cat["multipliers"].get(spend_cat, cat["multipliers"].get("other", 1.0))
        if mult <= 0:
            mult = 1.0

        est_pts = 0.0
        if is_annual_fee_tx(cat_id, merchant, amt, category):
            est_pts = 0.0
        elif amt < 0:
            est_pts = abs(amt) * mult
        elif amt > 0 and not is_statement_credit_not_refund(cat_id, merchant, amt, category):
            # Merchant return claws back points
            est_pts = -(amt * mult)

        if t["date"].startswith("2026-"):
            points_2026_by_prog[cat["points_program"]] += est_pts

        cur.execute(
            """
            INSERT INTO transactions
            (id, date, account_id, user_card_id, merchant, category, amount, multiplier_used, estimated_points, matched_perk_key)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, '')
            ON CONFLICT(id) DO UPDATE SET
                multiplier_used = excluded.multiplier_used,
                estimated_points = excluded.estimated_points
            """,
            (t["id"], t["date"], acct_id, card_id, merchant, category, amt, mult, round(est_pts, 1)),
        )

    for pkey, pts in points_2026_by_prog.items():
        cur.execute(
            "UPDATE points_programs SET auto_earned_2026 = ?, updated_at = ? WHERE program_key = ?",
            (int(round(max(0.0, pts))), ts, pkey),
        )

    # 4. Auto-detect Perk & Statement Credit Usage
    user_cards_rows = cur.execute("SELECT * FROM user_cards WHERE active = 1").fetchall()
    for uc in user_cards_rows:
        card_id = uc["id"]
        cat_id = uc["catalog_id"]
        cat = CARD_CATALOG.get(cat_id)
        if not cat:
            continue

        card_txs = cur.execute(
            "SELECT * FROM transactions WHERE user_card_id = ? ORDER BY date DESC", (card_id,)
        ).fetchall()

        for perk in cat.get("perks", []):
            pkey = perk["key"]
            cadence = perk["cadence"]
            max_amt = perk["amount"]
            cur_period = current_period_key(cadence, TODAY)

            # Evaluate current period (and Oct 2026 for monthly history)
            periods_to_eval = [cur_period]
            if cadence == "monthly":
                periods_to_eval.append("2026-10")

            for p_str in periods_to_eval:
                existing_p = cur.execute(
                    "SELECT * FROM perk_usage WHERE user_card_id = ? AND perk_key = ? AND period_key = ?",
                    (card_id, pkey, p_str),
                ).fetchone()

                if existing_p and existing_p["manual_override"] == 1:
                    continue

                p_txs = [x for x in card_txs if tx_period_key(x["date"], cadence) == p_str]
                used, status, auto_flag, summary = evaluate_perk_for_period(perk, p_txs, max_amt, p_str, uc)

                cur.execute(
                    """
                    INSERT INTO perk_usage
                    (user_card_id, perk_key, period_key, used_amount, max_amount, status, auto_detected, manual_override, matched_tx_summary, enrolled, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, 1, ?)
                    ON CONFLICT(user_card_id, perk_key, period_key) DO UPDATE SET
                        used_amount = excluded.used_amount,
                        status = excluded.status,
                        auto_detected = excluded.auto_detected,
                        matched_tx_summary = excluded.matched_tx_summary,
                        updated_at = excluded.updated_at
                    """,
                    (card_id, pkey, p_str, used, max_amt, status, auto_flag, summary, ts),
                )

    # 5. Seed / Update Sign-Up Bonus (SUB) Trackers
    for uc in user_cards_rows:
        card_id = uc["id"]
        cat_id = uc["catalog_id"]
        cat = CARD_CATALOG.get(cat_id)
        if not cat or not cat.get("default_sub"):
            continue

        # Only track cards opened in 2026
        opened = uc["opened_date"] or ""
        if not opened.startswith("2026-") or cat_id == "chase_prime_visa":
            continue

        sub_meta = cat["default_sub"]
        od = date.fromisoformat(opened)
        deadline = od + timedelta(days=sub_meta["months"] * 30 + 3)

        # Calculate net eligible spend within SUB window (exclude annual fees & merchant refunds, keep statement credits)
        card_txs = cur.execute(
            "SELECT * FROM transactions WHERE user_card_id = ? AND date >= ? AND date <= ?",
            (card_id, opened, deadline.isoformat()),
        ).fetchall()

        net_spend = 0.0
        for x in card_txs:
            amt = x["amount"]
            if is_annual_fee_tx(cat_id, x["merchant"], amt, x["category"]):
                continue
            if amt < 0:
                net_spend += abs(amt)
            elif amt > 0 and not is_statement_credit_not_refund(cat_id, x["merchant"], amt, x["category"]):
                net_spend -= amt

        net_spend = round(max(0.0, net_spend), 2)
        completed = 1 if net_spend >= sub_meta["target_spend"] else 0

        existing_sub = cur.execute(
            "SELECT * FROM sub_trackers WHERE user_card_id = ?", (card_id,)
        ).fetchone()

        if existing_sub:
            target_sp = float(existing_sub["target_spend"])
            if cat_id == "amex_gold" and abs(target_sp - 6000.0) < 0.01:
                target_sp = 8000.0
            total_with_adj = net_spend + existing_sub["manual_spend_adj"]
            comp = 1 if total_with_adj >= target_sp else 0
            cur.execute(
                "UPDATE sub_trackers SET target_spend = ?, auto_spend = ?, completed = ? WHERE id = ?",
                (target_sp, net_spend, comp, existing_sub["id"]),
            )
        else:
            note = "Excludes annual fee & product returns automatically"
            cur.execute(
                """
                INSERT INTO sub_trackers
                (user_card_id, bonus_amount, bonus_unit, target_spend, auto_spend, manual_spend_adj, start_date, deadline_date, completed, notes)
                VALUES (?, ?, ?, ?, ?, 0, ?, ?, ?, ?)
                """,
                (
                    card_id,
                    sub_meta["bonus_amount"],
                    sub_meta["bonus_unit"],
                    sub_meta["target_spend"],
                    net_spend,
                    opened,
                    deadline.isoformat(),
                    completed,
                    note,
                ),
            )

    # Save metadata settings
    set_setting_in_tx(cur, "last_monarch_sync", snap.get("synced_at", ts))
    if snap.get("finicity_excluded"):
        set_setting_in_tx(cur, "finicity_excluded", json.dumps(snap["finicity_excluded"]))

    conn.commit()
    conn.close()
    return {"ok": True, "transactions_synced": len(txs), "cards_synced": len(snap.get("accounts", []))}


def set_setting_in_tx(cur, key: str, value: str):
    cur.execute(
        "INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (key, str(value)),
    )


def evaluate_perk_for_period(perk: dict, p_txs: list, max_amt: float, period_key: str, uc) -> tuple[float, str, int, str]:
    pkey = perk["key"]

    if pkey == "amex_gold_dunkin":
        credits = [x for x in p_txs if x["amount"] > 0 and "dunkin" in (x["merchant"] or "").lower()]
        charges = [x for x in p_txs if x["amount"] < 0 and "dunkin" in (x["merchant"] or "").lower()]
        if credits:
            tot = min(max_amt, round(sum(x["amount"] for x in credits), 2))
            status = "used" if tot >= max_amt - 0.05 else "partial"
            return tot, status, 1, f"Matched {credits[0]['date'][5:]} · Dunkin'"
        if charges:
            tot = min(max_amt, round(sum(abs(x["amount"]) for x in charges), 2))
            return tot, "partial", 1, f"Pending · Dunkin' ({charges[0]['date'][5:]})"
        return 0.0, "unused", 0, ""

    if pkey == "amex_gold_dining":
        credits = [
            x for x in p_txs
            if x["amount"] > 0
            and x["amount"] <= 10.5
            and any(k in (x["merchant"] or "").lower() for k in ["american express", "grubhub", "five guys", "cheesecake", "goldbelly", "wine.com"])
            and (x["category"] or "") in ("Restaurants", "Cafes", "Alcohol", "Shopping")
        ]
        if credits:
            tot = min(max_amt, round(sum(x["amount"] for x in credits), 2))
            status = "used" if tot >= max_amt - 0.05 else "partial"
            return tot, status, 1, f"Matched {credits[0]['date'][5:]} · Grubhub"
        return 0.0, "unused", 0, ""

    if pkey == "amex_gold_uber":
        uber_txs = [x for x in p_txs if "uber" in (x["merchant"] or "").lower()]
        if uber_txs:
            return max_amt, "used", 1, f"{len(uber_txs)} Uber Eats orders · {uber_txs[0]['date'][5:]}"
        return 0.0, "unused", 0, "Uber Wallet"

    if pkey == "amex_gold_resy":
        resy_credits = [
            x for x in p_txs
            if x["amount"] > 0 and ("resy" in (x["merchant"] or "").lower() or (x["amount"] == 50.0 and "american express" in (x["merchant"] or "").lower()))
        ]
        if resy_credits:
            tot = min(max_amt, round(sum(x["amount"] for x in resy_credits), 2))
            return tot, "used" if tot >= max_amt else "partial", 1, "Matched · Resy"
        resy_spots = [x for x in p_txs if x["amount"] < 0 and any(k in (x["merchant"] or "").lower() for k in ["her name is han", "resy"])]
        if resy_spots:
            return 0.0, "unused", 0, f"Pending? {resy_spots[0]['merchant']} ({resy_spots[0]['date'][5:]})"
        return 0.0, "unused", 0, "US Resy restaurants"

    if pkey == "csp_hotel_credit":
        credits = [
            x for x in p_txs
            if x["amount"] >= 50.0 and "chase" in (x["merchant"] or "").lower() and "travel" in (x["category"] or "").lower()
        ]
        if credits:
            return max_amt, "used", 1, f"Matched {credits[0]['date'][5:]} · Chase Travel"
        return 0.0, "unused", 0, "Chase Travel hotel"

    if pkey == "csp_doordash_monthly":
        dd_txs = [x for x in p_txs if "doordash" in (x["merchant"] or "").lower()]
        non_rest = [x for x in dd_txs if (x["category"] or "") not in ("Restaurants", "Fast Food", "Cafes")]
        if non_rest:
            return max_amt, "used", 1, f"Matched {non_rest[0]['date'][5:]}"
        return 0.0, "unused", 0, "Grocery / convenience pickup"

    if pkey == "vx_travel_credit":
        return 0.0, "unused", 0, "Capital One Travel portal"

    if pkey == "vx_anniversary_miles":
        if (uc["opened_date"] or "").startswith("2026-"):
            return 0.0, "unused", 0, f"Posts {uc['renewal_date']}"
        return max_amt, "used", 0, ""

    if pkey == "citi_hotel_100":
        return 0.0, "unused", 0, "$500+ stay on CitiTravel.com"

    return 0.0, "unused", 0, ""
