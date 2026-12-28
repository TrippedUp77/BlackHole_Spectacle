use crate::{gpu::Gpu, motion::Motion};
use std::{io::Write, path::Path};

/// Bounded offscreen reference capture. Same render passes and seeds as the window.
pub fn run(dir: &Path) {
    std::fs::create_dir_all(dir).unwrap();
    let mut log = std::fs::File::create(dir.join("native.csv")).unwrap();
    let g = pollster::block_on(unsafe { Gpu::new(0) });
    writeln!(log, "# {}", g.adapter).unwrap();
    let mut m = Motion::new();
    let mut last = 0.;
    for line in include_str!("../qa/sequence.txt").lines() {
        let (sec, label) = line.split_once(' ').unwrap();
        let t = sec.parse::<f64>().unwrap();
        m.advance(t - last);
        last = t;
        match label {
            "hover" | "repeat" => m.input(2050., 1090., 2050., 1090., 0),
            "click" | "double" => {
                for _ in 0..if label == "click" { 1 } else { 2 } {
                    m.input(600., 600., 600., 600., 1);
                    m.input(600., 600., 600., 600., -1);
                }
            }
            _ => (),
        }
        let f = m.frame();
        g.capture(&f, &dir.join(format!("{label}.raw")));
        writeln!(
            log,
            "{label},{t},{:?},{},{},{},{},{}",
            m.phase, m.time, f[0], f[1], f[2], f[5]
        )
        .unwrap();
    }
}
