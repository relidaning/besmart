"""BeSmart dashboard, module lists and task completion. Credentials never enter shell IPC."""
import argparse
from datetime import date, timedelta
import getpass
import http.client
import json
import base64
import subprocess
from urllib.parse import unquote, urlencode, urlsplit
import tempfile
from pathlib import Path

SESSION = Path.home() / ".config/besmart/dashboard-token"
FIELDS = {
    "checkins": ("today_completed", "today_total", "score_today", "streak"),
    "todos": ("active", "overdue", "high_priority", "completed"),
    "reviews": ("due_today", "total_courses"),
    "studyplans": ("active", "completed", "total"),
}


def request(path, *, expected=200, limit=16384, raw=False, **options):
    conn = http.client.HTTPConnection("127.0.0.1", 5090, timeout=5)
    try:
        conn.request(url="/api/" + path, **options)
        response = conn.getresponse()
        if response.status in (401, 403):
            raise PermissionError
        if response.status != expected:
            raise ValueError
        body = response.read(limit + 1)
        if len(body) > limit:
            raise ValueError
        payload = json.loads(body)
        return payload if raw or path.startswith("calendar?") else payload["data"]
    finally:
        conn.close()


def login():
    body = json.dumps(dict(email=input("Email: ").strip(), password=getpass.getpass()))
    token = request("auth/login", method="POST", body=body,
                    headers={"Content-Type": "application/json"})["token"]
    if not isinstance(token, str) or not token or len(token) > 4096:
        raise ValueError
    SESSION.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=SESSION.parent, mode="w", delete=False) as f:
        f.write(token)
    Path(f.name).replace(SESSION)


def history(headers):
    records = request("checkins/scores", method="GET", headers=headers)
    if not isinstance(records, list) or len(records) > 31:
        raise ValueError
    # The server marks the live day, including before the day boundary, with -1.
    today = None
    scores = {}
    for row in records:
        day = date.fromisoformat(row["score_date"])
        score = row["score"]
        if type(score) not in (int, float) or not -1e9 <= score <= 1e9:
            raise ValueError
        scores[day] = score
        if row["id"] == -1:
            today = day
    if not today:
        raise ValueError
    days = [today - timedelta(days=i) for i in reversed(range(14))]
    return [{"day": d.day, "score": scores.get(d)} for d in days]


def growth(data):
    rows = data["attributes"]
    if not isinstance(rows, list) or len(rows) != 4:
        raise ValueError
    result = {}
    for row in rows:
        level, xp, floor, ceiling = (row[k] for k in ("level", "xp", "floor", "next"))
        if not all(type(n) is int and 0 <= n <= 1e9 for n in (level, xp, floor, ceiling)):
            raise ValueError
        if not floor <= xp < ceiling:
            raise ValueError
        result[row["attribute"]] = dict(level=level, xp=xp, left=ceiling-xp,
                                        progress=(xp-floor)/(ceiling-floor))
    return [dict(attribute=k, **result[k]) for k in ("wisdom", "health", "capability", "wealth")]


def year(data, today):
    rows = data["heatmap"]
    if not isinstance(rows, list) or len(rows) > 371:
        raise ValueError
    xp = {}
    for row in rows:
        value = row["xp"]
        if type(value) is not int or not 0 <= value <= 1e9:
            raise ValueError
        xp[date.fromisoformat(row["day"])] = value
    start = today - timedelta(days=364 + today.weekday())
    return [xp.get(start + timedelta(days=i), 0) for i in range((today-start).days + 1)]


def label(value):
    if not isinstance(value, str):
        raise ValueError
    return " ".join(value[:240].split())


def calendar(headers, today):
    start = today.replace(day=1)
    end = today + timedelta(days=90)
    rows = request(f"calendar?from={start}&to={end}", method="GET", headers=headers, limit=262144)
    if not isinstance(rows, list) or len(rows) > 1000:
        raise ValueError
    return [dict(date=date.fromisoformat(r["date"]).isoformat(), title=label(r["title"]),
                 time=label(r["time"] or "")[:5], done=bool(r["done"])) for r in rows]


