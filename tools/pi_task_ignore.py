#!/usr/bin/env python3
"""Reglas de .gitignore para pi-task: las fotos del árbol usan siempre las de antes de Pi.

  save  ROOT STATE                  copies every .gitignore to STATE/gi0 (list in STATE/gi0.list), and lists in STATE/git0
                                    the folders that have their own .git, and in STATE/gitids every .git with its device and inode
  check ROOT STATE TAMPERED REMOVED puts back the ones that changed or disappeared and prints their paths
  aside ROOT STATE ASIDE            moves the new ones to ASIDE (list in ASIDE.list)
  back  ROOT ASIDE                  puts them back
  links                             stdin "git ls-files -s -z" -> stdout submodule paths
  new   ASIDE                       stdin "git ls-files -s -z" -> stdout ASIDE.list without paths inside submodules
  minus FILE_A FILE_B               paths in A that are not in B
  gits  ROOT STATE                  stdout the folders (never ROOT) with a .git that was not there before Pi
  ungit ROOT STATE DIRS REMOVED     moves the .git of each folder in the file DIRS to REMOVED and prints their paths, one per line
  displaced ROOT STATE              prints the .git entries from before Pi (STATE/gitids) that are not in their place, and where they are
  spare ROOT STATE                  stdin paths -> stdout those that are not part of a displaced repository of the user
  clear ROOT STATE REMOVED [LIST]   stdin "git ls-tree -r -z" -> stdout its paths, after moving to REMOVED the folders, files and links
                                    that are now in the place of one of them or of its parent folders (list for people in STATE/moved).
                                    It also copies to REMOVED the files and links whose content is not the one in the tree, only those in
                                    the file LIST if given (pairs of path and copy in STATE/saved). If something cannot be copied, it fails
  saved ROOT STATE                  ends STATE/saved: deletes the copies equal to what is now in their place, prints the others, one per line
Path lists are separated by NUL. STATE/ignored has the folders ignored before Pi: git never enters them,
so their .gitignore files do not matter. Never runs git.
"""
import filecmp, hashlib, os, shutil, stat, sys

NAME = ".gitignore"


def read_list(path):
    with open(path, "rb") as f:
        return [os.fsdecode(x) for x in f.read().split(b"\0") if x]


def write_list(f, paths):
    f.write(b"".join(os.fsencode(p) + b"\0" for p in paths))


def walk(root, state):
    """{path with the normal name: real path}. On a case-insensitive disk git also reads .GITIGNORE."""
    ignored = set(p.rstrip("/") for p in read_list(os.path.join(state, "ignored")) if p.endswith("/"))
    res = {}

    def fail(e):
        raise e
    for d, dirs, files in os.walk(root, onerror=fail):
        rd = os.path.relpath(d, root)
        rd = "" if rd == "." else rd
        dirs[:] = [x for x in dirs if x != ".git" and os.path.join(rd, x) not in ignored]
        for x in files:
            if x.lower() == NAME:
                res[os.path.join(rd, NAME)] = os.path.join(rd, x)
    return res


def entries(root, enter_git=True):
    """(path, DirEntry) of the whole tree, ignored folders included, except ROOT's own .git. Skips what it cannot read."""
    todo = [""]
    while todo:
        d = todo.pop()
        try:
            with os.scandir(os.path.join(root, d)) as it:
                found = list(it)
        except OSError:
            continue
        for e in found:
            is_git = e.name.lower() == ".git"
            if is_git and not d:
                continue
            rel = os.path.join(d, e.name)
            yield rel, e
            if e.is_dir(follow_symlinks=False) and (enter_git or not is_git):
                todo.append(rel)


def file_id(path):
    st = os.lstat(path)
    return "%d:%d" % (st.st_dev, st.st_ino)


def read_ids(state):
    """{"device:inode": path} of every .git from before Pi. They keep it when they, or a folder above, are renamed."""
    parts = [x.split(":", 2) for x in read_list(os.path.join(state, "gitids"))]
    return {dev + ":" + ino: rel for dev, ino, rel in parts}


