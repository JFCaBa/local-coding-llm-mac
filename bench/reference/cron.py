import re
from datetime import datetime,timedelta
M={k:i+1 for i,k in enumerate("JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC".split())};W={k:i for i,k in enumerate("SUN MON TUE WED THU FRI SAT".split())}
def f(s,lo,hi,N={}):
    o=set()
    def v(x):
        x=x.upper()
        if x in N:return N[x]
        if not re.fullmatch("[0-9]+",x) or not lo<=int(x)<=hi:raise ValueError(x)
        return int(x)
    for e in s.split(","):
        b,_,p=e.partition("/")
        if _ and (not re.fullmatch("[0-9]+",p) or int(p)<1):raise ValueError(e)
        if b=="*":a,z=lo,hi
        elif "-" in b:a,z=map(v,b.split("-",1))
        else:a=v(b);z=hi if _ else a
        if a>z:raise ValueError(e)
        o|=set(range(a,z+1,int(p or 1)))
    return o
def next_run(expr,after):
    p=expr.split()
    if len(p)!=5:raise ValueError(expr)
    mi,h,d,m,w=f(p[0],0,59),f(p[1],0,23),f(p[2],1,31),f(p[3],1,12,M),{x%7 for x in f(p[4],0,7,W)}
    t=after.replace(second=0,microsecond=0)+timedelta(minutes=1);day=t.replace(hour=0,minute=0);OR=p[2][0]!="*" and p[4][0]!="*"
    for _ in range(366*41):
        if day.month in m:
            a,b=day.day in d,(day.weekday()+1)%7 in w
            if (a or b) if OR else (a and b):
                for H in sorted(h):
                    for I in sorted(mi):
                        c=day.replace(hour=H,minute=I)
                        if c>=t:return c
        day+=timedelta(1)
    raise ValueError("never")
