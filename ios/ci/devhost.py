#!/usr/bin/env python3
"""A real brain with a fake model and a fake Mac, seeded with a believable day — for the iOS
screenshot tests in CI (and for trying the app locally without your real data).

    pip install -e brain && python3 ios/ci/devhost.py            # serves http://127.0.0.1:8080

The model is a tiny keyword matcher on 127.0.0.1:8001; the "Mac" marks every command done and
reports a healthy heartbeat. Dates are relative to today, so screenshots always look current.
"""
from __future__ import annotations

import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
from datetime import date, datetime, timedelta
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from zoneinfo import ZoneInfo

import httpx

TZ = ZoneInfo("America/Chicago")
PORT = int(os.environ.get("PORT", "8080"))
TOKEN = "ci-token"
BASE = f"http://127.0.0.1:{PORT}"
ROOT = Path(__file__).resolve().parents[2]
SARAH = "+17855550000"
FAMILY = "iMessage;+;chat5512"
# A tiny generated portrait (not a real person), so Sarah has a contact photo in screenshots.
SARAH_PHOTO = (
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAoHBwgHBgoICAgLCgoLDhgQDg0NDh0VFhEYIx8lJCIfIiEmKzcvJik0KSEiMEEx"
    "NDk7Pj4+JS5ESUM8SDc9Pjv/2wBDAQoLCw4NDhwQEBw7KCIoOzs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7Ozs7"
    "Ozs7Ozs7Ozs7Ozs7Ozv/wAARCABgAGADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAA"
    "AgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6"
    "Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXG"
    "x8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREA"
    "AgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5"
    "OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPE"
    "xcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD0DdRuqPdRuryz1bEm6jdUe6jdQFiTdRuq"
    "PdRuoCxJuo3VHuo3UBYk3Ubqj3UbqAsSbqN1R7qN1AWGbqN1R5ozSLsSbqN1R5p0amSRUHVjigCe2ge5k2rwO59K049NgUfN"
    "lz7mp4YUgjCIMf1qSumNNLc451W3oVX063YYAK+4NZ11avbNz8ynoa26bJGsiFHGQacqaewo1Wnqc9uo3UtzF5Fw8eeAeKiz"
    "XK9DsWquSbqN1R5ozQOxHmjNR5ozSLsSZq3phzfx/j/KqGakgmMM6SD+E5pxdmmTJXTR1dFMilSaMOhBU9xT67jzQoopGYIp"
    "ZiAB1JoAxdZOLtf9ys/NSX1z9ou3cH5ei/Sq+a4pu8mejCNopEmaM1HmjNSXYZmjNR7qN1SVYkzRmo91PhiluH2RIXPtQGxc"
    "sNRezkwctGeq1uQ6naTLkTKp7huKzrbQGYBriTb6qv8AjV1NGslUAoWPqSa6YKokcdV0myaTUbSNcmdT9DmsXUdUa7/dx5WL"
    "9TWq2j2RUgREZ7hjxVOfw+MZglOfRv8AGnNVGhU3STuY+aM0txbT2rbZoyvv2NRbq5nodqs9iTNGaj3UbqQWI91G6o91KCSQ"
    "B1NIuxcsbOW+m2Jwo+83pXV2tpDaRhIlA45Pc1BpdktnZqpUeYwy5q7XbThyq/U82tVc3ZbBRRRWpzhRRRQBHNBFcRlJUDA+"
    "tcvqenPYS5GWiY/K39K6yoLy1S7tmicDkcH0NZ1IKSNqVVwfkcZuo3UkqNFK0bjDKcGmbq4T1Bm6rmkx+fqcCZxhs/lzWfmt"
    "DQnVdXgLEAZI5+lOHxIKnwM7WiiivRPFCiiigAooooAKKKKAOS8Qx+VqZbOfMUN9O39Ky91avid1OpKAQSIwD7cmsbNefU+N"
    "nsUdaaP/2Q=="
)
CATALOG = [  # every calendar and reminder list on the "Mac" (Show on Today)
    {"title": "Family", "color": "#FF9500", "kind": "event", "account": "iCloud"},
    {"title": "Personal", "color": "#0A7AFF", "kind": "event", "account": "iCloud"},
    {"title": "Work", "color": "#34C759", "kind": "event", "account": "Exchange"},
    {"title": "Birthdays", "color": "#8E8E93", "kind": "event", "account": None},
    {"title": "Household", "color": "#0A7AFF", "kind": "reminder", "account": "iCloud"},
    {"title": "⏳ Waiting on", "color": "#0E8C96", "kind": "reminder", "account": "iCloud"},
    {"title": "Groceries", "color": "#FF9500", "kind": "reminder", "account": "iCloud"},
    {"title": "Work", "color": "#8E8E93", "kind": "reminder", "account": "iCloud"},
]