def save_ids(root, state):
    with open(os.path.join(state, "gitids"), "wb") as f:
        write_list(f, [file_id(os.path.join(root, rel)) + ":" + rel
                       for rel, e in entries(root, enter_git=False) if e.name.lower() == ".git"])


def displaced(root, state):
    """[(old path, where it is now or None)] for the .git entries from before Pi that are not in their place."""
    names = {}

    def in_place(rel, fid):  # with the exact name: a case-insensitive disk also opens "old" when it is called "Old"
        d = ""
        for part in rel.split("/"):
            if d not in names:
                try:
                    names[d] = set(os.listdir(os.path.join(root, d)))
                except OSError:
                    names[d] = set()
            if part not in names[d]:
                return False
            d = os.path.join(d, part)
        p = os.path.join(root, rel)
        return file_id(p) == fid or not os.path.isdir(p)  # git itself may rewrite a .git that is a file
    missing = {fid: rel for fid, rel in read_ids(state).items() if not in_place(rel, fid)}
    if not missing:
        return []
    where, inodes = {}, set(int(fid.split(":")[1]) for fid in missing)
    for rel, e in entries(root):
        if e.inode() in inodes:
            fid = file_id(os.path.join(root, rel))
            if fid in missing:
                where.setdefault(fid, rel)
    return sorted((rel, where.get(fid)) for fid, rel in missing.items())


def print_displaced(root, state):
    for old, new in displaced(root, state):
        line = "%s → %s" % (old, new) if new else "%s (ya no está: borrado, sustituido o sacado del proyecto)" % old
        sys.stdout.buffer.write((ascii(line) if "\n" in line else line).encode("utf-8", "surrogateescape") + b"\n")


def in_displaced(root, state):
    """Function that tells whether a path is part of a displaced repository of the user, in its old place or in the new one, or holds one."""
    keep = set()
    for old, new in displaced(root, state):
        if new or not os.path.lexists(os.path.join(root, old)):
            keep.add(os.path.dirname(old))
        if new:
            keep.add(new)
            if os.path.basename(new).lower() == ".git":
                keep.add(os.path.dirname(new))
    return lambda p: any(p == k or p.startswith(k + "/") or k.startswith(p + "/") for k in keep)


def spare(root, state):
    """restore must not separate the files of a repository of the user from its .git."""
    skip = in_displaced(root, state)
    paths = [os.fsdecode(x) for x in sys.stdin.buffer.read().split(b"\0") if x]
    write_list(sys.stdout.buffer, [p for p in paths if not skip(p)])


def nested_gits(root, state, known=(), ids=()):
    """{folder: name of its .git}, without ROOT. It does not enter ignored folders or the ones in known: git does not either.
    The .git entries in ids (device and inode) are left out, and so is what is inside their folder."""
    ignored = set(p.rstrip("/") for p in read_list(os.path.join(state, "ignored")) if p.endswith("/"))
    res = {}

    def fail(e):
        raise e
    for d, dirs, files in os.walk(root, onerror=fail):
        rd = os.path.relpath(d, root)
        rd = "" if rd == "." else rd
        if rd:
            git = [x for x in dirs + files if x.lower() == ".git"]  # a folder, a file or a link; a case-insensitive disk also has .GIT
            if git and ids and file_id(os.path.join(d, git[0])) in ids:
                dirs[:] = []
            elif git:
                res[rd] = git[0]
        dirs[:] = [x for x in dirs if x.lower() != ".git" and os.path.join(rd, x) not in ignored and os.path.join(rd, x) not in known]
    return res


def gits(root, state):
    known = set(read_list(os.path.join(state, "git0")))
    # "./": a folder whose name starts with ":" is not special syntax for git
    write_list(sys.stdout.buffer, ["./" + d for d in sorted(nested_gits(root, state, known, read_ids(state)))])


