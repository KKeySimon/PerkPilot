#!/usr/bin/env python3
"""
PerkPilot Local PWA & API Server.
Zero external dependencies — runs cleanly on Python 3.13 stdlib + SQLite.
"""

import csv
import io
import json
import mimetypes
import os
import socket
import urllib.parse
import urllib.request
import urllib.error
from datetime import date, datetime
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

from db import init_db, get_conn, get_setting, set_setting, now_iso
from catalog import (
    CARD_CATALOG,
    POINTS_PROGRAMS,
    SPEND_CATEGORIES,
    TRANSFER_PARTNERS,
    MERCHANT_HINTS,
)
from sync_monarch import sync_from_snapshot, current_period_key, TODAY
from simplefin_sync import claim_simplefin_token, sync_from_simplefin

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
STATIC_DIR = os.path.join(BASE_DIR, "static")
TRANSFER_JSON_PATH = os.path.join(BASE_DIR, "data", "transfer_partners.json")


def load_transfer_partners_feed() -> dict:
    if os.path.exists(TRANSFER_JSON_PATH):
        try:
            with open(TRANSFER_JSON_PATH, "r") as f:
                return json.load(f)
        except Exception:
            pass
    return {"version": "1.0", "updated_at": TODAY.isoformat(), "source": "Built-in", "partners": []}


def sync_live_transfer_bonuses() -> dict:
    """Checks FrequentMiler's public Current Point Transfer Bonuses tracker and updates transfer_partners.json."""
    feed = load_transfer_partners_feed()
    partners = feed.get("partners") or []
    bonuses_found = 0
    try:
        req = urllib.request.Request(
            "https://frequentmiler.com/current-point-transfer-bonuses/",
            headers={"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15"},
        )
        with urllib.request.urlopen(req, timeout=12) as resp:
            html = resp.read().decode("utf-8", errors="ignore")
        import re as _re
        clean_txt = _re.sub(r"<[^>]+>", " ", html)
        matchers = {
            "virgin_atlantic": ("virgin atlantic", "flying club"),
            "flying_blue": ("flying blue", "air france", "klm"),
            "british_avios": ("british airways", "avios", "qatar", "iberia"),
            "aeroplan": ("aeroplan", "air canada"),
            "avianca_lifemiles": ("lifemiles", "avianca"),
            "cathay_asia_miles": ("cathay", "asia miles"),
            "jetblue": ("jetblue", "trueblue"),
            "hilton": ("hilton",),
            "marriott": ("marriott", "bonvoy"),
            "choice_privileges": ("choice privileges",),
            "wyndham": ("wyndham",),
        }
        issuers = ["American Express", "Amex", "Chase", "Citi", "Capital One", "Bilt", "Wells Fargo"]
        found_map = {}
        for chunk in _re.split(r"[.\n\r|]", clean_txt):
            low = chunk.lower()
            if "bonus" not in low:
                continue
            m = _re.search(r"(\d{2,3})%", chunk)
            if not m:
                continue
            pct = m.group(1)
            for pid, kws in matchers.items():
                if pid not in found_map and any(k in low for k in kws):
                    iss = next((i for i in issuers if i.lower() in low), "Promo")
                    short_iss = "Amex" if iss == "American Express" else ("CapOne" if iss == "Capital One" else iss)
                    found_map[pid] = f"+{pct}% {short_iss} bonus"
        for p in partners:
            p["active_bonus"] = found_map.get(p["id"])
            if p["active_bonus"]:
                bonuses_found += 1
    except Exception:
        pass

    feed["updated_at"] = date.today().isoformat()
    with open(TRANSFER_JSON_PATH, "w") as f:
        json.dump(feed, f, indent=2)
    return {"ok": True, "bonuses_found": bonuses_found, "updated_at": feed["updated_at"]}


