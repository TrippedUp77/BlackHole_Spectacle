#![windows_subsystem = "windows"]
mod gpu;
mod motion;
mod seeds;
mod verify;
mod window;
fn main() {
    let mut opt = window::Options {
        seconds: None,
        trace: None,
        bench: false,
    };
    let mut args = std::env::args_os().skip(1);
    while let Some(a) = args.next() {
        if a == "--verify" {
            if let Some(dir) = args.next() {
                verify::run(std::path::Path::new(&dir))
            }
            return;
        }
        if a == "--trace" {
            opt.trace = args.next().map(Into::into)
        }
        if a == "--seconds" {
            opt.seconds = args
                .next()
                .and_then(|s| s.to_str()?.parse::<u32>().ok())
                .map(|s| s.clamp(1, 120))
        }
        if a == "--bench" {
            opt.bench = true;
            opt.seconds = Some(27);
        }
    }
    if opt.trace.is_some() && opt.seconds.is_none() {
        opt.seconds = Some(60)
    }
    // One window, one thread. The loop drops the DX12 surface before DestroyWindow.
    unsafe { window::run(opt) }
}
