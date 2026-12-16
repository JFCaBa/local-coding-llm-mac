import json,sys,os,time,urllib.request,random,glob
url,model,label=sys.argv[1:4]; effort=sys.argv[4] if len(sys.argv)>4 else None
src="".join(open(f,errors="ignore").read() for f in sorted(glob.glob(os.path.dirname(os.path.abspath(__file__))+"/../omlx-venv/lib/python3*/site-packages/mlx_lm/*.py")))
def run(n,maxt,seed,msgs=None):
    r=random.Random(seed); o=r.randrange(0,60000)
    msgs=msgs or [{"role":"user","content":f"[{seed}-{time.time()}]\n{src[o:o+n]}\n\nWrite a Python LRU cache class with tests."}]
    b={"model":model,"messages":msgs,"stream":True,"stream_options":{"include_usage":True},"max_tokens":maxt,"temperature":1.0,"top_p":.95,"top_k":20}
    if effort: b["chat_template_kwargs"]={"reasoning_effort":effort}
    t=time.time(); first=None; u={}; txt=""; th=""
    q=urllib.request.Request(url+"/chat/completions",json.dumps(b).encode(),{"Content-Type":"application/json","Authorization":"Bearer local"})
    for l in urllib.request.urlopen(q,timeout=900):
        l=l.decode().strip()
        if not l.startswith("data: ") or l=="data: [DONE]": continue
        d=json.loads(l[6:]); u=d.get("usage") or u
        if d.get("error"): print(d["error"])
        for c in d.get("choices",[]):
            x=c["delta"]; a=x.get("content") or ""; e=x.get("reasoning_content") or x.get("reasoning") or ""
            if (a or e) and first is None: first=time.time()
            txt+=a; th+=e
    end=time.time()
    if first is None: sys.exit(f"{label}: no answer from the server")
    p=u.get("prompt_tokens",0); g=u.get("completion_tokens",0)
    print(f"{label:22} prompt={p:6} ttft={first-t:6.1f}s prefill={p/(first-t):6.0f} tok/s  gen={g:5} decode={(g-1)/(end-first):5.1f} tok/s thinking_chars={len(th)}",flush=True)
    return msgs,txt
run(200,40,0)
run(20000,300,1)
m,t=run(45000,300,2)
run(0,100,3,m+[{"role":"assistant","content":t or "ok"},{"role":"user","content":"Now add a TTL."}])
