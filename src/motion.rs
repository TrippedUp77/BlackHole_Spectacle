//! Reference timeline in seconds. Integrate speed before crossing a boundary,
//! including frames spanning the entire 85 ms stop. Never sleep to fake a hold.
#[derive(Default, Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    #[default]
    Idle,
    Charge,
    Cancel,
    Click,
    Wind,
    Crush,
    Hold,
    Release,
    Reassemble,
    Recovery,
}
use Phase::*;
#[derive(Default)]
pub struct Motion {
    pub phase: Phase,
    pub elapsed: f64,
    pub time: f64,
    speed: f64,
    trail: f64,
    duration: f64,
    low: f64,
    high: f64,
    from: f64,
    to: f64,
    latched: bool,
    inside: bool,
    present: bool,
    clock: f64,
    press: Option<(f64, f64, f64)>,
    pending: f64,
    first: (f64, f64),
}
pub const CENTER: (f64, f64) = (2050., 1090.);
fn smooth(x: f64) -> f64 {
    let x = x.clamp(0., 1.);
    x * x * (3. - 2. * x)
}
fn ease(x: f64) -> f64 {
    let x = x.clamp(0., 1.);
    x * x * x * (10. + x * (6. * x - 15.))
}
fn area(x: f64) -> f64 {
    x * x * x * (1. - 0.5 * x)
}
impl Motion {
    pub fn new() -> Self {
        Self {
            speed: 1.,
            ..Self::default()
        }
    }
    fn stage(&mut self, state: Phase, duration: f64, high: f64, to: f64) {
        self.phase = state;
        self.elapsed = 0.;
        self.pending = 0.;
        self.press = None;
        self.duration = duration;
        self.low = self.speed;
        self.high = high;
        self.from = self.trail;
        self.to = to;
    }
    fn hover(&mut self) {
        if !self.inside {
            if self.phase == Charge {
                self.stage(Cancel, 0.45 + 1.45 * self.trail, 1., 0.)
            }
            if self.present && self.phase == Idle {
                self.latched = false
            }
        } else if self.present
            && !self.latched
            && self.pending == 0.
            && self.press.is_none()
            && self.phase == Idle
        {
            self.stage(Charge, 5., 12., 0.72)
        }
    }
    pub fn leave(&mut self, exit: bool) {
        self.present = false;
        self.press = None;
        self.inside = false;
        self.hover();
        if exit && self.phase == Idle {
            self.latched = false
        }
    }
    pub fn suspend(&mut self) {
        self.pending = 0.;
        self.leave(false)
    }
    // u,v in artwork pixels. x,y are actual client pixels for the drag thresholds.
    pub fn input(&mut self, u: f64, v: f64, x: f64, y: f64, button: i8) {
        if !(0.0..=3840.).contains(&u) || !(0.0..=2400.).contains(&v) {
            self.leave(true);
            return;
        }
        self.present = true;
        let (dx, dy) = (u - CENTER.0, v - CENTER.1);
        let r =
            ((0.995004 * dx + 0.099833 * dy) / 518.).hypot((-0.099833 * dx + 0.995004 * dy) / 432.);
        self.inside = r < if self.inside { 0.987 } else { 0.944 };
        if let Some((a, b, _)) = self.press {
            if (x - a).hypot(y - b) > 6. {
                self.press = None
            }
        }
        self.hover();
        if self.phase != Idle {
            return;
        }
        if button == 1 {
            self.press = Some((x, y, self.clock))
        }
        if button == -1 {
            if let Some((_, _, start)) = self.press.take() {
                if !self.inside && self.clock - start < 0.7 {
                    if self.pending > 0. {
                        if (x - self.first.0).hypot(y - self.first.1) < 14. {
                            self.stage(Click, 0.60, 13., 0.73)
                        }
                    } else {
                        self.first = (x, y);
                        self.pending = 0.235
                    }
                }
            }
            self.hover();
        }
    }
    fn finish(&mut self) {
        self.speed = self.high;
        self.trail = self.to;
        match self.phase {
            Click => self.stage(Recovery, if self.high > 10. { 1.75 } else { 1.48 }, 1., 0.),
            Charge => {
                self.latched = true;
                self.stage(Wind, 1.35, 27., 0.95)
            }
            Wind => self.stage(Crush, 1.30, 34., 1.),
            Crush => {
                self.speed = 0.;
                self.stage(Hold, 0.085, 0., 1.)
            }
            Hold => {
                self.speed = 34.;
                self.stage(Release, 2.70, 6.4, 0.54)
            }
            Release => self.stage(Reassemble, 4.05, 2.6, 0.22),
            Reassemble => self.stage(Recovery, 1.35, 1., 0.),
            _ => {
                self.stage(Idle, 0., 1., 0.);
                self.hover()
            }
        }
    }
    pub fn advance(&mut self, dt: f64) {
        self.clock += dt;
        let mut left = dt;
        let mut d = 0.;
        while left > 1e-10 {
            if self.phase == Idle {
                if self.pending == 0. {
                    d += left;
                    break;
                }
                let h = left.min(self.pending);
                self.pending -= h;
                left -= h;
                d += h;
                if self.pending < 1e-9 {
                    self.stage(Click, 0.6, 8.4, 0.45)
                }
                continue;
            }
            let h = left.min(self.duration - self.elapsed);
            let u = self.elapsed / self.duration;
            let v = (self.elapsed + h) / self.duration;
            d += h * self.low + (self.high - self.low) * self.duration * (area(v) - area(u));
            self.speed = self.low + (self.high - self.low) * smooth(v);
            self.trail = self.from + (self.to - self.from) * smooth(v);
            self.elapsed += h;
            left -= h;
            if self.elapsed >= self.duration - 1e-9 {
                self.finish()
            }
        }
        self.time = (self.time + d) % 31536000.;
    }
    pub fn frame(&self) -> [f32; 8] {
        let t = match self.phase {
            Wind => self.elapsed,
            Crush => 1.35 + self.elapsed,
            Hold => 2.65,
            Release => 2.65 + self.elapsed,
            Reassemble => 5.35 + self.elapsed,
            _ => -1.,
        };
        let collapse = smooth((t - 0.69) / 1.96) * (1. - ease((t - 4.92) / 4.37));
        let age = (t - 2.65).max(0.);
        let travel = age + 0.068 * (-age / 0.068).exp_m1();
        let cloud = -(-1.58 * travel).exp_m1() * (1. - ease((t - 5.04) / 3.91));
        [
            self.trail,
            collapse,
            cloud,
            ease((t - 2.71) / 2.61),
            self.time,
            t,
            0.,
            0.,
        ]
        .map(|v| v as f32)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn enter(a: &mut Motion) {
        a.input(2050., 1090., 2050., 1090., 0)
    }
    #[test]
    fn timing() {
        let mut a = Motion::new();
        enter(&mut a);
        a.advance(4.9999);
        assert_eq!(a.phase, Charge);
        a.advance(0.0001);
        assert_eq!(a.phase, Wind);
        a.advance(2.65);
        let held = a.frame();
        assert_eq!(a.phase, Hold);
        a.advance(0.08499);
        assert_eq!(held, a.frame());
        a.advance(0.00001);
        assert_eq!(a.phase, Release);
        for hz in [24, 60, 90, 120, 240] {
            let mut a = Motion::new();
            let mut b = Motion::new();
            enter(&mut a);
            enter(&mut b);
            for _ in 0..16 * hz {
                a.advance(1. / hz as f64)
            }
            b.advance(16.);
            assert!((a.time - b.time).abs() < 1e-8);
            assert_eq!(a.phase, Idle);
            enter(&mut a);
            assert_eq!(a.phase, Idle);
            a.leave(true);
            enter(&mut a);
            assert_eq!(a.phase, Charge);
            a.advance(6.);
            a.suspend();
            assert_eq!(a.phase, Wind);
            a.advance(10.);
            assert_eq!(a.phase, Idle);
        }
    }
    #[test]
    fn cancel() {
        let mut a = Motion::new();
        enter(&mut a);
        a.advance(4.98);
        a.suspend();
        assert_eq!(a.phase, Cancel);
        a.advance(4.);
        assert_eq!(a.phase, Idle);
        for n in 1..=2 {
            for _ in 0..n {
                a.input(200., 50., 200., 50., 1);
                a.input(200., 50., 200., 50., -1);
                a.advance(0.1)
            }
            a.advance(0.24);
            assert_eq!(a.phase, Click);
            assert_eq!(a.high, if n == 1 { 8.4 } else { 13. });
            a.advance(3.);
            assert_eq!(a.phase, Idle);
        }
        a.input(200., 50., 200., 50., 1);
        a.input(300., 50., 300., 50., 0);
        a.input(200., 50., 200., 50., -1);
        a.advance(0.3);
        assert_eq!(a.phase, Idle);
    }
}
