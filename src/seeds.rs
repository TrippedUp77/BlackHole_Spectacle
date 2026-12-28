//! Startup-only Mulberry32. Use doubles until packing to mirror Float32Array.
use std::f64::consts::TAU;
const LANES: [f64; 15] = [
    1.115, 1.17, 1.24, 1.32, 1.41, 1.51, 1.63, 1.77, 1.93, 2.12, 2.34, 2.60, 2.90, 3.25, 3.62,
];
const SEED: u32 = 0x0e0e7b02;
type Row = [f32; 12];

struct Rng(u32);
impl Rng {
    fn r(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x6d2b79f5);
        let a = self.0;
        let t = (a ^ (a >> 15)).wrapping_mul(1 | a);
        let t = t.wrapping_add((t ^ (t >> 7)).wrapping_mul(61 | t)) ^ t;
        (t ^ (t >> 14)) as f64 / 4294967296.0
    }
    fn range(&mut self, a: f64, b: f64) -> f64 {
        a + (b - a) * self.r()
    }
    fn lane(&mut self, power: f64, sigma: f64) -> f64 {
        let lane = (self.r().powf(power) * LANES.len() as f64) as usize;
        let u = (1.0 - self.r()).max(1e-7);
        let g = (-2.0 * u.ln()).sqrt() * (TAU * self.r()).cos();
        LANES[lane] + g.clamp(-0.9, 0.9) * sigma
    }
    fn size(&mut self, ab: [f64; 2], sizes: [[f64; 4]; 3]) -> (f64, f64) {
        let x = self.r();
        let [a, b, c, d] = sizes[(x >= ab[0]) as usize + (x >= ab[1]) as usize];
        (self.range(a, b), self.range(c, d))
    }
}
pub fn points() -> Vec<Row> {
    let mut data = Vec::with_capacity(162400);
    let mut r = Rng(SEED ^ 0x9a7f31c5);
    let mut put = |a: [f64; 12]| data.push(a.map(|x| x as f32));
    // Outer swirls
    for _ in 0..70000 {
        let lane = r.r() < 0.64;
        let rho = if lane {
            r.lane(1.28, 0.033)
        } else {
            1.10 + 2.78 * r.r().powf(1.72)
        }
        .clamp(1.09, 3.88);
        let phi = r.r() * TAU;
        let seed = r.r();
        let life = if lane {
            r.range(155., 295.)
        } else {
            r.range(130., 245.)
        };
        let dr = (rho - 1.065).clamp(0.012, 0.42) * (0.22 + 0.78 * r.r());
        let (size, mut alpha) = r.size(
            [0.78, 0.95],
            [
                [1.30, 2.75, 0.18, 0.48],
                [2.75, 4.40, 0.28, 0.62],
                [4.60, 8.40, 0.42, 0.82],
            ],
        );
        if lane {
            alpha *= 1.2
        } else if rho > 2.9 {
            alpha *= 0.62
        }
        put([
            phi,
            rho,
            seed,
            0.,
            size,
            alpha,
            life,
            0.,
            r.r(),
            dr,
            r.range(0.92, 1.08),
            r.range(0.35, 1.30),
        ]);
    }
    // Crescent
    for _ in 0..46000 {
        let pick = r.r();
        let rho = if pick < 0.12 {
            r.range(1.032, 1.055)
        } else if pick < 0.58 {
            r.range(1.055, 1.13)
        } else if pick < 0.86 {
            r.range(1.13, 1.25)
        } else {
            r.range(1.25, 1.58)
        };
        let phi = r.r() * TAU;
        let seed = r.r();
        let dr = (rho - 1.030).max(0.004).min(r.range(0.008, 0.085));
        let (size, mut alpha) = r.size(
            [0.80, 0.965],
            [
                [1.25, 2.75, 0.22, 0.55],
                [2.75, 4.50, 0.34, 0.68],
                [4.60, 7.80, 0.42, 0.80],
            ],
        );
        if rho < 1.09 {
            alpha *= 1.12
        }
        put([
            phi,
            rho,
            seed,
            1.,
            size,
            alpha,
            r.range(62., 140.),
            r.range(0.94, 1.06),
            r.r(),
            dr,
            0.,
            r.range(0.4, 1.5),
        ]);
    }
    // Moving dust distributed through the fixed fan light.
    for _ in 0..30000 {
        let rho = (1.10 + 2.25 * r.r().powf(2.15)).clamp(1.09, 3.38);
        let dr = ((rho - 1.06).clamp(0.012, 0.2) * (0.20 + 0.68 * r.r())).min(rho - 1.045);
        let (size, alpha) = r.size(
            [0.78, 0.95],
            [
                [1.25, 2.80, 0.36, 0.74],
                [2.80, 4.50, 0.50, 0.90],
                [4.60, 7.60, 0.62, 1.],
            ],
        );
        put([
            r.r() * TAU,
            rho,
            r.r(),
            2.,
            size,
            alpha,
            r.range(105., 225.),
            r.range(0.94, 1.06),
            r.r(),
            dr,
            0.,
            r.range(0.4, 1.5),
        ]);
    }
    for _ in 0..14000 {
        let pick = r.r();
        let rho = if pick < 0.24 {
            r.range(1.14, 1.55)
        } else if pick < 0.74 {
            r.range(1.55, 2.55)
        } else {
            r.range(2.55, 4.10)
        };
        let (size, alpha) = r.size(
            [0.70, 0.92],
            [
                [1.40, 2.80, 0.22, 0.54],
                [2.80, 4.60, 0.34, 0.68],
                [4.50, 7.80, 0.46, 0.84],
            ],
        );
        let dr = ((rho - 1.06).clamp(0.01, 0.32) * (0.18 + 0.72 * r.r())).min(rho - 1.045);
        put([
            r.r() * TAU,
            rho,
            r.r(),
            3.,
            size,
            alpha,
            r.range(95., 210.),
            r.range(0.94, 1.06),
            r.r(),
            dr,
            0.,
            r.range(0.45, 1.60),
        ]);
    }
    let (st, ct) = 0.1f64.sin_cos();
    for _ in 0..2400 {
        let (mut x, mut y) = (0., 0.);
        for _ in 0..20 {
            x = r.r() * 3840.;
            y = r.r() * 2400.;
            let (dx, dy) = ((x - 2050.) / 518., (y - 1090.) / 432.);
            if (ct * dx + st * dy).hypot(-st * dx + ct * dy) > 1.38 {
                break;
            }
        }
        let pick = r.r();
        let (size, alpha, spike) = if pick < 0.85 {
            (r.range(1.2, 2.4), 0.16 + 0.46 * r.r().powf(1.6), 0.)
        } else if pick < 0.975 {
            (
                r.range(2.4, 3.9),
                0.30 + 0.42 * r.r(),
                if r.r() < 0.30 {
                    r.range(0.15, 0.34)
                } else {
                    0.
                },
            )
        } else {
            (r.range(4.2, 6.4), r.range(0.56, 0.90), r.range(0.38, 0.78))
        };
        put([
            x,
            y,
            r.r(),
            4.,
            size,
            alpha,
            r.range(0.35, 1.4),
            0.,
            r.r() * TAU,
            spike,
            0.,
            0.,
        ]);
    }
    data
}
pub fn ribbons() -> Vec<Row> {
    let mut r = Rng(SEED ^ 0x4c3d2b1f);
    let mut data = Vec::with_capacity(14000);
    for _ in 0..14000 {
        let k = r.r();
        let row = if k < 0.56 {
            let rho = if r.r() < 0.60 {
                r.lane(1.22, 0.045)
            } else {
                1.22 + 2.55 * r.r().powf(1.25)
            }
            .clamp(1.2, 3.86);
            let dr = (rho - 1.08).clamp(0.02, 0.36) * (0.25 + 0.75 * r.r());
            let len = r.range(16., 92.) * (0.82 + 0.24 * (rho / 3.2).clamp(0., 1.));
            [
                r.r() * TAU,
                rho,
                r.r(),
                0.,
                len,
                r.range(0.13, 0.33),
                r.range(155., 320.),
                r.range(0.93, 1.07),
                r.r(),
                dr,
                r.range(0.8, 2.05),
                r.range(0.3, 1.),
            ]
        } else if k < 0.82 {
            let rho = if r.r() < 0.56 {
                r.range(1.065, 1.16)
            } else {
                r.range(1.16, 1.45)
            };
            let dr = (rho - 1.03).max(0.004).min(r.range(0.008, 0.075));
            [
                r.r() * TAU,
                rho,
                r.r(),
                1.,
                r.range(12., 48.),
                r.range(0.12, 0.36),
                r.range(72., 140.),
                r.range(0.95, 1.05),
                r.r(),
                dr,
                r.range(0.70, 1.70),
                r.range(0.40, 1.30),
            ]
        } else {
            let rho = (1.10 + 2.20 * r.r().powf(2.15)).clamp(1.09, 3.35);
            let dr = ((rho - 1.06).clamp(0.012, 0.20) * (0.20 + 0.68 * r.r())).min(rho - 1.045);
            [
                r.r() * TAU,
                rho,
                r.r(),
                2.,
                r.range(18., 70.),
                r.range(0.20, 0.42),
                r.range(110., 240.),
                r.range(0.93, 1.07),
                r.r(),
                dr,
                r.range(0.72, 1.65),
                r.range(0.40, 1.30),
            ]
        };
        data.push(row.map(|x| x as f32));
    }
    data
}

#[test]
fn generation() {
    for (i, rows) in [points(), ribbons()].iter().enumerate() {
        assert_eq!(rows.len(), [162400, 14000][i]);
        if let Ok(reference) = std::fs::read(format!("tmp/{i}.bin")) {
            let result = bytemuck::cast_slice::<_, u8>(rows);
            assert_eq!(result.len(), reference.len());
            assert_eq!(
                result.iter().zip(&reference).position(|(a, b)| a != b),
                None
            );
        }
    }
}