def ungit(root, state, dirs, removed):
    dirs = read_list(dirs)
    users = [new for _, new in displaced(root, state) if new] if dirs else []
    for d in map(os.path.normpath, dirs):
        for x in os.listdir(os.path.join(root, d)):
            # not if Pi put a repository of the user inside the new .git
            if x.lower() == ".git" and not any(u.startswith(os.path.join(d, x) + "/") for u in users):
                move_out(root, os.path.join(d, x), removed)
                print(ascii(os.path.join(d, x))[1:-1] if "\n" in d else os.path.join(d, x))


def copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if os.path.islink(src):
        os.symlink(os.readlink(src), dst)
    else:
        shutil.copy2(src, dst)


def same(a, b):
    if os.path.islink(a) or os.path.islink(b):
        return os.path.islink(a) and os.path.islink(b) and os.readlink(a) == os.readlink(b)
    return os.path.isfile(a) and os.path.isfile(b) and filecmp.cmp(a, b, shallow=False)


def new_place(rel, dest):
    dst, n = os.path.join(dest, rel), 1
    while os.path.lexists(dst):
        dst = os.path.join(dest, rel) + ".%d" % n
        n += 1
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    return dst


def move_out(root, rel, dest):
    dst = new_place(rel, dest)
    shutil.move(os.path.join(root, rel), dst)
    return dst


def clear_way(root, rel, removed):
    """Before Pi every parent of rel was a real folder: moves out the file or link that is now in its place. Returns its path and the new one."""
    parts = rel.split("/")[:-1]
    for i in range(1, len(parts) + 1):
        p = "/".join(parts[:i])
        full = os.path.join(root, p)
        if os.path.lexists(full) and (os.path.islink(full) or not os.path.isdir(full)):
            return p, move_out(root, p, removed)


def is_blob(path, mode, oid):
    """Whether the file or link is, byte by byte, that entry of a git tree. Without git, so that no filter can hide a difference."""
    st = os.lstat(path)
    if stat.S_ISLNK(st.st_mode):
        now, data = "120000", os.fsencode(os.readlink(path))
    elif stat.S_ISREG(st.st_mode):
        now = "100755" if st.st_mode & 0o100 else "100644"
        if now == mode:
            with open(path, "rb") as f:
                data = f.read()
    else:
        return False
    return now == mode and (hashlib.sha1 if len(oid) == 40 else hashlib.sha256)(b"blob %d\0" % len(data) + data).hexdigest() == oid


def copy_out(root, rel, removed):
    """Copies a file or link, and returns the path of the copy. What cannot be read, or is not a file, is moved."""
    src = os.path.join(root, rel)
    if not os.path.islink(src) and not (os.path.isfile(src) and os.access(src, os.R_OK)):
        return move_out(root, rel, removed)
    dst = new_place(rel, removed)
    try:
        copy(src, dst)
    except BaseException:
        if os.path.lexists(dst):
            os.remove(dst)
        raise
    return dst


def saved(root, state):
    lst = os.path.join(state, "saved")
    if not os.path.exists(lst):
        return
    pairs = read_list(lst)
    for rel, dst in zip(pairs[::2], pairs[1::2]):
        p = os.path.join(root, rel)
        if os.path.lexists(p) and os.access(dst, os.R_OK) and same(p, dst) and (os.path.islink(p) or not (os.stat(p).st_mode ^ os.stat(dst).st_mode) & 0o100):
            os.remove(dst)
            continue
        line = "  %s → %s" % (rel, dst)
        sys.stdout.buffer.write((ascii(line) if "\n" in line else line).encode("utf-8", "surrogateescape") + b"\n")
    os.remove(lst)


