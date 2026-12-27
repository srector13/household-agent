"""Configuration loading (config.yaml + env overrides for secrets)."""
from __future__ import annotations

import os
import re
from pathlib import Path
from typing import Any, ClassVar, Literal
from zoneinfo import ZoneInfo

import yaml
from pydantic import BaseModel, Field, field_validator, model_validator


class LLMConfig(BaseModel):
    base_url: str = "http://localhost:8000/v1"
    model: str = "qwen"
    api_key: str | None = None
    temperature: float = 0.0
    disable_thinking: bool = True
    # How hard the model thinks before answering: "off", "default" (the model's own), "low", "medium"
    # or "high". Empty = follow disable_thinking (off when it's on, the model's default when it's off).
    reasoning: Literal["", "off", "default", "low", "medium", "high"] = ""
    timeout_s: float = 30.0
    max_tokens: int = 1024

    @property
    def thinking(self) -> str:
        return self.reasoning or ("off" if self.disable_thinking else "default")

    # Thinking spends tokens and time before the answer starts, so a reasoning level never runs with less
    # than this (a 1024-token cap would cut the answer off mid-way).
    _FLOORS: ClassVar[dict[str, tuple[int, float]]] = {"low": (2048, 60.0), "medium": (4096, 120.0), "high": (8192, 180.0)}

    @property
    def effective_max_tokens(self) -> int:
        return max(self.max_tokens, self._FLOORS.get(self.thinking, (0, 0))[0])

    @property
    def effective_timeout_s(self) -> float:
        return max(self.timeout_s, self._FLOORS.get(self.thinking, (0, 0))[1])


class AllowEntry(BaseModel):
    handle: str | None = None
    chat_id: str | None = None
    label: str | None = None
    enabled: bool = True
    is_me: bool = False  # my own number: a notes-to-self capture inbox

    @model_validator(mode="after")
    def _check(self):
        self.handle = (self.handle or "").strip() or None
        self.chat_id = (self.chat_id or "").strip() or None
        self.label = (self.label or "").strip() or None
        if not self.handle and not self.chat_id:
            raise ValueError("each entry needs a phone number, email or chat id")
        if self.handle and "@" not in self.handle and len(re.sub(r"\D", "", self.handle)) < 7:
            raise ValueError(f"{self.handle!r} doesn't look like a phone number or email")
        if (self.label or "").strip().lower() in ("me", "myself", "self", "note to self", "notes to self"):
            self.is_me = True
        return self


class IMessageWatch(BaseModel):
    allow: list[AllowEntry] = Field(default_factory=list)
    allow_self_notes: bool = False


# IMAP servers for the common providers: you only give the address and an app-specific password.
MAIL_PROVIDERS: dict[str, dict[str, Any]] = {
    "icloud": {"label": "iCloud", "host": "imap.mail.me.com", "port": 993},
    "gmail": {"label": "Gmail", "host": "imap.gmail.com", "port": 993},
}