def day(n: int) -> str:
    return (datetime.now(TZ).date() + timedelta(days=n)).isoformat()


# ---- fake model ----------------------------------------------------------------------------------
def act(type_, title="", **kw):
    base = {"type": type_, "ref": None, "collection": None, "person": None, "title": title, "due_date": None,
            "due_time": None, "start": None, "end": None, "all_day": False, "location": None, "url": None,
            "notes": None, "summary": None, "first_step": None, "steps": [], "source_quote": title}
    base.update(kw)
    return base


def rules():
    return [
        ("photos", [act("track_promise", "Send Sarah the photos", due_date=day(0), summary="You told Sarah you'd send them tonight.")], .92),
        ("babysitter", [act("waiting_on", "Babysitter answer", due_date=day(2), summary="Sarah is checking with the babysitter.")], .9),
        ("taxes", [act("create_reminder", "Do our taxes", due_date=day(6), first_step="Find last year's return",
                       steps=["Gather the W-2s", "Download the 1099s", "Book the accountant"])], .9),
        ("kindle", [act("save_to_collection", "Kindle Paperwhite", collection="gift_ideas",
                        url="https://example.com/kindle", summary="Sarah would love one for her birthday.")], .9),
        ("ring size", [act("save_to_collection", "Ring size 6", collection="about_person")], .9),
        ("taco", [act("save_to_collection", "Taqueria El Sol on Main St", collection="places",
                       url="https://example.com/taqueria", summary="Sarah wants to try it.")], .88),
        ("klara", [act("save_to_collection", "Klara and the Sun", collection="watch_read")], .9),
        ("scarf", [act("save_to_collection", "Scarf", collection="gift_ideas", person="Sarah")], .9),
        ("eggs", [act("create_reminder", "Pick up eggs", due_date=day(1))], .94),
        ("milk and bread", [act("create_reminder", "Pick up milk"), act("create_reminder", "Pick up bread")], .92),
        ("dentist", [act("create_event", "Dentist", start=f"{day(2)}T15:30", location="Main St Dental")], .91),
        ("pick up emma", [act("create_event", "Pick up Emma from school", start=f"{day(1)}T15:15")], .9),
        ("water bill", [act("create_reminder", "Pay the water bill", due_date=day(0), due_time="17:00")], .93),
        ("plumber", [act("create_reminder", "Call the plumber about the sink")], .55),  # low confidence → review
        ("gutters", [act("create_reminder", "Clean the gutters")], .9),
        ("fly fishing", [act("save_to_collection", "Loves fly fishing", collection="about_person",
                             person="Alex's brother")], .9),  # Nick's profile knows that name → tied to Nick
        ("pack a bag", [act("create_reminder", "Pack a bag for the kids", due_date=day(0), due_time="23:59")], .93),
        ("soccer", [act("create_event", "Soccer practice", start=f"{day(0)}T23:00", end=f"{day(0)}T23:45",
                        location="Riverside Park")], .92),
    ]


