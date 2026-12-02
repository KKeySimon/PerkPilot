"""
SimpleFIN Bridge v1 Protocol Sync Engine for PerkPilot Python Backend.
1. Claims Base64 Setup Tokens via POST -> permanent Access URL.
2. Calls GET <access_url>/accounts?start-date=<epoch>&pending=1 using HTTP Basic Auth.
3. Matches credit card accounts (including previously Finicity-hidden Discover & Wells Fargo cards),
   deduplicates overlapping Monarch transactions, and recomputes points, perks, and SUB spend.
"""

import base64
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime
import json

from db import get_conn, get_setting, set_setting, now_iso
from catalog import CARD_CATALOG, POINTS_PROGRAMS
from sync_monarch import (
    match_account_to_catalog,
    classify_tx_spend_category,
    is_annual_fee_tx,
    is_statement_credit_not_refund,
    current_period_key,
    tx_period_key,
    evaluate_perk_for_period,
)


def claim_simplefin_token(token_or_url: str) -> str:
    raw = (token_or_url or "").strip()
    if not raw:
        raise ValueError("Paste a SimpleFIN Setup Token from beta-bridge.simplefin.org.")

    if raw.startswith("https://") and "@" in raw:
        return raw

    # Normalize Base64 padding
    b64 = raw.replace("-", "+").replace("_", "/")
    rem = len(b64) % 4
    if rem:
        b64 += "=" * (4 - rem)

    try:
        claim_url = base64.b64decode(b64).decode("utf-8").strip()
    except Exception as exc:
        raise ValueError("Invalid Base64 Setup Token.") from exc

    if not claim_url.startswith("https://"):
        raise ValueError("Decoded Setup Token is not an HTTPS SimpleFIN claim URL.")

    req = urllib.request.Request(
        claim_url,
        data=b"",
        method="POST",
        headers={"Content-Length": "0", "User-Agent": "PerkPilot/1.0"},
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            access_url = resp.read().decode("utf-8").strip()
    except urllib.error.HTTPError as err:
        if err.code == 403:
            raise ValueError(
                "This Setup Token was already claimed (tokens are one-time-use). Generate a new Setup Token in SimpleFIN Bridge."
            ) from err
        raise ValueError(f"SimpleFIN token claim failed (HTTP {err.code}).") from err

    if not access_url.startswith("https://"):
        raise ValueError("SimpleFIN returned an invalid Access URL.")
    return access_url


def fetch_simplefin_accounts(
    access_url: str,
    days_back: int = 35,
    balances_only: bool = False,
    account_ids: list[str] | None = None,
) -> dict:
    parsed = urllib.parse.urlsplit(access_url.strip())
    if not parsed.username or not parsed.password or not parsed.hostname:
        raise ValueError("Stored SimpleFIN Access URL is missing credentials.")

    clean_netloc = parsed.hostname + (f":{parsed.port}" if parsed.port else "")
    base_path = parsed.path.rstrip("/") + "/accounts"
    if balances_only:
        params: list[tuple[str, str]] = [("balances-only", "1")]
    else:
        start_epoch = int(time.time()) - (min(days_back, 60) * 86400)
        params = [("start-date", str(start_epoch)), ("pending", "1")]
        for aid in account_ids or []:
            params.append(("account", aid))

    query = urllib.parse.urlencode(params)
    target_url = urllib.parse.urlunsplit((parsed.scheme, clean_netloc, base_path, query, ""))

    creds = f"{urllib.parse.unquote(parsed.username)}:{urllib.parse.unquote(parsed.password)}".encode("utf-8")
    auth_header = "Basic " + base64.b64encode(creds).decode("ascii")

    req = urllib.request.Request(
        target_url,
        method="GET",
        headers={
            "Authorization": auth_header,
            "Accept": "application/json",
            "User-Agent": "PerkPilot/1.0",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        if err.code in (401, 403):
            raise ValueError("SimpleFIN access revoked or expired (HTTP 403). Reconnect with a new Setup Token.") from err
        raise ValueError(f"SimpleFIN request failed (HTTP {err.code}).") from err


SIMON_KNOWN_LAST4S = {"1001", "1002", "1003", "1004", "1005", "1006"}


def detect_account_owner(name: str, org: str, last4: str) -> str:
    lower = f"{name} {org}".lower()
    if "household" in lower or "authorized" in lower:
        return "household"
    if "primary" in lower or (last4 and last4 in SIMON_KNOWN_LAST4S):
        return "primary"
    return "other"


def looks_like_credit_card(name: str, org: str) -> bool:
    name_l = name.lower()
    non_card = (
        "checking", "chk", "savings", "sav", "money market", "mma", "401k", "403b",
        "ira", "roth", "brokerage", "investment", "mortgage", "loan", "heloc",
        "apple cash", "cash account", "cash management", "hsa", "debit", "certificate"
    )
    if any(w in name_l for w in non_card):
        return False
    cat_id, _ = match_strict_card_catalog(name, org)
    return cat_id is not None


def match_strict_card_catalog(name: str, institution: str) -> tuple[str | None, str]:
    name_l = name.lower()
    inst_l = institution.lower()
    combined = f"{name_l} {inst_l}"

    m = re.search(r"(?:\.\.\.|[-xX*•\s\(])(\d{4,5})\)?\s*$", name)
    last4 = m.group(1)[-4:] if m else ""

    if "venture x" in name_l or ("capital one" in inst_l and "venture" in name_l):
        return "cap1_venture_x", last4
    if "strata" in name_l or ("citi" in inst_l and "premier" in name_l):
        return "citi_strata_premier", last4
    if "prime visa" in name_l or ("amazon" in name_l and ("chase" in inst_l or "visa" in name_l or "prime" in name_l)):
        return "chase_prime_visa", last4
    if "freedom unlimited" in name_l or ("chase" in inst_l and "freedom" in name_l):
        return "chase_freedom_unlimited", last4
    if "sapphire preferred" in name_l:
        return "chase_sapphire_preferred", last4
    if "sapphire reserve" in name_l:
        return "chase_sapphire_reserve", last4
    if "platinum" in name_l and ("amex" in combined or "american express" in combined):
        return "amex_platinum", last4
    if "gold" in name_l and ("amex" in combined or "american express" in combined):
        return "amex_gold", last4
    if "apple card" in name_l:
        return "apple_card", last4 or "APPL"
    if "bilt" in name_l:
        return "wf_bilt", last4
    if "active cash" in name_l:
        return "wf_active_cash", last4
    if "autograph" in name_l or "wells fargo" in inst_l or "wf.com" in inst_l:
        return "wf_autograph", last4
    if "discover" in name_l or "discover" in inst_l or "dfs" in inst_l:
        return "discover_it", last4
    if any(w in name_l for w in ("credit card", "visa", "mastercard", "card")):
        return "chase_freedom_unlimited", last4
    return None, last4


def infer_display_category(merchant: str) -> str:
    m = merchant.lower()
    if any(k in m for k in ("dunkin", "coffee", "cafe")):
        return "Cafes"
    if any(k in m for k in ("uber eats", "doordash", "grubhub", "shake shack", "tst*", "resy", "han", "dining")):
        return "Restaurants"
    if any(k in m for k in ("trader joe", "whole foods", "hmart", "safeway", "kroger")):
        return "Groceries"
    if any(k in m for k in ("uber", "lyft", "mta", "bart", "citi bike")):
        return "Taxi & Ride Shares"
    if any(k in m for k in ("airlines", "cathay", "united", "delta", "airbnb", "hotel", "hyatt", "travel")):
        return "Travel & Vacation"
    if any(k in m for k in ("us mobile", "at&t", "verizon", "t-mobile")):
        return "Phone"
    if any(k in m for k in ("netflix", "spotify", "apple.com/bill")):
        return "Subscriptions"
    return "Shopping"


def clean_merchant(raw: str) -> str:
    return re.sub(r"^(TST\*|SQ \*|DD \*)", "", raw).strip()


def sync_from_simplefin(payload_override: dict | None = None) -> dict:
    """
    Fetches live accounts & transactions from SimpleFIN (or ingests `payload_override` for unit testing),
    merges/deduplicates against SQLite, and recomputes perks, points, and SUB progress.
    """
    if payload_override is not None:
        balance_set = payload_override
        use_two_stage = False
    else:
        access_url = get_setting("simplefin_access_url", "").strip()
        if not access_url:
            return {"ok": False, "error": "SimpleFIN is not connected yet."}
        balance_set = fetch_simplefin_accounts(access_url, balances_only=True)
        use_two_stage = True

    conn = get_conn()
    cur = conn.cursor()
    ts = now_iso()
    today = date.today()

    warnings = list(balance_set.get("errors") or [])
    synced_cards = 0
    new_txs = 0

    selected_ids = set(json.loads(get_setting("simplefin_selected_ids", "[]") or "[]"))
    excluded_ids = set(json.loads(get_setting("simplefin_excluded_ids", "[]") or "[]"))
    discovered = []
    valid_sfin_keys = set()

    # Pre-scan to see if there is a unique non-household Discover or Wells Fargo card
    primary_discover = []
    primary_wf = []
    parsed_accts = []
    for s_acct in balance_set.get("accounts") or []:
        org_obj = s_acct.get("org") or {}
        org_combined = " ".join(filter(None, [org_obj.get("name"), org_obj.get("domain"), org_obj.get("id")]))
        org_display = org_obj.get("name") or org_obj.get("domain") or "Bank"
        acct_name = s_acct.get("name") or "Card"
        if not looks_like_credit_card(acct_name, org_combined):
            continue
        cat_id, last4 = match_strict_card_catalog(acct_name, org_combined)
        if not cat_id or cat_id not in CARD_CATALOG:
            continue
        owner_hint = detect_account_owner(acct_name, org_combined, last4)
        if owner_hint != "household":
            if cat_id == "discover_it":
                primary_discover.append(s_acct["id"])
            elif cat_id.startswith("wf_"):
                primary_wf.append(s_acct["id"])
        parsed_accts.append((s_acct, org_display, cat_id, last4, owner_hint))

    target_sfin_ids = []
    for s_acct, org_name, cat_id, last4, owner_hint in parsed_accts:
        cat = CARD_CATALOG[cat_id]
        bal = float(s_acct.get("balance") or 0.0)
        is_unique_finicity = (
            (cat_id == "discover_it" and len(primary_discover) == 1 and primary_discover[0] == s_acct["id"])
            or (cat_id.startswith("wf_") and len(primary_wf) == 1 and primary_wf[0] == s_acct["id"])
        )

        if (owner_hint == "primary" or is_unique_finicity) and s_acct["id"] not in excluded_ids:
            selected_ids.add(s_acct["id"])
        if owner_hint == "household" and s_acct["id"] not in selected_ids:
            excluded_ids.add(s_acct["id"])

        is_selected = s_acct["id"] in selected_ids
        discovered.append(
            {
                "id": s_acct["id"],
                "name": acct_name if (acct_name := s_acct.get("name")) else cat["name"],
                "org_name": org_name,
                "last4": last4,
                "balance": bal,
                "catalog_id": cat_id,
                "owner_hint": owner_hint,
                "selected": is_selected,
            }
        )

        if not is_selected:
            continue
        target_sfin_ids.append(s_acct["id"])

        sfin_acct_key = f"sfin:{s_acct['id']}"
        valid_sfin_keys.add(sfin_acct_key)

        # Match existing card by sfin key, exact last4, or Monarch seed card with matching/empty last4
        card_row = cur.execute(
            """
            SELECT * FROM user_cards
            WHERE active = 1 AND (
                monarch_account_id = ?
                OR (? != '' AND ? != 'APPL' AND last4 = ?)
                OR (catalog_id = ? AND (? = '' OR last4 = '' OR last4 = 'APPL' OR last4 = ?))
            )
            ORDER BY id ASC LIMIT 1
            """,
            (sfin_acct_key, last4, last4, last4, cat_id, last4, last4),
        ).fetchone()

        if card_row:
            card_id = card_row["id"]
            cur.execute(
                "UPDATE user_cards SET current_balance = ?, last4 = CASE WHEN last4 = '' THEN ? ELSE last4 END WHERE id = ?",
                (bal, last4, card_id),
            )
        else:
            cur.execute(
                """
                INSERT INTO user_cards
                (catalog_id, nickname, last4, issuer, network, annual_fee, opened_date, renewal_date,
                 monarch_account_id, current_balance, points_program, card_theme, active)
                VALUES (?, ?, ?, ?, ?, ?, ?, '', ?, ?, ?, ?, 1)
                """,
                (
                    cat_id,
                    cat["name"],
                    last4,
                    cat["issuer"],
                    cat["network"],
                    cat["annual_fee"],
                    today.isoformat(),
                    sfin_acct_key,
                    bal,
                    cat["points_program"],
                    cat["card_theme"],
                ),
            )
            card_id = cur.lastrowid

        synced_cards += 1
        tx_list = s_acct.get("transactions") or []
        if use_two_stage:
            try:
                tx_resp = fetch_simplefin_accounts(access_url, days_back=35, balances_only=False, account_ids=[s_acct["id"]])
                tx_accts = tx_resp.get("accounts") or []
                tx_list = tx_accts[0].get("transactions") or [] if tx_accts else []
            except Exception as exc:
                warnings.append(f"{acct_name}: {exc}")
                tx_list = []

        for stx in tx_list:
            amt = float(stx.get("amount") or 0.0)
            raw_m = (stx.get("payee") or stx.get("description") or "").strip()
            low_m = raw_m.lower()
            if any(p in low_m for p in ("payment thank you", "autopay", "mobile pymt", "online payment")) or low_m == "payment":
                continue

            epoch = stx.get("transacted_at") or stx.get("posted") or int(time.time())
            d_str = datetime.fromtimestamp(int(epoch)).date().isoformat()
            disp_cat = infer_display_category(raw_m)
            spend_cat = classify_tx_spend_category(raw_m, disp_cat)
            mult = cat["multipliers"].get(spend_cat, cat["multipliers"].get("other", 1.0))
            if mult <= 0:
                mult = 1.0

            if is_annual_fee_tx(cat_id, raw_m, amt, disp_cat):
                est_pts = 0.0
            elif amt < 0:
                est_pts = abs(amt) * mult
            elif amt > 0 and not is_statement_credit_not_refund(cat_id, raw_m, amt, disp_cat):
                est_pts = -(amt * mult)
            else:
                est_pts = 0.0

            sfin_tx_id = f"sfin_{s_acct['id']}_{stx['id']}"
            existing_sfin = cur.execute("SELECT id FROM transactions WHERE id = ?", (sfin_tx_id,)).fetchone()
            if existing_sfin:
                cur.execute(
                    """
                    UPDATE transactions
                    SET date = ?, merchant = ?, category = ?, amount = ?, multiplier_used = ?, estimated_points = ?
                    WHERE id = ?
                    """,
                    (d_str, clean_merchant(raw_m), disp_cat, amt, mult, round(est_pts, 1), sfin_tx_id),
                )
                continue

            # Deduplicate against overlapping Monarch seed transactions (±2 days, identical card & amount)
            overlap = cur.execute(
                """
                SELECT id FROM transactions
                WHERE id NOT LIKE 'sfin_%'
                  AND user_card_id = ?
                  AND ABS(amount - ?) < 0.01
                  AND ABS(julianday(date) - julianday(?)) <= 2
                LIMIT 1
                """,
                (card_id, amt, d_str),
            ).fetchone()

            if overlap:
                cur.execute("DELETE FROM transactions WHERE id = ?", (overlap["id"],))

            cur.execute(
                """
                INSERT INTO transactions
                (id, date, account_id, user_card_id, merchant, category, amount, multiplier_used, estimated_points, matched_perk_key)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, '')
                """,
                (sfin_tx_id, d_str, sfin_acct_key, card_id, clean_merchant(raw_m), disp_cat, amt, mult, round(est_pts, 1)),
            )
            if not overlap:
                new_txs += 1

    # Purge any unselected SimpleFIN cards previously imported
    stale_sfin_cards = cur.execute(
        "SELECT id, monarch_account_id FROM user_cards WHERE monarch_account_id LIKE 'sfin:%'"
    ).fetchall()
    for sc in stale_sfin_cards:
        if sc["monarch_account_id"] not in valid_sfin_keys:
            cur.execute("DELETE FROM transactions WHERE user_card_id = ? OR account_id = ?", (sc["id"], sc["monarch_account_id"]))
            cur.execute("DELETE FROM user_cards WHERE id = ?", (sc["id"],))

    # Recompute 2026 points, current-period perks, and SUB auto_spend
    pts_by_prog = {k: 0.0 for k in POINTS_PROGRAMS}
    for row in cur.execute(
        """
        SELECT t.estimated_points, u.points_program
        FROM transactions t
        JOIN user_cards u ON u.id = t.user_card_id
        WHERE u.active = 1 AND t.date >= '2026-01-01'
        """
    ).fetchall():
        pts_by_prog[row["points_program"]] = pts_by_prog.get(row["points_program"], 0.0) + float(row["estimated_points"] or 0.0)

    for pkey, pts in pts_by_prog.items():
        cur.execute(
            "UPDATE points_programs SET auto_earned_2026 = ?, updated_at = ? WHERE program_key = ?",
            (int(round(max(0.0, pts))), ts, pkey),
        )

    for uc in cur.execute("SELECT * FROM user_cards WHERE active = 1").fetchall():
        cat = CARD_CATALOG.get(uc["catalog_id"])
        if not cat:
            continue
        c_txs = cur.execute("SELECT * FROM transactions WHERE user_card_id = ? ORDER BY date DESC", (uc["id"],)).fetchall()
        for perk in cat.get("perks", []):
            p_str = current_period_key(perk["cadence"], today)
            ex = cur.execute(
                "SELECT manual_override FROM perk_usage WHERE user_card_id = ? AND perk_key = ? AND period_key = ?",
                (uc["id"], perk["key"], p_str),
            ).fetchone()
            if ex and ex["manual_override"] == 1:
                continue
            p_txs = [x for x in c_txs if tx_period_key(x["date"], perk["cadence"]) == p_str]
            used, status, auto_flag, summary = evaluate_perk_for_period(perk, p_txs, perk["amount"], p_str, uc)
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
                (uc["id"], perk["key"], p_str, used, perk["amount"], status, auto_flag, summary, ts),
            )

    for sub in cur.execute("SELECT * FROM sub_trackers").fetchall():
        uc = cur.execute("SELECT * FROM user_cards WHERE id = ?", (sub["user_card_id"],)).fetchone()
        if not uc:
            continue
        w_txs = cur.execute(
            "SELECT * FROM transactions WHERE user_card_id = ? AND date >= ? AND date <= ?",
            (uc["id"], sub["start_date"], sub["deadline_date"]),
        ).fetchall()
        net_sp = 0.0
        for x in w_txs:
            amt = x["amount"]
            if is_annual_fee_tx(uc["catalog_id"], x["merchant"], amt, x["category"]):
                continue
            if amt < 0:
                net_sp += abs(amt)
            elif amt > 0 and not is_statement_credit_not_refund(uc["catalog_id"], x["merchant"], amt, x["category"]):
                net_sp -= amt
        net_sp = round(max(0.0, net_sp), 2)
        comp = 1 if (net_sp + float(sub["manual_spend_adj"] or 0.0)) >= float(sub["target_spend"]) else 0
        cur.execute("UPDATE sub_trackers SET auto_spend = ?, completed = ? WHERE id = ?", (net_sp, comp, sub["id"]))

    cur.execute(
        "INSERT INTO settings (key, value) VALUES ('last_simplefin_sync', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (ts,),
    )
    cur.execute(
        "INSERT INTO settings (key, value) VALUES ('simplefin_warnings', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (json.dumps(warnings),),
    )
    cur.execute(
        "INSERT INTO settings (key, value) VALUES ('simplefin_selected_ids', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (json.dumps(sorted(selected_ids)),),
    )
    cur.execute(
        "INSERT INTO settings (key, value) VALUES ('simplefin_excluded_ids', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (json.dumps(sorted(excluded_ids)),),
    )
    cur.execute(
        "INSERT INTO settings (key, value) VALUES ('simplefin_discovered', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (json.dumps(discovered),),
    )

    conn.commit()
    conn.close()
    return {
        "ok": True,
        "cards_synced": synced_cards,
        "new_transactions": new_txs,
        "warnings": warnings,
    }
