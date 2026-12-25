#!/usr/bin/env python3
"""Multi-provider, multi-account concurrent calendar backend for Flui.

Supports:
- Google Calendar (OAuth 2.0 PKCE + sub-calendar discovery)
- Outlook / Microsoft 365 (Microsoft Graph OAuth 2.0 PKCE + sub-calendar discovery)
- Apple iCloud (CalDAV + PROPFIND automatic calendar discovery)
- Proton Calendar (Private .ics feed)
- Generic CalDAV (REPORT + optional PROPFIND discovery)
- Generic iCal (.ics / webcal:// feed)
"""

from __future__ import annotations

import base64
import gzip
import hashlib
import hmac
import html
import json
import os
import secrets
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import webbrowser
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import date, datetime, time as dt_time, timedelta, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from typing import Any
from zoneinfo import ZoneInfo

OAUTH_TIMEOUT_SECS = 180
HTTP_TIMEOUT_SECS = 6
MAX_WORKERS = 16
MAX_EVENTS_PER_ACCOUNT = 250
MAX_TOTAL_EVENTS = 600
FORECAST_MONTHS = 4
USER_AGENT = "flui-shell/1.0"

GOOGLE_AUTH_URI = "https://accounts.google.com/o/oauth2/v2/auth"
GOOGLE_TOKEN_URI = "https://oauth2.googleapis.com/token"
GOOGLE_SCOPES = [
    "https://www.googleapis.com/auth/calendar.readonly",
    "https://www.googleapis.com/auth/userinfo.email",
]
GOOGLE_CALENDAR_LIST_API = "https://www.googleapis.com/calendar/v3/users/me/calendarList"
GOOGLE_EVENTS_API = "https://www.googleapis.com/calendar/v3/calendars/{cal_id}/events"
GOOGLE_USERINFO_API = "https://www.googleapis.com/oauth2/v2/userinfo"

OUTLOOK_AUTH_URI = "https://login.microsoftonline.com/common/oauth2/v2.0/authorize"
OUTLOOK_TOKEN_URI = "https://login.microsoftonline.com/common/oauth2/v2.0/token"
OUTLOOK_SCOPES = ["offline_access", "User.Read", "Calendars.Read"]
OUTLOOK_ME_API = "https://graph.microsoft.com/v1.0/me"
OUTLOOK_CALENDARS_API = "https://graph.microsoft.com/v1.0/me/calendars"
OUTLOOK_CALENDAR_VIEW_API = "https://graph.microsoft.com/v1.0/me/calendars/{cal_id}/calendarView"

APPLE_CALDAV_DEFAULT_URL = "https://caldav.icloud.com/"

PROVIDER_LABELS = {
    "google": "Google",
    "outlook": "Outlook",
    "apple": "Apple",
    "proton": "Proton",
    "caldav": "CalDAV",
    "ical": "iCal",
}

DEFAULT_COLORS = [
    "#60A5FA",
    "#4ADE80",
    "#FBBF24",
    "#C084FC",
    "#FB7185",
    "#2DD4BF",
    "#F97316",
    "#A78BFA",
]

DAY_CODES = {
    "MO": 0,
    "TU": 1,
    "WE": 2,
    "TH": 3,
    "FR": 4,
    "SA": 5,
    "SU": 6,
}

_TOKEN_LOCKS: dict[str, threading.Lock] = {}
_TOKEN_LOCKS_GUARD = threading.Lock()


def token_lock_for(account_id: str) -> threading.Lock:
    with _TOKEN_LOCKS_GUARD:
        lock = _TOKEN_LOCKS.get(account_id)
        if lock is None:
            lock = threading.Lock()
            _TOKEN_LOCKS[account_id] = lock
        return lock


def get_data_dir() -> str:
    xdg_data = os.environ.get("XDG_DATA_HOME", "").strip()
    base = xdg_data if xdg_data else os.path.join(os.path.expanduser("~"), ".local", "share")
    path = os.path.join(base, "flui", "gcal")
    os.makedirs(path, mode=0o700, exist_ok=True)
    os.chmod(path, 0o700)
    secrets_dir = os.path.join(path, "secrets")
    os.makedirs(secrets_dir, mode=0o700, exist_ok=True)
    os.chmod(secrets_dir, 0o700)
    return path


def get_cache_dir() -> str:
    xdg_cache = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = xdg_cache if xdg_cache else os.path.join(os.path.expanduser("~"), ".cache")
    path = os.path.join(base, "quickshell", "gcal")
    os.makedirs(path, mode=0o700, exist_ok=True)
    os.chmod(path, 0o700)
    return path


DATA_DIR = get_data_dir()
SECRETS_DIR = os.path.join(DATA_DIR, "secrets")
CACHE_DIR = get_cache_dir()

ACCOUNTS_FILE = os.path.join(DATA_DIR, "accounts.json")
OAUTH_APPS_FILE = os.path.join(DATA_DIR, "oauth_apps.json")
SETTINGS_FILE = os.path.join(DATA_DIR, "settings.json")
NOTIF_STATE_FILE = os.path.join(DATA_DIR, "notif_state.json")

DEFAULT_SETTINGS = {
    "sync_interval_mins": 90,
    "months_ahead": 4,
    "show_dots": True,
    "show_descriptions": True,
    "show_locations": True,
    "mask_all_details": False,
    "notifications_enabled": True,
    "daily_digest": True,
    "default_reminder_mins": 15,
}


def secret_path(account_id: str) -> str:
    safe_id = "".join(c for c in account_id if c.isalnum() or c in ("-", "_"))
    return os.path.join(SECRETS_DIR, f"{safe_id}.json")


def account_cache_path(account_id: str) -> str:
    safe_id = "".join(c for c in account_id if c.isalnum() or c in ("-", "_"))
    return os.path.join(CACHE_DIR, f"cache_{safe_id}.json")


def atomic_write_json(path: str, payload: Any, mode: int = 0o600) -> None:
    parent = os.path.dirname(path)
    os.makedirs(parent, mode=0o700, exist_ok=True)
    tmp_path = f"{path}.tmp.{os.getpid()}.{threading.get_ident()}.{secrets.token_hex(4)}"
    fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def read_json(path: str) -> Any:
    if not os.path.exists(path):
        return None
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return None


def http_read_bytes(
    url: str,
    method: str = "GET",
    data: bytes | None = None,
    headers: dict[str, str] | None = None,
    timeout: int = HTTP_TIMEOUT_SECS,
) -> bytes:
    """Issue an HTTP request with transparent gzip decompression."""
    req_headers = {
        "User-Agent": USER_AGENT,
        "Accept-Encoding": "gzip",
    }
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=data, method=method, headers=req_headers)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
        encoding = (resp.headers.get("Content-Encoding") or "").lower()
        if "gzip" in encoding:
            return gzip.decompress(raw)
        return raw


def read_stdin_json() -> dict[str, Any]:
    line = sys.stdin.readline()
    if not line:
        raise ValueError("Expected JSON input on stdin")
    data = json.loads(line.strip())
    if not isinstance(data, dict):
        raise ValueError("JSON payload must be an object")
    return data


def normalize_feed_url(url: str) -> str:
    cleaned = url.strip()
    if cleaned.lower().startswith("webcal://"):
        cleaned = "https://" + cleaned[9:]
    parsed = urllib.parse.urlparse(cleaned)
    if parsed.scheme.lower() != "https" or not parsed.netloc:
        raise ValueError("URL must start with https:// (or webcal://) and include a valid host")
    return cleaned


def mask_hint(value: str, prefix: int = 8, suffix: int = 12) -> str:
    v = (value or "").strip()
    if not v:
        return ""
    if len(v) <= prefix + suffix + 3:
        return v[:4] + "..." if len(v) > 4 else "***"
    return f"{v[:prefix]}...{v[-suffix:]}"


def mask_url_hint(url: str) -> str:
    v = (url or "").strip()
    if not v:
        return ""
    parsed = urllib.parse.urlparse(v)
    if parsed.scheme and parsed.netloc:
        return f"{parsed.scheme}://{parsed.netloc}/..."
    return mask_hint(v)


def load_accounts() -> list[dict[str, Any]]:
    data = read_json(ACCOUNTS_FILE)
    if isinstance(data, dict) and isinstance(data.get("accounts"), list):
        return data["accounts"]
    return []


def save_accounts(accounts: list[dict[str, Any]]) -> None:
    atomic_write_json(ACCOUNTS_FILE, {"accounts": accounts}, 0o600)


def load_oauth_apps() -> dict[str, dict[str, str]]:
    data = read_json(OAUTH_APPS_FILE)
    return data if isinstance(data, dict) else {}


def save_oauth_apps(apps: dict[str, dict[str, str]]) -> None:
    atomic_write_json(OAUTH_APPS_FILE, apps, 0o600)


def load_settings() -> dict[str, Any]:
    out = dict(DEFAULT_SETTINGS)
    data = read_json(SETTINGS_FILE)
    if isinstance(data, dict):
        if isinstance(data.get("sync_interval_mins"), (int, float)):
            out["sync_interval_mins"] = max(15, min(240, int(data["sync_interval_mins"])))
        if isinstance(data.get("months_ahead"), (int, float)):
            out["months_ahead"] = max(1, min(6, int(data["months_ahead"])))
        if isinstance(data.get("default_reminder_mins"), (int, float)):
            out["default_reminder_mins"] = max(0, min(1440, int(data["default_reminder_mins"])))
        for bkey in (
            "show_dots",
            "show_descriptions",
            "show_locations",
            "mask_all_details",
            "notifications_enabled",
            "daily_digest",
        ):
            if bkey in data:
                out[bkey] = bool(data[bkey])
    return out


def save_settings(settings: dict[str, Any]) -> None:
    atomic_write_json(SETTINGS_FILE, settings, 0o600)


def load_account_secret(account_id: str) -> dict[str, Any]:
    data = read_json(secret_path(account_id))
    return data if isinstance(data, dict) else {}