class FakeModel(BaseHTTPRequestHandler):
    def _send(self, obj):
        b = json.dumps(obj).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):  # /v1/models, and the weather (HA_WEATHER_URL points here)
        if self.path.startswith("/v1/forecast"):
            return self._send(fake_forecast())
        self._send({"data": [{"id": "Qwen/Qwen3-32B"}, {"id": "glimmer"}, {"id": "gpt-oss-20b"}]})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        name = body.get("response_format", {}).get("json_schema", {}).get("name")
        if name == "daily_pick":
            return self._send({"choices": [{"message": {"content": json.dumps({
                "picks": [{"n": 1, "why": "you promised Sarah", "first_step": "Open Photos, pick 5 favorites"},
                          {"n": 2, "why": "due today", "first_step": "Open the water company's app"},
                          {"n": 3, "why": "a quick win", "first_step": None}],
                "note": "Three things. That's a full day."})}}]})
        if name == "answer":  # Ask your brain
            q = body["messages"][-1]["content"].rsplit("Question:", 1)[-1].lower()
            a = ("Sarah's ring size is 6." if "ring" in q else
                 "The plumber isn't booked yet — it's waiting for your yes." if "plumber" in q else
                 "The dentist is Thursday at 3:30 at Main St Dental." if "dentist" in q else
                 "Sarah would love a Kindle Paperwhite." if "gift" in q or "birthday" in q else
                 "I don't have that saved.")
            key = ("ring" if "ring" in q else "plumber" if "plumber" in q else "dentist" if "dentist" in q
                   else "kindle" if "gift" in q or "birthday" in q else None)
            notes = body["messages"][-1]["content"].split("Question:", 1)[0].splitlines()
            used = [int(l[1:l.index("]")]) for l in notes if key and l.startswith("[") and key in l.lower()][:2]
            return self._send({"choices": [{"message": {"content": json.dumps({"answer": a, "used": used})}}]})
        if name == "short_titles":  # Lock Screen titles: keep the last few words (the brain checks them)
            lines = [l for l in body["messages"][-1]["content"].splitlines() if ". " in l]
            out = []
            for l in lines:
                n, _, t = l.partition(". ")
                words = t.split(" · ")[0].split()
                out.append({"n": int(n), "short": " ".join(words[-3:])[:20], "tiny": " ".join(words[-2:])[:12]})
            return self._send({"choices": [{"message": {"content": json.dumps({"titles": out})}}]})
        if name == "lessons":  # nightly learning: the corrections confirm the top rule again
            ids = re.findall(r"^\[(L\w+)\]", body["messages"][-1]["content"], flags=re.M)
            return self._send({"choices": [{"message": {"content": json.dumps({
                "add": [], "reinforce": ids[:1], "revise": [], "remove": []})}}]})
        if name == "profile":  # nightly learning: keep the old profile, add what's obvious
            content = body["messages"][-1]["content"]
            who = content.split("\n", 1)[0].removeprefix("Person: ").strip()
            old = json.loads(content.split("Old profile: ", 1)[1].split("\n", 1)[0])
            if who == "Sarah":
                old["relationship"] = old.get("relationship") or "wife"
                old["gift_likes"] = list(dict.fromkeys([*(old.get("gift_likes") or []), "insulated water bottles"]))
            if who == "Nick":
                old["relationship"] = old.get("relationship") or "brother-in-law"
                old["also_called"] = list(dict.fromkeys([*(old.get("also_called") or []), "Alex's brother"]))
            return self._send({"choices": [{"message": {"content": json.dumps(old)}}]})
        if name == "outdoor":  # weather: which titles happen outdoors
            lines = [l for l in body["messages"][-1]["content"].splitlines() if ". " in l]
            outside = ("lawn", "soccer", "gutters", "car wash", "wash the car", "park", "hike")
            out = [{"n": int(l.partition(". ")[0]), "outdoor": any(w in l.lower() for w in outside)} for l in lines]
            return self._send({"choices": [{"message": {"content": json.dumps({"titles": out})}}]})
        if name == "breakdown":
            return self._send({"choices": [{"message": {"content": json.dumps({
                "first_step": "Put the ladder by the garage", "steps": ["Get gloves and a bucket", "Start at the front"]})}}]})
        msg = body["messages"][-1]["content"]
        if '"""' in msg:
            msg = msg.split('"""')[-2]
        out = {"actionable": False, "actions": [], "confidence": .9, "reasoning_brief": "Chit-chat."}
        for key, acts, conf in rules():
            if key in msg.lower():
                out = {"actionable": True, "actions": acts, "confidence": conf, "reasoning_brief": "Clear request."}
                break
        self._send({"choices": [{"message": {"content": json.dumps(out)}}]})

    def log_message(self, *a):
        pass


