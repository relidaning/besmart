import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "stats", Path(__file__).parent / "lidaning.besmart/stats.py")
stats = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stats)


class DashboardTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        stats.SESSION = Path(directory.name) / "session"
        connection = patch.object(stats.http.client, "HTTPConnection")
        self.addCleanup(connection.stop)
        self.conn = connection.start().return_value
        self.response = self.conn.getresponse.return_value
        self.response.status = 200

    def test_plan_detail(self):
        stats.SESSION.write_text("token")
        def task(key, parent, order):
            return dict(id=key, parent_task_id=parent, name=str(key), sort_order=order,
                        description="阶段验收", planned_start="2027-01-04",
                        planned_end="2027-01-17", is_completed=key == 3)
        data = dict(id=33, name="FDE", start_date="2027-01-04", end_date="2027-12-31",
                    tasks=[task(2, None, 2), task(4, 1, 2), task(3, 1, 1), task(1, None, 1)])
        self.response.read.return_value = json.dumps(dict(data=data)).encode()
        result = stats.plan_detail(33)
        self.conn.request.assert_called_once_with(url="/api/plans/33", method="GET",
                                                 headers={"Authorization": "Bearer token"})
        self.assertEqual([(r["id"], r["depth"]) for r in result["items"]],
                         [(1, 0), (3, 1), (4, 1), (2, 0)])
        self.assertTrue(result["items"][1]["done"])
        self.assertEqual(result["items"][0]["content"], "阶段验收")
        with self.assertRaises(ValueError):
            stats.plan_detail(0)

        self.assertFalse(result["items"][0]["done"])
        data["tasks"][1]["is_completed"] = True
        self.response.read.return_value = json.dumps(dict(data=data)).encode()
        self.assertTrue(stats.plan_detail(33)["items"][0]["done"])

    def test_complete_plan_task(self):
        stats.SESSION.write_text("token")
        for ids in [(0, 4), (33, -1)]:
            with self.assertRaises(ValueError):
                stats.complete_plan_task(*ids)
        self.conn.request.assert_not_called()
        task = dict(plan_id=33, id=4, is_completed=True)
        self.response.read.return_value = json.dumps(dict(data=task)).encode()
        self.assertEqual(stats.complete_plan_task(33, 4), {"success": True})
        self.conn.request.assert_called_once_with(
            url="/api/plans/33/tasks/4", method="PUT",
            headers={"Authorization": "Bearer token", "Content-Type": "application/json"},
            body=json.dumps({"is_completed": True}))
        for change in [dict(id=5), dict(plan_id=34), dict(is_completed=False)]:
            self.response.read.return_value = json.dumps(dict(data={**task, **change})).encode()
            with self.assertRaises(ValueError):
                stats.complete_plan_task(33, 4)

    def test_daily_diary(self):
        stats.SESSION.write_text("token")
        self.response.read.return_value = b'{"success":true,"path":"private","heading":"today"}'
        text = "\nFirst line\n\n\n中文\n"
        self.assertEqual(stats.add_diary({"text": text, "type": "weekly"}), {"success": True})
        self.conn.request.assert_called_once_with(
            url="/api/checkins/diary", method="POST",
            body=json.dumps(dict(text=text, type="daily", previous=False, photos=[])),
            headers={"Authorization": "Bearer token", "Content-Type": "application/json"})
        self.response.status = 401
        with self.assertRaises(PermissionError):
            stats.add_diary({"text": text})

    def test_invalid_diary(self):
        for text in (None, "   ", "a" * 4001, "😀" * 2001):
            with self.assertRaises(ValueError):
                stats.add_diary({"text": text})
        self.conn.request.assert_not_called()

    def test_create_todo(self):
        stats.SESSION.write_text("token")
        self.response.status = 201
        self.response.read.return_value = b'{"data":{"id":9}}'
        form = dict(title="Study", description="Notes\n中文", priority="high", due_date="2028-02-29")
        self.assertEqual(stats.create_todo(form), {"success": True})
        self.conn.request.assert_called_once_with(
            url="/api/todos", method="POST", body=json.dumps(form),
            headers={"Authorization": "Bearer token", "Content-Type": "application/json"})
        self.response.status = 401
        with self.assertRaises(PermissionError):
            stats.create_todo(dict(form, description="", priority="medium", due_date=""))

    def test_invalid_todo_is_not_sent(self):
        form = dict(title="Study", description="", priority="medium", due_date="")
        for invalid in (dict(title="  "), dict(priority="urgent"), dict(due_date="2027-02-29")):
            with self.assertRaises(ValueError):
                stats.create_todo({**form, **invalid})
        self.conn.request.assert_not_called()

    def test_login_and_stats(self):
        self.response.read.return_value = b'{"data":{"token":"test"}}'
        with patch("builtins.input", return_value="demo@example.org"), \
                patch.object(stats.getpass, "getpass", return_value="password"):
            stats.login()
        self.assertEqual(stats.SESSION.stat().st_mode & 0o777, 0o600)
        self.assertEqual(stats.SESSION.read_text(), "test")
        data = {k: dict.fromkeys(fields, 2) for k, fields in stats.FIELDS.items()}
        data["checkins"]["score_today"] = None
        self.response.read.return_value = json.dumps({"data": data}).encode()
        data["checkins"]["score_today"] = 0
        self.assertEqual(stats.snapshot(), dict(data, history=[], growth=[], year=[], events=None, date=stats.date.today().isoformat()))
        self.conn.request.assert_any_call(url="/api/dashboard/stats", method="GET",
                                             headers={"Authorization": "Bearer test"})

    def test_growth(self):
        rows = [dict(attribute=k, level=1, xp=75, floor=50, next=200)
                for k in ("health", "capability", "wisdom", "wealth")]
        first = stats.growth({"attributes": rows})[0]
        self.assertEqual(first["attribute"], "wisdom")
        self.assertAlmostEqual(first["progress"], 1/6)
        rows[0]["next"] = 50
        with self.assertRaises(ValueError):
            stats.growth({"attributes": rows})

    def test_score_window(self):
        self.response.read.return_value = json.dumps({"data": [
            {"id": -1, "score_date": "2026-01-02", "score": 0},
            {"id": 1, "score_date": "2025-12-31", "score": 42}
        ]}).encode()
        days = stats.history({})
        self.assertEqual(len(days), 14)
        self.assertEqual(days[-3:], [{"day": 31, "score": 42}, {"day": 1, "score": None},
                                    {"day": 2, "score": 0}])

    def test_calendar_and_growth_dates(self):
        today = stats.date(2026, 12, 19)
        self.response.read.return_value = json.dumps([
            dict(date="2026-12-20", time=None, title="All day", done=False, id=3)
        ]).encode()
        self.assertEqual(stats.calendar({}, today), [
            dict(date="2026-12-20", time="", title="All day", done=False)])
        days = stats.year({"heatmap": [{"day": today.isoformat(), "xp": 3}]}, today)
        self.assertEqual(len(days), 370)
        self.assertEqual(days[-2:], [0, 3])

    def test_module_pages(self):
        todo = dict(title="Work", description="private", priority="high", due_date=None)
        self.response.read.side_effect = [
            json.dumps({"data": [dict(todo, id=i) for i in range(1, 101)]}).encode(),
            json.dumps({"data": [dict(todo, id=101)]}).encode()]
        items = stats.module({}, "todos")
        self.assertEqual(len(items), 101)
        self.assertEqual(items[-1], dict(title="Work", id=101, done=False, meta="high", content="private"))

    def test_checkin_preview(self):
        tasks = [dict(id=1, schedule_name="Read\nChapter 3\nTake notes", task_date="2026-12-19"),
                 dict(id=2, schedule_name="Walk", task_date="2026-12-18")]
        self.response.read.return_value = json.dumps({"data": {"tasks": tasks}}).encode()
        items = stats.module({}, "checkins")
        self.assertEqual([(i["title"], i["content"]) for i in items],
                         [("Read", "Chapter 3 Take notes"), ("Walk", "2026-12-18")])

    def test_completion(self):
        stats.SESSION.write_text("test")
        self.response.read.return_value = b'{"success":true,"xp":{},"bonus":null}'
        for key, path in [("checkins", "checkins/tasks"), ("todos", "todos")]:
            self.assertTrue(stats.complete(key, 7)["success"])
            self.conn.request.assert_called_with(url=f"/api/{path}/7/complete", method="POST",
                                                 headers={"Authorization": "Bearer test"})

    def test_completion_errors(self):
        stats.SESSION.write_text("test")
        with self.assertRaises(KeyError):
            stats.complete("reviews", 1)
        with self.assertRaises(ValueError):
            stats.complete("todos", 0)
        self.conn.request.assert_not_called()
        self.response.read.return_value = b'{"success":false}'
        with self.assertRaises(ValueError):
            stats.complete("todos", 1)
        self.response.status = 401
        with self.assertRaises(PermissionError):
            stats.complete("checkins", 1)

    def test_review_detail(self):
        stats.SESSION.write_text("test")
        data = dict(title="Lesson", record=dict(id=4, reviewed_times=1, is_reviewed=0),
                    content="---\ntags: [test]\n---\n# Section\n- first\n> quote\n```\n# code\n```\n<img src='x'>",
                    memory=dict(preview=dict(again=1, hard=3, ok=5, easy=10),
                                recall=0.75, reps=1, lapses=0))
        self.response.read.return_value = json.dumps(data).encode()
        detail = stats.review_detail(4)
        self.assertEqual(detail["number"], 2)
        self.assertEqual(detail["preview"], [1, 3, 5, 10])
        self.assertEqual([b["kind"] for b in detail["blocks"]], ["heading", "list", "blockquote", "code", "html"])
        self.assertEqual(detail["blocks"][-1]["html"], "&lt;img src='x'&gt;")
        self.assertEqual(detail["blocks"][3]["html"], "<pre># code</pre>")
        with self.assertRaises(ValueError):
            stats.review_detail(5)

    def test_markdown(self):
        doc = stats.markdown("**bold** *italic* ~~gone~~ `code` [link](https://example.org)\n\n"
                             "|A|B|\n|---|---|\n|1|2|\n\n- [x] task\n\n"
                             "[danger](javascript:alert)\n\n<img src='file:///tmp/a'>", "")
        html = "".join(b["html"] for b in doc["blocks"])
        for part in ("<b>bold</b>", "<i>italic</i>", "<s>gone</s>", "<code", "<table", "☑", "link:0"):
            self.assertIn(part, html)
        self.assertEqual(doc["links"], ["https://example.org"])
        self.assertNotIn("javascript:", html)
        self.assertNotIn("<img", html)

    def test_vault_image_scope(self):
        stats.SESSION.write_text("test")
        self.response.getheader.return_value = "image/png"
        self.response.read.return_value = b"demo"
        doc = stats.markdown("![[cat.png|120]]\n\n![alt](https://example.org/x.png)\n\n"
                             "![](file:///tmp/a)\n\n![](../demo)", "folder/a.md")
        self.conn.request.assert_called_once_with(
            "GET", "/api/reviews/vault/image?src=cat.png&note=folder%2Fa.md",
            headers={"Authorization": "Bearer test"})
        self.assertEqual(doc["blocks"][0]["width"], 120)
        self.assertEqual(doc["blocks"][0]["image"], "data:image/png;base64,ZGVtbw==")
        self.assertTrue(all("image" not in b for b in doc["blocks"][1:]))

    def test_review_grades(self):
        stats.SESSION.write_text("test")
        for rating in ("again", "hard", "ok", "easy"):
            self.response.read.side_effect = [
                b'{"record":{"id":4,"is_reviewed":0}}',
                b'{"success":true,"next":{"date":"2026-12-20"}}']
            self.assertEqual(stats.rate(4, rating)["next"], "2026-12-20")
            self.conn.request.assert_called_with(
                url="/api/reviews/records/4/complete", method="POST",
                headers={"Authorization": "Bearer test", "Content-Type": "application/json"},
                body=json.dumps({"rating": rating}))

    def test_prevent_duplicate_review(self):
        stats.SESSION.write_text("test")
        self.response.read.return_value = b'{"record":{"id":4,"is_reviewed":1}}'
        self.assertTrue(stats.rate(4, "again")["already"])
        with self.assertRaises(ValueError):
            stats.rate(4, "unknown")
        self.conn.request.assert_called_once_with(
            url="/api/reviews/records/4/detail", method="GET", headers={"Authorization": "Bearer test"})

    def test_missing_and_expired(self):
        with self.assertRaises(PermissionError):
            stats.snapshot()
        self.conn.request.assert_not_called()
        stats.SESSION.write_text("expired")
        self.response.status = 401
        with self.assertRaises(PermissionError):
            stats.snapshot()

    def test_invalid_data(self):
        stats.SESSION.write_text("test")
        for body in (b" " * 16385, b'{"data":{"checkins":{"today_completed":"text"}}}'):
            self.response.read.return_value = body
            with self.assertRaises(ValueError):
                stats.snapshot()


if __name__ == "__main__":
    unittest.main()
