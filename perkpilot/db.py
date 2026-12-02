import sqlite3
import os
from datetime import datetime

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.path.join(BASE_DIR, "data", "perkpilot.db")


def get_conn():
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_db():
    conn = get_conn()
    cur = conn.cursor()

    cur.executescript(
        """
        CREATE TABLE IF NOT EXISTS user_cards (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            catalog_id TEXT NOT NULL,
            nickname TEXT NOT NULL,
            last4 TEXT DEFAULT '',
            issuer TEXT NOT NULL,
            network TEXT NOT NULL,
            annual_fee REAL DEFAULT 0,
            opened_date TEXT DEFAULT '',
            renewal_date TEXT DEFAULT '',
            monarch_account_id TEXT UNIQUE,
            current_balance REAL DEFAULT 0,
            points_program TEXT NOT NULL,
            card_theme TEXT DEFAULT 'obsidian',
            active INTEGER DEFAULT 1,
            notes TEXT DEFAULT ''
        );

        CREATE TABLE IF NOT EXISTS perk_usage (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_card_id INTEGER NOT NULL,
            perk_key TEXT NOT NULL,
            period_key TEXT NOT NULL,
            used_amount REAL DEFAULT 0,
            max_amount REAL NOT NULL,
            status TEXT DEFAULT 'unused',
            auto_detected INTEGER DEFAULT 0,
            manual_override INTEGER DEFAULT 0,
            matched_tx_summary TEXT DEFAULT '',
            enrolled INTEGER DEFAULT 1,
            updated_at TEXT NOT NULL,
            UNIQUE(user_card_id, perk_key, period_key),
            FOREIGN KEY (user_card_id) REFERENCES user_cards(id) ON DELETE CASCADE
        );

        CREATE TABLE IF NOT EXISTS points_programs (
            program_key TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            short_name TEXT NOT NULL,
            currency_type TEXT NOT NULL,
            auto_earned_2026 INTEGER DEFAULT 0,
            manual_adjustment INTEGER DEFAULT 0,
            cpp_valuation REAL DEFAULT 1.0,
            color TEXT DEFAULT '#6366f1',
            updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS sub_trackers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_card_id INTEGER NOT NULL,
            bonus_amount INTEGER NOT NULL,
            bonus_unit TEXT NOT NULL,
            target_spend REAL NOT NULL,
            auto_spend REAL DEFAULT 0,
            manual_spend_adj REAL DEFAULT 0,
            start_date TEXT NOT NULL,
            deadline_date TEXT NOT NULL,
            completed INTEGER DEFAULT 0,
            notes TEXT DEFAULT '',
            UNIQUE(user_card_id),
            FOREIGN KEY (user_card_id) REFERENCES user_cards(id) ON DELETE CASCADE
        );

        CREATE TABLE IF NOT EXISTS transactions (
            id TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            account_id TEXT NOT NULL,
            user_card_id INTEGER,
            merchant TEXT DEFAULT '',
            category TEXT DEFAULT '',
            amount REAL NOT NULL,
            multiplier_used REAL DEFAULT 1.0,
            estimated_points REAL DEFAULT 0,
            matched_perk_key TEXT DEFAULT '',
            FOREIGN KEY (user_card_id) REFERENCES user_cards(id) ON DELETE SET NULL
        );

        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );
        """
    )

    conn.commit()
    conn.close()


def get_setting(key, default=""):
    conn = get_conn()
    row = conn.execute("SELECT value FROM settings WHERE key = ?", (key,)).fetchone()
    conn.close()
    return row["value"] if row else default


def set_setting(key, value):
    conn = get_conn()
    conn.execute(
        "INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (key, str(value)),
    )
    conn.commit()
    conn.close()


def now_iso():
    return datetime.now().isoformat(timespec="seconds")