def fake_forecast() -> dict:
    """Open-Meteo-shaped: mild and dry, showers this evening (Soccer practice) and rain all day in 2 days
    (the day "Mow the lawn" is due), so the app shows a heads-up and a move suggestion."""
    today = datetime.now(TZ).date()
    hourly = {"time": [], "temperature_2m": [], "precipitation_probability": [], "weathercode": []}
    daily = {"time": [], "weathercode": [], "temperature_2m_max": [], "temperature_2m_min": [],
             "precipitation_probability_max": []}
    for i in range(8):
        d = today + timedelta(days=i)
        highs = [58, 61, 54, 63, 66, 60, 57, 59]
        for h in range(24):
            wet = (i == 2) or (i == 0 and h >= 20)
            hourly["time"].append(f"{d.isoformat()}T{h:02d}:00")
            hourly["temperature_2m"].append(highs[i] - 12 + (12 if 12 <= h <= 16 else 6 if 9 <= h <= 19 else 0))
            hourly["precipitation_probability"].append(70 if wet else 10)
            hourly["weathercode"].append(63 if wet else 2)
        daily["time"].append(d.isoformat())
        daily["weathercode"].append(63 if i == 2 else 80 if i == 0 else 2)
        daily["temperature_2m_max"].append(highs[i])
        daily["temperature_2m_min"].append(highs[i] - 12)
        daily["precipitation_probability_max"].append(70 if i in (0, 2) else 10)
    return {"hourly": hourly, "daily": daily}


# ---- seeding ---------------------------------------------------------------------------------------
AUTH = {"Authorization": f"Bearer {TOKEN}"}


def heartbeat(c: httpx.Client):
    c.post("/api/agent/heartbeat", headers=AUTH, json={
        "agent_version": "0.6.0", "fda_ok": True, "reminders_ok": True, "calendar_ok": True,
        "contacts_ok": True, "reminderkit_ok": True, "uptime_s": 3600, "buffered_events": 0})


def run_mac(c: httpx.Client):
    cmds = c.get("/api/agent/commands?wait=0", headers=AUTH).json()["commands"]
    for i, cmd in enumerate(cmds):
        c.post(f"/api/agent/commands/{cmd['command_id']}/result", headers=AUTH,
               json={"status": "done", "apple_item_id": cmd["payload"].get("apple_item_id") or f"x-apple-{cmd['command_id']}"})


def seed_profiles(db_path: str, now: datetime):
    """What a few nights of learning would know: Sarah and Nick (whom Sarah calls "Alex's brother"), and house rules.
    Written before the messages, so "Alex's brother" in them is tied to Nick."""
    utc = now.astimezone(ZoneInfo("UTC"))
    con = sqlite3.connect(db_path)
    profiles = {
        "sarah": {"relationship": "wife", "also_called": [], "summary": "Loves the outdoors and good coffee.",
                  "gift_likes": ["insulated water bottles", "pottery"], "facts": ["Ring size 6"], "pinned": {}},
        "nick": {"relationship": "brother-in-law (Sarah's brother)", "also_called": ["Alex's brother"],
                 "gift_likes": ["fly fishing gear"], "facts": [], "summary": None, "pinned": {}},
    }
    for label, data in profiles.items():
        con.execute("INSERT OR REPLACE INTO person_profiles (label, data, updated_at) VALUES (?,?,?)",
                    (label, json.dumps(data), utc.isoformat()))

    def ago(days):
        return (utc - timedelta(days=days)).isoformat()
    lessons = [
        {"id": "Ldev0001", "text": "Untimed chores from Sarah are for the evening.", "seen": 4,
         "first_seen": ago(20), "last_seen": ago(1), "source": "night"},
        {"id": "Ldev0002", "text": "Don't make reminders from store receipts.", "seen": 1,
         "first_seen": utc.isoformat(), "last_seen": utc.isoformat(), "source": "night"},
        {"id": "Ldev0003", "text": "Put school pickups on the Family calendar.", "seen": 1,
         "first_seen": ago(9), "last_seen": ago(9), "source": "you"},
    ]
    kv = {"lessons": lessons, "learning_last": now.date().isoformat(), "learning_since": utc.isoformat(),
          "learning_ran_at": utc.isoformat()}
    for k, v in kv.items():
        con.execute("INSERT OR REPLACE INTO kv (key, value) VALUES (?,?)", (k, json.dumps(v)))
    con.commit()
    con.close()