def module(headers, key):
    # Load only the selected tab. Keep review notes and vault paths out of list previews.
    paths = {"checkins": "checkins/today", "todos": "todos?completed=false&limit=100",
             "reviews": "reviews/due?limit=500", "studyplans": "plans"}
    path = paths[key]
    rows = []
    for page in range(1, 6):
        url = path + (f"&page={page}" if key == "todos" else "")
        data = request(url, method="GET", headers=headers, limit=1048576)
        batch = data["tasks"] if key == "checkins" else data
        if not isinstance(batch, list):
            raise ValueError
        rows.extend(batch[:500])
        if key != "todos" or len(batch) < 100:
            break
    items = []
    for row in rows[:500]:
        ident = row["id"]
        validate_id(ident)
        title = row[{"checkins": "schedule_name", "todos": "title",
                     "reviews": "course_name", "studyplans": "name"}[key]]
        meta = {"checkins": ("schedule_type", "category"), "todos": ("priority", "due_date"),
                "reviews": ("planned_date",), "studyplans": ("start_date", "end_date")}[key]
        content = ""
        if key == "todos":
            content = label(row.get("description") or "")
        elif key == "checkins":
            lines = title.strip().splitlines()
            title = lines[0] if lines else ""
            content = label(" ".join(lines[1:])) or label(row.get("task_date") or "")
        items.append(dict(id=ident, title=label(title), content=content, done=bool(row.get("is_completed")),
                          meta=" · ".join(label(row[k]) for k in meta if row.get(k))))
    return sorted(items, key=lambda item: item["done"])


def plan_detail(ident):
    validate_id(ident)
    plan = request(f"plans/{ident}", method="GET", headers=auth_headers(), limit=4194304)
    if plan["id"] != ident:
        raise ValueError
    children = {}
    for task in sorted(plan["tasks"], key=lambda row: row["sort_order"]):
        children.setdefault(task["parent_task_id"], []).append(task)
    items = []
    stack = [(task, 0) for task in reversed(children.get(None, []))]
    seen = set()
    while stack:
        task, depth = stack.pop()
        key = task["id"]
        validate_id(key)
        if key in seen:
            raise ValueError
        seen.add(key)
        nested = children.get(key, [])
        items.append(dict(id=key, title=task["name"], content=task.get("description") or "",
                          meta=label(task["planned_start"]) + " – " + label(task["planned_end"]),
                          done=bool(task["is_completed"]), depth=depth, group=bool(nested)))
        stack.extend((child, depth + 1) for child in reversed(nested))
    if len(items) != len(plan["tasks"]):
        raise ValueError
    done = {}
    for item in reversed(items):
        key = item["id"]
        if item["group"]:
            item["done"] = all(done[child["id"]] for child in children[key])
        done[key] = item["done"]
    return dict(title=plan["name"], description=plan.get("description") or "",
                dates=label(plan["start_date"]) + " – " + label(plan["end_date"]), items=items)


def auth_headers():
    if not SESSION.exists():
        raise PermissionError
    return {"Authorization": "Bearer " + SESSION.read_text().strip()}


def add_diary(form):
    text = form.get("text") if isinstance(form, dict) else None
    if not isinstance(text, str) or not text.strip() or len(text.encode("utf-16-le")) > 8000:
        raise ValueError
    body = json.dumps(dict(text=text, type="daily", previous=False, photos=[]))
    result = request("checkins/diary", method="POST", raw=True, body=body,
                     headers={**auth_headers(), "Content-Type": "application/json"})
    if result["success"] is not True:
        raise ValueError
    return {"success": True}


def create_todo(form):
    if not isinstance(form, dict) or not all(isinstance(form.get(k), str)
            for k in ("title", "description", "priority", "due_date")):
        raise ValueError
    if not form["title"].strip() or form["priority"] not in ("low", "medium", "high"):
        raise ValueError
    due = form["due_date"]
    if due and date.fromisoformat(due).isoformat() != due:
        raise ValueError
    body = json.dumps({k: form[k] for k in ("title", "description", "priority", "due_date")})
    todo = request("todos", method="POST", expected=201, limit=1048576, body=body,
                   headers={**auth_headers(), "Content-Type": "application/json"})
    validate_id(todo["id"])
    return {"success": True}


