# long-context check: prompt sizes (thousands of tokens, or pass your own) up to the 68k limit, then a second turn on the cached prefix
import json,os,sys,time,urllib.request,glob
src="".join(open(f,errors="ignore").read() for f in sorted(glob.glob(os.path.dirname(os.path.abspath(__file__))+"/../omlx-venv/lib/python3*/site-packages/mlx_lm/**/*.py",recursive=True)))
def ask(msgs,m):
    b={"model":"Qwen4-35B-A3B-oQ2.5h","messages":msgs,"stream":True,"stream_options":{"include_usage":True},"max_tokens":m,"temperature":.6,"top_p":.95,"top_k":20,"chat_template_kwargs":{"reasoning_effort":"low"}}
    t=time.time();first=None;u={};x="";err=None
    q=urllib.request.Request("http://127.0.0.1:8000/v1/chat/completions",json.dumps(b).encode(),{"Content-Type":"application/json","Authorization":"Bearer local"})
    try:
        for l in urllib.request.urlopen(q,timeout=900):
            l=l.decode().strip()
            if not l.startswith("data: ") or l=="data: [DONE]":continue
            d=json.loads(l[6:]);u=d.get("usage") or u;err=d.get("error") or err
            for c in d.get("choices",[]):
                a=(c["delta"].get("content") or "")
                if a or c["delta"].get("reasoning_content"): first=first or time.time()
                x+=a
    except Exception as e: err=repr(e)+(e.read().decode()[:300] if hasattr(e,"read") else "")
    e=time.time();g=u.get("completion_tokens",0)
    print(f"prompt={u.get('prompt_tokens')} ttft={(first or e)-t:.1f}s gen={g} decode={g/(e-(first or t)):.1f} err={err}",flush=True);return x
for k in map(int,sys.argv[1:] or (20,32,40,50,60,66)):
    s=src[k*1000:k*1000+int(k*1000*3.9)]
    m=[{"role":"user","content":f"[{time.time()}]\nThe secret word is ZAFIRO{k}.\n{s}\n\nFirst write the secret word. Then write a Python LRU cache class with unit tests."}]
    a=ask(m,2000);print("  recall","ok" if f"ZAFIRO{k}" in a else "FAIL")
    ask(m+[{"role":"assistant","content":a or "ok"},{"role":"user","content":"Now add a TTL to the class."}],1000)
