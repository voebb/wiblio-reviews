"""Private Wiblio Dev variant of Website Reviews. No desktop sync or HTTP listener."""

import base64
import json
import os
import re
import sqlite3
import sys
from datetime import datetime, timezone
from pathlib import Path

DATABASE = Path.home() / "code/wiblio-dev-runtime/reviews/dev.sqlite3"
STATES = ("open", "in_progress", "ready", "done")
ACTIONS = {"open": ["in_progress"], "in_progress": ["ready", "open"],
           "ready": ["done", "in_progress"], "done": ["open"]}
SUMMARY = "id, created_at, comment, reporter, status, status_revision"
SCHEMA = """
CREATE TABLE IF NOT EXISTS reviews (
    id INTEGER PRIMARY KEY AUTOINCREMENT, created_at TEXT NOT NULL,
    reporter_id INTEGER NOT NULL, reporter TEXT NOT NULL, request_id TEXT NOT NULL,
    comment TEXT NOT NULL, screenshot BLOB NOT NULL, context TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open','in_progress','ready','done')),
    status_revision INTEGER NOT NULL DEFAULT 0, UNIQUE(reporter_id, request_id)
);
CREATE INDEX IF NOT EXISTS reviews_by_user ON reviews(reporter_id, id);
CREATE TABLE IF NOT EXISTS review_status_history (
    review_id INTEGER NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
    changed_at TEXT NOT NULL, previous_status TEXT NOT NULL, status TEXT NOT NULL,
    revision INTEGER NOT NULL, reason TEXT NOT NULL, actor TEXT NOT NULL,
    commit_refs TEXT NOT NULL, PRIMARY KEY (review_id, revision)
);
"""


class Problem(Exception):
    def __init__(self, status):
        self.status = status


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def number(value, minimum=1):
    if type(value) is not int or not minimum <= value < 2**63:
        raise Problem(422)
    return value


def connect(path=DATABASE):
    os.umask(0o077)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    db = sqlite3.connect(path, timeout=4)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys = ON")
    db.executescript(SCHEMA)
    return db


class Reviews:
    def __init__(self, db, *, user_id=None, username="MCP", admin=False):
        self.db = db
        self.machine = user_id is None
        self.actor = "MCP" if self.machine else username
        self.user_id = None if self.machine else number(user_id)
        self.manage = self.machine or admin is True

    def add(self, data):
        if self.machine:
            raise Problem(403)
        png = base64.b64decode(data["png"], validate=True)
        if not png.startswith(b"\x89PNG\r\n\x1a\n") or len(png) > 2 * 1024**2:
            raise Problem(422)
        comment = data["comment"].strip()
        if not 0 < len(comment) <= 2000 or not re.fullmatch("[a-f0-9-]{36}", data["request_id"]):
            raise Problem(422)
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            existing = self.db.execute(
                "SELECT id, comment, screenshot FROM reviews WHERE reporter_id=? AND request_id=?",
                (self.user_id, data["request_id"])).fetchone()
            if existing:
                if existing["comment"] != comment or existing["screenshot"] != png:
                    raise Problem(409)
                return {"id": existing["id"]}
            if self.db.execute("SELECT coalesce(sum(length(screenshot)),0) FROM reviews").fetchone()[0] + len(png) > 1024**3:
                raise Problem(507)
            cursor = self.db.execute(
                """INSERT INTO reviews(created_at, reporter_id, reporter, request_id, comment, screenshot, context)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (now(), self.user_id, self.actor, data["request_id"], comment, png, json.dumps(data["context"])))
            return {"id": cursor.lastrowid}

    def listing(self, status="", before=0):
        before = number(before, 0)
        if status and status not in STATES:
            raise Problem(422)
        conditions, values = [], []
        if not self.manage:
            conditions.append("reporter_id=?")
            values.append(self.user_id)
        if status:
            conditions.append("status=?")
            values.append(status)
        if before:
            conditions.append("id<?")
            values.append(before)
        where = " WHERE " + " AND ".join(conditions) if conditions else ""
        rows = self.db.execute(f"SELECT {SUMMARY} FROM reviews{where} ORDER BY id DESC LIMIT 21", values).fetchall()
        return {"reviews": [dict(row) for row in rows[:20]], "next": rows[19]["id"] if len(rows) > 20 else None}

    def get(self, review_id, *, image=False):
        columns = SUMMARY + ", context" + (", screenshot" if image else "")
        row = self.db.execute(
            f"SELECT {columns} FROM reviews WHERE id=? AND (? OR reporter_id=?)",
            (number(review_id), self.manage, self.user_id)).fetchone()
        if not row:
            raise Problem(404)
        item = dict(row)
        item["context"] = json.loads(item["context"])
        if image:
            item["png"] = base64.b64encode(item.pop("screenshot")).decode("ascii")
        item["history"] = [dict(entry) for entry in self.db.execute(
            """SELECT revision, changed_at, status, actor, reason, commit_refs
               FROM review_status_history WHERE review_id=? ORDER BY revision DESC""", (review_id,))]
        item["actions"] = list(ACTIONS[item["status"]]) if self.manage else []
        if self.machine:
            item["actions"] = [state for state in item["actions"] if state in ("in_progress", "ready", "open")
                               and item["status"] != "done"]
        return item

    def change(self, review_id, expected_revision, status, reason="", commit_refs=""):
        if not self.manage:
            raise Problem(403)
        if not isinstance(reason, str) or len(reason) > 1000 or not isinstance(commit_refs, str):
            raise Problem(422)
        if commit_refs and not re.fullmatch(r"[a-f0-9]{7,40}(?:, ?[a-f0-9]{7,40}){0,7}", commit_refs):
            raise Problem(422)
        with self.db:
            self.db.execute("BEGIN IMMEDIATE")
            current = self.get(review_id)
            if number(expected_revision, 0) != current["status_revision"]:
                raise Problem(409)
            if status not in current["actions"]:
                raise Problem(403)
            if (self.machine or status == "ready" or current["status"] in ("ready", "done") and status != "done") and not reason.strip():
                raise Problem(422)
            revision = expected_revision + 1
            self.db.execute("UPDATE reviews SET status=?,status_revision=? WHERE id=?", (status, revision, review_id))
            self.db.execute(
                """INSERT INTO review_status_history
                   (review_id, changed_at, previous_status, status, revision, reason, actor, commit_refs)
                   VALUES (?,?,?,?,?,?,?,?)""",
                (review_id, now(), current["status"], status, revision, reason.strip(), self.actor, commit_refs))
            return self.get(review_id)


def browser(db, request):
    user = request["user"]
    store = Reviews(db, user_id=number(user["id"]), username=user["username"], admin=user["admin"])
    data = request["data"]
    if request["operation"] == "create":
        return store.add(data)
    if request["operation"] == "show":
        return store.get(data["id"], image=True)
    if request["operation"] == "index":
        return store.listing(data["status"], data["before"])
    if request["operation"] == "update":
        return store.change(data["id"], data["revision"], data["status"], data["reason"])
    raise Problem(422)


if __name__ == "__main__":
    try:
        result = browser(connect(Path(sys.argv[1])), json.load(sys.stdin))
        print(json.dumps({"result": result, "status": 200}))
    except Problem as error:
        print(json.dumps({"status": error.status}))
