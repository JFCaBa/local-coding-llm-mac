# run a benchmark command and leave nothing alive behind it
import os,re,signal,subprocess as sp
def reap(d):  # swift test starts xctest in its own process group: find what was built in the run folder by its path
    built=re.compile(re.escape(os.path.realpath(d))+r"/(?:[^/]+/){0,2}\.build/")  # same depth as run.py looks for Package.swift
    for l in sp.run(["ps","-wwAo","pid=,command="],capture_output=True,text=True,errors="replace").stdout.splitlines():
        pid,_,cmd=l.strip().partition(" ")
        if built.search(cmd) and int(pid)!=os.getpid():
            try:os.kill(int(pid),signal.SIGKILL)
            except (ProcessLookupError,PermissionError):pass
def killgroup(p,s):
    try:os.killpg(p.pid,s)
    except (ProcessLookupError,PermissionError):pass
def run(cmd,d,limit,**kw):  # exit code, or "timeout"
    p=sp.Popen(cmd,cwd=d,stdin=sp.DEVNULL,start_new_session=True,**kw)
    try:return p.wait(limit)
    except sp.TimeoutExpired:return "timeout"
    finally:  # also on Ctrl+C
        try:
            if p.poll() is None:
                killgroup(p,signal.SIGTERM)  # lets pi-local unload the model
                try:p.wait(15)
                except sp.TimeoutExpired:pass
        finally:  # a second Ctrl+C must not skip this
            killgroup(p,signal.SIGKILL);p.wait();reap(d)
