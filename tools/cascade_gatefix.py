# Cascade-3 (botdev MLX): oMLX 0.8.6rc2 cannot load its 8-bit MoE routers. Writes a copy with them dequantized. Run from the repo root with omlx-venv/bin/python
import json,os,shutil,glob,mlx.core as mx
S='models/Cascade-3-30B-A3B-MLX-24GB';D=S+'-gatefix';os.makedirs(D,exist_ok=True)
c=json.load(open(S+'/config.json'))
gates=[k for k in c['quantization'] if k.endswith('.mixer.gate')]
for key in ('quantization','quantization_config'):
    if key in c:
        for g in gates: c[key].pop(g,None)
for f in os.listdir(S):
    if os.path.isfile(f'{S}/{f}') and not f.endswith('.safetensors') and f!='SHA256SUMS': shutil.copy(f'{S}/{f}',D)
json.dump(c,open(D+'/config.json','w'),indent=2)
idx=json.load(open(S+'/model.safetensors.index.json'));n=0
for p in sorted(glob.glob(S+'/*.safetensors')):
    w=mx.load(p)
    for g in gates:
        if g+'.scales' in w:
            x=mx.dequantize(w[g+'.weight'],w.pop(g+'.scales'),w.pop(g+'.biases'),64,8).astype(mx.bfloat16)
            assert x.shape==(128,c['hidden_size']),x.shape
            w[g+'.weight']=x;n+=1
            for s in ('.scales','.biases'): idx['weight_map'].pop(g+s)
    mx.eval(w);mx.save_safetensors(f'{D}/{os.path.basename(p)}',w,metadata={'format':'mlx'});del w;mx.clear_cache()
assert n==len(gates),(n,len(gates))
json.dump(idx,open(D+'/model.safetensors.index.json','w'),indent=1)
print('gates',n,'of',len(gates))
