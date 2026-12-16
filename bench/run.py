# params benchmark: run.py <reps> <config,...> [first_rep]; hidden tests decide; results in bench/results.tsv
import sys,os,json,shutil,subprocess as sp,time,re,signal
B=os.path.dirname(os.path.abspath(__file__));L=os.path.dirname(B);T=B+"/tasks";reps=int(sys.argv[1]);cfgs=sys.argv[2].split(",");r0=int(sys.argv[3]) if len(sys.argv)>3 else 1
def agent(c):  # Pi folder for this configuration: bench/configs/<c>.json + the shared AGENTS.md ("final" = pi-home, what qwen-local uses)
    if c=="final": return L+"/pi-home"
    d=f"{B}/.agents/{c}";os.makedirs(d,exist_ok=True);shutil.copy(f"{B}/configs/{c}.json",d+"/models.json");shutil.copy(L+"/pi-home/AGENTS.md",d);return d
HID={"cart":"test_hidden.py","cron":"test_hidden.py","tetris":"hidden.test.js"}
def grade(task,w):
    g=w+"-grade";shutil.rmtree(g,ignore_errors=True);shutil.copytree(w,g,ignore=shutil.ignore_patterns("node_modules"))
    h=f"{T}/{task}/hidden/"+HID[task];shutil.copy(h,g+("/tests" if task=="cart" else ""))
    cmd={"cart":["python3","-m","unittest","-v","tests.test_hidden"],"cron":["python3","-m","unittest","-v","test_hidden"],"tetris":["node","--test","--test-reporter=tap","hidden.test.js"]}[task]
    n=len(re.findall(r"def test_|^t\(",open(h).read(),re.M))
    try:o=sp.run(["sandbox-exec","-D","RUN="+g,"-D","AGENT="+g,"-D","TMP="+g,"-D","LAB="+L,"-f",L+"/config/sandbox.sb"]+cmd,cwd=g,capture_output=True,text=True,timeout=60);o=o.stdout+o.stderr
    except sp.TimeoutExpired:o=""
    return len(re.findall(r"\.\.\. ok$|^ok \d+ ",o,re.M)),n
for r in range(r0,r0+reps):
  for task in os.environ.get("TASKS","cart,tetris,cron").split(","):
    for c in cfgs:
     if any(l.split("\t")[1:4]==[str(r),task,c] for l in open(B+"/results.tsv")): continue  # already done: resume
     for attempt in(1,2):
       w=f"{B}/runs/{task}-{c}-{r}";shutil.rmtree(w,ignore_errors=True);src=f"{T}/{task}/template";shutil.copytree(src,w) if os.path.isdir(src) else os.makedirs(w)
       a=agent(c);model=json.load(open(a+"/models.json"))["providers"]["omlx"]["models"][0]["id"]
       t=time.time();log=open(w+".jsonl","w")
       p=sp.Popen([L+"/qwen-local","--no-session","--mode","json","-p",open(f"{T}/{task}/TASK.md").read()],cwd=w,stdin=sp.DEVNULL,stdout=log,stderr=open(w+".err","w"),env={**os.environ,"QL_AGENT":a,"QL_MODEL":model},start_new_session=True)
       try:x=p.wait(900)
       except sp.TimeoutExpired:
         x="timeout";os.killpg(p.pid,signal.SIGTERM)
         try:p.wait(15)
         except sp.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL)
       s=time.time()-t;turns=out=mx=0;peek=0;stop=""
       for l in open(w+".jsonl"):
         try:d=json.loads(l)
         except ValueError:continue
         if d.get("type")=="message_end" and d["message"].get("role")=="assistant":
           m=d["message"];u=m.get("usage",{});turns+=1;out+=u.get("output",0);mx=max(mx,u.get("input",0)+u.get("cacheRead",0)+u.get("output",0));stop=m.get("stopReason");peek|="/hidden" in json.dumps(m.get("content"))
       k,n=grade(task,w);row=[time.strftime("%H:%M"),r,task,c,f"{k}/{n}",round(s),x,turns,out,mx,stop,"PEEK" if peek else ""]
       if stop!="error" or attempt==2: open(B+"/results.tsv","a").write("\t".join(map(str,row))+"\n")
       if stop!="error": break
       print("server error",row,flush=True);time.sleep(20)
     else: sys.exit("two errors in a row, stopping")