def validate_id(ident):
    if type(ident) is not int or not 0 < ident < 2**53:
        raise ValueError


def complete_plan_task(plan_id, task_id):
    validate_id(plan_id)
    validate_id(task_id)
    task = request(f"plans/{plan_id}/tasks/{task_id}", method="PUT", limit=4194304,
                   headers={**auth_headers(), "Content-Type": "application/json"},
                   body=json.dumps({"is_completed": True}))
    if task["id"] != task_id or task["plan_id"] != plan_id or task["is_completed"] is not True:
        raise ValueError
    return {"success": True}


def complete(key, ident):
    validate_id(ident)
    prefix = {"checkins": "checkins/tasks", "todos": "todos"}[key]
    response = request(f"{prefix}/{ident}/complete", method="POST", headers=auth_headers(), raw=True)
    if response["success"] is not True:
        raise ValueError
    return {"success": True}


RATINGS = ("again", "hard", "ok", "easy")


def vault_image(src, note, budget):
    # Only resolve paths through the authenticated app. Never let a note
    # direct the shell or the helper to a local file or a remote host.
    if not isinstance(src, str) or not src or len(src) > 1024:
        return None
    path = unquote(src)
    uri = urlsplit(path)
    if uri.scheme or uri.netloc or path.startswith(("/", "\\")) or ".." in path.split("/"):
        return None
    query = urlencode({"src": path, "note": note})
    conn = http.client.HTTPConnection("127.0.0.1", 5090, timeout=2)
    try:
        conn.request("GET", "/api/reviews/vault/image?" + query, headers=auth_headers())
        response = conn.getresponse()
        mime = response.getheader("Content-Type")
        if response.status != 200 or mime not in ("image/png", "image/jpeg", "image/webp", "image/gif"):
            return None
        data = response.read(budget + 1)
        if 0 < len(data) <= budget:
            return "data:" + mime + ";base64," + base64.b64encode(data).decode("ascii")
    finally:
        conn.close()


def markdown(content, note):
    if not isinstance(content, str) or len(content) > 512_000:
        raise ValueError
    try:
        rendered = subprocess.run(
            ["/usr/bin/node", "--max-old-space-size=160", str(Path(__file__).with_name("markdown.mjs"))],
            input=content, capture_output=True, text=True, timeout=6, check=True)
        doc = json.loads(rendered.stdout)
    except (OSError, subprocess.SubprocessError, ValueError):
        # Always leave a readable note when the external parser is unavailable.
        return {"blocks": [{"kind": "source", "text": content}], "links": []}
    if len(doc["blocks"]) > 5000:
        raise ValueError
    budget = 6 * 1024 * 1024
    attempts = 0
    for block in doc["blocks"]:
        if block["kind"] != "image":
            continue
        src = block.pop("src", None)
        if attempts >= 8 or budget < 1024:
            continue
        attempts += 1
        try:
            image = vault_image(src, note, min(budget, 3 * 1024 * 1024))
            if image:
                block["image"] = image
                budget -= len(image)
        except (OSError, http.client.HTTPException, ValueError):
            pass
    return doc


def read_record(ident):
    validate_id(ident)
    data = request(f"reviews/records/{ident}/detail", raw=True, limit=2097152,
                   method="GET", headers=auth_headers())
    if data["record"]["id"] != ident:
        raise ValueError
    return data


def review_detail(ident):
    data = read_record(ident)
    record, memory = data["record"], data["memory"]
    preview = [memory["preview"][key] for key in RATINGS]
    if not all(type(n) is int and 0 < n <= 1000000 for n in preview):
        raise ValueError
    if not all(type(n) is int and 0 <= n < 1e9 for n in
               (memory["reps"], memory["lapses"], record["reviewed_times"])):
        raise ValueError
    recall = memory["recall"]
    if recall is not None and (type(recall) not in (float, int) or not 0 <= recall <= 1):
        raise ValueError
    return dict(title=label(data["title"]), number=record["reviewed_times"] + 1,
                **markdown(data["content"] or record.get("course_description") or "",
                           record.get("vault_path") or ""),
                preview=preview, recall=recall, reps=memory["reps"], lapses=memory["lapses"],
                done=bool(record["is_reviewed"]))