def _mail_id(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")[:40] or "mail"


class MailAccount(BaseModel):
    """One mailbox to watch (iCloud, Gmail, or any IMAP server)."""
    id: str = ""                    # stable key (the IMAP position is stored per account); from the address
    name: str = ""                  # shown in the app: "iCloud", "Family Gmail"
    provider: Literal["icloud", "gmail", "other"] = "other"
    enabled: bool = True
    host: str = ""
    port: int = Field(993, ge=1, le=65535)
    username: str = ""              # the email address (iCloud: your @icloud.com / @me.com address)
    password: str | None = None     # an app-specific password, never the account password
    folders: list[str] = Field(default_factory=lambda: ["INBOX"])

    @model_validator(mode="after")
    def _fill(self):
        self.username = self.username.strip()
        preset = MAIL_PROVIDERS.get(self.provider)
        if preset and not self.host:
            self.host, self.port = preset["host"], preset["port"]
        if not self.host:
            raise ValueError("each mail account needs an IMAP server (or pick iCloud or Gmail)")
        if not self.username:
            raise ValueError("each mail account needs a username (your email address)")
        self.id = self.id or _mail_id(self.username)
        self.name = (self.name or "").strip() or (preset["label"] if preset else self.username)
        self.folders = [f.strip() for f in self.folders if f.strip()] or ["INBOX"]
        return self


class MailWatch(BaseModel):
    enabled: bool = False
    accounts: list[MailAccount] = Field(default_factory=list)
    read_all: bool = True                  # read everyone's mail, except never-read senders and junk
    skip_marketing: bool = True            # skip sales, newsletters, social and auto-replies (headers + Gmail tabs)
    allow_senders: list[str] = Field(default_factory=list)   # always read (even if it looks like a newsletter)
    block_senders: list[str] = Field(default_factory=list)   # never read: addresses or patterns (*@linkedin.com)
    labels: dict[str, str] = Field(default_factory=dict)
    # One-account settings from before accounts existed; moved into `accounts` (id "main") on load.
    host: str = ""
    port: int = 993
    username: str = ""
    password: str | None = None
    folders: list[str] = Field(default_factory=lambda: ["INBOX"])

    @model_validator(mode="after")
    def _legacy(self):
        if self.host and self.username and not any(a.id == "main" for a in self.accounts):
            provider = next((k for k, v in MAIL_PROVIDERS.items() if v["host"] == self.host.strip()), "other")
            self.accounts.insert(0, MailAccount(id="main", provider=provider, host=self.host.strip(), port=self.port,
                                                username=self.username, password=self.password,
                                                folders=list(self.folders)))
        self.host, self.username, self.password = "", "", None
        ids = [a.id for a in self.accounts]
        if len(ids) != len(set(ids)):
            raise ValueError("two mail accounts have the same address")
        return self

    def active(self) -> list[MailAccount]:
        return [a for a in self.accounts if a.enabled and a.password]


class ScreenshotsWatch(BaseModel):
    """Screenshots on the Mac's Photos library (iCloud-synced from the phone), read with on-device OCR."""
    enabled: bool = True
    catch_up_days: int = Field(0, ge=0, le=7)   # on first run, also read screenshots from the last N days


class CallsWatch(BaseModel):
    """Missed calls (the Mac's call history, synced from the iPhone) → "Call back …" reminders."""
    enabled: bool = True
    wait_min: int = Field(10, ge=0, le=240)     # give them time to call back / text first
    voicemail: bool = True                       # add the voicemail transcript when the Mac can read it


class WatchConfig(BaseModel):
    imessage: IMessageWatch = Field(default_factory=IMessageWatch)
    mail: MailWatch = Field(default_factory=MailWatch)
    screenshots: ScreenshotsWatch = Field(default_factory=ScreenshotsWatch)
    calls: CallsWatch = Field(default_factory=CallsWatch)


class CalendarsConfig(BaseModel):
    default: str = "Family"
    default_duration_min: int = 60
    alert_minutes_before: int | None = 30


class RulesConfig(BaseModel):
    default_alert_time: str = "07:00"
    # A to-do with no time of day ("pack a bag for the kids") is due right now — today or with no date
    # at all. One for a later day ("grab eggs tomorrow") goes on that day at default_alert_time.
    no_time_due_now: bool = True
    # Gift ideas always wait for a yes, so you can say who each one is for (links shared while
    # planning Christmas are often for someone other than the sender).
    review_gifts: bool = True
    # Put a to-do in one of your own Reminders lists when it clearly belongs there ("milk" → Groceries).
    route_to_lists: bool = True
    # Don't create what's already there: "milk" already on Groceries, the dentist already on your calendar.
    skip_duplicates: bool = True
    review_threshold: float = Field(0.75, ge=0, le=1)
    reminder_list: str = Field("Household", min_length=1)  # every to-do goes to this one list
    create_missing_lists: bool = True
    self_updates: bool = True        # my replies ("I'll do it tomorrow") may update/complete/cancel items
    person_in_title: bool = False    # "Pick up eggs · Sarah" (the name is always in the notes)
    person_tags: bool = True         # tag reminders with the person (#Sarah) — needs the Mac's ReminderKit support
    open_item_days: int = Field(21, ge=1, le=365)  # how far back items stay editable by context
    track_promises: bool = True      # notice "I'll send it tonight" in my own messages
    waiting_list: str = Field("⏳ Waiting on", min_length=1)  # things other people owe me (a column per person)
    waiting_default_days: int = Field(3, ge=1, le=60)         # follow up after this long if no date was given
    breakdown: bool = True           # big/vague tasks get a tiny first step + a few steps in the notes
    # Home Screen widget: overdue to-dos tied to someone else leave the widget after this many days
    # overdue ("+N more" still counts them; Today and Wrap Up still show them). 0 = never.
    fade_others_days: int = Field(3, ge=0, le=60)
    calendars: CalendarsConfig = Field(default_factory=CalendarsConfig)

    @model_validator(mode="before")
    @classmethod
    def _migrate_lists(cls, data):
        # v0.1 had `lists: {default, routes}`; routing is gone, the default list is the one list.
        if isinstance(data, dict) and "lists" in data:
            data = dict(data)
            old = data.pop("lists") or {}
            if "reminder_list" not in data and isinstance(old, dict) and old.get("default"):
                data["reminder_list"] = old["default"]
        return data

    @field_validator("default_alert_time")
    @classmethod
    def _hhmm(cls, v: str) -> str:
        m = re.fullmatch(r"\s*(\d{1,2}):(\d{2})(?::\d{2})?\s*", v or "")
        if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
            raise ValueError("use a 24-hour time like 16:00")
        return f"{int(m.group(1)):02d}:{m.group(2)}"


class Collection(BaseModel):
    """A place to save things that aren't to-dos (gift ideas, places to try…) — one Reminders list each."""
    key: str = Field(pattern=r"^[a-z][a-z0-9_]{1,30}$")
    label: str = Field(min_length=1, max_length=60)
    description: str = Field(min_length=3, max_length=300)  # tells the model what belongs here
    list: str = Field(min_length=1, max_length=80)          # Reminders list name ({person} allowed, but see below)
    group_by_person: bool = False   # one section per person in the list → a column each in column view
    enabled: bool = True

    @field_validator("list")
    @classmethod
    def _template(cls, v: str) -> str:
        try:
            v.format(person="x")
        except (KeyError, IndexError, ValueError) as e:
            raise ValueError("list name may only use the {person} placeholder") from e
        return v

    @field_validator("label")
    @classmethod
    def _one_someday(cls, v: str) -> str:
        # The default until 0.32, kept in saved settings. Someday is the smart list; this one is Ideas.
        return "Ideas" if v == "Someday / ideas" else v


DEFAULT_COLLECTIONS = [
    Collection(key="gift_ideas", label="Gift ideas", list="🎁 Gift ideas", group_by_person=True,
               description="Something a person says they want, like, or need, or that would make a good gift for "
                           "them — include the link or product details."),
    Collection(key="about_person", label="Things to remember", list="👤 People", group_by_person=True,
               description="Lasting facts about a person worth remembering: sizes, favorites, allergies, "
                           "preferences, important names and dates."),
    Collection(key="places", label="Places to try", list="📍 Places to try",
               description="Restaurants, shops, trips, or activities someone suggests trying."),
    Collection(key="watch_read", label="Watch & read", list="🎬 Watch & read",
               description="Movies, shows, books, podcasts, or articles someone recommends."),
    Collection(key="recipes", label="Recipes", list="🍳 Recipes to try",
               description="Recipes or dishes someone wants to make or try, with the link."),
    Collection(key="someday", label="Ideas", list="💭 Someday",
               description="Ideas and plans without a date: home projects, things to buy or research, "
                           "\"we should…\" thoughts that aren't a concrete task."),
]


class DailyConfig(BaseModel):
    """Today's few things each morning, a shutdown recap each evening."""
    enabled: bool = True
    morning_time: str = "07:30"
    evening_time: str = "20:30"
    count: int = Field(3, ge=1, le=7)
    today_view: bool = False  # move the picks into Reminders' Today view (due today); restored if not done. Off: the timeline + Plan today replace it
    discord: bool = True      # send the briefing and recap to Discord
    weekly_day: Literal["mon", "tue", "wed", "thu", "fri", "sat", "sun"] = "sun"  # weekly reset nudge
    weekly_time: str = "17:00"

    @field_validator("morning_time", "evening_time", "weekly_time")
    @classmethod
    def _hhmm(cls, v: str) -> str:
        m = re.fullmatch(r"\s*(\d{1,2}):(\d{2})\s*", v or "")
        if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
            raise ValueError("use a 24-hour time like 07:30")
        return f"{int(m.group(1)):02d}:{m.group(2)}"


class PushConfig(BaseModel):
    """iPhone notifications (Web Push to the installed app)."""
    enabled: bool = True
    daily: bool = True        # morning three + evening recap
    review: bool = True       # something needs a yes/no
    new_items: bool = True    # a reminder / event / saved note was just added
    followups: bool = True    # waiting-on items that are due (in the morning push)
    weekly: bool = True       # Sunday weekly-review nudge
    system: bool = True       # Mac offline, model down, missing permission (ignores quiet hours)
    discord_too: bool = True  # keep sending the daily briefing / review alerts to Discord as well
    quiet_start: str = "22:00"
    quiet_end: str = "07:00"
    # Native app notifications through Apple (needs a paid Apple Developer account): the .p8 key's
    # contents, its Key ID and your Team ID. Without them the app checks the brain in the background.
    apns_key: str | None = None
    apns_key_id: str = ""
    apns_team_id: str = ""

    @field_validator("quiet_start", "quiet_end")
    @classmethod
    def _hhmm(cls, v: str) -> str:
        if not v:
            return ""
        m = re.fullmatch(r"\s*(\d{1,2}):(\d{2})\s*", v)
        if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
            raise ValueError("use a 24-hour time like 22:00")
        return f"{int(m.group(1)):02d}:{m.group(2)}"


class AlertsConfig(BaseModel):
    discord_webhook_url: str | None = None
    heartbeat_timeout_s: int = 180


class DashboardConfig(BaseModel):
    public_url: str = "http://localhost:8080"
    password: str | None = None
    app_name: str = Field("Second Brain", min_length=1, max_length=40)  # home-screen / PWA name


class AppUpdatesConfig(BaseModel):
    """Install the iPhone/iPad app from the brain (the release pipeline signs it; see docs/SIGNING.md)."""
    repo: str = "srector13/household-agent"   # GitHub repo whose releases carry the signed app
    passphrase: str | None = None             # the same IOS_DIST_PASSPHRASE the pipeline encrypts it with


class ConnectorConfig(BaseModel):
    """Second Brain as an MCP connector for Muse, Claude and other assistants (docs/CONNECTOR.md)."""
    enabled: bool = False
    allow_changes: bool = True    # capture, add to a list, tick off a to-do
    allow_ask: bool = True        # Ask and "about a person"
    public_url: str = ""          # where the assistant reaches it; default https://<brain>:8443 (Funnel)


class SecurityConfig(BaseModel):
    agent_token: str = ""


class StorageConfig(BaseModel):
    db_path: str = "/data/brain.db"
    backup_dir: str = "/data/backups"
    backup_keep: int = 14


class LearningConfig(BaseModel):
    """Nightly learning on your own model: house rules from your corrections, and people profiles."""
    enabled: bool = True
    time: str = "03:00"   # local; runs once a day at or after this time

    @field_validator("time")
    @classmethod
    def _hhmm(cls, v: str) -> str:
        m = re.fullmatch(r"\s*(\d{1,2}):(\d{2})\s*", v or "")
        if not m or int(m.group(1)) > 23 or int(m.group(2)) > 59:
            raise ValueError("use a 24-hour time like 03:00")
        return f"{int(m.group(1)):02d}:{m.group(2)}"


class WeatherHome(BaseModel):
    lat: float | None = Field(None, ge=-90, le=90)
    lon: float | None = Field(None, ge=-180, le=180)
    label: str | None = None

    @property
    def is_set(self) -> bool:
        return self.lat is not None and self.lon is not None


class WeatherConfig(BaseModel):
    """Forecast for home (Open-Meteo, no key): moves outdoor to-dos off bad days, flags outdoor events."""
    enabled: bool = True
    home: WeatherHome = Field(default_factory=WeatherHome)
    rain_pct: int = Field(60, ge=1, le=100)     # rain chance that counts as a rainy day / hour
    cold_f: int = Field(32, ge=-60, le=80)      # at or below: too cold
    hot_f: int = Field(95, ge=50, le=140)       # at or above: too hot


class Config(BaseModel):
    timezone: str = "America/Chicago"
    llm: LLMConfig = Field(default_factory=LLMConfig)
    watch: WatchConfig = Field(default_factory=WatchConfig)
    rules: RulesConfig = Field(default_factory=RulesConfig)
    collections: list[Collection] = Field(default_factory=lambda: [c.model_copy() for c in DEFAULT_COLLECTIONS])
    daily: DailyConfig = Field(default_factory=DailyConfig)
    push: PushConfig = Field(default_factory=PushConfig)
    learning: LearningConfig = Field(default_factory=LearningConfig)
    weather: WeatherConfig = Field(default_factory=WeatherConfig)
    alerts: AlertsConfig = Field(default_factory=AlertsConfig)
    dashboard: DashboardConfig = Field(default_factory=DashboardConfig)
    app_updates: AppUpdatesConfig = Field(default_factory=AppUpdatesConfig)
    connector: ConnectorConfig = Field(default_factory=ConnectorConfig)
    security: SecurityConfig = Field(default_factory=SecurityConfig)
    storage: StorageConfig = Field(default_factory=StorageConfig)

    @field_validator("timezone")
    @classmethod
    def _tz(cls, v: str) -> str:
        try:
            ZoneInfo(v)
        except Exception as e:  # ZoneInfoNotFoundError is a KeyError, not a ValueError
            raise ValueError(f"unknown timezone {v!r}") from e
        return v

    @field_validator("collections")
    @classmethod
    def _unique_keys(cls, v: list[Collection]) -> list[Collection]:
        keys = [c.key for c in v]
        if len(keys) != len(set(keys)):
            raise ValueError("collection keys must be unique")
        return v

    def collection(self, key: str | None) -> Collection | None:
        return next((c for c in self.collections if c.key == key and c.enabled), None)

    @property
    def tz(self) -> ZoneInfo:
        return ZoneInfo(self.timezone)


ENV_OVERRIDES: dict[str, tuple[str, ...]] = {
    "HA_AGENT_TOKEN": ("security", "agent_token"),
    "HA_DISCORD_WEBHOOK_URL": ("alerts", "discord_webhook_url"),
    "HA_MAIL_PASSWORD": ("watch", "mail", "password"),
    "HA_DASHBOARD_PASSWORD": ("dashboard", "password"),
    "HA_DB_PATH": ("storage", "db_path"),
    "HA_LLM_BASE_URL": ("llm", "base_url"),
    "HA_LLM_MODEL": ("llm", "model"),
    "HA_APP_PASSPHRASE": ("app_updates", "passphrase"),
}


def _set_path(d: dict[str, Any], path: tuple[str, ...], value: str) -> None:
    for key in path[:-1]:
        if not isinstance(d.get(key), dict):
            d[key] = {}
        d = d[key]
    d[path[-1]] = value


def load_raw(path: str | os.PathLike | None = None) -> dict[str, Any]:
    """config.yaml + env overrides, as a plain dict (the base the dashboard's edits sit on)."""
    path = path or os.environ.get("HA_CONFIG", "/config/config.yaml")
    raw: dict[str, Any] = {}
    p = Path(path)
    if p.exists():
        raw = yaml.safe_load(p.read_text()) or {}
    for env, keypath in ENV_OVERRIDES.items():
        if os.environ.get(env):
            _set_path(raw, keypath, os.environ[env])
    return raw


def load_config(path: str | os.PathLike | None = None) -> Config:
    return Config.model_validate(load_raw(path))