def save_account_secret(account_id: str, secret_data: dict[str, Any]) -> None:
    atomic_write_json(secret_path(account_id), secret_data, 0o600)


def next_color(accounts: list[dict[str, Any]]) -> str:
    used = {a.get("color") for a in accounts}
    for col in DEFAULT_COLORS:
        if col not in used:
            return col
    return DEFAULT_COLORS[len(accounts) % len(DEFAULT_COLORS)]


def make_account_id(provider: str) -> str:
    return f"{provider}_{secrets.token_hex(3)}"


def migrate_legacy_storage() -> None:
    """Migrate single-account files and legacy ~/.cache secrets into multi-account store."""
    legacy_creds = os.path.join(CACHE_DIR, "credentials.json")
    legacy_tokens = os.path.join(CACHE_DIR, "tokens.json")
    old_creds_file = os.path.join(DATA_DIR, "credentials.json")
    old_tokens_file = os.path.join(DATA_DIR, "tokens.json")
    old_ical_file = os.path.join(DATA_DIR, "ical.json")
    old_caldav_file = os.path.join(DATA_DIR, "caldav.json")
    old_cfg_file = os.path.join(DATA_DIR, "config.json")

    if os.path.exists(legacy_creds):
        data = read_json(legacy_creds)
        if data and not os.path.exists(old_creds_file):
            if isinstance(data, dict) and isinstance(data.get("installed"), dict):
                data = data["installed"]
            atomic_write_json(old_creds_file, data, 0o600)
        try:
            os.remove(legacy_creds)
        except OSError:
            pass

    if os.path.exists(legacy_tokens):
        data = read_json(legacy_tokens)
        if data and not os.path.exists(old_tokens_file):
            atomic_write_json(old_tokens_file, data, 0o600)
        try:
            os.remove(legacy_tokens)
        except OSError:
            pass

    if os.path.exists(ACCOUNTS_FILE):
        return

    accounts: list[dict[str, Any]] = []
    oauth_apps = load_oauth_apps()

    old_creds = read_json(old_creds_file)
    old_tokens = read_json(old_tokens_file)
    if isinstance(old_creds, dict) and old_creds.get("client_id"):
        if "installed" in old_creds and isinstance(old_creds["installed"], dict):
            old_creds = old_creds["installed"]
        oauth_apps["google"] = {
            "client_id": old_creds.get("client_id", ""),
            "client_secret": old_creds.get("client_secret", ""),
        }
        save_oauth_apps(oauth_apps)
        if isinstance(old_tokens, dict) and (old_tokens.get("access_token") or old_tokens.get("refresh_token")):
            acc_id = make_account_id("google")
            accounts.append(
                {
                    "id": acc_id,
                    "provider": "google",
                    "label": "Google",
                    "identity": "",
                    "color": next_color(accounts),
                    "enabled": True,
                    "visible": True,
                    "mask_details": False,
                    "calendars": [],
                    "selected_calendars": ["primary"],
                    "created_at": int(time.time()),
                }
            )
            save_account_secret(acc_id, old_tokens)

    old_ical = read_json(old_ical_file)
    if isinstance(old_ical, dict) and old_ical.get("url"):
        acc_id = make_account_id("ical")
        accounts.append(
            {
                "id": acc_id,
                "provider": "ical",
                "label": "iCal",
                "identity": mask_url_hint(old_ical["url"]),
                "color": next_color(accounts),
                "enabled": True,
                "visible": True,
                "mask_details": False,
                "calendars": [],
                "selected_calendars": [],
                "created_at": int(time.time()),
            }
        )
        save_account_secret(acc_id, {"url": old_ical["url"]})

    old_caldav = read_json(old_caldav_file)
    if isinstance(old_caldav, dict) and old_caldav.get("url"):
        acc_id = make_account_id("caldav")
        accounts.append(
            {
                "id": acc_id,
                "provider": "caldav",
                "label": "CalDAV",
                "identity": old_caldav.get("username", ""),
                "color": next_color(accounts),
                "enabled": True,
                "visible": True,
                "mask_details": False,
                "calendars": [],
                "selected_calendars": [],
                "created_at": int(time.time()),
            }
        )
        save_account_secret(acc_id, old_caldav)

    if accounts:
        save_accounts(accounts)
        for p in (old_creds_file, old_tokens_file, old_ical_file, old_caldav_file, old_cfg_file):
            try:
                if os.path.exists(p):
                    os.remove(p)
            except OSError:
                pass


def is_account_authenticated(acc: dict[str, Any]) -> bool:
    sec = load_account_secret(acc["id"])
    prov = acc.get("provider")
    if prov in ("google", "outlook"):
        if sec.get("auth_invalid"):
            return False
        return bool(sec.get("access_token") or sec.get("refresh_token"))
    if prov in ("ical", "proton"):
        return bool(sec.get("url"))
    if prov in ("apple", "caldav"):
        return bool(sec.get("url") and sec.get("username") and sec.get("password"))
    return False


def public_account_view(acc: dict[str, Any]) -> dict[str, Any]:
    prov = acc.get("provider", "")
    return {
        "id": acc["id"],
        "provider": prov,
        "provider_label": PROVIDER_LABELS.get(prov, prov.title()),
        "label": acc.get("label") or PROVIDER_LABELS.get(prov, prov.title()),
        "identity": acc.get("identity") or "",
        "color": acc.get("color") or DEFAULT_COLORS[0],
        "enabled": acc.get("enabled", True),
        "visible": acc.get("visible", True),
        "mask_details": acc.get("mask_details", False),
        "authenticated": is_account_authenticated(acc),
        "calendars": acc.get("calendars") or [],
        "selected_calendars": acc.get("selected_calendars") or [],
    }


def build_status() -> dict[str, Any]:
    accounts = load_accounts()
    apps = load_oauth_apps()
    oauth_summary = {}
    for prov in ("google", "outlook"):
        app = apps.get(prov, {})
        has_creds = bool(app.get("client_id"))
        oauth_summary[prov] = {
            "has_creds": has_creds,
            "client_id_hint": mask_hint(app.get("client_id", "")) if has_creds else "",
        }
    return {
        "accounts": [public_account_view(a) for a in accounts],
        "oauth_apps": oauth_summary,
        "settings": load_settings(),
    }


def cmd_update_settings() -> None:
    try:
        payload = read_stdin_json()
        settings = load_settings()
        if "sync_interval_mins" in payload:
            settings["sync_interval_mins"] = max(15, min(240, int(payload["sync_interval_mins"])))
        if "months_ahead" in payload:
            settings["months_ahead"] = max(1, min(6, int(payload["months_ahead"])))
        if "default_reminder_mins" in payload:
            settings["default_reminder_mins"] = max(0, min(1440, int(payload["default_reminder_mins"])))
        for bkey in (
            "show_dots",
            "show_descriptions",
            "show_locations",
            "mask_all_details",
            "notifications_enabled",
            "daily_digest",
        ):
            if bkey in payload:
                settings[bkey] = bool(payload[bkey])
        save_settings(settings)
        if settings.get("mask_all_details"):
            for acc in load_accounts():
                cpath = account_cache_path(acc["id"])
                try:
                    if os.path.exists(cpath):
                        os.remove(cpath)
                except OSError:
                    pass
        print(json.dumps({"status": "ok", **build_status()}))
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def get_oauth_client_for(account_id: str, provider: str) -> dict[str, str] | None:
    sec = load_account_secret(account_id)
    if sec.get("client_id"):
        return {
            "client_id": sec["client_id"],
            "client_secret": sec.get("client_secret", ""),
        }
    apps = load_oauth_apps()
    app = apps.get(provider)
    if isinstance(app, dict) and app.get("client_id"):
        return {
            "client_id": app["client_id"],
            "client_secret": app.get("client_secret", ""),
        }
    return None


