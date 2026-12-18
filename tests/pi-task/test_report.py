import json, os, subprocess, sys, tempfile, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
SCRIPT = os.path.join(ROOT, "tools", "pi_task_report.py")


def msg(out, stop="stop"):
    return json.dumps({"type": "message", "message": {"role": "assistant", "stopReason": stop,
                       "usage": {"input": 5, "output": out, "cacheRead": 1}}}) + "\n"


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.dir = self.d.name
        self.addCleanup(self.d.cleanup)

    def sess(self, text):
        os.makedirs(os.path.join(self.dir, "session"), exist_ok=True)
        with open(os.path.join(self.dir, "session", "a.jsonl"), "w") as f:
            f.write(text)

    def run_cli(self, status="FAIL", note=None, check_lines=0, diffstat_lines=0):
        cl = os.path.join(self.dir, "c.log")
        with open(cl, "w") as f:
            f.write("".join("check%d\n" % i for i in range(check_lines)))
        ds = os.path.join(self.dir, "ds.txt")
        with open(ds, "w") as f:
            f.write("".join("file%d | 1 +\n" % i for i in range(diffstat_lines)))
        out = os.path.join(self.dir, "report.md")
        cmd = [sys.executable, SCRIPT, "--status", status, "--keep", self.dir,
               "--check-log", cl, "--diffstat", ds, "--out", out]
        if note is not None:
            cmd += ["--note", note]
        p = subprocess.run(cmd, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(out) as f:
            body = f.read()
        self.assertEqual(p.stdout.strip(), body.strip())
        return body

    def test_stats_last_stop_length(self):
        import pi_task_report as r
        self.sess(msg(100, "stop") + msg(200, "length"))
        self.assertEqual(r.session_stats(os.path.join(self.dir, "session")),
                         {"turns": 2, "out_tokens": 300, "last_stop": "length"})

    def test_ignores_bad_lines(self):
        import pi_task_report as r
        self.sess("not json\n" + json.dumps({"type": "other"}) + "\n" + msg(7))
        s = r.session_stats(os.path.join(self.dir, "session"))
        self.assertEqual((s["turns"], s["out_tokens"]), (1, 7))

    def test_no_session(self):
        import pi_task_report as r
        self.assertEqual(r.session_stats(os.path.join(self.dir, "nope")),
                         {"turns": 0, "out_tokens": 0, "last_stop": "none"})

    def test_attempts(self):
        import pi_task_report as r
        self.assertEqual(r.attempts(self.dir), [])
        with open(os.path.join(self.dir, "attempts.tsv"), "w") as f:
            f.write("1\t0\t1\n2\t0\t0\n")
        self.assertEqual(r.attempts(self.dir), [(1, 0, 1), (2, 0, 0)])

    def test_report_format(self):
        self.sess(msg(10))
        with open(os.path.join(self.dir, "attempts.tsv"), "w") as f:
            f.write("1\t0\t1\n")
        body = self.run_cli(note="x", check_lines=50)
        lines = body.splitlines()
        self.assertEqual(lines[0], "# pi-task: FAIL")
        self.assertEqual(lines[1], "intentos: 1 · turnos de Pi: 1 · tokens de salida: 10 · última parada: stop")
        self.assertIn("nota: x", lines)
        self.assertIn("check49", body)
        self.assertIn("check30", body)
        self.assertNotIn("check29\n", body)

    def test_truncation(self):
        body = self.run_cli(note="n" * 1000, diffstat_lines=100)
        self.assertIn("…(recortado)", body)
        self.assertNotIn("n" * 301, body)
        self.assertIn("file29 |", body)
        self.assertNotIn("file30 |", body)

    def test_empty_diffstat(self):
        self.assertIn("## Cambios\nninguno", self.run_cli(status="CHECK_BROKEN"))

    def test_only_existing_paths(self):
        open(os.path.join(self.dir, "failed.patch"), "w").close()
        body = self.run_cli()
        self.assertIn("failed.patch", body)
        self.assertNotIn("diff.patch", body)
        self.assertNotIn("pi.log", body)
        self.assertNotIn("session:", body)


if __name__ == "__main__":
    unittest.main()
