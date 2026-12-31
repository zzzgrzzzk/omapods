#!/usr/bin/env python3
"""Helper checks that do not need Omarchy or a real PinePods server."""

from __future__ import annotations

import json
import os
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HELPER = Path(__file__).resolve().parents[1] / "bin" / "pinepods-companion"
API_KEY = "test-key-123"


class FakePinepods(BaseHTTPRequestHandler):
    inbox_mode = "count"
    expected_key = API_KEY

    def log_message(self, fmt, *args):
        return

    def _key_ok(self) -> bool:
        return self.headers.get("Api-Key") == self.expected_key

    def _send(self, status: int, payload):
        body = b"" if payload is None else json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        if self.path.startswith("/api/data/verify_key"):
            if not self._key_ok():
                self._send(401, {"detail": "no"})
                return
            self._send(200, {"status": "success"})
            return
        if self.path.startswith("/api/data/get_user"):
            if not self._key_ok():
                self._send(401, {"detail": "no"})
                return
            self._send(200, {"status": "success", "retrieved_id": 7})
            return
        if self.path.startswith("/api/data/get_queued_episodes"):
            if not self._key_ok():
                self._send(401, {"detail": "no"})
                return
            self._send(
                200,
                {
                    "data": [
                        {
                            "episodetitle": "<b>Second</b>",
                            "podcastname": "Show",
                            "episodeid": 2,
                            "is_youtube": False,
                            "queueposition": 2,
                        },
                        {
                            "episodetitle": "First episode",
                            "podcastname": "Show",
                            "episodeid": 1,
                            "is_youtube": True,
                            "queueposition": 1,
                        },
                    ]
                },
            )
            return
        if self.path.startswith("/api/data/inbox/count"):
            if self.inbox_mode == "missing":
                self._send(404, {"detail": "missing"})
                return
            if not self._key_ok():
                self._send(401, {"detail": "no"})
                return
            self._send(200, {"count": 4})
            return
        if self.path.startswith("/api/data/stream/"):
            self._send(404, {"detail": "not downloaded"})
            return
        if self.path.startswith("/media.mp3"):
            body = b"ID3fake-audio"
            self.send_response(200)
            self.send_header("Content-Type", "audio/mpeg")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/api/data/inbox"):
            if self.inbox_mode == "missing":
                self._send(404, {"detail": "missing"})
                return
            if not self._key_ok():
                self._send(401, {"detail": "no"})
                return
            query = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            try:
                offset = max(0, int((query.get("offset") or ["0"])[0]))
            except ValueError:
                offset = 0
            try:
                limit = max(1, int((query.get("limit") or ["50"])[0]))
            except ValueError:
                limit = 50
            episodes = [
                {
                    "episodetitle": "<b>Inbox newest</b>",
                    "podcastname": "Inbox Show",
                    "episodeid": 11,
                    "is_youtube": False,
                    "queued": False,
                },
                {
                    "episodetitle": "Inbox older",
                    "podcastname": "Other Show",
                    "episodeid": 10,
                    "is_youtube": True,
                    "queued": True,
                },
                {
                    "episodetitle": "Inbox third",
                    "podcastname": "Inbox Show",
                    "episodeid": 9,
                    "is_youtube": False,
                    "queued": False,
                },
                {
                    "episodetitle": "Inbox fourth",
                    "podcastname": "Other Show",
                    "episodeid": 8,
                    "is_youtube": False,
                    "queued": False,
                },
            ]
            self._send(200, {"total": 4, "episodes": episodes[offset:offset + limit]})
            return
        self._send(404, {"detail": "no"})

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length)
        if not self._key_ok():
            self._send(401, {"detail": "no"})
            return
        if self.path == "/api/data/queue_pod":
            body = json.loads(raw.decode("utf-8"))
            if body.get("user_id") != 7 or "episode_id" not in body or body.get("position") != "top":
                self._send(400, {"detail": "bad"})
                return
            self._send(200, {"detail": "ok"})
            return
        if self.path == "/api/data/get_episode_metadata":
            body = json.loads(raw.decode("utf-8"))
            if body.get("user_id") != 7 or "episode_id" not in body:
                self._send(400, {"detail": "bad"})
                return
            host = self.headers.get("Host")
            self._send(
                200,
                {
                    "episode": {
                        "episodeid": body.get("episode_id"),
                        "episodetitle": "Playable episode",
                        "podcastname": "Inbox Show",
                        "episodeduration": 120,
                        "listenduration": 15,
                        "completed": False,
                        "is_youtube": bool(body.get("is_youtube")),
                        "episodeurl": f"http://{host}/media.mp3",
                    }
                },
            )
            return
        if self.path in ("/api/data/progress", "/api/data/record_listen_duration"):
            self._send(200, {"detail": "ok"})
            return
        if self.path in ("/api/data/queue_bump", "/api/data/remove_queued_pod"):
            body = json.loads(raw.decode("utf-8"))
            if body.get("user_id") != 7 or "episode_id" not in body:
                self._send(400, {"detail": "bad"})
                return
            self._send(200, {"detail": "ok"})
            return
        self._send(404, {"detail": "no"})


class HelperTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = Path(self.tmp.name)
        self.env = os.environ.copy()
        self.env["PINEPODS_COMPANION_HOME"] = str(self.home)
        FakePinepods.inbox_mode = "count"
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), FakePinepods)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base = f"http://127.0.0.1:{self.server.server_address[1]}"

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.tmp.cleanup()

    def run_helper(self, args, stdin=None):
        proc = subprocess.run(
            [sys.executable, str(HELPER), *args],
            input=stdin,
            text=True,
            capture_output=True,
            env=self.env,
            check=False,
        )
        payload = json.loads(proc.stdout)
        self.assertNotIn(API_KEY, proc.stdout)
        self.assertNotIn(API_KEY, proc.stderr)
        return proc.returncode, payload

    def save(self, url=None, key=API_KEY):
        return self.run_helper(["save"], stdin=json.dumps({"serverUrl": url or self.base, "apiKey": key}))

    def test_missing_key(self):
        code, payload = self.run_helper(["status"])
        self.assertNotEqual(code, 0)
        self.assertEqual(payload["state"], "missing_key")

    def test_save_url_only_asks_for_api_key(self):
        code, payload = self.run_helper(
            ["save"],
            stdin=json.dumps({"serverUrl": "pods.example.com", "apiKey": ""}),
        )
        self.assertNotEqual(code, 0)
        self.assertEqual(payload["state"], "missing_key")
        self.assertIn("API-ключ", payload["message"])
        self.assertIn("пароль", payload["message"].lower())
        self.assertEqual(
            payload["keysUrl"],
            "https://pods.example.com/settings?page=account&section=api_keys",
        )
        self.assertFalse((self.home / "credentials.json").exists())

    def test_open_keys_url_normalizes_without_scheme(self):
        code, payload = self.run_helper(
            ["open-keys", "--print"],
            stdin=json.dumps({"serverUrl": "https://pods.example.com/"}),
        )
        self.assertEqual(code, 0)
        self.assertEqual(
            payload["url"],
            "https://pods.example.com/settings?page=account&section=api_keys",
        )

    def test_save_is_owner_only_and_status_hides_key(self):
        code, payload = self.save()
        self.assertEqual(code, 0)
        cred = self.home / "credentials.json"
        mode = stat.S_IMODE(cred.stat().st_mode)
        self.assertEqual(mode, 0o600)
        dir_mode = stat.S_IMODE(self.home.stat().st_mode)
        self.assertEqual(dir_mode, 0o700)
        code, status = self.run_helper(["status"])
        self.assertEqual(code, 0)
        self.assertEqual(status["state"], "ready")
        self.assertEqual(status["userId"], 7)
        self.assertTrue(status["inboxSupported"])
        self.assertEqual(status["inboxCount"], 4)
        self.assertEqual(status["inboxTotal"], 4)
        self.assertEqual(status["inbox"][0]["episodeId"], 11)
        code, page = self.run_helper(["inbox", "--offset", "2", "--limit", "2"])
        self.assertEqual(code, 0)
        self.assertEqual(page["inboxTotal"], 4)
        self.assertEqual([row["episodeId"] for row in page["inbox"]], [9, 8])
        self.assertNotIn(API_KEY, json.dumps(page))
        self.assertEqual(status["inbox"][0]["title"], "<b>Inbox newest</b>")
        self.assertEqual(status["inbox"][0]["podcast"], "Inbox Show")
        self.assertEqual(status["queue"][0]["episodeId"], 1)
        self.assertEqual(status["queue"][0]["title"], "First episode")
        self.assertNotIn("apiKey", status)
        self.assertNotIn(API_KEY, json.dumps(status))

    def test_bad_key(self):
        self.save(key="wrong-key")
        code, payload = self.run_helper(["status"])
        self.assertNotEqual(code, 0)
        self.assertEqual(payload["state"], "bad_key")

    def test_unreachable(self):
        self.save(url="http://127.0.0.1:1")
        code, payload = self.run_helper(["status"])
        self.assertNotEqual(code, 0)
        self.assertEqual(payload["state"], "unreachable")

    def test_queue_without_inbox(self):
        FakePinepods.inbox_mode = "missing"
        self.save()
        code, payload = self.run_helper(["status"])
        self.assertEqual(code, 0)
        self.assertFalse(payload["inboxSupported"])
        self.assertIsNone(payload["inboxCount"])
        self.assertEqual(payload["inbox"], [])
        self.assertEqual(payload["queueTotal"], 2)

    def test_bump_and_remove(self):
        self.save()
        code, payload = self.run_helper(["bump", "--episode-id", "1", "--youtube", "1"])
        self.assertEqual(code, 0)
        self.assertTrue(payload["ok"])
        code, payload = self.run_helper(["remove", "--episode-id", "2", "--youtube", "0"])
        self.assertEqual(code, 0)
        self.assertTrue(payload["ok"])

    def test_play_uses_local_player_without_exposing_key(self):
        fake_bin = self.home / "bin"
        fake_bin.mkdir()
        mpv = fake_bin / "mpv"
        mpv.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, socket, sys, time\n"
            "args = sys.argv[1:]\n"
            "open(os.environ['PINEPODS_FAKE_MPV_ARGS'], 'w', encoding='utf-8').write('\\n'.join(args))\n"
            "sock_path = ''\n"
            "for arg in args:\n"
            "    if arg.startswith('--input-ipc-server='):\n"
            "        sock_path = arg.split('=', 1)[1]\n"
            "if os.path.exists(sock_path):\n"
            "    os.unlink(sock_path)\n"
            "server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)\n"
            "server.bind(sock_path)\n"
            "server.listen(5)\n"
            "server.settimeout(0.2)\n"
            "paused = False\n"
            "end = time.time() + 8\n"
            "while time.time() < end:\n"
            "    try:\n"
            "        conn, _ = server.accept()\n"
            "    except socket.timeout:\n"
            "        continue\n"
            "    data = conn.recv(4096).decode('utf-8')\n"
            "    reply = {'error': 'success', 'data': None}\n"
            "    if 'pause' in data and 'set_property' in data:\n"
            "        paused = 'true' in data\n"
            "        reply['data'] = paused\n"
            "    elif '\"pause\"' in data:\n"
            "        reply['data'] = paused\n"
            "    elif 'time-pos' in data:\n"
            "        reply['data'] = 16.5\n"
            "    elif 'duration' in data:\n"
            "        reply['data'] = 120\n"
            "    elif 'idle-active' in data:\n"
            "        reply['data'] = False\n"
            "    elif 'quit' in data:\n"
            "        conn.sendall((json.dumps(reply) + '\\n').encode())\n"
            "        conn.close()\n"
            "        break\n"
            "    conn.sendall((json.dumps(reply) + '\\n').encode())\n"
            "    conn.close()\n",
            encoding="utf-8",
        )
        mpv.chmod(0o755)
        args_path = self.home / "mpv-args.txt"
        self.env["PATH"] = str(fake_bin) + os.pathsep + self.env.get("PATH", "")
        self.env["PINEPODS_FAKE_MPV_ARGS"] = str(args_path)
        self.save()
        code, payload = self.run_helper(["play", "--episode-id", "11", "--youtube", "0"])
        self.assertEqual(code, 0, payload)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["player"]["title"], "Playable episode")
        self.assertNotIn(API_KEY, json.dumps(payload))
        recorded = args_path.read_text(encoding="utf-8")
        self.assertNotIn(API_KEY, recorded)
        self.assertIn("127.0.0.1", recorded)
        self.assertIn("--start=15.000", recorded)
        code, player = self.run_helper(["player"])
        self.assertEqual(code, 0)
        self.assertTrue(player["player"]["available"])
        self.assertNotIn(API_KEY, json.dumps(player))
        # stop fake mpv
        subprocess.run(["pkill", "-f", str(mpv)], check=False)

    def test_queue_next_and_open_episode(self):
        self.save()
        code, payload = self.run_helper(["queue-next", "--episode-id", "11", "--youtube", "0"])
        self.assertEqual(code, 0)
        self.assertTrue(payload["ok"])
        code, payload = self.run_helper(["open-episode", "--episode-id", "10", "--youtube", "1", "--print"])
        self.assertEqual(code, 0)
        self.assertEqual(payload["url"], self.base + "/episode?episode_id=10&youtube=true")
        self.assertNotIn(API_KEY, payload["url"])

    def test_notify_defaults_off(self):
        code, payload = self.run_helper(["status"])
        self.assertFalse(payload["notifyInbox"])
        code, payload = self.run_helper(["set-notify", "--enabled", "1"])
        self.assertEqual(code, 0)
        self.assertTrue(payload["notifyInbox"])
        mode = stat.S_IMODE((self.home / "config.json").stat().st_mode)
        self.assertEqual(mode, 0o600)


if __name__ == "__main__":
    unittest.main()