def cmd_set_oauth_app() -> None:
    try:
        payload = read_stdin_json()
        provider = str(payload.get("provider") or "").strip().lower()
        if provider not in ("google", "outlook"):
            raise ValueError("Provider must be 'google' or 'outlook'")
        cid = str(payload.get("client_id") or "").strip()
        csec = str(payload.get("client_secret") or "").strip()
        if not cid:
            raise ValueError("Client ID is required")
        if provider == "google" and not csec:
            raise ValueError("Client Secret is required for Google Desktop OAuth")

        apps = load_oauth_apps()
        apps[provider] = {"client_id": cid, "client_secret": csec}
        save_oauth_apps(apps)
        print(json.dumps({"status": "ok", **build_status()}))
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def cmd_add_account() -> None:
    try:
        payload = read_stdin_json()
        provider = str(payload.get("provider") or "").strip().lower()
        if provider not in PROVIDER_LABELS:
            raise ValueError(f"Unsupported provider: {provider}")

        accounts = load_accounts()
        acc_id = make_account_id(provider)
        label = str(payload.get("label") or "").strip() or PROVIDER_LABELS[provider]
        color = str(payload.get("color") or "").strip() or next_color(accounts)

        account_entry: dict[str, Any] = {
            "id": acc_id,
            "provider": provider,
            "label": label,
            "identity": "",
            "color": color,
            "enabled": True,
            "visible": True,
            "mask_details": bool(payload.get("mask_details", False)),
            "calendars": [],
            "selected_calendars": [],
            "created_at": int(time.time()),
        }
        secret_entry: dict[str, Any] = {}

        if provider in ("google", "outlook"):
            use_saved = bool(payload.get("use_saved_oauth", True))
            cid = str(payload.get("client_id") or "").strip()
            csec = str(payload.get("client_secret") or "").strip()
            apps = load_oauth_apps()
            if cid:
                if provider == "google" and not csec:
                    raise ValueError("Client Secret is required for Google Desktop OAuth")
                if bool(payload.get("save_as_default", True)):
                    apps[provider] = {"client_id": cid, "client_secret": csec}
                    save_oauth_apps(apps)
                else:
                    secret_entry["client_id"] = cid
                    secret_entry["client_secret"] = csec
            elif not (use_saved and apps.get(provider, {}).get("client_id")):
                raise ValueError(f"Enter {PROVIDER_LABELS[provider]} OAuth Client credentials first")
            if provider == "google":
                account_entry["selected_calendars"] = ["primary"]

        elif provider in ("ical", "proton"):
            url = normalize_feed_url(str(payload.get("url") or ""))
            account_entry["identity"] = mask_url_hint(url)
            secret_entry = {"url": url}

        elif provider in ("apple", "caldav"):
            raw_url = str(payload.get("url") or "").strip()
            if provider == "apple" and not raw_url:
                raw_url = APPLE_CALDAV_DEFAULT_URL
            url = normalize_feed_url(raw_url)
            username = str(payload.get("username") or "").strip()
            password = str(payload.get("password") or "")
            if not username:
                raise ValueError("Username / Apple ID is required")
            if not password:
                raise ValueError("App Password is required")

            account_entry["identity"] = username
            secret_entry = {"url": url, "username": username, "password": password}

            discovered = discover_caldav_calendars(url, username, password)
            if discovered:
                account_entry["calendars"] = discovered
                account_entry["selected_calendars"] = [c["id"] for c in discovered]

        save_account_secret(acc_id, secret_entry)
        accounts.append(account_entry)
        save_accounts(accounts)
        print(
            json.dumps(
                {
                    "status": "ok",
                    "account": public_account_view(account_entry),
                    **build_status(),
                }
            )
        )
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def cmd_update_account() -> None:
    try:
        payload = read_stdin_json()
        acc_id = str(payload.get("id") or "").strip()
        if not acc_id:
            raise ValueError("Account id is required")

        accounts = load_accounts()
        target = next((a for a in accounts if a["id"] == acc_id), None)
        if not target:
            raise ValueError("Account not found")

        if "label" in payload and str(payload["label"]).strip():
            target["label"] = str(payload["label"]).strip()
        if "color" in payload and str(payload["color"]).strip():
            target["color"] = str(payload["color"]).strip()
        if "enabled" in payload:
            target["enabled"] = bool(payload["enabled"])
        if "visible" in payload:
            target["visible"] = bool(payload["visible"])
        if "mask_details" in payload:
            target["mask_details"] = bool(payload["mask_details"])
            if target["mask_details"]:
                cpath = account_cache_path(acc_id)
                try:
                    if os.path.exists(cpath):
                        os.remove(cpath)
                except OSError:
                    pass
        if "selected_calendars" in payload and isinstance(payload["selected_calendars"], list):
            target["selected_calendars"] = [str(x) for x in payload["selected_calendars"]]

        save_accounts(accounts)
        print(
            json.dumps(
                {
                    "status": "ok",
                    "account": public_account_view(target),
                    **build_status(),
                }
            )
        )
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def cmd_remove_account(acc_id: str) -> None:
    accounts = load_accounts()
    filtered = [a for a in accounts if a["id"] != acc_id]
    save_accounts(filtered)
    for path in (secret_path(acc_id), account_cache_path(acc_id)):
        try:
            if os.path.exists(path):
                os.remove(path)
        except OSError:
            pass
    print(json.dumps({"status": "removed", "id": acc_id, **build_status()}))


def cmd_logout_all() -> None:
    for acc in load_accounts():
        for path in (secret_path(acc["id"]), account_cache_path(acc["id"])):
            try:
                if os.path.exists(path):
                    os.remove(path)
            except OSError:
                pass
    for path in (ACCOUNTS_FILE, OAUTH_APPS_FILE):
        try:
            if os.path.exists(path):
                os.remove(path)
        except OSError:
            pass
    print(json.dumps({"status": "logged_out", **build_status()}))


def refresh_oauth_token_unlocked(account_id: str, provider: str, refresh_token: str) -> str | None:
    creds = get_oauth_client_for(account_id, provider)
    if not creds or not creds.get("client_id"):
        return None

    token_uri = GOOGLE_TOKEN_URI if provider == "google" else OUTLOOK_TOKEN_URI
    form: dict[str, str] = {
        "client_id": creds["client_id"],
        "refresh_token": refresh_token,
        "grant_type": "refresh_token",
    }
    if creds.get("client_secret"):
        form["client_secret"] = creds["client_secret"]
    if provider == "outlook":
        form["scope"] = " ".join(OUTLOOK_SCOPES)

    data = urllib.parse.urlencode(form).encode("utf-8")
    try:
        raw = http_read_bytes(token_uri, method="POST", data=data)
        new_tokens = json.loads(raw.decode("utf-8"))
        sec = load_account_secret(account_id)
        sec.update(new_tokens)
        sec.pop("auth_invalid", None)
        sec["expires_at"] = time.time() + int(new_tokens.get("expires_in", 3600)) - 60
        save_account_secret(account_id, sec)
        return sec.get("access_token")
    except urllib.error.HTTPError as exc:
        if exc.code in (400, 401):
            sec = load_account_secret(account_id)
            sec["auth_invalid"] = True
            save_account_secret(account_id, sec)
        return None
    except Exception:
        return None


def get_valid_oauth_token(account_id: str, provider: str) -> str:
    """Thread-safe token retrieval & refresh (avoids concurrent refresh races)."""
    with token_lock_for(account_id):
        sec = load_account_secret(account_id)
        access_token = sec.get("access_token")
        if not access_token:
            raise PermissionError("Account requires sign-in")

        if time.time() >= sec.get("expires_at", 0):
            rt = sec.get("refresh_token")
            if rt:
                refreshed = refresh_oauth_token_unlocked(account_id, provider, rt)
                if refreshed:
                    return refreshed
            raise PermissionError("Session expired; please sign in again")
        return access_token


def perform_auth(account_id: str) -> None:
    accounts = load_accounts()
    acc = next((a for a in accounts if a["id"] == account_id), None)
    if not acc:
        print(json.dumps({"status": "error", "message": "Account not found."}))
        return

    provider = acc.get("provider", "")
    if provider not in ("google", "outlook"):
        print(json.dumps({"status": "error", "message": f"{provider} does not use browser OAuth."}))
        return

    creds = get_oauth_client_for(account_id, provider)
    if not creds or not creds.get("client_id"):
        print(json.dumps({"status": "error", "message": "OAuth Client ID is not configured."}))
        return

    expected_state = secrets.token_urlsafe(32)
    code_verifier = secrets.token_urlsafe(64)
    digest = hashlib.sha256(code_verifier.encode("ascii")).digest()
    code_challenge = base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")

    callback_result: dict[str, str] = {}

    class CallbackHandler(BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            if parsed.path not in ("/callback", "/"):
                self.send_response(404)
                self.end_headers()
                return

            params = urllib.parse.parse_qs(parsed.query)
            if "error" in params:
                err = html.escape(params["error"][0])
                callback_result["error"] = params.get("error_description", [params["error"][0]])[0]
                callback_result["done"] = "1"
                self._send_html(400, f"<h2>Authorization Denied</h2><p>{err}</p>", ok=False)
                return

            if "code" in params:
                recv_state = params.get("state", [""])[0]
                if not recv_state or not hmac.compare_digest(recv_state, expected_state):
                    callback_result["error"] = "CSRF state mismatch on OAuth callback."
                    callback_result["done"] = "1"
                    self._send_html(400, "<h2>Invalid OAuth State</h2><p>Retry from Flui.</p>", ok=False)
                    return

                callback_result["code"] = params["code"][0]
                callback_result["done"] = "1"
                label = html.escape(PROVIDER_LABELS.get(provider, provider))
                self._send_html(
                    200,
                    f"<h2>{label} Connected to Flui</h2><p>You can close this tab and return to Flui.</p>",
                    ok=True,
                )
                return

            self.send_response(400)
            self.end_headers()

        def _send_html(self, status_code: int, body_html: str, ok: bool) -> None:
            accent = "#4ade80" if ok else "#f87171"
            page = (
                "<!doctype html><html><body style='font-family:sans-serif;background:#09090b;"
                f"color:{accent};display:flex;align-items:center;justify-content:center;"
                "height:100vh;flex-direction:column;margin:0;'>"
                f"{body_html}</body></html>"
            ).encode("utf-8")
            self.send_response(status_code)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(page)))
            self.end_headers()
            self.wfile.write(page)

        def log_message(self, format: str, *args: Any) -> None:
            pass

    server = HTTPServer(("127.0.0.1", 0), CallbackHandler)
    server.timeout = 1.0
    port = server.server_address[1]
    redirect_uri = f"http://127.0.0.1:{port}/callback"

    auth_uri = GOOGLE_AUTH_URI if provider == "google" else OUTLOOK_AUTH_URI
    token_uri = GOOGLE_TOKEN_URI if provider == "google" else OUTLOOK_TOKEN_URI
    scopes = GOOGLE_SCOPES if provider == "google" else OUTLOOK_SCOPES

    auth_params = {
        "client_id": creds["client_id"],
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": " ".join(scopes),
        "state": expected_state,
        "code_challenge": code_challenge,
        "code_challenge_method": "S256",
    }
    if provider == "google":
        auth_params["access_type"] = "offline"
        auth_params["prompt"] = "select_account consent"
    else:
        auth_params["prompt"] = "select_account"

    auth_url = f"{auth_uri}?{urllib.parse.urlencode(auth_params)}"
    print(json.dumps({"event": "auth_url", "url": auth_url, "account_id": account_id}), flush=True)
    try:
        webbrowser.open(auth_url)
    except Exception:
        pass

    deadline = time.monotonic() + OAUTH_TIMEOUT_SECS
    try:
        while "done" not in callback_result and time.monotonic() < deadline:
            server.handle_request()
    finally:
        server.server_close()

    if "error" in callback_result:
        print(json.dumps({"status": "error", "message": callback_result["error"]}))
        return

    code = callback_result.get("code")
    if not code:
        print(json.dumps({"status": "error", "message": "Timed out waiting for sign-in."}))
        return

    token_form: dict[str, str] = {
        "code": code,
        "client_id": creds["client_id"],
        "redirect_uri": redirect_uri,
        "grant_type": "authorization_code",
        "code_verifier": code_verifier,
    }
    if creds.get("client_secret"):
        token_form["client_secret"] = creds["client_secret"]

    try:
        raw = http_read_bytes(
            token_uri,
            method="POST",
            data=urllib.parse.urlencode(token_form).encode("utf-8"),
        )
        res = json.loads(raw.decode("utf-8"))
        sec = load_account_secret(account_id)
        sec.update(res)
        sec.pop("auth_invalid", None)
        sec["client_id"] = creds["client_id"]
        if creds.get("client_secret"):
            sec["client_secret"] = creds["client_secret"]
        sec["expires_at"] = time.time() + int(res.get("expires_in", 3600)) - 60
        save_account_secret(account_id, sec)

        refresh_account_metadata(account_id)
        print(json.dumps({"status": "authenticated", "account_id": account_id, **build_status()}))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace")
        print(json.dumps({"status": "error", "message": f"Token exchange failed ({exc.code}): {detail}"}))
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def refresh_account_metadata(account_id: str) -> dict[str, Any] | None:
    accounts = load_accounts()
    acc = next((a for a in accounts if a["id"] == account_id), None)
    if not acc:
        return None

    prov = acc.get("provider")
    if prov == "google":
        token = get_valid_oauth_token(account_id, "google")
        headers = {"Authorization": f"Bearer {token}"}
        with ThreadPoolExecutor(max_workers=2) as pool:
            u_fut = pool.submit(http_read_bytes, GOOGLE_USERINFO_API, "GET", None, headers)
            c_fut = pool.submit(http_read_bytes, GOOGLE_CALENDAR_LIST_API, "GET", None, headers)
            try:
                u = json.loads(u_fut.result().decode("utf-8"))
                if u.get("email"):
                    acc["identity"] = u["email"]
            except Exception:
                pass
            try:
                cl = json.loads(c_fut.result().decode("utf-8"))
                cals = []
                for item in cl.get("items", []):
                    if item.get("hidden"):
                        continue
                    cals.append(
                        {
                            "id": item.get("id", ""),
                            "name": item.get("summaryOverride") or item.get("summary") or "Calendar",
                            "primary": bool(item.get("primary")),
                        }
                    )
                    if item.get("primary") and not acc.get("identity"):
                        acc["identity"] = item.get("id", "")
                if cals:
                    acc["calendars"] = cals
                    if not acc.get("selected_calendars") or acc["selected_calendars"] == ["primary"]:
                        acc["selected_calendars"] = [c["id"] for c in cals]
            except Exception:
                pass

    elif prov == "outlook":
        token = get_valid_oauth_token(account_id, "outlook")
        headers = {"Authorization": f"Bearer {token}"}
        with ThreadPoolExecutor(max_workers=2) as pool:
            u_fut = pool.submit(http_read_bytes, OUTLOOK_ME_API, "GET", None, headers)
            c_fut = pool.submit(http_read_bytes, OUTLOOK_CALENDARS_API, "GET", None, headers)
            try:
                u = json.loads(u_fut.result().decode("utf-8"))
                ident = u.get("mail") or u.get("userPrincipalName") or ""
                if ident:
                    acc["identity"] = ident
            except Exception:
                pass
            try:
                cl = json.loads(c_fut.result().decode("utf-8"))
                cals = []
                for item in cl.get("value", []):
                    cals.append(
                        {
                            "id": item.get("id", ""),
                            "name": item.get("name") or "Calendar",
                            "primary": bool(item.get("isDefaultCalendar")),
                        }
                    )
                if cals:
                    acc["calendars"] = cals
                    if not acc.get("selected_calendars"):
                        acc["selected_calendars"] = [c["id"] for c in cals]
            except Exception:
                pass

    elif prov in ("apple", "caldav"):
        sec = load_account_secret(account_id)
        discovered = discover_caldav_calendars(sec.get("url", ""), sec.get("username", ""), sec.get("password", ""))
        if discovered:
            acc["calendars"] = discovered
            if not acc.get("selected_calendars"):
                acc["selected_calendars"] = [c["id"] for c in discovered]

    save_accounts(accounts)
    return acc


