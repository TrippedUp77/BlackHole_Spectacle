//! All Win32 callbacks and presentation run on the owning thread.
//! Mouse messages are observations. No system input hooks, capture, cursor
//! changes, raw input registrations or injections.
use crate::{
    gpu::{fit, Gpu},
    motion::{Motion, Phase},
};
use std::{
    cell::{Cell, RefCell},
    io::Write,
    path::PathBuf,
    ptr::{null, null_mut},
    time::{Duration, Instant},
};
use windows_sys::{
    core::w,
    Win32::{
        Foundation::*,
        Graphics::Gdi::{
            GetMonitorInfoW, MonitorFromWindow, ScreenToClient, ValidateRect, MONITORINFO,
            MONITOR_DEFAULTTONEAREST,
        },
        System::{LibraryLoader::GetModuleHandleW, RemoteDesktop::*, Threading::*},
        UI::{Accessibility::*, HiDpi::*, Input::KeyboardAndMouse::*, WindowsAndMessaging::*},
    },
};
const WAKE: u32 = WM_APP + 102;
const WM_MOUSELEAVE_: u32 = 0x02a3;
const STEP: Duration = Duration::from_nanos(16_666_667);
thread_local! {
 static WINDOW:Cell<HWND>=const{Cell::new(null_mut())};
 static DIRTY:Cell<bool>=const{Cell::new(true)};
 static QUIT:Cell<bool>=const{Cell::new(false)};
 static STATE:RefCell<State>=RefCell::new(State::new());
}
struct State {
    motion: Motion,
    paused: bool,
    power: bool,
    locked: bool,
    // A move-only host can forward movement on a physical button transition.
    // Never look for presses independently of a host mouse message.
    observed: Option<(i32, i32)>,
    forwarded: bool,
    track: bool,
    scripted: bool,
    fresh: bool,
    last: Option<(i32, i32)>,
    pause_count: u32,
}
impl State {
    fn new() -> Self {
        Self {
            motion: Motion::new(),
            paused: true,
            power: false,
            locked: false,
            observed: None,
            forwarded: false,
            track: false,
            scripted: false,
            fresh: true,
            last: None,
            pause_count: 0,
        }
    }
    fn pause(&mut self, p: bool) {
        if p && !self.paused {
            self.motion.suspend();
            self.observed = None;
            self.last = None;
            self.pause_count += 1;
        }
        if self.paused != p {
            self.fresh = true
        }
        self.paused = p;
    }
    fn pointer(&mut self, w: u32, h: u32, x: i32, y: i32, button: i8) {
        let [a, b, c, d] = fit(w, h);
        if c < 1. || d < 1. {
            return;
        }
        self.last = Some((x, y));
        self.motion.input(
            (x as f64 - a as f64) * 3840. / c as f64,
            (y as f64 - b as f64) * 2400. / d as f64,
            x as f64,
            y as f64,
            button,
        )
    }
}
fn state<T>(f: impl FnOnce(&mut State) -> T) -> T {
    STATE.with(|s| f(&mut s.borrow_mut()))
}
unsafe fn size(hwnd: HWND) -> (u32, u32) {
    let mut r = RECT::default();
    GetClientRect(hwnd, &mut r);
    (r.right.max(0) as u32, r.bottom.max(0) as u32)
}
unsafe fn embedded(hwnd: HWND) -> bool {
    GetWindowLongW(hwnd, GWL_STYLE) as u32 & WS_CHILD != 0
}
unsafe fn class_is(hwnd: HWND, names: &[&str]) -> bool {
    let mut buf = [0u16; 64];
    let n = GetClassNameW(hwnd, buf.as_mut_ptr(), 64).max(0) as usize;
    names
        .iter()
        .any(|s| s.encode_utf16().eq(buf[..n].iter().copied()))
}
unsafe fn desktop_point(hwnd: HWND) -> Option<(i32, i32)> {
    let mut p = POINT::default();
    if GetCursorPos(&mut p) == 0 {
        return None;
    }
    let root = GetAncestor(WindowFromPoint(p), GA_ROOT);
    if root.is_null()
        || !(root == GetShellWindow()
            || root == GetAncestor(hwnd, GA_ROOT)
            || class_is(root, &["WorkerW", "Progman"]))
    {
        return None;
    }
    if ScreenToClient(hwnd, &mut p) == 0 {
        return None;
    }
    Some((p.x, p.y))
}
unsafe fn covered(hwnd: HWND) -> bool {
    if IsWindowVisible(hwnd) == 0 || IsIconic(hwnd) != 0 {
        return true;
    }
    let f = GetForegroundWindow();
    // A standalone window can be visible above the active application
    // without taking keyboard focus.
    if !embedded(hwnd) {
        let mut above = GetWindow(hwnd, GW_HWNDPREV);
        while !above.is_null() && above != f {
            above = GetWindow(above, GW_HWNDPREV);
        }
        if above.is_null() {
            return false;
        }
    }
    if f.is_null()
        || f == hwnd
        || f == GetAncestor(hwnd, GA_ROOT)
        || f == GetShellWindow()
        || IsIconic(f) != 0
        || IsWindowVisible(f) == 0
        || class_is(
            f,
            &[
                "WorkerW",
                "Progman",
                "Shell_TrayWnd",
                "Shell_SecondaryTrayWnd",
            ],
        )
        || GetWindowLongW(f, GWL_EXSTYLE) as u32 & (WS_EX_TRANSPARENT | WS_EX_LAYERED) != 0
    {
        return false;
    }
    let (mut app, mut viewport) = (RECT::default(), RECT::default());
    if GetWindowRect(f, &mut app) == 0 || GetWindowRect(hwnd, &mut viewport) == 0 {
        return false;
    }
    if embedded(hwnd) {
        let mut m = MONITORINFO {
            cbSize: size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        if GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mut m) != 0 {
            viewport.top = viewport.top.max(m.rcWork.top);
            viewport.left = viewport.left.max(m.rcWork.left);
            viewport.right = viewport.right.min(m.rcWork.right);
            viewport.bottom = viewport.bottom.min(m.rcWork.bottom);
        }
    }
    app.left <= viewport.left
        && app.right >= viewport.right
        && app.top <= viewport.top
        && app.bottom >= viewport.bottom
}
// Only foreground / visibility events. A covered window has no recurring timer.
unsafe extern "system" fn visibility(
    _: HWINEVENTHOOK,
    event: u32,
    h: HWND,
    obj: i32,
    _: i32,
    _: u32,
    _: u32,
) {
    if obj != OBJID_WINDOW
        || (event == EVENT_OBJECT_LOCATIONCHANGE && h != GetForegroundWindow() && h != WINDOW.get())
    {
        return;
    }
    let win = WINDOW.get();
    if !win.is_null() && !DIRTY.replace(true) {
        PostMessageW(win, WAKE, 0, 0);
    }
}
unsafe extern "system" fn proc(hwnd: HWND, msg: u32, a: usize, b: isize) -> isize {
    match msg {
        WM_CLOSE | WM_DESTROY => {
            QUIT.set(true);
            return 0;
        }
        WM_ERASEBKGND => return 1,
        WM_PAINT => {
            ValidateRect(hwnd, null());
            return 0;
        }
        WM_DISPLAYCHANGE | WM_SHOWWINDOW | WM_WINDOWPOSCHANGED | WM_SIZE | WM_DPICHANGED | WAKE => {
            DIRTY.set(true);
            if (msg == WM_SHOWWINDOW && a == 0) || (msg == WM_SIZE && a == SIZE_MINIMIZED as usize)
            {
                state(|s| s.pause(true))
            }
            if msg == WM_DPICHANGED && !embedded(hwnd) && b != 0 {
                let r = *(b as *const RECT);
                SetWindowPos(
                    hwnd,
                    null_mut(),
                    r.left,
                    r.top,
                    r.right - r.left,
                    r.bottom - r.top,
                    SWP_NOZORDER | SWP_NOACTIVATE,
                );
                return 0;
            }
        }
        WM_POWERBROADCAST => {
            state(|s| match a as u32 {
                PBT_APMSUSPEND => {
                    s.power = true;
                    s.pause(true)
                }
                PBT_APMRESUMEAUTOMATIC | PBT_APMRESUMESUSPEND => s.power = false,
                _ => {}
            });
            DIRTY.set(true);
            return 1;
        }
        WM_WTSSESSION_CHANGE => {
            state(|s| match a as u32 {
                WTS_SESSION_LOCK => {
                    s.locked = true;
                    s.pause(true)
                }
                WTS_SESSION_UNLOCK => s.locked = false,
                _ => {}
            });
            DIRTY.set(true);
            return 0;
        }
        WM_NCHITTEST if embedded(hwnd) => return HTTRANSPARENT as isize,
        WM_MOUSEACTIVATE if embedded(hwnd) => return MA_NOACTIVATE as isize,
        WM_MOUSELEAVE_ => {
            state(|s| {
                s.track = false;
                s.observed = None;
                if !s.scripted && !s.paused {
                    s.motion.leave(true);
                    s.last = None
                }
            });
            return 0;
        }
        WM_MOUSEMOVE | WM_LBUTTONDOWN | WM_LBUTTONDBLCLK | WM_LBUTTONUP => {
            if state(|s| s.paused || s.scripted) {
                return 0;
            }
            let (w, h) = size(hwnd);
            let (x, y) = (b as i16 as i32, (b >> 16) as i16 as i32);
            let child = embedded(hwnd);
            // Only request native leave tracking when Windows is actually
            // routing the pointer here. Forwarded messages can be synthetic.
            let mut cursor = POINT::default();
            if !child
                && !state(|s| s.track)
                && GetCursorPos(&mut cursor) != 0
                && WindowFromPoint(cursor) == hwnd
            {
                let mut t = TRACKMOUSEEVENT {
                    cbSize: size_of::<TRACKMOUSEEVENT>() as u32,
                    dwFlags: TME_LEAVE,
                    hwndTrack: hwnd,
                    dwHoverTime: 0,
                };
                let ok = TrackMouseEvent(&mut t) != 0;
                state(|s| s.track = ok);
            }
            // Smiley sends a WM_MOUSEMOVE on desktop clicks for new packages.
            // Read only the left button at that location. If normal button messages
            // arrive, give them priority from then on. No global button listeners.
            let observed = msg == WM_MOUSEMOVE
                && child
                && state(|s| !s.forwarded && s.observed.is_none())
                && GetAsyncKeyState(VK_LBUTTON as i32) < 0
                && desktop_point(hwnd) == Some((x, y));
            state(|s| {
                let button = match msg {
                    WM_MOUSEMOVE if observed => {
                        s.observed = Some((x, y));
                        1
                    }
                    WM_MOUSEMOVE => 0,
                    _ => {
                        s.forwarded = true;
                        s.observed = None;
                        if msg == WM_LBUTTONUP {
                            -1
                        } else {
                            1
                        }
                    }
                };
                s.pointer(w, h, x, y, button);
            });
            return 0;
        }
        _ => {}
    }
    DefWindowProcW(hwnd, msg, a, b)
}
unsafe fn check_pointer(hwnd: HWND, w: u32, h: u32) {
    if state(|s| s.scripted) {
        return;
    }
    if state(|s| s.observed.is_some()) && GetAsyncKeyState(VK_LBUTTON as i32) >= 0 {
        let point = desktop_point(hwnd);
        state(|s| {
            s.observed = None;
            if let Some((x, y)) = point {
                s.pointer(w, h, x, y, -1)
            } else {
                s.motion.leave(true)
            }
        })
    }
    // A host can stop forwarding when the pointer leaves the desktop, without
    // sending WM_MOUSELEAVE. Validate an active charge against the desktop.
    if embedded(hwnd) && state(|s| s.motion.phase == Phase::Charge) {
        let point = desktop_point(hwnd);
        state(|s| {
            if let Some((x, y)) = point {
                if Some((x, y)) != s.last {
                    s.pointer(w, h, x, y, 0)
                }
            } else {
                s.motion.leave(true);
                s.last = None
            }
        });
    }
}
struct Timer(HANDLE);
impl Timer {
    unsafe fn new() -> Self {
        let mut h = CreateWaitableTimerExW(
            null(),
            null(),
            CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
            TIMER_ALL_ACCESS,
        );
        if h.is_null() {
            h = CreateWaitableTimerExW(null(), null(), 0, TIMER_ALL_ACCESS)
        }
        assert!(!h.is_null());
        Self(h)
    }
    unsafe fn wait(&self, due: Option<Instant>) {
        if let Some(t) = due {
            let remaining = t.saturating_duration_since(Instant::now());
            if remaining.is_zero() {
                return;
            }
            let interval = -((remaining.as_nanos() / 100).max(1) as i64);
            assert_ne!(SetWaitableTimer(self.0, &interval, 0, None, null(), 0), 0);
            MsgWaitForMultipleObjectsEx(1, &self.0, INFINITE, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        } else {
            CancelWaitableTimer(self.0);
            MsgWaitForMultipleObjectsEx(0, null(), INFINITE, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        }
    }
}
impl Drop for Timer {
    fn drop(&mut self) {
        unsafe {
            CloseHandle(self.0);
        }
    }
}

pub struct Options {
    pub seconds: Option<u32>,
    pub trace: Option<PathBuf>,
    pub bench: bool,
}
pub unsafe fn run(opt: Options) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    let module = GetModuleHandleW(null());
    let name = w!("EventHorizon.DX12");
    let cls = WNDCLASSW {
        hInstance: module,
        lpfnWndProc: Some(proc),
        lpszClassName: name,
        hCursor: LoadCursorW(null_mut(), IDC_ARROW),
        ..Default::default()
    };
    assert_ne!(RegisterClassW(&cls), 0);
    let width = GetSystemMetrics(SM_CXSCREEN);
    let height = GetSystemMetrics(SM_CYSCREEN);
    let w = 1280.min(width * 3 / 4);
    let h = w * 5 / 8;
    let (style, x, y, w, h) = if opt.bench {
        (WS_POPUP, 0, 0, 3840, 2400)
    } else {
        (WS_OVERLAPPEDWINDOW, (width - w) / 2, (height - h) / 2, w, h)
    };
    let hwnd = CreateWindowExW(
        0,
        name,
        w!("Event Horizon - Cinematic Impact"),
        style,
        x,
        y,
        w,
        h,
        null_mut(),
        null_mut(),
        module,
        null(),
    );
    assert!(!hwnd.is_null());
    WINDOW.set(hwnd);
    let timer = Timer::new();
    let mut gpu = pollster::block_on(Gpu::new(hwnd as isize));
    let mut log = Vec::with_capacity(if opt.trace.is_some() { 8192 } else { 0 });
    state(|s| s.scripted = opt.bench);
    let hooks = [
        (EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND),
        (EVENT_SYSTEM_MINIMIZESTART, EVENT_SYSTEM_MINIMIZEEND),
        (EVENT_OBJECT_LOCATIONCHANGE, EVENT_OBJECT_LOCATIONCHANGE),
        (EVENT_OBJECT_SHOW, EVENT_OBJECT_HIDE),
    ]
    .map(|(a, b)| {
        SetWinEventHook(
            a,
            b,
            null_mut(),
            Some(visibility),
            0,
            0,
            WINEVENT_OUTOFCONTEXT,
        )
    });
    WTSRegisterSessionNotification(hwnd, NOTIFY_FOR_THIS_SESSION);
    ShowWindow(hwnd, SW_SHOWNOACTIVATE);
    let start = Instant::now();
    let end = opt.seconds.map(|n| start + Duration::from_secs(n as u64));
    let mut last = start;
    let mut next = start;
    let mut dims = (0, 0);
    let mut triggered = false;
    let mut frames = 0u64;
    let mut errors = 0;
    'pump: loop {
        let mut msg = MSG::default();
        for _ in 0..128 {
            if PeekMessageW(&mut msg, null_mut(), 0, 0, PM_REMOVE) == 0 {
                break;
            }
            if msg.message == WM_QUIT {
                break 'pump;
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if QUIT.get() || end.is_some_and(|e| Instant::now() >= e) {
            break;
        }
        if DIRTY.replace(false) {
            let old = dims;
            dims = size(hwnd);
            let (w, h) = dims;
            let sleep = w == 0 || h == 0 || covered(hwnd);
            state(|s| {
                s.pause(sleep || s.power || s.locked);
                if !s.paused && old != dims {
                    if let Some((x, y)) = s.last {
                        s.pointer(w, h, x, y, 0)
                    }
                }
                if !s.paused && s.fresh {
                    last = Instant::now();
                    next = last;
                    s.fresh = false
                }
            });
        }
        if state(|s| s.paused) {
            timer.wait(end);
            continue;
        }
        if Instant::now() < next {
            timer.wait(Some(next));
            continue;
        }
        let (w, h) = dims;
        check_pointer(hwnd, w, h);
        let now = Instant::now();
        let dt = (now - last).as_secs_f64();
        last = now;
        let elapsed = (now - start).as_secs_f64();
        let (frame, phase, pauses) = state(|s| {
            if dt > 0.5 {
                s.motion.suspend();
                s.observed = None
            } else {
                s.motion.advance(dt)
            }
            if opt.bench && !triggered && elapsed >= 10. {
                s.pointer(w, h, 2050, 1090, 0);
                triggered = true
            }
            (s.motion.frame(), s.motion.phase, s.pause_count)
        });
        if gpu.present(w, h, &frame) {
            frames += 1;
            errors = 0
        } else {
            errors += 1;
            if errors >= 12 {
                break;
            }
        }
        if log.len() < log.capacity() {
            log.push((elapsed, w, h, phase, frame, pauses, frames));
        }
        next += STEP;
        if next < Instant::now() {
            next = Instant::now()
        }
    }
    for h in hooks {
        if !h.is_null() {
            UnhookWinEvent(h);
        }
    }
    WTSUnRegisterSessionNotification(hwnd);
    WINDOW.set(null_mut());
    if let Some(path) = opt.trace {
        if let Ok(file) = std::fs::File::create(path) {
            let mut f = std::io::BufWriter::new(file);
            let _ = writeln!(f, "# {}, DX12", gpu.adapter);
            let _ = writeln!(
                f,
                "seconds,width,height,phase,time,trail,nova,pauses,frames"
            );
            for (t, w, h, p, v, n, k) in log {
                let _ = writeln!(f, "{t:.7},{w},{h},{p:?},{},{},{},{n},{k}", v[4], v[0], v[5]);
            }
        }
    }
    drop(gpu);
    DestroyWindow(hwnd);
    UnregisterClassW(name, module);
}
