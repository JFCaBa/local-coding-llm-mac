# python3 tests/bench_procs.py — after a time limit, nothing started from the run folder may stay alive
import os,sys,tempfile,time,subprocess as sp
sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","bench"))
import procs
# parent -> child in the same group, and a grandchild in its own group (what swift test does with xctest)
PARENT="""import subprocess,sys,time
subprocess.Popen([sys.executable,"-c","import time;time.sleep(60)","SAME"])
for p in ("/.build/test.xctest","/my app/pkg/.build/test.xctest"):  # run.py also takes a Package.swift up to two folders down
    subprocess.Popen([sys.executable,"-c","import time;time.sleep(60)",sys.argv[1]+p],start_new_session=True)
time.sleep(60)"""
def alive(mark): return [l for l in sp.run(["ps","-wwAo","pid=,command="],capture_output=True,text=True).stdout.splitlines() if mark in l]
def check(cond,msg):
    if not cond: sys.exit("FALLA: "+msg)
with tempfile.TemporaryDirectory() as d, tempfile.TemporaryDirectory() as other:
    d=os.path.realpath(d)
    bystander=sp.Popen([sys.executable,"-c","import time;time.sleep(60)",os.path.realpath(other)+"/.build/x"])
    try:
        x=procs.run([sys.executable,"-c",PARENT.replace('"SAME"',repr(d+"-same")),d],d,2,stdout=sp.DEVNULL)
        time.sleep(0.5)
        check(x=="timeout","no avisa del corte: %r"%x)
        check(not alive(d+"/.build/"),"queda vivo el proceso con grupo propio")
        check(not alive(d+"/my app/pkg/.build/"),"queda vivo el de un paquete en subcarpeta")
        check(not alive(d+"-same"),"queda vivo el hijo del mismo grupo")
        check(bystander.poll() is None,"ha matado un proceso de otra carpeta")
        check(procs.run(["true"],d,5,stdout=sp.DEVNULL)==0,"no devuelve el codigo de salida")
    finally:
        bystander.kill();sp.run(["pkill","-9","-f",d])
print("OK")