def cmd_refresh_calendars(account_id: str) -> None:
    try:
        acc = refresh_account_metadata(account_id)
        if not acc:
            raise ValueError("Account not found")
        print(json.dumps({"status": "ok", "account": public_account_view(acc), **build_status()}))
    except Exception as exc:
        print(json.dumps({"status": "error", "message": str(exc)}))


def format_event_time(start_dt: datetime, is_all_day: bool, today_date: date) -> tuple[str, str, str]:
    local_dt = start_dt.astimezone() if start_dt.tzinfo else start_dt
    ev_date = local_dt.date()
    date_key = ev_date.strftime("%Y-%m-%d")
    delta_days = (ev_date - today_date).days
    if delta_days == 0:
        day_label = "Today"
    elif delta_days == 1:
        day_label = "Tomorrow"
    elif 0 <= delta_days < 7:
        day_label = local_dt.strftime("%a")
    else:
        day_label = local_dt.strftime("%b %d").replace(" 0", " ")

    if is_all_day:
        return date_key, f"{day_label} · All Day", "All Day"
    time_part = local_dt.strftime("%I:%M %p").lstrip("0")
    return date_key, f"{day_label} · {time_part}", time_part


def clean_description(raw: str, max_len: int = 280) -> str:
    if not raw:
        return ""
    text = html.unescape(raw)
    out: list[str] = []
    in_tag = False
    for ch in text:
        if ch == "<":
            in_tag = True
            out.append(" ")
        elif ch == ">":
            in_tag = False
        elif not in_tag:
            out.append(ch)
    collapsed = " ".join("".join(out).split()).strip()
    if len(collapsed) > max_len:
        return collapsed[: max_len - 1].rstrip() + "…"
    return collapsed


def parse_iso_datetime(raw: str) -> tuple[datetime, bool]:
    local_tz = datetime.now().astimezone().tzinfo
    if "T" not in raw:
        d = date.fromisoformat(raw[:10])
        return datetime.combine(d, dt_time.min, tzinfo=local_tz), True

    clean = raw.strip()
    if clean.endswith("Z"):
        clean = clean[:-1] + "+00:00"
    if "." in clean:
        head, tail = clean.split(".", 1)
        tz_pos = max(tail.find("+"), tail.find("-"))
        if tz_pos != -1:
            clean = f"{head}{tail[tz_pos:]}"
        else:
            clean = head
    dt_obj = datetime.fromisoformat(clean)
    if dt_obj.tzinfo is None:
        dt_obj = dt_obj.replace(tzinfo=local_tz)
    return dt_obj, False


def fetch_google_single_calendar(
    acc: dict[str, Any],
    token: str,
    cal_id: str,
    cal_name: str,
    window_start: datetime,
    window_end: datetime,
    today_date: date,
) -> list[dict[str, Any]]:
    params = {
        "timeMin": window_start.astimezone(timezone.utc).isoformat(),
        "timeMax": window_end.astimezone(timezone.utc).isoformat(),
        "singleEvents": "true",
        "orderBy": "startTime",
        "maxResults": MAX_EVENTS_PER_ACCOUNT,
    }
    url = (
        GOOGLE_EVENTS_API.format(cal_id=urllib.parse.quote(cal_id, safe=""))
        + "?"
        + urllib.parse.urlencode(params)
    )
    raw_bytes = http_read_bytes(url, headers={"Authorization": f"Bearer {token}"})
    raw = json.loads(raw_bytes.decode("utf-8"))
    default_rems = [
        int(r["minutes"])
        for r in raw.get("defaultReminders", [])
        if isinstance(r, dict) and isinstance(r.get("minutes"), (int, float))
    ]

    events: list[dict[str, Any]] = []
    for item in raw.get("items", []):
        if item.get("status") == "cancelled":
            continue
        start = item.get("start", {})
        start_raw = start.get("dateTime") or start.get("date") or ""
        if not start_raw:
            continue
        try:
            dt_obj, is_all_day = parse_iso_datetime(start_raw)
        except Exception:
            continue

        rem_mins: int | None = None
        rem_reason = ""
        rems = item.get("reminders")
        if isinstance(rems, dict):
            if rems.get("useDefault") and default_rems:
                rem_mins = min(default_rems)
                rem_reason = "Calendar default"
            elif isinstance(rems.get("overrides"), list) and rems["overrides"]:
                ov_mins = [
                    int(o["minutes"])
                    for o in rems["overrides"]
                    if isinstance(o, dict) and isinstance(o.get("minutes"), (int, float))
                ]
                if ov_mins:
                    rem_mins = min(ov_mins)
                    rem_reason = "Google reminder"

        date_key, time_full, time_short = format_event_time(dt_obj, is_all_day, today_date)
        events.append(
            {
                "id": f"{acc['id']}:{item.get('id', '')}",
                "summary": item.get("summary", "(No Title)"),
                "description": clean_description(item.get("description", "")),
                "date": date_key,
                "all_day": is_all_day,
                "start": dt_obj.isoformat(),
                "time": time_full,
                "time_short": time_short,
                "location": item.get("location", ""),
                "htmlLink": item.get("htmlLink", ""),
                "calendar_name": cal_name,
                "reminder_mins": rem_mins,
                "reminder_reason": rem_reason,
            }
        )
    return events