def rate(ident, rating):
    if rating not in RATINGS:
        raise ValueError
    # A write can succeed even if the response is lost. Never blindly resubmit it.
    if read_record(ident)["record"]["is_reviewed"]:
        return {"success": True, "already": True}
    response = request(f"reviews/records/{ident}/complete", method="POST", raw=True,
                       headers={**auth_headers(), "Content-Type": "application/json"},
                       body=json.dumps({"rating": rating}))
    if response["success"] is not True:
        raise ValueError
    return {"success": True, "next": date.fromisoformat(response["next"]["date"]).isoformat()}


def snapshot():
    headers = auth_headers()
    data = request("dashboard/stats", method="GET", headers=headers)
    result = {}
    for group, fields in FIELDS.items():
        result[group] = {}
        for key in fields:
            value = data[group][key]
            if key == "score_today" and value is None:
                value = 0
            if type(value) not in (int, float) or not (-1e9 if key == "score_today" else 0) <= value <= 1e9:
                raise ValueError
            result[group][key] = value
    today = date.today()
    result["date"] = today.isoformat()
    optional_errors = (OSError, http.client.HTTPException, ValueError, KeyError, TypeError, RecursionError, OverflowError)
    try:
        garden = request("garden/summary", method="GET", headers=headers, limit=65536)
    except optional_errors:
        garden = {}
    for key, fetch in (("history", lambda: history(headers)), ("growth", lambda: growth(garden)),
                       ("year", lambda: year(garden, today)), ("events", lambda: calendar(headers, today))):
        try:
            result[key] = fetch()
        except optional_errors:
            # An unavailable chart should not hide the current dashboard.
            result[key] = None if key == "events" else []
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--login", action="store_true")
    action.add_argument("--module", choices=FIELDS)
    action.add_argument("--today-diary", action="store_true")
    action.add_argument("--diary", action="store_true")
    action.add_argument("--create-todo", action="store_true")
    action.add_argument("--complete", nargs=2, metavar=("MODULE", "ID"))
    action.add_argument("--complete-plan-task", nargs=2, type=int, metavar=("PLAN", "TASK"))
    action.add_argument("--plan", type=int)
    action.add_argument("--review", type=int)
    action.add_argument("--rate", nargs=2, metavar=("ID", "RATING"))
    args = parser.parse_args()
    try:
        if args.login:
            login()
            print("Signed in. Open BeSmart on the dashboard to refresh.")
        elif args.complete_plan_task:
            print(json.dumps(complete_plan_task(*args.complete_plan_task)))
        elif args.plan is not None:
            print(json.dumps(plan_detail(args.plan)))
        elif args.review is not None:
            print(json.dumps(review_detail(args.review)))
        elif args.rate:
            print(json.dumps(rate(int(args.rate[0]), args.rate[1])))
        elif args.today_diary:
            print(json.dumps(request("checkins/diary", method="GET", headers=auth_headers(), limit=1048576)))
        elif args.diary:
            print(json.dumps(add_diary(json.loads(input()))))
        elif args.create_todo:
            print(json.dumps(create_todo(json.loads(input()))))
        elif args.complete:
            print(json.dumps(complete(args.complete[0], int(args.complete[1]))))
        elif args.module:
            print(json.dumps({"items": module(auth_headers(), args.module)}))
        else:
            print(json.dumps(snapshot()))
    except PermissionError:
        if args.login:
            parser.error("Check your credentials, email verification and file permissions.")
        print('{"error":"login"}')
    except (EOFError, OSError, http.client.HTTPException, ValueError, KeyError, TypeError, RecursionError):
        if args.login:
            parser.error("Could not connect to BeSmart or save the session.")
        print('{"error":"offline"}')