def clear(root, state, removed, only=None):
    skip = in_displaced(root, state) if os.path.exists(os.path.join(state, "gitids")) else lambda p: False
    only = only and set(read_list(only))
    lst = os.path.join(state, "saved")  # a path already there has its copy, and what it has now was written by the previous round
    done = set(read_list(lst)[::2]) if os.path.exists(lst) else set()
    res, moved, copies = [], open(os.path.join(state, "moved"), "a", encoding="utf-8", errors="surrogateescape"), open(lst, "ab", buffering=0)
    for e in sys.stdin.buffer.read().split(b"\0"):
        if not e or e.startswith(b"160000 "):
            continue
        info, rel = e.split(b"\t", 1)
        mode, _, oid = info.decode().split()
        rel = os.fsdecode(rel)
        if skip(rel):
            continue
        out = [clear_way(root, rel, removed)]
        p = os.path.join(root, rel)
        if os.path.isdir(p) and not os.path.islink(p):
            out.append((rel, move_out(root, rel, removed)))
        for m in filter(None, out):
            print("  %s → %s" % m, file=moved, flush=True)
        if os.path.lexists(p) and rel not in done and (only is None or rel in only):
            if not (os.access(p, os.R_OK) or os.path.islink(p)) or not is_blob(p, mode, oid):
                write_list(copies, [rel, copy_out(root, rel, removed)])
        res.append(rel)
    write_list(sys.stdout.buffer, res)


def save(root, state):
    store = os.path.join(state, "gi0")
    found = walk(root, state)
    for real in found.values():
        copy(os.path.join(root, real), os.path.join(store, real))
    with open(store + ".list", "wb") as f:
        write_list(f, found.values())
    with open(os.path.join(state, "git0"), "wb") as f:
        write_list(f, nested_gits(root, state))
    save_ids(root, state)


def check(root, state, tampered, removed):
    store = os.path.join(state, "gi0")
    changed = []
    skip = in_displaced(root, state)
    for rel in read_list(store + ".list"):
        if skip(rel):  # it went with its repository: a new copy would only get in the way of putting that back
            continue
        clear_way(root, rel, removed)
        p, s = os.path.join(root, rel), os.path.join(store, rel)
        if os.path.lexists(p) and same(p, s):
            continue
        if os.path.lexists(p):
            move_out(root, rel, tampered)
        copy(s, p)
        changed.append(rel)
    print(" ".join(changed))


def aside(root, state, dest):
    known = set(os.path.join(os.path.dirname(p), NAME) for p in read_list(os.path.join(state, "gi0.list")))
    new = [real for norm, real in sorted(walk(root, state).items()) if norm not in known]
    if not new:
        return
    with open(dest + ".list", "wb") as f:  # first the list: "back" works even if this stops half way
        write_list(f, new)
    for rel in new:
        move_out(root, rel, dest)


def back(root, dest):
    lst = dest + ".list"
    if not os.path.exists(lst):
        return
    for rel in read_list(lst):
        src = os.path.join(dest, rel)
        if os.path.lexists(src):
            shutil.move(src, os.path.join(root, rel))
    if os.path.isdir(dest):
        for d, _, _ in os.walk(dest, topdown=False):
            os.rmdir(d)  # only empty folders are left
    os.remove(lst)


def links():
    entries = [e.split(b"\t", 1) for e in sys.stdin.buffer.read().split(b"\0") if e]
    return [os.fsdecode(e[1]) for e in entries if e[0].startswith(b"160000 ")]


def main():
    mode, a = sys.argv[1], sys.argv[2:]
    if mode == "links":
        write_list(sys.stdout.buffer, links())
    elif mode == "new":
        subs = tuple(p + "/" for p in links())
        write_list(sys.stdout.buffer, [p for p in read_list(a[0] + ".list") if not p.startswith(subs)])
    elif mode == "minus":
        drop = set(read_list(a[1]))
        write_list(sys.stdout.buffer, [p for p in read_list(a[0]) if p not in drop])
    else:
        {"save": save, "check": check, "aside": aside, "back": back, "gits": gits, "ungit": ungit,
         "displaced": print_displaced, "spare": spare, "clear": clear, "saved": saved}[mode](*a)


if __name__ == "__main__":
    try:
        main()
    except OSError as e:
        sys.exit("%s: %s" % (e.strerror, e.filename))