def fetch_outlook_single_calendar(
    acc: dict[str, Any],
    token: str,
    cal_id: str | None,
    cal_name: str,
    window_start: datetime,
    window_end: datetime,
    today_date: date,
) -> list[dict[str, Any]]:
    params = urllib.parse.urlencode(
        {
            "startDateTime": window_start.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "endDateTime": window_end.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "$top": str(MAX_EVENTS_PER_ACCOUNT),
            "$orderby": "start/dateTime",
        }
    )
    if cal_id:
        url = OUTLOOK_CALENDAR_VIEW_API.format(cal_id=urllib.parse.quote(cal_id, safe="")) + "?" + params
    else:
        url = f"https://graph.microsoft.com/v1.0/me/calendarView?{params}"

    raw_bytes = http_read_bytes(
        url,
        headers={
            "Authorization": f"Bearer {token}",
            "Prefer": 'outlook.timezone="UTC"',
        },
    )
    raw = json.loads(raw_bytes.decode("utf-8"))

    events: list[dict[str, Any]] = []
    for item in raw.get("value", []):
        if item.get("isCancelled"):
            continue
        start_info = item.get("start", {})
        dt_str = start_info.get("dateTime") or ""
        if not dt_str:
            continue
        is_all_day = bool(item.get("isAllDay"))
        try:
            if is_all_day:
                dt_obj, _ = parse_iso_datetime(dt_str[:10])
            else:
                if "+" not in dt_str and not dt_str.endswith("Z"):
                    dt_str += "Z"
                dt_obj, _ = parse_iso_datetime(dt_str)
        except Exception:
            continue

        loc = ""
        if isinstance(item.get("location"), dict):
            loc = item["location"].get("displayName", "") or ""
        rem_mins: int | None = None
        rem_reason = ""
        if item.get("isReminderOn") and isinstance(item.get("reminderMinutesBeforeStart"), (int, float)):
            rem_mins = max(0, int(item["reminderMinutesBeforeStart"]))
            rem_reason = "Outlook reminder"
        date_key, time_full, time_short = format_event_time(dt_obj, is_all_day, today_date)
        events.append(
            {
                "id": f"{acc['id']}:{item.get('id', '')}",
                "summary": item.get("subject") or "(No Title)",
                "description": clean_description(item.get("bodyPreview", "")),
                "date": date_key,
                "all_day": is_all_day,
                "start": dt_obj.isoformat(),
                "time": time_full,
                "time_short": time_short,
                "location": loc,
                "htmlLink": item.get("webLink", ""),
                "calendar_name": cal_name,
                "reminder_mins": rem_mins,
                "reminder_reason": rem_reason,
            }
        )
    return events


def unfold_ics_lines(ics_text: str) -> list[str]:
    normalized = ics_text.replace("\r\n", "\n").replace("\r", "\n")
    unfolded: list[str] = []
    for line in normalized.split("\n"):
        if (line.startswith(" ") or line.startswith("\t")) and unfolded:
            unfolded[-1] += line[1:]
        else:
            unfolded.append(line)
    return unfolded


def unescape_ics_text(value: str) -> str:
    return (
        value.replace("\\n", "\n")
        .replace("\\N", "\n")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
        .strip()
    )


def parse_ics_datetime(value: str, params: dict[str, str], default_tz: Any) -> tuple[datetime, bool]:
    val = value.strip()
    is_date = params.get("VALUE", "").upper() == "DATE" or (len(val) == 8 and val.isdigit())
    if is_date:
        d = datetime.strptime(val[:8], "%Y%m%d").date()
        return datetime.combine(d, dt_time.min, tzinfo=default_tz), True

    if val.endswith("Z"):
        dt_obj = datetime.strptime(val[:15], "%Y%m%dT%H%M%S").replace(tzinfo=timezone.utc)
        return dt_obj, False

    dt_naive = datetime.strptime(val[:15], "%Y%m%dT%H%M%S")
    tzid = params.get("TZID", "").strip().strip('"')
    if tzid:
        try:
            return dt_naive.replace(tzinfo=ZoneInfo(tzid)), False
        except Exception:
            pass
    return dt_naive.replace(tzinfo=default_tz), False


def parse_ics_prop(line: str) -> tuple[str, dict[str, str], str] | None:
    if ":" not in line:
        return None
    left, value = line.split(":", 1)
    parts = left.split(";")
    name = parts[0].strip().upper()
    params: dict[str, str] = {}
    for p in parts[1:]:
        if "=" in p:
            k, v = p.split("=", 1)
            params[k.strip().upper()] = v.strip()
    return name, params, value


def parse_rrule(rule_str: str) -> dict[str, str]:
    result: dict[str, str] = {}
    for part in rule_str.strip().split(";"):
        if "=" in part:
            k, v = part.split("=", 1)
            result[k.strip().upper()] = v.strip().upper()
    return result


def add_months(dt_obj: datetime, months: int) -> datetime:
    total_months = (dt_obj.year * 12 + (dt_obj.month - 1)) + months
    year = total_months // 12
    month = (total_months % 12) + 1
    day = dt_obj.day
    while day > 1:
        try:
            return dt_obj.replace(year=year, month=month, day=day)
        except ValueError:
            day -= 1
    return dt_obj.replace(year=year, month=month, day=1)


def expand_rrule_occurrences(
    dtstart: datetime,
    rrule_str: str,
    exdates: set[datetime],
    window_start: datetime,
    window_end: datetime,
    default_tz: Any,
) -> list[datetime]:
    rule = parse_rrule(rrule_str)
    freq = rule.get("FREQ")
    if freq not in ("DAILY", "WEEKLY", "MONTHLY", "YEARLY"):
        return [dtstart] if window_start <= dtstart <= window_end else []

    interval = max(1, int(rule["INTERVAL"])) if rule.get("INTERVAL", "").isdigit() else 1
    count_limit = int(rule["COUNT"]) if rule.get("COUNT", "").isdigit() else None

    until_dt: datetime | None = None
    if "UNTIL" in rule:
        try:
            until_dt, _ = parse_ics_datetime(rule["UNTIL"], {}, default_tz)
        except Exception:
            until_dt = None

    effective_end = min(window_end, until_dt) if until_dt else window_end
    if effective_end < window_start:
        return []

    byday_list: list[int] = []
    if "BYDAY" in rule:
        for item in rule["BYDAY"].split(","):
            code = item[-2:]
            if code in DAY_CODES:
                byday_list.append(DAY_CODES[code])
        byday_list = sorted(set(byday_list))

    occurrences: list[datetime] = []
    produced = 0
    max_iters = 5000

    if freq == "WEEKLY" and byday_list:
        week_start = dtstart - timedelta(days=dtstart.weekday())
        step = 0
        while step < max_iters:
            base_week = week_start + timedelta(weeks=step * interval)
            if base_week > effective_end:
                break
            for wd in byday_list:
                cand = base_week + timedelta(days=wd)
                if cand < dtstart:
                    continue
                if until_dt and cand > until_dt:
                    return occurrences
                produced += 1
                if count_limit is not None and produced > count_limit:
                    return occurrences
                if cand > window_end:
                    return occurrences
                if cand >= window_start and cand not in exdates:
                    occurrences.append(cand)
            step += 1
        return occurrences

    cur = dtstart
    step = 0
    while step < max_iters:
        if until_dt and cur > until_dt:
            break
        if cur > window_end:
            break
        produced += 1
        if count_limit is not None and produced > count_limit:
            break
        if cur >= window_start and cur not in exdates:
            occurrences.append(cur)

        step += 1
        if freq == "DAILY":
            cur = dtstart + timedelta(days=step * interval)
        elif freq == "WEEKLY":
            cur = dtstart + timedelta(weeks=step * interval)
        elif freq == "MONTHLY":
            cur = add_months(dtstart, step * interval)
        else:
            cur = add_months(dtstart, step * interval * 12)

    return occurrences


def parse_ics_trigger_minutes(trigger_val: str) -> int | None:
    """Parse RFC 5545 relative TRIGGER (e.g. -PT15M, -PT1H, -P1D, PT0S) to lead minutes."""
    val = (trigger_val or "").strip().upper()
    if not val:
        return None
    if val.startswith("-"):
        val = val[1:]
    elif val.startswith("+"):
        return None
    if not val.startswith("P"):
        return None
    val = val[1:]
    date_part, time_part = (val.split("T", 1) + [""])[:2] if "T" in val else (val, "")
    total_mins = 0
    num = ""
    for ch in date_part:
        if ch.isdigit():
            num += ch
        elif num:
            n = int(num)
            num = ""
            if ch == "W":
                total_mins += n * 7 * 1440
            elif ch == "D":
                total_mins += n * 1440
    num = ""
    for ch in time_part:
        if ch.isdigit():
            num += ch
        elif num:
            n = int(num)
            num = ""
            if ch == "H":
                total_mins += n * 60
            elif ch == "M":
                total_mins += n
    return total_mins