def get_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def days_left_for_cadence(cadence: str, ref: date = TODAY, renewal_date_str: str = "") -> tuple[int, str]:
    y, m = ref.year, ref.month
    if cadence == "monthly":
        if m == 12:
            end = date(y, 12, 31)
        else:
            end = date(y, m + 1, 1) - date.resolution
        return (end - ref).days, end.strftime("%b %d")
    if cadence == "quarterly":
        q_end_month = ((m - 1) // 3 + 1) * 3
        if q_end_month == 12:
            end = date(y, 12, 31)
        else:
            end = date(y, q_end_month + 1, 1) - date.resolution
        return (end - ref).days, end.strftime("%b %d")
    if cadence == "anniversary" and renewal_date_str:
        try:
            rd = date.fromisoformat(renewal_date_str)
            return max(0, (rd - ref).days), rd.strftime("%b %d, %Y")
        except ValueError:
            pass
    if cadence in ("semi_annual", "annual", "anniversary"):
        end = date(y, 12, 31) if m > 6 or cadence != "semi_annual" else date(y, 6, 30)
        return (end - ref).days, end.strftime("%b %d, %Y")
    return 999, "4-Yr Window"


def build_dashboard_payload() -> dict:
    conn = get_conn()
    cur = conn.cursor()

    # Points programs
    prog_rows = cur.execute("SELECT * FROM points_programs").fetchall()
    programs = {}
    for r in prog_rows:
        d = dict(r)
        d["total_balance"] = max(0, int(d["auto_earned_2026"] + d["manual_adjustment"]))
        d["estimated_value_usd"] = round(d["total_balance"] * (d["cpp_valuation"] / 100.0), 2)
        programs[d["program_key"]] = d

    # User cards
    card_rows = cur.execute("SELECT * FROM user_cards WHERE active = 1 ORDER BY annual_fee DESC, id ASC").fetchall()
    usage_rows = cur.execute("SELECT * FROM perk_usage").fetchall()
    usage_map = {(r["user_card_id"], r["perk_key"], r["period_key"]): dict(r) for r in usage_rows}

    # 2026 spend & points per card
    spend_stats = {}
    for r in cur.execute(
        """
        SELECT user_card_id,
               SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END) as gross_spend,
               SUM(estimated_points) as pts_earned,
               COUNT(*) as tx_count
        FROM transactions
        WHERE date >= '2026-01-01'
        GROUP BY user_card_id
        """
    ).fetchall():
        spend_stats[r["user_card_id"]] = dict(r)

    # All 2026 captured credits across all periods (including Oct + Nov!)
    captured_2026_by_card = {}
    for r in usage_rows:
        if str(r["period_key"]).startswith("2026"):
            captured_2026_by_card[r["user_card_id"]] = (
                captured_2026_by_card.get(r["user_card_id"], 0.0) + float(r["used_amount"] or 0.0)
            )

    cards_out = []
    all_active_perks = []
    total_captured_2026 = 0.0
    total_expiring_soon_value = 0.0
    total_annual_fees = 0.0
    total_portfolio_roi = 0.0

    for uc in card_rows:
        cid = uc["id"]
        cat_id = uc["catalog_id"]
        cat = CARD_CATALOG.get(cat_id, {})
        prog = programs.get(uc["points_program"], {"cpp_valuation": 1.0, "short_name": "Pts"})
        cpp = prog["cpp_valuation"]

        card_perks = []
        annual_max_credits = 0.0

        for p in cat.get("perks", []):
            pkey = p["key"]
            cadence = p["cadence"]
            p_period = current_period_key(cadence, TODAY)
            u = usage_map.get((cid, pkey, p_period), {})
            used_amt = float(u.get("used_amount", 0.0))
            max_amt = float(p["amount"])
            remaining = round(max(0.0, max_amt - used_amt), 2)
            status = u.get("status") or ("used" if used_amt >= max_amt else ("partial" if used_amt > 0 else "unused"))
            days_left, exp_label = days_left_for_cadence(cadence, TODAY, uc["renewal_date"] or "")

            # Year-1 anniversary miles note
            is_future_anniv = pkey == "vx_anniversary_miles" and (uc["opened_date"] or "").startswith("2026-")
            if not is_future_anniv and remaining > 0 and days_left <= 40:
                total_expiring_soon_value += remaining

            annual_max_credits += float(p.get("annual_max", max_amt))

            perk_obj = {
                "user_card_id": cid,
                "card_name": uc["nickname"],
                "card_last4": uc["last4"],
                "card_theme": uc["card_theme"],
                "perk_key": pkey,
                "title": p["title"],
                "cadence": cadence,
                "period_key": p_period,
                "used_amount": used_amt,
                "max_amount": max_amt,
                "remaining_amount": remaining,
                "annual_max": p.get("annual_max", max_amt),
                "status": status,
                "auto_detected": bool(u.get("auto_detected", 0)),
                "manual_override": bool(u.get("manual_override", 0)),
                "matched_tx_summary": u.get("matched_tx_summary", ""),
                "enrollment_required": p.get("enrollment_required", False),
                "description": p.get("description", ""),
                "days_left": days_left,
                "expires_label": exp_label,
                "is_future_anniv": is_future_anniv,
            }
            card_perks.append(perk_obj)
            all_active_perks.append(perk_obj)

        st = spend_stats.get(cid, {"gross_spend": 0.0, "pts_earned": 0.0, "tx_count": 0})
        pts_earned = max(0.0, float(st["pts_earned"] or 0.0))
        pts_value_usd = round(pts_earned * (cpp / 100.0), 2)
        credits_captured = round(captured_2026_by_card.get(cid, 0.0), 2)
        soft_perks = cat.get("soft_perks", [])
        soft_value = sum(sp.get("est_value", 0) for sp in soft_perks)

        annual_fee = float(uc["annual_fee"] or 0.0)
        earned_card_usd = round(credits_captured + pts_value_usd, 2)
        # Pure hard Earned So Far minus Annual Fee Paid
        hard_net_roi = round(earned_card_usd - annual_fee, 2)
        full_net_roi = hard_net_roi

        total_captured_2026 += credits_captured
        total_annual_fees += annual_fee
        total_portfolio_roi += hard_net_roi

        days_to_renewal = None
        if uc["renewal_date"]:
            try:
                rd = date.fromisoformat(uc["renewal_date"])
                days_to_renewal = (rd - TODAY).days
            except ValueError:
                pass

        if annual_fee == 0:
            roi_verdict = "No fee"
        elif hard_net_roi >= 50:
            roi_verdict = "Ahead of fee"
        elif hard_net_roi >= 0:
            roi_verdict = "Fee covered"
        else:
            roi_verdict = f"${abs(hard_net_roi):.0f} to break even"

        cards_out.append(
            {
                "id": cid,
                "catalog_id": cat_id,
                "nickname": uc["nickname"],
                "last4": uc["last4"],
                "issuer": uc["issuer"],
                "network": uc["network"],
                "annual_fee": annual_fee,
                "opened_date": uc["opened_date"],
                "renewal_date": uc["renewal_date"],
                "days_to_renewal": days_to_renewal,
                "current_balance": uc["current_balance"],
                "points_program": uc["points_program"],
                "points_short_name": prog["short_name"],
                "cpp_valuation": cpp,
                "card_theme": uc["card_theme"],
                "highlights": cat.get("highlights", ""),
                "multipliers": cat.get("multipliers", {}),
                "perks": card_perks,
                "soft_perks": soft_perks,
                "soft_value": soft_value,
                "annual_max_credits": annual_max_credits,
                "credits_captured_2026": credits_captured,
                "earned_2026": earned_card_usd,
                "spend_2026": round(float(st["gross_spend"] or 0.0), 2),
                "pts_earned_2026": int(round(pts_earned)),
                "pts_value_2026": pts_value_usd,
                "tx_count_2026": st["tx_count"],
                "hard_net_roi": hard_net_roi,
                "full_net_roi": full_net_roi,
                "roi_verdict": roi_verdict,
            }
        )

    # Sort perks: unused expiring soonest first, then partial, then used
    def perk_sort_key(p):
        status_rank = 0 if (p["status"] != "used" and not p["is_future_anniv"]) else (1 if p["is_future_anniv"] else 2)
        return (status_rank, p["days_left"], -p["remaining_amount"])

    all_active_perks.sort(key=perk_sort_key)

    # Transfer partners hydrated with live combined pooled balances across user's cards!
    active_prog_keys = {c["points_program"] for c in cards_out}
    partners_out = []
    for tp in TRANSFER_PARTNERS:
        combined_pts = 0
        contributing = []
        for pkey, ratio in tp["programs"].items():
            prog_obj = programs.get(pkey)
            if not prog_obj:
                continue
            bal = prog_obj["total_balance"]
            converted = int(round(bal * ratio))
            if bal > 0 or pkey in active_prog_keys:
                combined_pts += converted
                contributing.append(
                    {
                        "program_key": pkey,
                        "short_name": prog_obj["short_name"],
                        "color": prog_obj["color"],
                        "ratio": ratio,
                        "raw_balance": bal,
                        "partner_points": converted,
                        "in_wallet": pkey in active_prog_keys,
                    }
                )
        partners_out.append(
            {
                **tp,
                "combined_partner_points": combined_pts,
                "contributing_programs": contributing,
            }
        )
    partners_out.sort(key=lambda x: (-len([c for c in x["contributing_programs"] if c["in_wallet"]]), -x["combined_partner_points"]))

    # Sign-Up Bonus Trackers
    sub_rows = cur.execute(
        """
        SELECT s.*, u.nickname, u.last4, u.card_theme, u.issuer
        FROM sub_trackers s
        JOIN user_cards u ON u.id = s.user_card_id
        WHERE u.active = 1
        ORDER BY s.completed ASC, s.deadline_date ASC
        """
    ).fetchall()
    subs_out = []
    for s in sub_rows:
        sd = dict(s)
        tot_spend = round(sd["auto_spend"] + sd["manual_spend_adj"], 2)
        rem_spend = round(max(0.0, sd["target_spend"] - tot_spend), 2)
        pct = min(100.0, round((tot_spend / sd["target_spend"]) * 100.0, 1)) if sd["target_spend"] > 0 else 100.0
        try:
            dl = date.fromisoformat(sd["deadline_date"])
            d_left = (dl - TODAY).days
        except ValueError:
            d_left = 0
        sd["current_spend"] = tot_spend
        sd["remaining_spend"] = rem_spend
        sd["progress_pct"] = pct
        sd["days_left"] = d_left
        sd["monthly_pace_needed"] = round(rem_spend / max(0.25, d_left / 30.0), 2) if rem_spend > 0 and d_left > 0 else 0.0
        subs_out.append(sd)

    # Recent perk/notable transactions
    recent_txs = [
        dict(r)
        for r in cur.execute(
            """
            SELECT t.*, u.nickname as card_name, u.last4 as card_last4
            FROM transactions t
            LEFT JOIN user_cards u ON u.id = t.user_card_id
            ORDER BY t.date DESC
            LIMIT 35
            """
        ).fetchall()
    ]

    finicity_raw = get_setting("finicity_excluded", "")
    finicity = json.loads(finicity_raw) if finicity_raw else None
    seats_key = get_setting("seats_aero_api_key", "")
    sfin_url = get_setting("simplefin_access_url", "")
    sfin_last = get_setting("last_simplefin_sync", "")
    sfin_warn_raw = get_setting("simplefin_warnings", "[]")
    sfin_disc_raw = get_setting("simplefin_discovered", "[]")

    conn.close()

    return {
        "today": TODAY.isoformat(),
        "last_monarch_sync": get_setting("last_monarch_sync", ""),
        "simplefin": {
            "connected": bool(sfin_url),
            "last_sync": sfin_last,
            "warnings": json.loads(sfin_warn_raw) if sfin_warn_raw else [],
            "discovered": json.loads(sfin_disc_raw) if sfin_disc_raw else [],
        },
        "lan_ip": get_lan_ip(),
        "finicity_excluded": finicity,
        "has_seats_aero_key": bool(seats_key),
        "kpis": {
            "cards_count": len(cards_out),
            "captured_2026": round(total_captured_2026, 2),
            "expiring_soon_usd": round(total_expiring_soon_value, 2),
            "total_annual_fees": round(total_annual_fees, 2),
            "portfolio_net_roi": round(total_portfolio_roi, 2),
            "total_points_value_usd": round(sum(p["estimated_value_usd"] for p in programs.values()), 2),
            "total_transferable_pts": sum(
                p["total_balance"] for p in programs.values() if p["currency_type"] == "transferable"
            ),
        },
        "cards": cards_out,
        "perks": all_active_perks,
        "points_programs": list(programs.values()),
        "transfer_partners": partners_out,
        "transfer_partner_feed": load_transfer_partners_feed(),
        "sub_trackers": subs_out,
        "spend_categories": SPEND_CATEGORIES,
        "merchant_hints": MERCHANT_HINTS,
        "catalog_presets": list(CARD_CATALOG.values()),
        "recent_transactions": recent_txs,
    }


def handle_awardwallet_import(raw_text: str) -> dict:
    """Parses CSV or JSON exported from AwardWallet and updates matching loyalty balances."""
    updated = []
    conn = get_conn()
    cur = conn.cursor()
    ts = now_iso()

    prog_rows = {r["program_key"]: dict(r) for r in cur.execute("SELECT * FROM points_programs").fetchall()}

    def match_prog(label: str) -> str | None:
        l = label.lower()
        if "membership rewards" in l or ("american express" in l and "delta" not in l and "hilton" not in l):
            return "amex_mr"
        if "ultimate rewards" in l or "chase" in l:
            return "chase_ur"
        if "capital one" in l or "venture" in l:
            return "cap1_miles"
        if "thankyou" in l or "citi" in l:
            return "citi_typ"
        if "bilt" in l:
            return "bilt_pts"
        if "discover" in l:
            return "discover_cb"
        if "wells fargo" in l:
            return "wf_rewards"
        if "amazon" in l:
            return "amazon_pts"
        if "apple" in l:
            return "apple_cash"
        return None

    records = []
    stripped = raw_text.strip()
    if stripped.startswith("[") or stripped.startswith("{"):
        parsed = json.loads(stripped)
        items = parsed if isinstance(parsed, list) else parsed.get("accounts", [])
        for it in items:
            name = it.get("Program") or it.get("DisplayName") or it.get("name") or ""
            bal = it.get("Balance") or it.get("balance") or 0
            records.append((str(name), bal))
    else:
        reader = csv.DictReader(io.StringIO(stripped))
        for row in reader:
            norm = {k.strip().lower(): v for k, v in row.items() if k}
            name = norm.get("program") or norm.get("program name") or norm.get("display name") or norm.get("account") or ""
            bal_raw = norm.get("balance") or norm.get("points") or "0"
            records.append((name, bal_raw))

    for name, bal_raw in records:
        pkey = match_prog(name)
        if not pkey or pkey not in prog_rows:
            continue
        clean_num = "".join(ch for ch in str(bal_raw) if ch.isdigit() or ch in ".-")
        if not clean_num:
            continue
        target_bal = int(round(float(clean_num)))
        auto_2026 = prog_rows[pkey]["auto_earned_2026"]
        new_adj = target_bal - auto_2026
        cur.execute(
            "UPDATE points_programs SET manual_adjustment = ?, updated_at = ? WHERE program_key = ?",
            (new_adj, ts, pkey),
        )
        updated.append({"program_key": pkey, "name": prog_rows[pkey]["name"], "new_balance": target_bal})

    conn.commit()
    conn.close()
    return {"ok": True, "updated": updated}


class PerkPilotHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=STATIC_DIR, **kwargs)

    def log_message(self, format, *args):
        pass  # Keep server output clean

    def send_json(self, data: dict, status: int = 200):
        raw = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def read_json_body(self) -> dict:
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0:
            return {}
        raw = self.rfile.read(length).decode("utf-8")
        return json.loads(raw)

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        if path == "/api/dashboard":
            return self.send_json(build_dashboard_payload())

        if path == "/api/transfer-partners":
            return self.send_json(load_transfer_partners_feed())

        if path == "/api/seats-aero/search":
            qs = urllib.parse.parse_qs(parsed.query)
            origin = (qs.get("origin", ["JFK"])[0] or "JFK").upper().strip()
            dest = (qs.get("dest", ["HND"])[0] or "HND").upper().strip()
            api_key = get_setting("seats_aero_api_key", "").strip()
            if not api_key:
                return self.send_json(
                    {
                        "ok": False,
                        "needs_key": True,
                        "error": "Add your Seats.aero Pro Partner API key to fetch live seat availability, or browse your matched transfer sweet spots below.",
                    },
                    200,
                )
            url = (
                f"https://seats.aero/partnerapi/search?"
                f"origin_airport={urllib.parse.quote(origin)}&destination_airport={urllib.parse.quote(dest)}&take=25"
            )
            req = urllib.request.Request(
                url,
                headers={
                    "Partner-Authorization": api_key,
                    "Accept": "application/json",
                    "User-Agent": "PerkPilot/1.0",
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=10) as resp:
                    payload = json.loads(resp.read().decode("utf-8"))
                return self.send_json({"ok": True, "results": payload.get("data", [])})
            except Exception as exc:
                return self.send_json({"ok": False, "error": f"Seats.aero request failed: {exc}"}, 200)

        # SPA fallback to index.html for root
        if path == "/":
            self.path = "/index.html"
        return super().do_GET()

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        try:
            body = self.read_json_body()
        except Exception as exc:
            return self.send_json({"ok": False, "error": str(exc)}, 400)

        if path == "/api/perks/toggle":
            cid = int(body["user_card_id"])
            pkey = body["perk_key"]
            period_key = body["period_key"]
            max_amt = float(body["max_amount"])
            used_amt = float(body["used_amount"])
            used_amt = max(0.0, min(max_amt, round(used_amt, 2)))
            status = "used" if used_amt >= max_amt - 0.01 else ("partial" if used_amt > 0 else "unused")
            ts = now_iso()

            conn = get_conn()
            conn.execute(
                """
                INSERT INTO perk_usage
                (user_card_id, perk_key, period_key, used_amount, max_amount, status, auto_detected, manual_override, matched_tx_summary, enrolled, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, 0, 1, 'Updated manually', 1, ?)
                ON CONFLICT(user_card_id, perk_key, period_key) DO UPDATE SET
                    used_amount = excluded.used_amount,
                    status = excluded.status,
                    manual_override = 1,
                    updated_at = excluded.updated_at
                """,
                (cid, pkey, period_key, used_amt, max_amt, status, ts),
            )
            conn.commit()
            conn.close()
            return self.send_json({"ok": True})

        if path == "/api/cards/add":
            cat_id = body.get("catalog_id", "discover_it")
            cat = CARD_CATALOG.get(cat_id)
            if not cat:
                return self.send_json({"ok": False, "error": "Unknown catalog card"}, 400)
            nickname = body.get("nickname") or cat["name"]
            last4 = (body.get("last4") or "").strip()[:4]
            opened = body.get("opened_date") or TODAY.isoformat()
            renewal = body.get("renewal_date") or ""
            annual_fee = float(body.get("annual_fee", cat["annual_fee"]))

            conn = get_conn()
            cur = conn.cursor()
            cur.execute(
                """
                INSERT INTO user_cards
                (catalog_id, nickname, last4, issuer, network, annual_fee, opened_date, renewal_date,
                 monarch_account_id, current_balance, points_program, card_theme, active)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, 0, ?, ?, 1)
                """,
                (
                    cat_id,
                    nickname,
                    last4,
                    cat["issuer"],
                    cat["network"],
                    annual_fee,
                    opened,
                    renewal,
                    cat["points_program"],
                    cat["card_theme"],
                ),
            )
            new_cid = cur.lastrowid
            ts = now_iso()
            for p in cat.get("perks", []):
                p_period = current_period_key(p["cadence"], TODAY)
                cur.execute(
                    """
                    INSERT OR IGNORE INTO perk_usage
                    (user_card_id, perk_key, period_key, used_amount, max_amount, status, auto_detected, manual_override, matched_tx_summary, enrolled, updated_at)
                    VALUES (?, ?, ?, 0, ?, 'unused', 0, 0, '', 1, ?)
                    """,
                    (new_cid, p["key"], p_period, p["amount"], ts),
                )
            conn.commit()
            conn.close()
            return self.send_json({"ok": True, "card_id": new_cid})

        if path == "/api/cards/delete":
            cid = int(body["card_id"])
            conn = get_conn()
            conn.execute("UPDATE user_cards SET active = 0 WHERE id = ?", (cid,))
            conn.commit()
            conn.close()
            return self.send_json({"ok": True})

        if path == "/api/cards/update":
            cid = int(body["card_id"])
            annual_fee = float(body["annual_fee"])
            renewal_date = body.get("renewal_date", "")
            last4 = body.get("last4", "")[:4]
            conn = get_conn()
            conn.execute(
                "UPDATE user_cards SET annual_fee = ?, renewal_date = ?, last4 = ? WHERE id = ?",
                (annual_fee, renewal_date, last4, cid),
            )
            conn.commit()
            conn.close()
            return self.send_json({"ok": True})

        if path == "/api/points/update":
            pkey = body["program_key"]
            target_total = int(body["target_balance"])
            cpp = float(body["cpp_valuation"])
            conn = get_conn()
            row = conn.execute("SELECT auto_earned_2026 FROM points_programs WHERE program_key = ?", (pkey,)).fetchone()
            if row:
                adj = target_total - int(row["auto_earned_2026"])
                conn.execute(
                    "UPDATE points_programs SET manual_adjustment = ?, cpp_valuation = ?, updated_at = ? WHERE program_key = ?",
                    (adj, cpp, now_iso(), pkey),
                )
                conn.commit()
            conn.close()
            return self.send_json({"ok": True})

        if path == "/api/points/import-awardwallet":
            res = handle_awardwallet_import(body.get("content", ""))
            return self.send_json(res)

        if path == "/api/sub/upsert":
            cid = int(body["user_card_id"])
            bonus_amt = int(body["bonus_amount"])
            bonus_unit = body.get("bonus_unit", "Points")
            target_spend = float(body["target_spend"])
            manual_adj = float(body.get("manual_spend_adj", 0.0))
            deadline = body["deadline_date"]

            conn = get_conn()
            existing = conn.execute("SELECT auto_spend FROM sub_trackers WHERE user_card_id = ?", (cid,)).fetchone()
            auto_sp = float(existing["auto_spend"]) if existing else 0.0
            comp = 1 if (auto_sp + manual_adj) >= target_spend else 0

            conn.execute(
                """
                INSERT INTO sub_trackers
                (user_card_id, bonus_amount, bonus_unit, target_spend, auto_spend, manual_spend_adj, start_date, deadline_date, completed, notes)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'Custom / updated tracker')
                ON CONFLICT(user_card_id) DO UPDATE SET
                    bonus_amount = excluded.bonus_amount,
                    bonus_unit = excluded.bonus_unit,
                    target_spend = excluded.target_spend,
                    manual_spend_adj = excluded.manual_spend_adj,
                    deadline_date = excluded.deadline_date,
                    completed = excluded.completed
                """,
                (cid, bonus_amt, bonus_unit, target_spend, auto_sp, manual_adj, TODAY.isoformat(), deadline, comp),
            )
            conn.commit()
            conn.close()
            return self.send_json({"ok": True})

        if path == "/api/settings/seats-key":
            set_setting("seats_aero_api_key", (body.get("api_key") or "").strip())
            return self.send_json({"ok": True})

        if path == "/api/transfer-partners/sync":
            return self.send_json(sync_live_transfer_bonuses())

        if path == "/api/sync/monarch":
            if get_setting("simplefin_access_url", "").strip():
                try:
                    return self.send_json(sync_from_simplefin())
                except Exception as exc:
                    return self.send_json({"ok": False, "error": str(exc)}, 200)
            res = sync_from_snapshot()
            return self.send_json(res)

        if path == "/api/simplefin/connect":
            try:
                access_url = claim_simplefin_token(body.get("token", ""))
                set_setting("simplefin_access_url", access_url)
                res = sync_from_simplefin()
                return self.send_json(res)
            except Exception as exc:
                return self.send_json({"ok": False, "error": str(exc)}, 200)

        if path == "/api/simplefin/sync":
            try:
                res = sync_from_simplefin()
                return self.send_json(res)
            except Exception as exc:
                return self.send_json({"ok": False, "error": str(exc)}, 200)

        if path == "/api/simplefin/toggle-account":
            acct_id = body.get("account_id", "")
            is_mine = bool(body.get("selected", False))
            sel = set(json.loads(get_setting("simplefin_selected_ids", "[]") or "[]"))
            exc = set(json.loads(get_setting("simplefin_excluded_ids", "[]") or "[]"))
            if is_mine:
                sel.add(acct_id)
                exc.discard(acct_id)
            else:
                sel.discard(acct_id)
                exc.add(acct_id)
            set_setting("simplefin_selected_ids", json.dumps(sorted(sel)))
            set_setting("simplefin_excluded_ids", json.dumps(sorted(exc)))
            try:
                return self.send_json(sync_from_simplefin())
            except Exception as exc_err:
                return self.send_json({"ok": False, "error": str(exc_err)}, 200)

        if path == "/api/simplefin/disconnect":
            set_setting("simplefin_access_url", "")
            set_setting("simplefin_warnings", "[]")
            return self.send_json({"ok": True})

        return self.send_json({"ok": False, "error": "Not found"}, 404)


def bootstrap():
    init_db()
    conn = get_conn()
    cnt = conn.execute("SELECT COUNT(*) as c FROM user_cards").fetchone()["c"]
    conn.close()
    if cnt == 0:
        sync_from_snapshot()


if __name__ == "__main__":
    mimetypes.add_type("image/svg+xml", ".svg")
    mimetypes.add_type("application/manifest+json", ".json")
    bootstrap()
    port = int(os.environ.get("PORT", "8420"))
    server = ThreadingHTTPServer(("0.0.0.0", port), PerkPilotHandler)
    print(f"PerkPilot PWA running on http://localhost:{port} (LAN: http://{get_lan_ip()}:{port})")
    server.serve_forever()
