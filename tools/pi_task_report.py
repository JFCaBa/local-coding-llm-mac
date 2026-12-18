#!/usr/bin/env python3
"""Informe corto de pi-task: escribe report.md y lo imprime."""
import argparse, glob, json, os

CUT = "…(recortado)"


def session_stats(session_dir):
    turns = out = 0
    last = "none"
    files = glob.glob(os.path.join(session_dir, "*.jsonl"))
    files.sort(key=lambda p: os.path.getmtime(p))
    for p in files:
        try:
            fh = open(p, encoding="utf-8", errors="replace")
        except OSError:
            continue
        with fh:
            for line in fh:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(d, dict) or d.get("type") != "message":
                    continue
                m = d.get("message")
                if not isinstance(m, dict) or m.get("role") != "assistant":
                    continue
                u = m.get("usage") or {}
                turns += 1
                out += u.get("output", 0) or 0
                last = m.get("stopReason") or "none"
    return {"turns": turns, "out_tokens": out, "last_stop": last}


def attempts(keep_dir):
    res = []
    try:
        fh = open(os.path.join(keep_dir, "attempts.tsv"), encoding="utf-8")
    except OSError:
        return res
    with fh:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            try:
                res.append((int(parts[0]), int(parts[1]), int(parts[2])))
            except ValueError:
                continue
    return res


def read_lines(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().splitlines()
    except (OSError, TypeError):
        return []


def clip(s, n):
    return s if len(s) <= n else s[:n] + CUT


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--status", required=True)
    ap.add_argument("--keep", required=True)
    ap.add_argument("--check-log")
    ap.add_argument("--diffstat")
    ap.add_argument("--out", required=True)
    ap.add_argument("--note", action="append", default=[])
    a = ap.parse_args()

    st = session_stats(os.path.join(a.keep, "session"))
    out = ["# pi-task: %s" % a.status,
           "intentos: %d · turnos de Pi: %d · tokens de salida: %d · última parada: %s"
           % (len(attempts(a.keep)), st["turns"], st["out_tokens"], st["last_stop"])]
    for note in a.note:
        out.append("nota: " + clip(note, 300))
    out.append("## Cambios")
    ds = [l for l in read_lines(a.diffstat)]
    if not any(l.strip() for l in ds):
        out.append("ninguno")
    else:
        out.extend(ds[:30])
        if len(ds) > 30:
            out.append(CUT)
    out.append("## Última comprobación (últimas 20 líneas)")
    out.extend(clip(l, 200) for l in read_lines(a.check_log)[-20:])
    names = [("diff", "diff.patch"), ("intento fallido", "failed.patch"),
             ("sesión", "session"), ("registro", "pi.log")]
    paths = ["%s: %s" % (lbl, os.path.join(a.keep, n)) for lbl, n in names
             if os.path.exists(os.path.join(a.keep, n))]
    if paths:
        out.append("## Ficheros")
        out.append(" · ".join(paths))
    text = "\n".join(out) + "\n"
    with open(a.out, "w", encoding="utf-8") as f:
        f.write(text)
    print(text, end="")


if __name__ == "__main__":
    main()