def parse_ics_events(
    ics_text: str,
    window_start: datetime,
    window_end: datetime,
    account_id: str = "",
    calendar_name: str = "",
) -> list[dict[str, Any]]:
    default_tz = datetime.now().astimezone().tzinfo
    today_date = datetime.now().astimezone().date()
    min_date_yyyymmdd = (window_start - timedelta(days=1)).strftime("%Y%m%d")
    max_date_yyyymmdd = (window_end + timedelta(days=1)).strftime("%Y%m%d")
    events: list[dict[str, Any]] = []

    in_event = False
    in_alarm = False
    cur: dict[str, Any] = {}
    cal_title = calendar_name

    for line in unfold_ics_lines(ics_text):
        upper = line.strip().upper()
        if not in_event and upper.startswith("X-WR-CALNAME:") and not cal_title:
            cal_title = unescape_ics_text(line.split(":", 1)[1])
            continue
        if upper == "BEGIN:VEVENT":
            in_event = True
            in_alarm = False
            cur = {"exdates": set()}
            continue
        if upper == "BEGIN:VALARM" and in_event:
            in_alarm = True
            continue
        if upper == "END:VALARM" and in_event:
            in_alarm = False
            continue
        if upper == "END:VEVENT":
            if in_event and cur.get("status", "").upper() != "CANCELLED" and "dtstart" in cur:
                dtstart, is_all_day = cur["dtstart"]
                exdates: set[datetime] = cur["exdates"]
                if "rrule" in cur:
                    starts = expand_rrule_occurrences(
                        dtstart, cur["rrule"], exdates, window_start, window_end, default_tz
                    )
                else:
                    raw_d = cur.get("dtstart_yyyymmdd", "")
                    if raw_d and (raw_d < min_date_yyyymmdd or raw_d > max_date_yyyymmdd):
                        starts = []
                    elif window_start <= dtstart <= window_end and dtstart not in exdates:
                        starts = [dtstart]
                    else:
                        starts = []

                for occ_start in starts:
                    date_key, time_full, time_short = format_event_time(occ_start, is_all_day, today_date)
                    rem_mins = cur.get("reminder_mins")
                    events.append(
                        {
                            "id": f"{account_id}:{cur.get('uid', '')}-{occ_start.isoformat()}",
                            "summary": cur.get("summary") or "(No Title)",
                            "description": cur.get("description", ""),
                            "date": date_key,
                            "all_day": is_all_day,
                            "start": occ_start.isoformat(),
                            "time": time_full,
                            "time_short": time_short,
                            "location": cur.get("location", ""),
                            "htmlLink": cur.get("url", ""),
                            "calendar_name": cal_title,
                            "reminder_mins": rem_mins,
                            "reminder_reason": "Scheduled alarm" if rem_mins is not None else "",
                        }
                    )
            in_event = False
            in_alarm = False
            cur = {}
            continue

        if not in_event:
            continue

        parsed = parse_ics_prop(line)
        if not parsed:
            continue
        name, params, value = parsed

        if in_alarm:
            if name == "TRIGGER" and cur.get("reminder_mins") is None:
                mins = parse_ics_trigger_minutes(value)
                if mins is not None:
                    cur["reminder_mins"] = mins
            continue

        if name == "UID":
            cur["uid"] = value.strip()
        elif name == "SUMMARY":
            cur["summary"] = unescape_ics_text(value)
        elif name == "DESCRIPTION":
            cur["description"] = clean_description(unescape_ics_text(value))
        elif name == "LOCATION":
            cur["location"] = unescape_ics_text(value)
        elif name == "URL":
            val = value.strip()
            if val.startswith("https://") or val.startswith("http://"):
                cur["url"] = val
        elif name == "STATUS":
            cur["status"] = value.strip()
        elif name == "RRULE":
            cur["rrule"] = value.strip()
        elif name == "DTSTART":
            val_s = value.strip()
            if len(val_s) >= 8 and val_s[:8].isdigit():
                cur["dtstart_yyyymmdd"] = val_s[:8]
            try:
                cur["dtstart"] = parse_ics_datetime(value, params, default_tz)
            except Exception:
                pass
        elif name == "EXDATE":
            for raw_dt in value.split(","):
                try:
                    ex_dt, _ = parse_ics_datetime(raw_dt, params, default_tz)
                    cur["exdates"].add(ex_dt)
                except Exception:
                    pass

    return events


def fetch_ical_events(
    acc: dict[str, Any], window_start: datetime, window_end: datetime
) -> list[dict[str, Any]]:
    sec = load_account_secret(acc["id"])
    raw_url = sec.get("url", "")
    if not raw_url:
        raise PermissionError("iCal URL is not configured")

    url = normalize_feed_url(raw_url)
    ics_text = http_read_bytes(url).decode("utf-8", errors="replace")

    if "BEGIN:VCALENDAR" not in ics_text and "BEGIN:VEVENT" not in ics_text:
        raise ValueError("Response is not a valid iCalendar (.ics) feed")

    return parse_ics_events(ics_text, window_start, window_end, account_id=acc["id"])


def propfind_request(url: str, username: str, password: str, depth: str, xml_body: str) -> bytes:
    token = base64.b64encode(f"{username}:{password}".encode("utf-8")).decode("ascii")
    return http_read_bytes(
        url,
        method="PROPFIND",
        data=xml_body.encode("utf-8"),
        headers={
            "Authorization": f"Basic {token}",
            "Content-Type": "application/xml; charset=utf-8",
            "Depth": depth,
        },
    )


def find_first_href(xml_bytes: bytes, target_tag: str) -> str | None:
    root = ET.fromstring(xml_bytes)
    for elem in root.iter():
        if elem.tag.split("}")[-1].lower() == target_tag.lower():
            for child in elem.iter():
                if child.tag.split("}")[-1].lower() == "href" and child.text:
                    return child.text.strip()
    return None


def parse_caldav_calendar_list(xml_bytes: bytes, base_url: str) -> list[dict[str, str]]:
    root = ET.fromstring(xml_bytes)
    calendars: list[dict[str, str]] = []
    seen: set[str] = set()

    for resp in root.iter():
        if resp.tag.split("}")[-1].lower() != "response":
            continue
        href = ""
        display_name = ""
        is_calendar = False
        supports_vevent = False
        has_comp_set = False

        for elem in resp.iter():
            tag = elem.tag.split("}")[-1].lower()
            if tag == "href" and elem.text and not href:
                href = elem.text.strip()
            elif tag == "displayname" and elem.text and not display_name:
                display_name = elem.text.strip()
            elif tag == "calendar":
                is_calendar = True
            elif tag == "supported-calendar-component-set":
                has_comp_set = True
                for comp in elem:
                    if comp.attrib.get("name", "").upper() == "VEVENT":
                        supports_vevent = True

        if not is_calendar or not href:
            continue
        if has_comp_set and not supports_vevent:
            continue

        full_url = urllib.parse.urljoin(base_url, href)
        if full_url in seen:
            continue
        seen.add(full_url)
        calendars.append({"id": full_url, "name": display_name or href.rstrip("/").split("/")[-1] or "Calendar"})

    return calendars


def discover_caldav_calendars(url: str, username: str, password: str) -> list[dict[str, str]]:
    """Discover CalDAV calendar collections via RFC 4791/6764 PROPFIND chain."""
    try:
        home_url = url
        principal_xml = propfind_request(
            url,
            username,
            password,
            "0",
            '<?xml version="1.0" encoding="utf-8" ?>'
            '<d:propfind xmlns:d="DAV:"><d:prop><d:current-user-principal/></d:prop></d:propfind>',
        )
        principal_href = find_first_href(principal_xml, "current-user-principal")
        if principal_href:
            principal_url = urllib.parse.urljoin(url, principal_href)
            home_xml = propfind_request(
                principal_url,
                username,
                password,
                "0",
                '<?xml version="1.0" encoding="utf-8" ?>'
                '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
                "<d:prop><c:calendar-home-set/></d:prop></d:propfind>",
            )
            home_href = find_first_href(home_xml, "calendar-home-set")
            if home_href:
                home_url = urllib.parse.urljoin(principal_url, home_href)

        list_xml = propfind_request(
            home_url,
            username,
            password,
            "1",
            '<?xml version="1.0" encoding="utf-8" ?>'
            '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
            "<d:prop><d:resourcetype/><d:displayname/><c:supported-calendar-component-set/></d:prop>"
            "</d:propfind>",
        )
        return parse_caldav_calendar_list(list_xml, home_url)
    except Exception:
        return []


def extract_caldav_ics_blocks(xml_bytes: bytes) -> list[str]:
    root = ET.fromstring(xml_bytes)
    blocks: list[str] = []
    for elem in root.iter():
        tag = elem.tag.split("}")[-1].lower()
        if tag == "calendar-data" and elem.text and elem.text.strip():
            blocks.append(elem.text)
    return blocks


