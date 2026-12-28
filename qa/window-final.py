# Send only to the test application's own HWND. Never move the real cursor.
import ctypes as c,ctypes.wintypes as w,subprocess as sp,time,csv,pathlib,itertools
u=c.WinDLL('user32',use_last_error=True)
u.SetThreadDpiAwarenessContext(c.c_void_p(-4))
def api(name,res,*args):
 fn=getattr(u,name);fn.restype=res;fn.argtypes=args;return fn
h=w.HWND;ui=w.UINT
api('GetWindowThreadProcessId',w.DWORD,h,c.POINTER(w.DWORD))
api('GetClassNameW',c.c_int,h,w.LPWSTR,c.c_int)
api('IsWindowVisible',w.BOOL,h)
api('IsWindow',w.BOOL,h)
api('SetWindowPos',w.BOOL,h,h,c.c_int,c.c_int,c.c_int,c.c_int,ui)
api('GetCursorPos',w.BOOL,c.POINTER(w.POINT))
api('GetSystemMetrics',c.c_int,c.c_int)
api('PostMessageW',w.BOOL,h,ui,w.WPARAM,w.LPARAM)
api('GetClientRect',w.BOOL,h,c.POINTER(w.RECT))
api('ShowWindowAsync',w.BOOL,h,c.c_int)
class Info(c.Structure):
 _fields_=[('size',ui),('flags',ui),('active',h),('focus',h),('capture',h),('menu',h),('move',h),('caret',h),('rect',w.RECT)]
api('GetGUIThreadInfo',w.BOOL,w.DWORD,c.POINTER(Info))
def nocapture(t):
 info=Info();info.size=c.sizeof(info)
 c.set_last_error(0)
 if not u.GetGUIThreadInfo(t,c.byref(info)):
  raise RuntimeError('GetGUIThreadInfo(%s): %s'%(t,c.get_last_error()))
 assert not info.capture,info.capture
def find(pid):
 result=[]
 @c.WINFUNCTYPE(w.BOOL,h,w.LPARAM)
 def see(wnd,_):
  p=w.DWORD()
  thread=u.GetWindowThreadProcessId(wnd,c.byref(p))
  if p.value==pid:
   buf=c.create_unicode_buffer(128);u.GetClassNameW(wnd,buf,128)
   if buf.value=='EventHorizon.DX12':result.append((wnd,thread))
  return True
 u.EnumWindows(see,0)
 return result[0] if result else None
def start(args):
 si=sp.STARTUPINFO();si.dwFlags|=sp.STARTF_USESHOWWINDOW;si.wShowWindow=4
 return sp.Popen([r'target\release\EventHorizon.exe',*args],startupinfo=si)
def wait(p):
 for _ in range(180):
  assert p.poll()==None,p.returncode
  v=find(p.pid)
  if v and u.IsWindowVisible(v[0]):return v
  time.sleep(.1)
 raise RuntimeError('no window')
def stop(p):
 if p.poll()==None:
  pair=find(p.pid)
  if pair:u.PostMessageW(pair[0],16,0,0)
  try:p.wait(3)
  except sp.TimeoutExpired:p.kill();p.wait(2)
def probe():
 trace=pathlib.Path('tmp/kuda-window.csv')
 p=start(['--trace',str(trace),'--seconds','52'])
 try:
  wnd,thr=wait(p)
  # Position a resizable non-activating standalone preview above current app.
  pt=w.POINT();u.GetCursorPos(c.byref(pt))
  x0=40 if pt.x>u.GetSystemMetrics(0)//2 else max(40,u.GetSystemMetrics(0)-1040)
  assert u.SetWindowPos(wnd,c.c_void_p(-1),x0,40,980,680,0x10)
  time.sleep(.42)
  def send(m,x=110,y=140):
   assert u.PostMessageW(wnd,m,int(m==513),x+(y<<16))
  def press():
   send(513);time.sleep(.085);nocapture(thr);send(514)
  send(516);time.sleep(.07);nocapture(thr);send(517)
  send(513);send(512,225);send(514,225);time.sleep(.53)
  press();time.sleep(2.6);press();press();time.sleep(2.8)
  assert u.SetWindowPos(wnd,c.c_void_p(-1),x0,40,820,560,0x10)
  time.sleep(.35)
  def hover():
   r=w.RECT();u.GetClientRect(wnd,c.byref(r))
   send(512,r.right//2,r.bottom//2)
  hover();time.sleep(.8)
  u.ShowWindowAsync(wnd,0);time.sleep(.8)
  u.ShowWindowAsync(wnd,4);u.SetWindowPos(wnd,c.c_void_p(-1),0,0,0,0,0x13);time.sleep(1.1)
  hover();time.sleep(6.8)
  u.ShowWindowAsync(wnd,0);time.sleep(.82)
  u.ShowWindowAsync(wnd,4);u.SetWindowPos(wnd,c.c_void_p(-1),0,0,0,0,0x13);time.sleep(13.0)
  assert p.poll() is None and u.IsWindow(wnd),'Native preview exited before final input check'
  nocapture(thr)
 finally:stop(p)
 assert p.returncode==0,p.returncode
 rows=list(csv.DictReader(trace.read_text().splitlines()[1:]))
 stages=[k for k,g in itertools.groupby(r['phase'] for r in rows)]
 print('Win32 phases',stages,'dimensions',set((r['width'],r['height']) for r in rows),'pauses',rows[-1]['pauses'])
 assert stages.count('Click')==2 and stages.count('Charge')==2 and 'Cancel' in stages
 assert set(('Wind','Crush','Hold','Release','Reassemble','Recovery')).issubset(stages) and stages[-1]=='Idle'
 assert len(set(r['width'] for r in rows))>=2
 pauses=[(a,b) for a,b in zip(rows,rows[1:]) if a['pauses']!=b['pauses']]
 assert len(pauses)>=2
 for a,b in pauses:
  assert abs(float(a['time'])-float(b['time']))<.05 and float(b['seconds'])-float(a['seconds'])>.55
 assert all(int(b['frames'])==int(a['frames'])+1 for a,b in zip(rows,rows[1:]))
 print('two pauses, repeated input, drag rejection, no capture, WM_CLOSE passed')
if __name__=='__main__':probe()


