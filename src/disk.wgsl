fn modulo(a:f32,b:f32)->f32 { return a-b*floor(a/b); }
fn square(a:f32)->f32 { return a*a; }
const W: f32 =  3840.0;
const H: f32 =  2400.0;
const TAU: f32 =  6.283185307179586;
const PI: f32 =  3.141592653589793;
const SHADOW_C: vec2f =  vec2f(2050.0, 1090.0);
const SHADOW_R: vec2f =  vec2f(518.0, 432.0);
const TILT: f32 =  0.10;
const TORB: f32 =  86.0;
const OM_MID: f32 =  6.283185307179586 * 502.0 / 86400.0;
const TH_SHEAR: f32 =  110.0;

// Deterministic noise

fn hash11(p0: f32) -> f32 {
  var p = p0;
  p = fract(p * 0.1031);
  p *= p + 33.33;
  p *= p + p;
  return fract(p);
}
fn hash21(p: vec2f) -> f32 {
  var p3: vec3f =  fract(vec3f(p.xyx) * 0.1031);
  p3 += vec3f(dot(p3, p3.yzx + vec3f(33.33)));
  return fract((p3.x + p3.y) * p3.z);
}
fn hash22(p: vec2f) -> vec2f {
  var p3: vec3f =  fract(vec3f(p.xyx) * vec3f(0.1031, 0.1030, 0.0973));
  p3 += vec3f(dot(p3, p3.yzx + vec3f(33.33)));
  return fract((p3.xx + p3.yz) * p3.zy);
}
fn vnoise(p: vec2f) -> f32 {
  var i: vec2f =  floor(p);
  var f: vec2f =  fract(p);
  f = f * f * (vec2f(3.0) - 2.0 * f);
  var a: f32 =  hash21(i);
  var b: f32 =  hash21(i + vec2f(1.0, 0.0));
  var c: f32 =  hash21(i + vec2f(0.0, 1.0));
  var d: f32 =  hash21(i + vec2f(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
fn fbm3(p0: vec2f) -> f32 {
  var p = p0;
  var s: f32 =  0.0;
  s += 0.50 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(17.1, 9.2);
  s += 0.25 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(3.7, 21.4);
  s += 0.125 * vnoise(p);
  return s / 0.875;
}
fn fbm4(p0: vec2f) -> f32 {
  var p = p0;
  var s: f32 =  0.0;
  s += 0.50 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(17.1, 9.2);
  s += 0.25 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(3.7, 21.4);
  s += 0.125 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(11.3, 5.9);
  s += 0.0625 * vnoise(p);
  return s / 0.9375;
}
fn fbm2(p0: vec2f) -> f32 {
  var p = p0;
  var s: f32 =  0.6667 * vnoise(p); p = mat2x2f(0.80, 0.60, -0.60, 0.80) * p * 2.03 + vec2f(7.3, 15.1);
  s += 0.3333 * vnoise(p);
  return s;
}
fn ridge(n: f32, sharp: f32) -> f32 {
  var r: f32 =  clamp(1.0 - abs(2.0 * n - 1.0), 0.0, 1.0);
  return pow(r, sharp);
}

// Scene geometry helpers

fn rotTilt(v: vec2f) -> vec2f {
  var c: f32 =  cos(TILT); var s =  sin(TILT);
  return vec2f(c * v.x - s * v.y, s * v.x + c * v.y);
}
fn invTilt(v: vec2f) -> vec2f {
  var c: f32 =  cos(TILT); var s =  sin(TILT);
  return vec2f(c * v.x + s * v.y, -s * v.x + c * v.y);
}
fn shadowSD(p: vec2f) -> f32 {
  var q: vec2f =  invTilt(p - SHADOW_C) / SHADOW_R;
  var ang: f32 =  atan2(q.y, q.x);
  var edge: f32 =  1.0 + 0.020 * sin(3.0 * ang + 0.7) + 0.011 * sin(5.0 * ang - 1.4) + 0.006 * sin(2.0 * ang + 2.1);
  edge += 0.030 * smoothstep(-0.10, 0.90, q.x) * (1.0 - 0.35 * abs(q.y));
  edge -= 0.012 * (1.0 - smoothstep(-0.90, 0.10, q.x));
  return length(q) / edge - 1.0;
}
fn wrapPi(a: f32) -> f32 { return a - TAU * floor((a + PI) / TAU); }
fn crescentWeight(phi: f32) -> f32 {
  var d1: f32 =  wrapPi(phi - 0.86 * PI);
  var d2: f32 =  wrapPi(phi - 0.48 * PI);
  var d3: f32 =  wrapPi(phi - 1.23 * PI);
  var mainW: f32 =  exp(-(d1 * d1) / (2.0 * 0.52 * 0.52));
  var lowerW: f32 =  0.42 * exp(-(d2 * d2) / (2.0 * 0.30 * 0.30));
  var upperW: f32 =  0.26 * exp(-(d3 * d3) / (2.0 * 0.24 * 0.24));
  return clamp(mainW + lowerW + upperW, 0.0, 1.0);
}
// Broad dust envelope around the bright crescent, wider toward upper/lower left.
fn crescentBroad(phi: f32) -> f32 {
  var d1: f32 =  wrapPi(phi - 0.86 * PI);
  var d2: f32 =  wrapPi(phi - 0.52 * PI);
  var d3: f32 =  wrapPi(phi - 1.20 * PI);
  return clamp(exp(-(d1 * d1) / (2.0 * 0.60 * 0.60)) + 0.22 * exp(-(d2 * d2) / (2.0 * 0.34 * 0.34)) + 0.24 * exp(-(d3 * d3) / (2.0 * 0.33 * 0.33)), 0.0, 1.0);
}
// Differential orbital rate: inner streams orbit faster than outer streams.
fn orbSpeed(r: f32) -> f32 {
  return TAU / (TORB * pow(max(r, 0.90) / 1.1, 1.5));
}
// Phase of a wave with an integer number of cycles per day. Keeps phase exact
// and seamless at day boundaries at any uptime (avoids large-angle accuracy loss).
fn dayPhase(cyclesPerDay: f32, t: f32) -> f32 {
  var td: f32 =  t - 86400.0 * floor(t / 86400.0);
  return TAU * fract(cyclesPerDay * td / 86400.0);
}
fn orbitalPhase(om: f32, t: f32) -> f32 {
  return dayPhase(502.0, t) + (om - OM_MID) * TH_SHEAR * tanh(t / TH_SHEAR);
}

// Backtrace to a reference time on the same ellipse. Along a dust orbit,
// rho and phi + th are constant. Only these material coordinates carry detail.
const FAN_STEP: f32 =  12.0;
fn fanTexture(rho: f32, materialAngle: f32, om: f32, epoch: f32) -> f32 {
  var angle: f32 =  materialAngle - orbitalPhase(om, epoch * FAN_STEP);
  var arc: f32 =  rho * wrapPi(PI - angle);
  var offset: vec2f =  32.0 * hash22(vec2f(modulo(epoch, 7200.0), 5.7));
  var uv: vec2f =  vec2f(rho * 2.05, arc * (4.1 + 2.0 * rho)) + offset;
  var curl: f32 =  fbm2(uv * 0.51 + vec2f(1.8, 4.7)) - 0.5;
  uv += vec2f(0.80, 1.35) * curl;
  var body: f32 =  fbm4(uv);
  var strands: f32 =  fbm3(uv * 2.35 + vec2f(7.1, 2.8));
  var folds: f32 =  0.5 + 0.5 * sin(uv.y * 4.2 + body * 5.4 + uv.x * 1.3);
  var lanes: f32 =  smoothstep(0.29, 0.71, 0.76 * body + 0.24 * folds);
  var filaments: f32 =  ridge(strands, 3.6) * (0.42 + 0.58 * folds);
  var grain: f32 =  vnoise(vec2f(rho * 124.0, arc * 108.0) + offset);
  return (0.82 * lanes + 0.46 * filaments) * (0.83 + 0.38 * grain);
}
// Seam-free polar flow coordinate. The angular coordinate uses cos/sin so the
// +/-PI seam is continuous; rf (the radius with inward drift added) supplies
// slow radial advection.
fn flowCoord(a: f32, angScale: f32, radScale: f32, rf: f32) -> vec2f {
  return vec2f(cos(a), sin(a)) * angScale + vec2f(rf * radScale, -rf * radScale);
}

// Sparse distant stars, slightly lensed around the shadow.

fn starField(p: vec2f, orbital: vec2f, rho: f32, phi: f32, t: f32) -> f32 {
  // Source-plane position. Radial compression + small azimuth shift near the
  // horizon bends the star background around the apparent shadow.
  var lens: f32 =  1.0 / (rho * rho + 0.18);
  var rhoS: f32 =  max(rho - 0.13 * lens, 0.6);
  var phiS: f32 =  phi + 0.20 * lens;
  var qS: vec2f =  vec2f(cos(phiS), sin(phiS)) * rhoS;
  var pS: vec2f =  SHADOW_C + rotTilt(qS * SHADOW_R);
  const CELL: f32 =  25.0;
  var g: vec2f =  pS / CELL;
  var id: vec2f =  floor(g);
  var f: vec2f =  fract(g);
  var h: f32 =  hash21(id + vec2f(0.37, 0.11));
  var present: f32 =  step(h, 0.048);
  if (present < 0.5) { return 0.0; }
  var h2: vec2f =  hash22(id + vec2f(17.0, 31.0));
  var c: vec2f =  vec2f(0.14) + h2 * 0.72;
  var d: vec2f =  (f - c) * CELL;
  var h3: f32 =  hash11(h * 91.7 + 3.1);
  var h4: f32 =  hash11(h * 37.3 + 11.9);
  var sigma: f32 =  mix(1.35, 2.25, h3 * h3);
  var core: f32 =  exp(-dot(d, d) / (2.0 * sigma * sigma));
  var glow: f32 =  exp(-dot(d, d) / (2.0 * 5.5 * 5.5)) * 0.12;
  var amp: f32 =  mix(0.06, 0.76, pow(h4, 3.5));
  // A few brighter stars get a very short engraved cross glint.
  var cross: f32 =  0.0;
  if (h4 > 0.86) {
    cross = exp(-abs(d.x) / 3.6) * exp(-abs(d.y) / 0.95) + exp(-abs(d.y) / 3.6) * exp(-abs(d.x) / 0.95);
    cross *= 0.22 * smoothstep(0.86, 0.98, h4);
  }
  var twCyc: f32 =  floor(mix(4800.0, 15800.0, h3));
  var tw: f32 =  0.84 + 0.16 * sin(dayPhase(twCyc, t) + h4 * TAU);
  return (core + glow + cross) * amp * tw;
}

// Forward map for particles and ribbons, inverse map for procedural density.
// frame.fx = exposure, collapse progress, expansion radius, change of winding.

fn disk(p: vec2f) -> f32 {
  var dv: vec2f =  p - SHADOW_C;
  var orbital: vec2f =  invTilt(dv) / SHADOW_R;
  var rho: f32 =  length(orbital);
  var phi: f32 =  atan2(orbital.y, orbital.x);
  var t: f32 =  frame.time;

  var sd: f32 =  shadowSD(p);
  if (sd < -0.006) { return 0.; }
  var outside: f32 =  smoothstep(-0.006, 0.026, sd);

  // Shared flow state.
  var om: f32 =  orbSpeed(rho);
  // Early on, th advances at the orbital Keplerian rate. After a few minutes the
  // differential twist saturates smoothly (tanh) into a bounded spiral offset
  // while the whole dust field keeps rotating at OM_MID. This keeps long-running
  // sessions free of infinitely wound, aliased hairline rings. The particle
  // layer continues true Keplerian differential orbits indefinitely.
  var th: f32 =  orbitalPhase(om, t);
  // Radial coordinates stay bounded for numerically clean rendering at any uptime.
  // Inward motion in the backdrop comes from bounded travelling density waves
  // (waveIn below); the GPU particle layer adds the orbiting dust streams.
  var rf: f32 =  rho;
  var cw: f32 =  crescentWeight(phi);
  var cb: f32 =  crescentBroad(phi);

  // Flow angle. A gentle log-spiral offset keeps the dust lanes organic.
  var aF: f32 =  phi + th + 0.46 * log(max(rho, 0.98));
  var dirF: vec2f =  vec2f(cos(aF), sin(aF));
  // Rotated unit directions for nearby flow layers (avoids extra trig calls).
  var dirF2: vec2f =  vec2f(dirF.x * 0.921061 - dirF.y * 0.389418, dirF.x * 0.389418 + dirF.y * 0.921061);
  var dirF3: vec2f =  vec2f(dirF.x * 0.968912 + dirF.y * 0.247404, -dirF.x * 0.247404 + dirF.y * 0.968912);
  var cF: vec2f =  dirF * 1.85 + vec2f(rf * 3.35, -rf * 3.35);

  // 1) Swirling dust clouds and fine plasma filaments (differential flow).

  var nCloud: f32 =  fbm4(cF + vec2f(2.7, 8.1));
  var nFine: f32 =  fbm4(dirF2 * 3.35 + vec2f(rf * 7.60, -rf * 7.60) + vec2f(5.2, 1.4));
  var nTiny: f32 =  fbm3(dirF3 * 5.80 + vec2f(rf * 14.5, -rf * 14.5) + vec2f(9.1, 4.3));
  // Inward-propagating density wave: phase = rho*K + omega*t, so crests travel
  // toward the horizon. Trig phases stay bounded and loop seamlessly each day.
  var waveIn: f32 =  0.5 + 0.5 * sin(rho * 9.0 + dayPhase(1800.0, t) + 1.25 * sin(2.0 * phi + 0.42 * th) + 0.55 * sin(3.0 * phi - th + rho * 2.2));

  var rIn: f32 =  smoothstep(1.035, 1.20, rho);
  var rOut: f32 =  1.0 - smoothstep(2.65, 4.05, rho);
  var discBand: f32 =  rIn * rOut;
  var sideBias: f32 =  0.26 + 0.74 * pow(abs(sin(phi)), 1.4);
  var swirlAng: f32 =  0.022 + 0.84 * cb + 0.060 * sideBias;

  // Soft dust cloud: thresholded so much of the field stays true black.
  var cloud: f32 =  smoothstep(0.52, 0.80, nCloud);
  var cloudWisp: f32 =  cloud * (0.50 + 0.70 * smoothstep(0.38, 0.72, nFine)) * (0.72 + 0.44 * waveIn);
  // Fine ridged filaments: stretched, curling plasma streamers.
  var fil1: f32 =  ridge(nFine, 6.0);
  var fil2: f32 =  ridge(nTiny, 4.5);
  var filMask: f32 =  smoothstep(0.47, 0.57, nCloud) * (1.0 - smoothstep(0.60, 0.78, nCloud) * 0.60);
  var dustSwirl: f32 =  discBand * swirlAng * (
      0.17 * cloudWisp
    + 0.37 * fil1 * filMask * (0.55 + 0.45 * cloud) * (0.78 + 0.36 * waveIn)
    + 0.11 * fil2 * filMask * fil1 * (0.78 + 0.36 * waveIn)
  );

  // Inner turbulent wake around the rim; almost absent on the right so the
  // shadow keeps its deep black silhouette.
  var wake: f32 =  exp(-square((rho - 1.15) / 0.17));
  var wakeW: f32 =  wake * (0.018 + 0.982 * cb);
  dustSwirl += wakeW * (0.085 * cloudWisp + 0.185 * fil1 * (0.35 + 0.65 * filMask));

  // 2) Faint outer dust lanes, mostly above and below the hole.

  var aO: f32 =  phi + th * 0.86 + 0.75 * log(max(rho, 0.98));
  var rfO: f32 =  rho;
  var cO: vec2f =  flowCoord(aO, 1.12, 2.05, rfO) + vec2f(6.4, 2.9);
  var nOuter: f32 =  fbm2(cO);
  var nOuter2: f32 =  fbm2(flowCoord(aO + 0.3, 2.7, 5.2, rfO) + vec2f(1.7, 14.2));
  var outerBand: f32 =  smoothstep(1.42, 1.85, rho) * (1.0 - smoothstep(2.85, 4.10, rho));
  var outerAng: f32 =  0.10 + 0.90 * pow(abs(sin(phi)), 1.45);
  var outerDust: f32 =  outerBand * outerAng * (
      0.022 * smoothstep(0.54, 0.84, nOuter)
    + 0.030 * ridge(nOuter2, 4.2) * smoothstep(0.48, 0.70, nOuter)
  );

  // 3) Broken lensed arcs. Radial bands warp organically; the gaps rotate with
  //    the orbital differential flow, so arcs creep and shear instead of looping.

  var arcWarp: f32 =  rho
    + 0.030 * sin(3.0 * phi + 0.7 + 0.8 * sin(rho * 1.20))
    + 0.017 * sin(5.0 * phi - 1.4 + 0.6 * sin(rho * 0.73 + 1.0))
    + 0.009 * sin(2.0 * phi + 2.1 + dayPhase(826.0, t))
    + 0.006 * sin(7.0 * phi + 0.3 + 0.4 * sin(rho * 1.9 + dayPhase(413.0, t)));
  var bp: f32 =  arcWarp * 7.15;
  var bid: f32 =  floor(bp);
  var bf: f32 =  fract(bp);
  var bd: f32 =  bf - 0.5;
  var bandCore: f32 =  exp(-(bd * bd) / (0.060 * 0.060));
  var bandHalo: f32 =  exp(-(bd * bd) / (0.195 * 0.195));
  var bh1: f32 =  hash11(bid * 7.31 + 2.17);
  var bh2: f32 =  hash11(bid * 3.73 + 9.41);
  var bandOn: f32 =  smoothstep(0.52, 0.76, bh1);
  var cGap: vec2f =  vec2f(cos(phi + th), sin(phi + th)) * 1.38 + vec2f(bid * 13.7, bid * 5.3);
  var gapN: f32 =  fbm3(cGap + vec2f(0.0, bid * 3.1));
  var gapN2: f32 =  vnoise(cGap * 2.13 + vec2f(bid * 4.7, 11.0));
  var gapFine: f32 =  vnoise(cGap * 5.30 + vec2f(bid * 7.1, 2.3));
  // Organic pinch: bend each arc locally and break it into dusty stretches.
  bd += 0.075 * (gapN - 0.5);
  bandCore = exp(-(bd * bd) / (0.060 * 0.060));
  bandHalo = exp(-(bd * bd) / (0.195 * 0.195));
  var gap: f32 =  smoothstep(0.545 + 0.09 * bh2, 0.715 + 0.09 * bh2, gapN + 0.12 * (gapN2 - 0.5) + 0.14 * (gapFine - 0.5));
  var arcRad: f32 =  smoothstep(1.10, 1.21, rho) * (1.0 - smoothstep(2.30, 3.12, rho));
  var arcFade: f32 =  1.0 - 0.48 * smoothstep(1.75, 2.75, rho);
  var arcGain: f32 =  0.24 + 0.76 * bh2;
  var arcSide: f32 =  0.38 + 0.34 * pow(abs(sin(phi)), 1.2) + 0.44 * cb;
  // Right-side arcs break up first so they never read as clean concentric rings.
  arcSide *= 1.0 - 0.34 * smoothstep(0.02, 0.96, orbital.x);
  var arcDustTex: f32 =  (0.50 + 0.62 * gapN2 + 0.22 * nFine) * (0.56 + 0.64 * gapFine);
  var arcs: f32 =  bandCore * gap * bandOn * arcGain;
  var arcLum: f32 =  arcs * arcRad * arcFade * arcSide * arcDustTex * 0.24;
  arcLum += bandHalo * gap * bandOn * arcGain * arcRad * arcFade * arcSide * 0.016;

  // Fine dusty veil bound to stronger arcs.
  var arcVeil: f32 =  bandHalo * arcRad * arcFade * arcSide * smoothstep(0.40, 0.78, gapN) * 0.018;

  // 4) Bright asymmetric accretion crescent hugging the left rim.

  var aC: f32 =  phi + th + 0.30 * log(max(rho, 0.98));
  var dirC: vec2f =  vec2f(cos(aC), sin(aC));
  var dirC2: vec2f =  vec2f(dirC.x * 0.939373 - dirC.y * 0.342898, dirC.x * 0.342898 + dirC.y * 0.939373);
  var dirC3: vec2f =  vec2f(dirC.x * 0.988771 + dirC.y * 0.149438, -dirC.x * 0.149438 + dirC.y * 0.988771);
  var cC: vec2f =  dirC * 2.65 + vec2f(rf * 5.40, -rf * 5.40);
  var nCr: f32 =  fbm4(cC + vec2f(4.1, 7.7));
  var nCrF: f32 =  fbm3(dirC2 * 5.8 + vec2f(rf * 13.5, -rf * 13.5) + vec2f(8.8, 2.6));
  var nCrR: f32 =  vnoise(dirC3 * 3.1 + vec2f(rf * 9.2, -rf * 9.2) + vec2f(1.9, 12.5));

  var dR: f32 =  rho - 1.0;
  var coreR: f32 =  exp(-(dR - 0.072) * (dR - 0.072) / (0.058 * 0.058));
  var bodyR: f32 =  exp(-(dR - 0.122) * (dR - 0.122) / (0.165 * 0.165));
  var haloR: f32 =  exp(-(dR - 0.230) * (dR - 0.230) / (0.360 * 0.360));
  var ringR: f32 =  exp(-(dR - 0.018) * (dR - 0.018) / (0.019 * 0.019));

  // Turbulent brightness structure: dense bright clumps, dust lanes, fine grain.
  var cresTex: f32 =  0.30 + 0.94 * smoothstep(0.34, 0.68, nCr);
  cresTex *= 0.56 + 0.78 * nCrF;
  cresTex *= 0.74 + 0.20 * sin(phi * 7.0 + nCr * 4.0 + dayPhase(690.0, t));
  var cresLum: f32 =  cw * (
      1.82 * coreR
    + 0.74 * bodyR
    + 0.14 * haloR
  ) * cresTex;
  cresLum += cw * ringR * (0.30 + 0.30 * nCrR);

  // Thin inner rim that wraps faintly around the rest of the shadow.
  var faintRim: f32 =  ringR * 0.050 + exp(-square((rho - 1.085) / 0.095)) * 0.016;
  faintRim *= 0.34 + 0.66 * smoothstep(0.42, 0.74, nCr) * (0.65 + 0.35 * nCrF);

  // 5) Only the soft light envelope is fixed in the tilted scene.

  var q: vec2f =  orbital;
  var fs: f32 =  (-q.x - 0.95) / 2.48;                 // 0 at rim, 1 at left needle tip
  var centerY: f32 =  0.078 + 0.040 * fs + 0.026 * sin(fs * 4.6 + 0.4);
  var halfW: f32 =  0.050 + 0.505 * pow(max(1.0 - fs, 0.0), 1.08);
  var fv: f32 =  (q.y - centerY) / halfW;
  var fanMask: f32 =  smoothstep(0.004, 0.045, fs) * (1.0 - smoothstep(0.80, 0.995, fs));
  var wedge: f32 =  exp(-fv * fv * 1.42);
  var fanRise: f32 =  0.16 + 0.84 * pow(max(1.0 - fs, 0.0), 0.88);
  var light: f32 =  wedge * fanMask * fanRise;
  var fanHalo: f32 =  exp(-fv * fv * 0.74) * fanMask * (1.0 - smoothstep(0.52, 0.94, fs));
  var fanLum: f32 =  0.0;
  if (light + fanHalo > 0.00001) {
    // Overlap two advected fields to bound shear. At a handoff the same
    // field has full weight on both sides, with zero blend derivative.
    var epoch: f32 =  floor(t / FAN_STEP);
    var w: f32 =  smoothstep(0.0, 1.0, fract(t / FAN_STEP));
    var a: f32 =  fanTexture(rho, phi + th, om, epoch);
    var b: f32 =  fanTexture(rho, phi + th, om, epoch + 1.0);
    var moving: f32 =  mix(a, b, w);
    // Preserve contrast during overlap. The disc detail excludes waveIn.
    moving = max(0.0, 0.50 + (moving - 0.50) * inverseSqrt(1.0 - 2.0*w*(1.0-w)));
    var disc: f32 =  0.45 * cloud + 0.70 * fil1 * (0.30 + 0.70 * filMask) + 0.55 * fil2 * fil1;
    fanLum = light * (moving * (0.88 + 0.84 * disc) + 0.31 * disc);
    fanLum += fanHalo * smoothstep(0.45, 0.87, moving) * 0.028;
  }
  // Keep the fan readable: calm the broad swirl where the fan wedge cuts through it.
  dustSwirl *= 1.0 - 0.58 * clamp(wedge * fanMask, 0.0, 1.0);

  // 6) Sparse lensed stars + subtle dusty fringe outside the main structure.

  var stars: f32 =  starField(p, orbital, rho, phi, t);
  var starMask: f32 =  smoothstep(1.06, 1.22, rho);
  stars *= starMask;

  // 7) Assemble luminance. R=G=B so the scene stays strictly monochrome.

  var dustLum: f32 =  0.0;
  dustLum += cresLum * 0.78;
  dustLum += faintRim;
  dustLum += dustSwirl * 0.48;
  dustLum += outerDust;
  dustLum += arcLum;
  dustLum += arcVeil;

  // Multi-scale dust grain: breaks soft gradients into a fine granular bed.
  var gLow: f32 =  vnoise(p * 0.31 + vec2f(13.7 + 2.6 * sin(dayPhase(140.0, t)), 5.9 + 2.2 * cos(dayPhase(97.0, t))));
  var gHi: f32 =  vnoise(p * 0.83 + vec2f(29.1 + 4.0 * sin(dayPhase(310.0, t)), 17.3 + 3.3 * cos(dayPhase(233.0, t))));
  dustLum *= 0.76 + 0.30 * gLow + 0.22 * gHi;
  dustLum += (vnoise(p * 1.7 + vec2f(4.0, 8.0)) - 0.5) * min(dustLum, 0.55) * 0.16;
  // The fan already carries grain in its own moving coordinates.
  var lum: f32 =  dustLum + fanLum + stars * 0.92;
  lum = max(lum, 0.0) * outside;
  // Remove the faintest residue so open space stays OLED black.
  lum = max(lum - 0.0022, 0.0) * 1.012;

  // Filmic shoulder: protects the crescent highlight while keeping deep shadows.
  var mapped: f32 =  1.0 - exp(-lum * 1.14);
  mapped = pow(mapped, 0.96);
  mapped = clamp(mapped, 0.0, 1.0);
  return mapped;
}
fn bell(x: f32) -> f32 { return exp(-x*x); }

// Front and rear skins of an expanding turbulent shell. Follow a projected
// ray to each surface, then evaluate the density in its moving coordinates.
// Distinct velocities, inclinations and depth parallax separate the layers.
fn skin(uv: vec2f, age: f32, layer: f32, curl: f32) -> f32 {
  var zoom: f32 = 1.+layer*(0.24-0.19*exp(-1.8*age));
  // Broad, unequal lobes on the near and far sides of the folded shell.
  var dir: vec2f = uv/max(0.0001,length(uv));
  zoom*=1.+0.095*dir.x-0.10*dir.y+0.085*sin(4.6*dir.x-3.5*dir.y+layer+0.52*age);
  var p: vec2f = uv/zoom;
  var radius: f32 = length(p);
  if (radius>1.64) { return 0.; }
  var z: f32 = layer*sqrt(max(0.003,1.0-0.79*radius*radius));
  var ray: vec3f = vec3f(p,z);
  ray = vec3f(ray.x,turn(ray.yz,(0.14+0.16*sin(0.91*age))*radius));
  ray = vec3f(turn(ray.xz,0.11*sin(1.16*age+layer)*radius),ray.y).xzy;
  var x: f32 = length(ray.xy);
  var n: vec2f = ray.xy/max(0.0001,x);
  var twist: f32 = 0.19*age+0.57*x+curl*6.3/(0.54+x)+0.37*ray.z;
  twist+=0.10*sin(4.7*ray.x+2.3*ray.y+layer+1.38*age)*exp(-0.15*age);
  var v: vec2f = turn(n,twist);
  var q: vec2f = v*x; var base = vec2f(8.3,5.6)*layer;
  var knots: f32 = fbm3(3.65*q+base+vec2f(0.34*ray.z,0.19*age));
  var flow: vec2f = turn(v,0.44*(knots-0.5)+0.075*sin(7.*x-1.7*age+ray.z*2.));
  var beams: f32 = fbm3(flow*13.5+q*2.9+base+vec2f(knots));
  var plasma: f32 = fbm3(q*21.+vec2f(3.4*knots)+base+vec2f(age*0.42,ray.z));
  var fine: f32 = fbm3(flow*42.+q*9.7+vec2f(3.9*beams+plasma));
  var fil: f32 = ridge(fine,4.6);
  var rays: f32 = smoothstep(0.34,0.84,0.75*beams+0.25*knots);
  var body: f32 = (0.06+1.18*rays)*(0.23+0.77*plasma)*(0.46+1.25*fil);
  // Thin, uneven folds travel at different radial speeds.
  var shell: f32 = x-0.78-0.35*(knots-0.5)-0.10*(plasma-0.5)-0.045*sin(1.7*age+layer);
  var edge: f32 = 0.70*bell(shell/0.074)+0.62*bell(shell/0.015)+0.32*bell((shell+0.14)/0.025);
  body+=edge*(0.12+rays)*(0.34+1.64*fine);
  var dust: f32 = vnoise(q*690.+base);
  return body*(0.6+0.8*dust)*exp(-1.19*x*x)*(1.-smoothstep(1.18,1.64,radius));
}

// A caustic has a thin white spine, a softer pair of streamers, and a
// finite leading tip. Bend is strongest close to the collapsed horizon.
fn lance(q: vec2f, span: f32, width: f32, bend: f32, skew: f32) -> f32 {
  var x: f32 = abs(q.x);
  var lengthPx: f32 = span*(1.+skew*sign(q.x));
  var u: f32 = x/max(1.,lengthPx);
  if (u>=1.) { return 0.; }
  var v: f32 = q.y-bend*q.x/(1.+x/175.);
  var w: f32 = width*(1.-0.83*u)+0.93;
  var spine: f32 = bell(v/w);
  var split: f32 = bell((abs(v)-2.2*w)/(0.51*w+0.41));
  return (1.-smoothstep(0.50,1.,u))*(2.75*spine+0.26*split+
         0.47*bell(v/(w*4.9))+0.12*bell(v/(w*15.)))/(1.+0.00145*x);
}

// Stable angular strata, each scattering the front into its own narrow
// range of directions. Length, inclination, opening and afterglow differ.
fn sheaf(a: f32, count: f32, r: f32, front: f32, age: f32, width: f32) -> f32 {
  var cell: f32 = a*count;
  var pair: vec2f = hash22(vec2f(modulo(floor(cell),count),count*0.73));
  var drift: f32 = 0.11*sin(5.7*pair.y+0.0025*r+2.8*age);
  var f: f32 = fract(cell);
  var off: f32 = f-(0.20+0.60*pair.x+drift);
  var reachPx: f32 = front*(0.45+0.82*pair.y);
  var u: f32 = r/max(1.,reachPx);
  var cut: f32 = (1.-smoothstep(0.78,1.,u))*smoothstep(0.,0.12,min(f,1.-f));
  var transverse: f32 = off*r*(TAU/count);
  var w: f32 = 1.18+width*(0.36+pair.x)*(1.-0.81*min(1.,u));
  var hair: f32 = bell(transverse/w);
  var veil: f32 = bell(transverse/(4.8*w));
  var head: f32 = bell((u-0.77)/0.17);
  return (hair*(0.85+0.86*head)+0.19*veil)*cut*(0.19+1.32*pair.y*pair.y);
}

fn radiation(d: vec2f, r: f32, t: f32, age: f32) -> f32 {
  var spark: f32 = smoothstep(2.610,2.650,t);
  var front: f32 = 204.+min(age*108000.,3150.);
  if (spark<=0. || age>1.07 || r>front*1.45) { return 0.; }
  var hot: f32 = smoothstep(0.,0.012,age);
  var decay: f32 = exp(-4.6*age)*(1.-smoothstep(0.74,1.07,age));
  var span: f32 = front*(1.-0.16*smoothstep(0.12,0.64,age));
  // The old disc tilt is the principal axis. Unequal polar lobes cut
  // across that axis; their fine strands fan out with the light front.
  var blades: f32 = lance(d,span,7.2,0.062,-0.13)
    +0.91*lance(turn(d,1.12),span*0.79,4.9,-0.19,0.22)
    +0.74*lance(turn(d,-0.62),span*0.64,3.6,0.16,-0.29)
    +0.62*lance(turn(d,-1.47),span*0.47,2.3,-0.13,0.14);
  var a: f32 = atan2(d.y,d.x)/TAU+0.5;
  var winding: f32 = 0.026/(1.+r/132.)+0.024*age/(1.+r/450.);
  var rad: f32 = a+winding;
  var fine: f32 = 1.35*sheaf(rad,29.,r,front*0.86,age,7.4)
       +0.94*sheaf(rad+0.151,79.,r,front*0.73,age,3.4)
       +0.65*sheaf(rad+0.328,197.,r,front*0.68,age,1.38);
  var lobes: f32 = 0.77+0.28*cos(3.*TAU*a+0.66)+0.24*cos(5.*TAU*a+0.83);
  var needles: f32 = fine*lobes*(1.+0.44*hot)/(1.+0.0011*r);
  return spark*decay*((0.92+0.81*hot)*blades+(0.79+1.19*hot)*needles);
}

fn releaseLight(p: vec2f) -> f32 {
  var t: f32 = frame.nova; var age = max(0.,t-2.65); var spread = frame.fx.z;
  var d: vec2f = turn(p-origin,-0.10);
  var radial: f32 = length(d);
  var critical: f32 = smoothstep(1.93,2.65,t)*exp(-7.*age);
  // At the held instant the photon ring is already broken into hot spikes.
  var ign: f32 = smoothstep(2.61,2.65,t);
  var nucleus: f32 = bell((radial-28.)/4.6)+0.3*bell((radial-38.)/15.);
  var light: f32 = critical*(0.46*exp(-radial/83.)+1.5*nucleus+
            0.52*exp(-abs(d.y)/3.4-abs(d.x)/185.)+ign*2.9*bell(radial/34.));
  light+=radiation(d,radial,t,age);
  if (age<=0.) { return light; }
  // One short, localized peak. The primary shock outruns a slower,
  // folded pressure shell, both well ahead of the massive particle layer.
  var impulse: f32 = smoothstep(0.,0.009,age)*exp(-7.1*age);
  light+=impulse*(5.7*bell(radial/(74.+184.*spread))+1.36*exp(-radial/388.));
  var tilted: vec2f = d/vec2f(1.,0.91);
  var r: f32 = length(tilted);
  var n: vec2f = tilted/max(0.001,r);
  if(age<1.6) {
    var ripple: f32 = fbm3(n*7.2+vec2f(0.38*age));
    var varR: f32 = ripple-0.5;
    var wave: f32 = 38.+3060.*(1.-exp(-3.54*age));
    var echo: f32 = 35.+2690.*(1.-exp(-1.89*age));
    var front: f32 = r-wave*(1.+0.026*varR+0.026*n.y);
    var second: f32 = r-echo*(1.+0.058*varR-0.063*n.x);
    var kick: f32 = smoothstep(0.,0.014,age)*exp(-1.25*age)*(1.-smoothstep(0.99,1.6,age));
    var caustic: f32 = 1.69*bell(front/4.3)+0.48*bell(front/21.)
        +0.37*bell((front+0.044*wave)/3.4);
    var wake: f32 = 0.86*bell(second/6.4)+0.25*bell(second/43.);
    light+=kick*(caustic*(0.58+ripple)+wake*(1.46-ripple));
  }
  var alive: f32 = smoothstep(0.,0.18,age)*(1.-smoothstep(6.36,8.98,t));
  if (alive<=0.) { return light; }
  var size: f32 = 34.+1600.*spread;
  var uv: vec2f = tilted/size;
  var curl: f32 = smoothstep(1.86,6.15,age);
  var nearGas: f32 = skin(uv,age,1.,curl);
  var farGas: f32 = skin(uv,age,-1.,curl);
  var volume: f32 = nearGas+0.78*farGas*exp(-1.12*nearGas);
  light+=alive*(volume*(1.06+0.60*exp(-age))+0.28*exp(-radial/(79.+122.*spread)));
  return light;
}

@fragment fn density(@builtin(position) pixel: vec4f) -> @location(0) vec4f {
  var p: vec2f = vec2f(pixel.x/1920.*W,(1.-(1200.-pixel.y)/1200.)*H);
  var source: vec2f = p;
  var c: f32 = frame.fx.y;
  var rho: f32 = 0.;
  if(c>0.) {
    var q: vec2f = traceBack(localAt(source),c);
    rho=length(q);
    source=designAt(q);
  }
  var value: f32 = 0.;
  if(c<=0. || rho<5.8) {
    value=disk(source);
    if(c>0.) {
      // Let the transported structures stay legible as area contracts.
      var fade: f32 = 1.-smoothstep(4.82,5.8,rho);
      var pressure: f32 = smoothstep(0.2,0.97,c);
      value*=fade*(1.+pressure*0.52)*(1.-0.88*smoothstep(0.05,0.55,frame.fx.z));
      var veil: f32 = smoothstep(1.02,1.22,rho)*(1.-smoothstep(2.75,4.0,rho));
      if(veil>0.) {
        var q: vec2f = localAt(source);
        var a: f32 = atan2(q.y,q.x)+orbitalPhase(orbSpeed(rho),frame.time);
        var v: vec2f = vec2f(cos(a),sin(a));
        var plume: f32 = fbm3(2.5*v+vec2f(3.7,-5.3)*rho);
        var hair: f32 = ridge(fbm2(6.3*v+vec2f(14.1,21.5)*rho+vec2f(1.4*plume)),4.);
        value+=pressure*veil*(0.06+0.77*hair)*smoothstep(0.32,0.79,plume)*(1.-frame.fx.z);
      }
      value=min(1.,value);
    }
  }
  var added: f32 = 0.;
  if (frame.nova>1.93) { added+=releaseLight(p); }
  return vec4f(vec3f(1.-(1.-value)*exp(-added)),1.);
}