def fetch_caldav_single_calendar(
    acc_id: str,
    target_url: str,
    cal_name: str,
    username: str,
    password: str,
    window_start: datetime,
    window_end: datetime,
) -> list[dict[str, Any]]:
    token = base64.b64encode(f"{username}:{password}".encode("utf-8")).decode("ascii")
    start_utc = window_start.astimezone(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    end_utc = window_end.astimezone(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    body = (
        '<?xml version="1.0" encoding="utf-8" ?>'
        '<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
        "  <d:prop>"
        "    <d:getetag />"
        "    <c:calendar-data />"
        "  </d:prop>"
        "  <c:filter>"
        '    <c:comp-filter name="VCALENDAR">'
        '      <c:comp-filter name="VEVENT">'
        f'        <c:time-range start="{start_utc}" end="{end_utc}"/>'
        "      </c:comp-filter>"
        "    </c:comp-filter>"
        "  </c:filter>"
        "</c:calendar-query>"
    ).encode("utf-8")

    url = normalize_feed_url(target_url)
    xml_bytes = http_read_bytes(
        url,
        method="REPORT",
        data=body,
        headers={
            "Authorization": f"Basic {token}",
            "Content-Type": "application/xml; charset=utf-8",
            "Depth": "1",
        },
    )
    events: list[dict[str, Any]] = []
    for block in extract_caldav_ics_blocks(xml_bytes):
        events.extend(
            parse_ics_events(block, window_start, window_end, account_id=acc_id, calendar_name=cal_name)
        )
    return events


def stamp_provenance(events: list[dict[str, Any]], acc: dict[str, Any]) -> list[dict[str, Any]]:
    prov = acc.get("provider", "")
    prov_label = PROVIDER_LABELS.get(prov, prov.title())
    acc_label = acc.get("label") or prov_label
    identity = acc.get("identity") or ""
    color = acc.get("color") or DEFAULT_COLORS[0]
    masked = bool(acc.get("mask_details", False)) or bool(load_settings().get("mask_all_details", False))

    stamped: list[dict[str, Any]] = []
    for ev in events:
        item = dict(ev)
        if masked:
            item["summary"] = f"Busy ({acc_label})"
            item["description"] = ""
            item["location"] = ""
            item["htmlLink"] = ""
        item["account_id"] = acc["id"]
        item["provider"] = prov
        item["provider_label"] = prov_label
        item["account_label"] = acc_label
        item["account_identity"] = identity
        item["account_color"] = color
        item["masked"] = masked
        stamped.append(item)
    return stamped


def sanitize_error_message(exc: Exception, sec: dict[str, Any] | None = None) -> str:
    msg = str(exc)
    if isinstance(exc, urllib.error.HTTPError):
        try:
            raw_err = exc.read()
            if raw_err:
                if "gzip" in (exc.headers.get("Content-Encoding") or "").lower():
                    raw_err = gzip.decompress(raw_err)
                parsed = json.loads(raw_err.decode("utf-8", errors="replace"))
                if isinstance(parsed, dict):
                    err_obj = parsed.get("error")
                    if isinstance(err_obj, dict) and err_obj.get("message"):
                        msg = f"HTTP {exc.code}: {err_obj['message']}"
                    elif isinstance(err_obj, str):
                        desc = parsed.get("error_description") or ""
                        msg = f"HTTP {exc.code}: {err_obj}" + (f" ({desc})" if desc else "")
        except Exception:
            pass
    if sec:
        for key in ("url", "password", "access_token", "refresh_token", "client_secret"):
            val = str(sec.get(key) or "")
            if val and val in msg:
                msg = msg.replace(val, "[redacted]")
    return msg


def collect_parallel_subcals(futs: list[Any]) -> list[dict[str, Any]]:
    collected: list[dict[str, Any]] = []
    first_err: Exception | None = None
    successes = 0
    for f in as_completed(futs):
        try:
            collected.extend(f.result())
            successes += 1
        except PermissionError:
            raise
        except Exception as exc:
            if first_err is None:
                first_err = exc
    if successes == 0 and first_err is not None:
        raise first_err
    return collected


def sync_single_account(
    acc: dict[str, Any],
    window_start: datetime,
    window_end: datetime,
    pool: ThreadPoolExecutor | None = None,
) -> dict[str, Any]:
    """Sync one account (parallelizing its sub-calendars on the shared pool)."""
    acc_id = acc["id"]
    prov = acc.get("provider", "")
    cache_file = account_cache_path(acc_id)
    today_date = datetime.now().astimezone().date()

    try:
        raw_events: list[dict[str, Any]] = []
        cal_names = {c["id"]: c.get("name", "") for c in acc.get("calendars", [])}

        if prov == "google":
            if not acc.get("calendars"):
                refreshed_acc = refresh_account_metadata(acc_id)
                if refreshed_acc:
                    acc = refreshed_acc
                    cal_names = {c["id"]: c.get("name", "") for c in acc.get("calendars", [])}
            token = get_valid_oauth_token(acc_id, "google")
            cal_ids = acc.get("selected_calendars") or ["primary"]
            if len(cal_ids) > 1 and pool is not None:
                futs = [
                    pool.submit(
                        fetch_google_single_calendar,
                        acc,
                        token,
                        cid,
                        cal_names.get(cid, ""),
                        window_start,
                        window_end,
                        today_date,
                    )
                    for cid in cal_ids
                ]
                raw_events.extend(collect_parallel_subcals(futs))
            else:
                for cid in cal_ids:
                    raw_events.extend(
                        fetch_google_single_calendar(
                            acc, token, cid, cal_names.get(cid, ""), window_start, window_end, today_date
                        )
                    )

        elif prov == "outlook":
            if not acc.get("calendars"):
                refreshed_acc = refresh_account_metadata(acc_id)
                if refreshed_acc:
                    acc = refreshed_acc
                    cal_names = {c["id"]: c.get("name", "") for c in acc.get("calendars", [])}
            token = get_valid_oauth_token(acc_id, "outlook")
            cal_ids = acc.get("selected_calendars") or []
            if len(cal_ids) > 1 and pool is not None:
                futs = [
                    pool.submit(
                        fetch_outlook_single_calendar,
                        acc,
                        token,
                        cid,
                        cal_names.get(cid, ""),
                        window_start,
                        window_end,
                        today_date,
                    )
                    for cid in cal_ids
                ]
                raw_events.extend(collect_parallel_subcals(futs))
            elif cal_ids:
                for cid in cal_ids:
                    raw_events.extend(
                        fetch_outlook_single_calendar(
                            acc, token, cid, cal_names.get(cid, ""), window_start, window_end, today_date
                        )
                    )
            else:
                raw_events.extend(
                    fetch_outlook_single_calendar(acc, token, None, "", window_start, window_end, today_date)
                )

        elif prov in ("ical", "proton"):
            raw_events = fetch_ical_events(acc, window_start, window_end)

        elif prov in ("apple", "caldav"):
            sec = load_account_secret(acc_id)
            raw_url = sec.get("url", "")
            username = sec.get("username", "")
            password = sec.get("password", "")
            if not raw_url or not username or not password:
                raise PermissionError("CalDAV credentials are not configured")
            selected = acc.get("selected_calendars") or []
            target_urls = selected if selected else [raw_url]
            if len(target_urls) > 1 and pool is not None:
                futs = [
                    pool.submit(
                        fetch_caldav_single_calendar,
                        acc_id,
                        u,
                        cal_names.get(u, ""),
                        username,
                        password,
                        window_start,
                        window_end,
                    )
                    for u in target_urls
                ]
                raw_events.extend(collect_parallel_subcals(futs))
            else:
                for u in target_urls:
                    raw_events.extend(
                        fetch_caldav_single_calendar(
                            acc_id, u, cal_names.get(u, ""), username, password, window_start, window_end
                        )
                    )
        else:
            raise ValueError(f"Unsupported provider: {prov}")

        raw_events.sort(key=lambda e: e.get("start", ""))
        raw_events = raw_events[:MAX_EVENTS_PER_ACCOUNT]
        events = stamp_provenance(raw_events, acc)
        sync_ts = datetime.now().strftime("%I:%M %p").lstrip("0")
        atomic_write_json(cache_file, {"last_sync": sync_ts, "events": events}, 0o600)
        return {
            "account_id": acc_id,
            "status": "ok",
            "last_sync": sync_ts,
            "error": "",
            "event_count": len(events),
            "events": events,
        }
    except PermissionError as exc:
        return {
            "account_id": acc_id,
            "status": "unauthenticated",
            "last_sync": "",
            "error": str(exc),
            "event_count": 0,
            "events": [],
        }
    except Exception as exc:
        sec_for_redact = load_account_secret(acc_id)
        safe_err = sanitize_error_message(exc, sec_for_redact)
        cached = read_json(cache_file)
        if isinstance(cached, dict) and isinstance(cached.get("events"), list):
            events = stamp_provenance(cached["events"], acc)
            return {
                "account_id": acc_id,
                "status": "cached",
                "last_sync": cached.get("last_sync", ""),
                "error": safe_err,
                "event_count": len(events),
                "events": events,
            }
        return {
            "account_id": acc_id,
            "status": "error",
            "last_sync": "",
            "error": safe_err,
            "event_count": 0,
            "events": [],
        }


def cmd_cached_events() -> None:
    """Return cached events immediately from disk (<10ms) with zero network I/O."""
    accounts = load_accounts()
    enabled_accounts = [a for a in accounts if a.get("enabled", True)]
    merged: list[dict[str, Any]] = []
    health: list[dict[str, Any]] = []

    for acc in enabled_accounts:
        cached = read_json(account_cache_path(acc["id"]))
        if isinstance(cached, dict) and isinstance(cached.get("events"), list):
            evs = stamp_provenance(cached["events"], acc)
            merged.extend(evs)
            health.append(
                {
                    "account_id": acc["id"],
                    "status": "cached",
                    "last_sync": cached.get("last_sync", ""),
                    "error": "",
                    "event_count": len(evs),
                }
            )

    merged.sort(key=lambda e: e.get("start", ""))
    print(
        json.dumps(
            {
                "status": "cached",
                "account_health": health,
                "events": merged[:MAX_TOTAL_EVENTS],
                **build_status(),
            }
        )
    )


def cmd_events() -> None:
    accounts = load_accounts()
    enabled_accounts = [a for a in accounts if a.get("enabled", True)]

    if not enabled_accounts:
        print(
            json.dumps(
                {
                    "status": "ok" if accounts else "unauthenticated",
                    "last_sync": "",
                    "account_health": [],
                    "events": [],
                    **build_status(),
                }
            )
        )
        return

    settings = load_settings()
    months = max(1, min(6, int(settings.get("months_ahead", FORECAST_MONTHS))))
    now_local = datetime.now().astimezone()
    window_start = now_local.replace(hour=0, minute=0, second=0, microsecond=0)
    window_end = add_months(window_start, months).replace(hour=23, minute=59, second=59)

    results_by_id: dict[str, dict[str, Any]] = {}
    # Two pools prevent parent account workers from deadlocking on sub-calendar tasks
    account_workers = min(MAX_WORKERS, len(enabled_accounts))
    subcal_workers = MAX_WORKERS
    with ThreadPoolExecutor(max_workers=account_workers) as acc_pool, ThreadPoolExecutor(
        max_workers=subcal_workers
    ) as sub_pool:
        future_map = {
            acc_pool.submit(sync_single_account, acc, window_start, window_end, sub_pool): acc["id"]
            for acc in enabled_accounts
        }
        for fut in as_completed(future_map):
            acc_id = future_map[fut]
            try:
                results_by_id[acc_id] = fut.result()
            except Exception as exc:
                results_by_id[acc_id] = {
                    "account_id": acc_id,
                    "status": "error",
                    "last_sync": "",
                    "error": str(exc),
                    "event_count": 0,
                    "events": [],
                }

    merged_events: list[dict[str, Any]] = []
    health_list: list[dict[str, Any]] = []
    for acc in enabled_accounts:
        res = results_by_id[acc["id"]]
        merged_events.extend(res["events"])
        health_list.append(
            {
                "account_id": acc["id"],
                "status": res["status"],
                "last_sync": res["last_sync"],
                "error": res["error"],
                "event_count": res["event_count"],
            }
        )

    merged_events.sort(key=lambda e: e.get("start", ""))
    print(
        json.dumps(
            {
                "status": "ok",
                "last_sync": datetime.now().strftime("%I:%M %p").lstrip("0"),
                "account_health": health_list,
                "events": merged_events[:MAX_TOTAL_EVENTS],
                **build_status(),
            }
        )
    )


def mask_identity_for_log(identity: str) -> str:
    val = (identity or "").strip()
    if not val:
        return "-"
    if "@" in val:
        local, domain = val.split("@", 1)
        prefix = local[:2] if len(local) > 2 else local[:1]
        return f"{prefix}***@{domain}"
    if "://" in val:
        return mask_url_hint(val)
    return mask_hint(val, 2, 2)


def cmd_trace() -> None:
    """Print a non-secret connection & cache trace for all configured accounts."""
    accounts = load_accounts()
    if not accounts:
        print("[gcal-sync] no accounts configured")
        return

    for acc in accounts:
        prov = PROVIDER_LABELS.get(acc.get("provider", ""), acc.get("provider", ""))
        label = acc.get("label") or prov
        ident = mask_identity_for_log(acc.get("identity") or "")
        enabled = "enabled" if acc.get("enabled", True) else "paused"
        visible = "visible" if acc.get("visible", True) else "hidden"
        auth = "connected" if is_account_authenticated(acc) else "disconnected"
        cached = read_json(account_cache_path(acc["id"]))
        cache_info = (
            f"cached={len(cached.get('events', []))}@{cached.get('last_sync', '?')}"
            if isinstance(cached, dict)
            else "cached=none"
        )
        print(f"[gcal-sync] {acc['id']} | {prov}·{label} ({ident}) | {auth} | {enabled} | {visible} | {cache_info}")


def load_notif_state() -> dict[str, Any]:
    data = read_json(NOTIF_STATE_FILE)
    if isinstance(data, dict) and isinstance(data.get("sent"), dict):
        cutoff = time.time() - (14 * 86400)
        pruned = {k: v for k, v in data["sent"].items() if isinstance(v, (int, float)) and v >= cutoff}
        return {"sent": pruned}
    return {"sent": {}}


def save_notif_state(state: dict[str, Any]) -> None:
    atomic_write_json(NOTIF_STATE_FILE, state, 0o600)


def format_clock_time(dt_obj: datetime) -> str:
    return dt_obj.astimezone().strftime("%I:%M %p").lstrip("0")


def cmd_check_notifications() -> None:
    """Compute due daily digest, missed catch-up alerts, and exact-time reminders."""
    settings = load_settings()
    if not settings.get("notifications_enabled", True):
        print(json.dumps({"due": [], "next_wake_ms": None}))
        return

    now = datetime.now().astimezone()
    now_ts = time.time()
    today_date = now.date()
    today_str = today_date.strftime("%Y-%m-%d")
    yesterday_str = (today_date - timedelta(days=1)).strftime("%Y-%m-%d")
    default_lead = max(0, int(settings.get("default_reminder_mins", 15)))
    daily_digest_on = bool(settings.get("daily_digest", True))

    state = load_notif_state()
    sent: dict[str, float] = state["sent"]
    due: list[dict[str, str]] = []
    min_wake_ms: int | None = None

    accounts = load_accounts()
    enabled_accounts = [a for a in accounts if a.get("enabled", True)]
    all_events: list[dict[str, Any]] = []
    for acc in enabled_accounts:
        cached = read_json(account_cache_path(acc["id"]))
        if isinstance(cached, dict) and isinstance(cached.get("events"), list):
            all_events.extend(stamp_provenance(cached["events"], acc))
    all_events.sort(key=lambda e: e.get("start", ""))

    # 1. Scheduled & missed individual event reminders
    emitted_event_ids_this_tick: set[str] = set()
    today_digest_events: list[tuple[dict[str, Any], str, str, str]] = []
    missed_digest_events: list[tuple[dict[str, Any], str, str, str]] = []
    yesterday_digest_sent = f"digest:{yesterday_str}" in sent

    for ev in all_events:
        ev_date = ev.get("date", "")
        is_all_day = bool(ev.get("all_day"))
        if not ev.get("start"):
            continue
        try:
            start_dt = datetime.fromisoformat(ev["start"])
            if start_dt.tzinfo is None:
                start_dt = start_dt.replace(tzinfo=now.tzinfo)
            start_local = start_dt.astimezone()
        except Exception:
            continue

        summary = ev.get("summary") or "(No Title)"
        ev_key_id = ev.get("id") or f"{ev_date}:{summary}"
        prov_tag = f"{ev.get('provider_label', ev.get('provider', ''))}·{ev.get('account_label', '')}"
        time_short = ev.get("time_short") or ("All Day" if is_all_day else format_clock_time(start_local))

        if ev_date == today_str:
            today_digest_events.append((ev, time_short, summary, prov_tag))

        explicit_mins = ev.get("reminder_mins")
        if is_all_day:
            if explicit_mins is not None:
                remind_at = start_local - timedelta(minutes=int(explicit_mins))
                reason = ev.get("reminder_reason") or f"-{explicit_mins}m"
            elif not daily_digest_on:
                remind_at = start_local.replace(hour=9, minute=0, second=0, microsecond=0)
                reason = "All-day morning alert"
            else:
                # Covered by daily start-of-day digest; catch up if yesterday's digest never ran
                if (
                    ev_date == yesterday_str
                    and not yesterday_digest_sent
                    and f"digest:{yesterday_str}:{ev_key_id}" not in sent
                ):
                    missed_digest_events.append((ev, time_short, summary, prov_tag))
                continue
        else:
            lead = int(explicit_mins) if explicit_mins is not None else default_lead
            remind_at = start_local - timedelta(minutes=lead)
            if explicit_mins is not None:
                base_reason = ev.get("reminder_reason") or "Scheduled"
                reason = f"{base_reason}, {lead}m before" if lead > 0 else f"{base_reason}, at start"
            else:
                reason = f"Default reminder, {lead}m before" if lead > 0 else "At start time"

        rem_key = f"rem:{ev_key_id}@{remind_at.isoformat()}"
        if rem_key in sent:
            continue

        delta_secs = (remind_at - now).total_seconds()
        if delta_secs <= 0:
            # Due now or missed within the last 18 hours
            if abs(delta_secs) <= 18 * 3600:
                if abs(delta_secs) > 300:
                    body = f"{time_short} • {prov_tag}\nMissed reminder (was scheduled for {format_clock_time(remind_at)} · {reason})"
                else:
                    body = f"{time_short} • {prov_tag}\n{reason}"
                if ev.get("location"):
                    body += f"\nLocation: {ev['location']}"
                due.append(
                    {
                        "key": rem_key,
                        "title": summary,
                        "body": body,
                        "urgency": "normal",
                    }
                )
                sent[rem_key] = now_ts
                emitted_event_ids_this_tick.add(ev_key_id)
            elif (
                ev_date == yesterday_str
                and daily_digest_on
                and not yesterday_digest_sent
                and f"digest:{yesterday_str}:{ev_key_id}" not in sent
            ):
                missed_digest_events.append((ev, time_short, summary, prov_tag))
        else:
            wait_ms = max(1000, int(delta_secs * 1000))
            if min_wake_ms is None or wait_ms < min_wake_ms:
                min_wake_ms = wait_ms

    # 2. Daily start-of-day digest: emit each event (and missed item) as its own notification
    if daily_digest_on:
        digest_due: list[dict[str, str]] = []
        for ev, time_short, summary, prov_tag in today_digest_events:
            ev_key_id = ev.get("id") or f"{today_str}:{summary}"
            ev_digest_key = f"digest:{today_str}:{ev_key_id}"
            if ev_digest_key in sent:
                continue
            sent[ev_digest_key] = now_ts
            if ev_key_id in emitted_event_ids_this_tick:
                continue
            body = f"{time_short} • {prov_tag}"
            if ev.get("location"):
                body += f"\nLocation: {ev['location']}"
            digest_due.append(
                {
                    "key": ev_digest_key,
                    "title": f"Today: {summary}",
                    "body": body,
                    "urgency": "low",
                }
            )

        for ev, time_short, summary, prov_tag in missed_digest_events:
            ev_key_id = ev.get("id") or f"{yesterday_str}:{summary}"
            ev_missed_key = f"digest:{yesterday_str}:{ev_key_id}"
            if ev_missed_key in sent or ev_key_id in emitted_event_ids_this_tick:
                continue
            sent[ev_missed_key] = now_ts
            body = f"Yesterday ({yesterday_str}) · {time_short} • {prov_tag}\nMissed daily notification"
            if ev.get("location"):
                body += f"\nLocation: {ev['location']}"
            digest_due.append(
                {
                    "key": ev_missed_key,
                    "title": f"Missed: {summary}",
                    "body": body,
                    "urgency": "low",
                }
            )

        due = digest_due + due
        sent[f"digest:{today_str}"] = now_ts

    save_notif_state(state)
    print(json.dumps({"due": due, "next_wake_ms": min_wake_ms}))


def main() -> None:
    migrate_legacy_storage()
    cmd = sys.argv[1] if len(sys.argv) > 1 else "events"

    if cmd == "status":
        print(json.dumps(build_status()))
    elif cmd == "trace":
        cmd_trace()
    elif cmd == "cached-events":
        cmd_cached_events()
    elif cmd == "check-notifications":
        cmd_check_notifications()
    elif cmd == "set-oauth-app":
        cmd_set_oauth_app()
    elif cmd == "add-account":
        cmd_add_account()
    elif cmd == "update-account":
        cmd_update_account()
    elif cmd == "update-settings":
        cmd_update_settings()
    elif cmd == "remove-account":
        if len(sys.argv) < 3:
            print(json.dumps({"status": "error", "message": "Account id required"}))
            sys.exit(1)
        cmd_remove_account(sys.argv[2])
    elif cmd == "refresh-calendars":
        if len(sys.argv) < 3:
            print(json.dumps({"status": "error", "message": "Account id required"}))
            sys.exit(1)
        cmd_refresh_calendars(sys.argv[2])
    elif cmd == "auth":
        if len(sys.argv) < 3:
            print(json.dumps({"status": "error", "message": "Account id required"}))
            sys.exit(1)
        perform_auth(sys.argv[2])
    elif cmd == "events":
        cmd_events()
    elif cmd == "logout":
        cmd_logout_all()
    else:
        print(json.dumps({"status": "error", "message": f"Unknown command: {cmd}"}), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
