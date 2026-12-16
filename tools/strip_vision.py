# builds a text-only copy of an MLX model folder: shards with vision tensors are rewritten without them, the rest are hard links
import json,os,struct,sys
src,dst=sys.argv[1:3]; os.makedirs(dst); V="vision_tower."
idx=json.load(open(f"{src}/model.safetensors.index.json")); wm=idx["weight_map"]; hit={f for k,f in wm.items() if k.startswith(V)}
cut=0
for f in os.listdir(src):
    p=f"{src}/{f}"
    if not os.path.isfile(p) or f=="model.safetensors.index.json": continue
    if f not in hit: os.link(p,f"{dst}/{f}"); continue
    with open(p,"rb") as i, open(f"{dst}/{f}","wb") as o:
        n=struct.unpack("<Q",i.read(8))[0]; h=json.loads(i.read(n)); base=8+n; new={}; pos=0; keep=[]
        for k,v in sorted(((k,v) for k,v in h.items() if k!="__metadata__"),key=lambda x:x[1]["data_offsets"][0]):
            a,b=v["data_offsets"]
            if k.startswith(V): cut+=b-a; continue
            new[k]={**v,"data_offsets":[pos,pos+b-a]}; keep.append((a,b)); pos+=b-a
        if "__metadata__" in h: new["__metadata__"]=h["__metadata__"]
        j=json.dumps(new,separators=(",",":")).encode(); j+=b" "*(-len(j)%8)
        o.write(struct.pack("<Q",len(j))+j)
        for a,b in keep:
            i.seek(base+a); left=b-a
            while left: d=i.read(min(left,1<<24)); o.write(d); left-=len(d)
idx["weight_map"]={k:f for k,f in wm.items() if not k.startswith(V)}
if "total_size" in idx.get("metadata",{}): idx["metadata"]["total_size"]-=cut
json.dump(idx,open(f"{dst}/model.safetensors.index.json","w")); print("removed",round(cut/1e9,2),"GB")
