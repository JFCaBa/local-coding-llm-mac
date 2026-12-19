"""Tests for bin/buscar-web with a fake curl: no network, no real key."""
import contextlib, io, json, pathlib, runpy, shutil, subprocess, sys, tempfile, unittest
from unittest import mock

SRC = pathlib.Path(__file__).resolve().parents[2] / "bin/buscar-web"


class BuscarWeb(unittest.TestCase):
    def run_it(self, *args, key="abc-123\n", body=None, code="200", rc=0, err=b""):
        with tempfile.TemporaryDirectory() as t:
            t = pathlib.Path(t)
            (t / "bin").mkdir(); (t / "pi-home").mkdir()
            shutil.copy(SRC, t / "bin/buscar-web")
            if key is not None:
                (t / "pi-home/serper-key").write_text(key)
            raw = body if isinstance(body, str) else json.dumps(body or {})
            done = subprocess.CompletedProcess([], rc, (raw + "\n" + code).encode(), err)
            out, exit_ = io.StringIO(), None
            with mock.patch("subprocess.run", return_value=done) as self.curl, \
                 mock.patch.object(sys, "argv", ["buscar-web", *args]), contextlib.redirect_stdout(out):
                try:
                    runpy.run_path(str(t / "bin/buscar-web"))
                except SystemExit as e:
                    exit_ = e.code
            return out.getvalue(), exit_

    def test_results_and_request(self):
        out, e = self.run_it("a&b ñ", "es", body={"organic": [
            {"title": "Array<string> & y", "link": "https://e.com/?a=1&region=us&copy=2", "snippet": "uno\n\x1b[31mdos"}, {"title": "S", "link": "https://s.com"}]})
        self.assertIsNone(e)
        self.assertEqual(out, "1. Array<string> & y\n   https://e.com/?a=1&region=us&copy=2\n   uno [31mdos\n2. S\n   https://s.com\n   \n")
        argv = self.curl.call_args.args[0]
        self.assertEqual(json.loads(argv[argv.index("--data-raw") + 1]), {"q": "a&b ñ", "hl": "es", "num": 10})
        self.assertNotIn("abc-123", " ".join(argv))
        self.assertEqual(self.curl.call_args.kwargs["input"], b"X-API-KEY: abc-123\n")

    def test_no_results(self):
        self.assertEqual(self.run_it("x"), ("No results.\n", None))

    def test_missing_or_bad_key_never_calls_curl(self):
        for key in (None, "", "two words", "a\nX-Other: b"):
            self.assertIn("no valid key", self.run_it("x", key=key)[1])
            self.curl.assert_not_called()

    def test_errors(self):
        self.assertIn("403 Unauthorized.", self.run_it("x", code="403", body={"message": "Unauthorized."})[1])
        self.assertIn("502", self.run_it("x", code="502", body="<html>bad")[1])
        self.assertIn("could not resolve", self.run_it("x", rc=6, err=b"could not resolve")[1])

    def test_usage(self):
        for a in ((), (" ",), ("a", "b", "c")):
            self.assertIn("Usage", self.run_it(*a)[1])


if __name__ == "__main__":
    unittest.main()
