# how often does a write call arrive as a real tool call vs leak into text
import json,sys,urllib.request
N=int(sys.argv[1]);url=sys.argv[2] if len(sys.argv)>2 else "http://127.0.0.1:1234/v1"
tool=[{"type":"function","function":{"name":"write","description":"Write a file","parameters":{"type":"object","properties":{"path":{"type":"string"},"content":{"type":"string"}},"required":["path","content"]}}}]
for stream in(False,True):
  for task in("Create hello.html, a minimal page that says hello.","Create count.html with a canvas and a JS for loop that draws 5 boxes when i < 5."):
    ok=leak=0;s=""
    for i in range(N):
        b={"model":(sys.argv[3] if len(sys.argv)>3 else "bench"),"messages":[{"role":"user","content":task+" Use the write tool."}],"tools":tool,"max_tokens":1500,"temperature":1.0,"top_p":.95,"top_k":20,"stream":stream}
        r=urllib.request.urlopen(urllib.request.Request(url+"/chat/completions",json.dumps(b).encode(),{"Content-Type":"application/json","Authorization":"Bearer local"}),timeout=300)
        txt="";tc=False
        if stream:
            for l in r:
                l=l.decode().strip()
                if l.startswith("data: {"):
                    for c in json.loads(l[6:]).get("choices",[]):
                        txt+=c["delta"].get("content") or "";tc|=bool(c["delta"].get("tool_calls"))
        else:
            m=json.load(r)["choices"][0]["message"];txt=m.get("content") or "";tc=bool(m.get("tool_calls"))
        ok+=tc;leak+=("<function=" in txt or "<tool_call" in txt)
        if not tc:s=txt[:160]
    print("stream" if stream else "sync",task[:14],f"parsed={ok}/{N} leaked={leak}/{N}",repr(s),flush=True)