def seed_learned_last(c: httpx.Client, db_path: str, now: datetime):
    """Last night learned 2 things (the "Learned" card on Home and the morning line)."""
    keys = {p["label"]: p["key"] for p in c.get("/api/v1/people").json()["people"]}
    utc = now.astimezone(ZoneInfo("UTC"))
    last = {"at": (utc - timedelta(hours=5)).isoformat(),
            "lessons_added": [{"id": "Ldev0002", "text": "Don't make reminders from store receipts."}],
            "lessons_revised": [], "lessons_removed": [],
            "profiles": [{"key": keys.get("Nick", "nick"), "label": "Nick", "changes": ["also called “Alex's brother”"]}],
            "signals": 6}
    con = sqlite3.connect(db_path)
    con.execute("INSERT OR REPLACE INTO kv (key, value) VALUES (?,?)", ("learned_last", json.dumps(last)))
    # ... and they are still waiting for keep / ignore (the What I Learned cards, with Edit)
    at = last.get("at") or now.isoformat()
    sarah = next((p for p in c.get("/api/v1/people").json()["people"] if p["label"] == "Sarah"), None)
    pending = [{"id": "LPdemo000001", "kind": "lesson", "at": at, "text": "Untimed chores from Sarah are for the evening.",
                "detail": "A new house rule, from what you changed lately", "person": None, "field": None, "value": None,
                "lesson_id": None}]
    if sarah:
        pending.append({"id": "LPdemo000002", "kind": "person", "at": at, "text": "Sarah likes Insulated water bottles",
                        "detail": None, "person": {"key": sarah["key"], "label": "Sarah"}, "field": "gift_likes",
                        "value": "Insulated water bottles", "lesson_id": None})
    con.execute("INSERT OR REPLACE INTO kv (key, value) VALUES (?,?)", ("learned_pending", json.dumps(pending)))
    con.execute("INSERT OR REPLACE INTO kv (key, value) VALUES (?,?)", ("learning_ran_at", json.dumps(last["at"])))
    con.commit()
    con.close()


