import importlib.util, pathlib, time, csv,itertools
p=pathlib.Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("winqa",p/"window-final.py")
q=importlib.util.module_from_spec(spec);spec.loader.exec_module(q)
trace=pathlib.Path("tmp/kuda-recovery.csv")
proc=q.start(["--trace",str(trace),"--seconds","34"])
try:
 hwnd,thread=q.wait(proc)
 pt=q.w.POINT();q.u.GetCursorPos(q.c.byref(pt))
 screen=q.u.GetSystemMetrics(0)
 x=20 if pt.x>screen//2 else max(20,screen-780)
 assert q.u.SetWindowPos(hwnd,q.c.c_void_p(-1),x,30,740,500,0x10)
 time.sleep(.5)
 r=q.w.RECT();assert q.u.GetClientRect(hwnd,q.c.byref(r))
 w,h=r.right,r.bottom;scale=min(w/3840,h/2400)
 cx=round((w-3840*scale)/2+2050*scale);cy=round((h-2400*scale)/2+1090*scale)
 assert q.u.PostMessageW(hwnd,512,0,cx+(cy<<16))
 time.sleep(18.0)
 assert proc.poll() is None
 q.nocapture(thread)
finally:q.stop(proc)
assert proc.returncode==0
rows=list(csv.DictReader(trace.read_text().splitlines()[1:]))
phases=[k for k,g in itertools.groupby(r['phase'] for r in rows)]
print("Recovery phases:",phases,"pauses:",rows[-1]["pauses"] if rows else "none")
expected=["Idle","Charge","Wind","Crush","Hold","Release","Reassemble","Recovery","Idle"]
assert phases==expected,(phases, "If a foreground app covers the preview, the intended pause will interrupt the trace.")
assert all(int(b["frames"])==int(a["frames"])+1 for a,b in zip(rows,rows[1:]))
assert rows[-1]["trail"]=="0" and rows[-1]["nova"]=="-1"
print("PASS: complete native hover, implosion, 85 ms hold, release, reassembly, idle recovery; no mouse capture.")
