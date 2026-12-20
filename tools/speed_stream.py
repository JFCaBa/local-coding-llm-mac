# speed_stream.py URL MODEL KEY FILE [reasoning_effort, default low; "-" leaves it out; "off" turns thinking off]: two streamed requests with ~4,800 tokens of input (the start of FILE) and 512 of output; prints read and write tokens/s. Same prompt for any OpenAI-compatible server
import json,sys,time,urllib.request as U
url,model,key,src=sys.argv[1:5];url=url.rstrip("/");eff=(sys.argv[5:6] or ["low"])[0]
code=open(src).read()
for run in (1,2):
    prompt=f"# run {run} {time.time()}\n"+code[:15000]+"\n\nWrite a detailed Python class implementing an LRU cache with TTL, with unit tests."
    body={"model":model,"messages":[{"role":"user","content":prompt}],"max_tokens":512,"temperature":0.6,"stream":True,
          "stream_options":{"include_usage":True}}
    if eff=="off": body["chat_template_kwargs"]={"enable_thinking":False}  # Basalt: max_tokens bounds only the answer, so no thinking = a fixed length
    elif eff!="-": body["chat_template_kwargs"]={"reasoning_effort":eff}
    t=time.time();first=last=None;u={};extra={}
    r=U.urlopen(U.Request(url+"/chat/completions",json.dumps(body).encode(),{"Content-Type":"application/json","Authorization":"Bearer "+key}),timeout=1800)
    for l in r:
        if not l.startswith(b"data: ") or b"[DONE]" in l: continue
        d=json.loads(l[6:])
        if d.get("usage"): u=d["usage"]
        if d.get("timings"): extra=d["timings"]
        c=(d.get("choices") or [{}])[0].get("delta",{})
        if c.get("content") or c.get("reasoning_content") or c.get("reasoning") or c.get("tool_calls"):
            last=time.time();first=first or last
    i,o=u.get("prompt_tokens"),u.get("completion_tokens")
    print(f"run {run}: entrada {i}, salida {o}, primer token {first-t:.1f}s, lectura {i/(first-t):.0f} tok/s, escritura {(o-1)/(last-first):.1f} tok/s",extra or "",flush=True)