def seed(db_path: str):
    c = httpx.Client(base_url=BASE, timeout=30)
    heartbeat(c)
    seed_profiles(db_path, datetime.now(TZ))
    c.post("/api/agent/avatars", headers=AUTH, json={"people": [
        {"handle": SARAH, "name": "Sarah Smith", "image": SARAH_PHOTO, "image_hash": "devhost1",
         # People v2: her birthday is in 9 days (Needs attention, the person page's Dates)
         "birthday": "1988-" + (datetime.now(TZ) + timedelta(days=9)).strftime("%m-%d")}]})
    now = datetime.now(TZ)
    msgs = [
        (SARAH, None, False, "That green scarf is so pretty"),
        (SARAH, None, False, "You have to read Klara and the Sun"),
        (SARAH, None, False, "Can you pack a bag for the kids?"),
        (SARAH, None, False, "Soccer practice is at Riverside Park today"),
        (SARAH, None, False, "We need milk and bread"),
        (SARAH, None, False, "Can you grab eggs tomorrow?"),
        (SARAH, None, False, "Don't forget the water bill is due today"),
        (SARAH, None, True, "I'll send you the photos tonight"),
        (SARAH, None, False, "I'll check with the babysitter and get back to you"),
        (SARAH, None, False, "I'd love a kindle for my birthday! Also my ring size is 6 btw"),
        (SARAH, None, False, "We should try the new taco place on Main"),
        (SARAH, None, False, "Dentist moved to Thursday 3:30"),
        (None, FAMILY, False, "Can someone pick up Emma tomorrow at 3:15?"),
        (SARAH, None, False, "maybe get the plumber to look at the sink"),
        (SARAH, None, False, "we should do our taxes before the end of the month"),
        (SARAH, None, False, "The gutters are overflowing again"),
        (SARAH, None, False, "Alex's brother is really into fly fishing now"),
    ]
    for i, (handle, chat, mine, text) in enumerate(msgs):
        r = c.post("/api/events?sync=true", headers=AUTH, json={
            "event_id": f"imessage:{1000 + i}", "source": "imessage", "sender_handle": handle or "+17855550001",
            "sender_label": "Sarah" if handle else "Dad", "chat_id": chat, "is_from_me": mine,
            "received_at": (now - timedelta(minutes=5 * (len(msgs) - i))).isoformat(), "text": text})
        r.raise_for_status()
    run_mac(c)
    soon = (now + timedelta(minutes=90)).replace(second=0, microsecond=0)
    soon = soon.replace(minute=0 if soon.minute < 30 else 30)

    def at(n, h, m):
        return datetime.combine(now.date() + timedelta(days=n), datetime.min.time(), TZ).replace(hour=h, minute=m).isoformat()

    past = (now - timedelta(hours=3)).replace(second=0, microsecond=0)
    c.post("/api/agent/snapshot", headers=AUTH, json={
        "events": [
            {"id": "ext-0", "title": "Coffee with Jen", "start": past.isoformat(), "end": (past + timedelta(minutes=45)).isoformat(),
             "calendar": "Personal", "calendar_color": "#0A7AFF", "location": "Blue Door Cafe"},
            {"id": "ext-pic", "title": "Emma's picture day", "start": at(0, 0, 0), "end": at(1, 0, 0), "all_day": True,
             "calendar": "Family", "calendar_color": "#FF9500"},
            {"id": "ext-1", "title": "Piano lesson", "start": soon.isoformat(), "end": (soon + timedelta(hours=1)).isoformat(),
             "calendar": "Family", "calendar_color": "#FF9500", "location": "Ms. Lee's"},
            {"id": "ext-2", "title": "Book club", "start": at(0, 19, 30), "end": at(0, 21, 0),
             "calendar": "Personal", "calendar_color": "#0A7AFF", "location": "Library"},
            {"id": "ext-3", "title": "Team sync", "start": at(2, 9, 0), "end": at(2, 9, 30),
             "calendar": "Work", "calendar_color": "#34C759"},
            {"id": "ext-4", "title": "Grandma's birthday", "start": at(4, 0, 0), "end": at(5, 0, 0), "all_day": True,
             "calendar": "Birthdays", "calendar_color": "#8E8E93"}],
        "reminders": [
            {"id": "rem-1", "title": "Renew passport", "list": "Household", "due": day(2), "list_color": "#0A7AFF"},
            {"id": "rem-2", "title": "Return library books", "list": "Household", "due": day(-1), "list_color": "#0A7AFF"},
            {"id": "rem-3", "title": "Submit expense report", "list": "Work", "due": day(0), "due_time": "23:30",
             "list_color": "#8E8E93"},
            {"id": "rem-4", "title": "Paper towels", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-5", "title": "Coffee beans", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-6", "title": "Bananas", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-7", "title": "Mow the lawn", "list": "Household", "due": day(2), "list_color": "#0A7AFF"},
            {"id": "rem-8", "title": "Chicken thighs", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-9", "title": "Yogurt", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-10", "title": "Spinach", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "rem-11", "title": "Tortillas", "list": "Groceries", "list_color": "#FF9500"}],
        "calendars": CATALOG})
    # weather: which titles are outdoors (what the background job would work out), then home → a forecast
    con = sqlite3.connect(db_path)
    con.execute("INSERT OR REPLACE INTO kv (key, value) VALUES (?,?)",
                ("outdoor_titles", json.dumps({"mow the lawn": True, "soccer practice": True})))
    con.commit()
    con.close()
    c.put("/api/v1/weather/home", json={"lat": 39.05, "lon": -95.68, "label": "Home"}).raise_for_status()
    # a missed call from the dentist's office 20 minutes ago → "Call back Dr. Lee's office"
    missed = (datetime.now(ZoneInfo("UTC")) - timedelta(minutes=20)).isoformat()
    c.post("/api/agent/calls", headers=AUTH, json={"calls": [
        {"id": "call-1", "handle": "+15552013000", "name": "Dr. Lee's office", "in_contacts": True, "at": missed,
         "answered": False, "outgoing": False, "duration": 0}], "voicemails": []}).raise_for_status()
    c.post("/api/today/repick")
    run_mac(c)
    # one stale item for the weekly reset
    con = sqlite3.connect(db_path)
    old = (datetime.now(TZ) - timedelta(days=12)).astimezone(ZoneInfo("UTC")).isoformat()
    con.execute("UPDATE items SET created_at=?, updated_at=? WHERE title='Clean the gutters'", (old, old))
    # "Pack a bag" was asked for this morning and is still open → it rides along at the now line
    asked = now - timedelta(hours=4)
    con.execute("UPDATE items SET state=json_set(state, '$.due', ?, '$.due_time', ?) WHERE title LIKE 'Pack a bag%'",
                (asked.date().isoformat(), asked.strftime("%H:%M")))
    con.execute("UPDATE events SET received_at=? WHERE text LIKE 'Can you pack a bag%'", (asked.isoformat(),))
    # a repeating bill, and a big task with a checklist (one step done)
    con.execute("""UPDATE items SET state=json_set(state, '$.repeat', json('{"freq":"monthly","interval":1}'))
                   WHERE title LIKE 'Pay the water bill%'""")
    con.execute("""UPDATE items SET state=json_set(state, '$.steps',
                   json('["Find last year''s return","Gather the W-2s and 1099s","Book a time with the accountant"]'),
                   '$.steps_done', json('[0]')) WHERE title LIKE 'Do our taxes%'""")
    con.commit()
    con.close()
    seed_learned_last(c, db_path, now)
    return c


def seed_choices(c: httpx.Client):
    """What you would have done yourself: two pins, a book you loved, a gift you gave, groceries in the cart."""
    for p in c.get("/api/v1/people").json()["people"]:
        if p["label"] in ("Sarah", "Family group"):
            c.put(f"/api/v1/people/{p['key']}/pin", json={"pinned": True}).raise_for_status()
    for waiting in c.get("/api/v1/review").json()["items"]:   # a gift always asks who it's for first
        if "green scarf" in waiting["event"]["text"]:
            c.post("/api/v1/review/approve", json={"event_id": waiting["event"]["id"]}).raise_for_status()
            run_mac(c)
    for key, title, status in (("watch_read", "Klara and the Sun", "loved"), ("gift_ideas", "Scarf", "done")):
        for card in c.get(f"/api/v1/lists/saved/{key}").json()["cards"]:
            if card["title"] == title:
                c.post(f"/api/v1/items/{card['item_id']}/saved_status", json={"status": status}).raise_for_status()
                if key == "gift_ideas":   # ticked on their page: "Given"
                    c.post(f"/api/items/{card['item_id']}/done", json={"done": True}).raise_for_status()
    for apple in ("rem-4", "rem-6"):
        c.post("/api/v1/apple/" + apple + "/done", json={"done": True})
    run_mac(c)


def main():
    tmp = Path(os.environ.get("DEVHOST_DIR") or tempfile.mkdtemp(prefix="secondbrain-"))
    tmp.mkdir(parents=True, exist_ok=True)
    db = tmp / "brain.db"
    for f in tmp.glob("brain.db*"):
        f.unlink()
    cfg = tmp / "config.yaml"
    cfg.write_text(f"""
timezone: America/Chicago
llm: {{base_url: "http://127.0.0.1:8001/v1", model: "Qwen/Qwen3-32B"}}
watch:
  imessage:
    allow_self_notes: true
    allow:
      - {{handle: "{SARAH}", label: "Sarah"}}
      - {{chat_id: "{FAMILY}", label: "Family group"}}
rules: {{reminder_list: Household, no_time_due_now: false}}  # keep a few undated to-dos for the demo
security: {{agent_token: {TOKEN}}}
storage: {{db_path: {db}, backup_dir: {tmp / 'backups'}}}
dashboard: {{public_url: "http://127.0.0.1:{PORT}"}}
push: {{quiet_start: "", quiet_end: ""}}
""")
    threading.Thread(target=HTTPServer(("127.0.0.1", 8001), FakeModel).serve_forever, daemon=True).start()
    env = {**os.environ, "HA_CONFIG": str(cfg), "HA_WEATHER_URL": "http://127.0.0.1:8001/v1/forecast"}
    server = subprocess.Popen([sys.executable, "-m", "uvicorn", "app.main:factory", "--factory", "--host", "127.0.0.1",
                               "--port", str(PORT), "--log-level", "warning"], cwd=ROOT / "brain", env=env)
    for _ in range(60):
        try:
            if httpx.get(f"{BASE}/api/v1/info", timeout=1).status_code == 200:
                break
        except httpx.HTTPError:
            time.sleep(0.5)
    else:
        server.kill()
        sys.exit("brain did not start")
    c = seed(str(db))
    try:
        seed_choices(c)
    except (httpx.HTTPError, KeyError) as e:
        print(f"devhost: extra demo data skipped ({e!r})", flush=True)
    print(f"devhost ready on {BASE} (data in {tmp})", flush=True)
    try:
        while server.poll() is None:
            time.sleep(60)
            try:  # a slow minute (the runner is busy building) must not take the devhost down
                heartbeat(c)
                run_mac(c)
            except httpx.HTTPError as e:
                print(f"devhost: fake Mac tick failed ({e!r}); retrying next minute", flush=True)
    except KeyboardInterrupt:
        pass
    finally:
        server.terminate()


if __name__ == "__main__":
    main()
