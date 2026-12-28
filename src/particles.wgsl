const SCENE: vec2f =  vec2f(3840.0, 2400.0);
const C: vec2f =  vec2f(2050.0, 1090.0);
const R: vec2f =  vec2f(518.0, 432.0);
const TILT: f32 =  0.10;
const TAU: f32 =  6.283185307179586;
const PI: f32 =  3.141592653589793;
fn rotT(v: vec2f) -> vec2f {
  var c: f32 =  cos(TILT); var s =  sin(TILT);
  return vec2f(c * v.x - s * v.y, s * v.x + c * v.y);
}
fn wrapPi(a: f32) -> f32 { return a - TAU * floor((a + PI) / TAU); }
fn crescentWeight(phi: f32) -> f32 {
  var d1: f32 =  wrapPi(phi - 0.86 * PI);
  var d2: f32 =  wrapPi(phi - 0.48 * PI);
  var d3: f32 =  wrapPi(phi - 1.23 * PI);
  var mainW: f32 =  exp(-(d1 * d1) / (2.0 * 0.56 * 0.56));
  var lowerW: f32 =  0.45 * exp(-(d2 * d2) / (2.0 * 0.28 * 0.28));
  var upperW: f32 =  0.25 * exp(-(d3 * d3) / (2.0 * 0.24 * 0.24));
  return clamp(mainW + lowerW + upperW, 0.0, 1.0);
}
// Fixed fan illumination field on the left (same shape as the backdrop fan).
// It never moves: orbiting dust is lit only while it passes through it.
fn fanField(q: vec2f) -> f32 {
  var fs: f32 =  (-q.x - 0.95) / 2.48;
  var centerY: f32 =  0.078 + 0.040 * fs + 0.026 * sin(fs * 4.6 + 0.4);
  var halfW: f32 =  0.050 + 0.505 * pow(max(1.0 - fs, 0.0), 1.08);
  var fv: f32 =  (q.y - centerY) / halfW;
  var wedge: f32 =  exp(-fv * fv * 1.42);
  var fMask: f32 =  smoothstep(0.004, 0.045, fs) * (1.0 - smoothstep(0.80, 0.995, fs));
  var fRise: f32 =  0.16 + 0.84 * pow(max(1.0 - fs, 0.0), 0.88);
  return wedge * fMask * fRise;
}
// Forward map for particles and ribbons, inverse map for procedural density.
// frame.fx = exposure, collapse progress, expansion radius, change of winding.
fn flight(q: vec2f, seed: f32, tail: f32) -> vec3f {
  var r: f32 = max(0.001,length(q));
  var h: f32 = fract(seed*437.43+0.173); var j = fract(seed*173.22+0.31);
  var depth: f32 = 2.*j-1.;
  var age: f32 = max(0.,frame.nova-2.65);
  var shell: f32 = mix(0.10+1.53*h,0.87+0.18*h,smoothstep(0.72,0.93,fract(seed*78.17)));
  var radial: f32 = sqrt(max(0.045,1.-depth*depth));
  var curl: f32 = smoothstep(1.86,6.12,age);
  // Outbound tails lie closer to the core. As radial velocity reverses,
  // the same particles trail on the outer side of the returning spiral.
  var wake: f32 = 0.065+0.31*exp(-1.15*age);
  var drift: f32 = tail*(0.07+0.22*curl+0.04*depth);
  var angle: f32 = -12.8/(0.37+r*sqrt(r))-0.24*age-5.8*curl/(0.68+shell)
               +0.43*depth+drift;
  var n: vec2f = turn(q/r,angle);
  var lobes: f32 = sin(9.*n.x+7.*n.y+0.7*age)+0.55*sin(15.*n.y-2.7*shell+age);
  n=turn(n,0.085*lobes+0.05*sin(17.*n.x+8.*depth+1.7*age));
  var thrust: f32 = 1.+0.09*lobes+0.115*n.x-0.087*n.y;
  // Leading grains and denser knots leave at different radial speeds.
  thrust*=1.+(h-0.5)*0.42*exp(-1.46*age);
  var v: vec3f = vec3f(n*radial,depth)*shell*thrust;
  v = vec3f(v.x,turn(v.yz,0.20+0.18*sin(age*0.92)));
  var zoom: f32 = 1./max(0.52,1.-0.25*frame.fx.z*v.z);
  var lengthScale: f32 = 1.+tail*mix(-wake,0.22,curl);
  return vec3f(turn(v.xy*vec2f(1.,0.90),0.10)*(1590.*frame.fx.z*zoom*lengthScale),zoom);
}
const T_INNER: f32 =  86.0;
const R_INNER: f32 =  1.1;
const ROT_K: f32 =  TAU / T_INNER * 1.153689732987167;
fn shadowSD(p: vec2f) -> f32 {
  var d: vec2f =  p - C;
  var cs: f32 =  cos(TILT); var sn =  sin(TILT);
  var q: vec2f =  vec2f(cs * d.x + sn * d.y, -sn * d.x + cs * d.y) / R;
  var ang: f32 =  atan2(q.y, q.x);
  var edge: f32 =  1.0 + 0.020 * sin(3.0 * ang + 0.7) + 0.011 * sin(5.0 * ang - 1.4) + 0.006 * sin(2.0 * ang + 2.1);
  edge += 0.030 * smoothstep(-0.10, 0.90, q.x) * (1.0 - 0.35 * abs(q.y));
  edge -= 0.012 * (1.0 - smoothstep(-0.90, 0.10, q.x));
  return length(q) / edge - 1.0;
}

struct Point {
  @builtin(position) position: vec4f,
  @location(0) center: vec2f, @location(1) pc: vec2f,
  @location(2) px: f32, @location(3) alpha: f32,
  @location(4) spike: f32, @location(5) kind: f32,
}
fn clip(p:vec2f) -> vec4f {
  return vec4f(p.x/SCENE.x*2.-1.,1.-p.y/SCENE.y*2.,0.,1.);
}
@vertex fn points(@builtin(vertex_index) id: u32,
              @location(0) aA: vec4f, @location(1) aB: vec4f, @location(2) aC: vec4f) -> Point {
  var t: f32 =  max(frame.time, 0.0);
  var kind: f32 =  aA.w;
  var seed: f32 =  aA.z;
  var pos: vec2f =  vec2f(0.0);
  var sizePx: f32 =  1.4;
  var alpha: f32 =  0.0;
  var spike: f32 =  0.0;
  if (kind < 0.5) {
    // Swirling disc dust: differential orbit with slow inward drift.
    var phi0: f32 =  aA.x;
    var r0: f32 =  max(aA.y, 1.09);
    var life: f32 =  max(aB.z, 1.0);
    var twK: f32 =  aC.w;
    var age: f32 =  fract(t / life + aC.x);
    var env: f32 =  smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.86, 1.0, age));
    var driftRadius: f32 =  clamp(aC.y, 0.0, max(0.0, r0 - 1.06));
    var r: f32 =  max(r0 - driftRadius * age, 1.055);
    var K: f32 =  ROT_K * aC.z * life;
    var travel: f32 =  K * age * inverseSqrt(r0);
    if (driftRadius > 0.0002) {
      travel = K * (2.0 / driftRadius) * (inverseSqrt(r) - inverseSqrt(r0));
    }
    var phi: f32 =  phi0 - travel;
    phi += 0.030 * sin(3.0 * phi0 + seed * 17.0 + t * 0.034)
         + 0.014 * sin(5.0 * phi0 - seed * 31.0 - t * 0.049);
    r += 0.017 * sin(4.0 * phi0 + seed * 23.0 - t * 0.043)
       + 0.008 * sin(7.0 * phi0 + seed * 11.0 + t * 0.058);
    r = max(r, 1.035);
    var orbital: vec2f =  r * vec2f(cos(phi), sin(phi));
    pos = C + rotT(orbital * R);
    var cw: f32 =  crescentWeight(phi);
    var fw: f32 =  fanField(orbital);
    var lit: f32 =  clamp(cw + 0.85 * fw, 0.0, 1.0);
    var radW: f32 =  mix(1.14, 0.50, smoothstep(1.14, 3.25, r0));
    var tw: f32 =  0.80 + 0.20 * sin(t * twK + seed * TAU + age * 8.0);
    alpha = aB.y * env * radW * mix(0.40, 1.0, lit) * tw * 1.0;
    sizePx = aB.x * (0.86 + 0.20 * inverseSqrt(max(r, 1.0))) * (1.0 + 0.24 * fw);
  } else if (kind < 1.5) {
    // Hot crescent rim dust: orbits through the angular crescent window.
    var phi0: f32 =  aA.x;
    var r0: f32 =  max(aA.y, 1.028);
    var life: f32 =  max(aB.z, 1.0);
    var age: f32 =  fract(t / life + aC.x);
    var env: f32 =  smoothstep(0.0, 0.075, age) * (1.0 - smoothstep(0.90, 1.0, age));
    var driftRadius: f32 =  clamp(aC.y, 0.0, max(0.0, r0 - 1.03));
    var r: f32 =  max(r0 - driftRadius * age, 1.026);
    var K: f32 =  ROT_K * aB.w * life;
    var travel: f32 =  K * age * inverseSqrt(r0);
    if (driftRadius > 0.0002) {
      travel = K * (2.0 / driftRadius) * (inverseSqrt(r) - inverseSqrt(r0));
    }
    var phi: f32 =  phi0 - travel;
    phi += 0.020 * sin(3.0 * phi0 + seed * 19.0 + t * 0.041)
         + 0.009 * sin(5.0 * phi0 - seed * 29.0 - t * 0.053);
    r += 0.010 * sin(5.0 * phi0 + seed * 27.0 - t * 0.047);
    r = max(r, 1.030);
    var orbital: vec2f =  r * vec2f(cos(phi), sin(phi));
    pos = C + rotT(orbital * R);
    var cw: f32 =  crescentWeight(phi);
    var fw: f32 =  fanField(orbital);
    var lit: f32 =  clamp(cw + 0.60 * fw, 0.0, 1.0);
    var radial: f32 =  mix(1.0, 0.46, smoothstep(1.16, 1.56, r0));
    var tw: f32 =  0.84 + 0.16 * sin(t * aC.w + seed * TAU + age * 10.0);
    alpha = aB.y * env * (0.004 + lit) * radial * tw * 1.0;
    sizePx = aB.x * (0.92 + 0.14 * inverseSqrt(max(r, 1.0))) * (1.0 + 0.20 * fw);
  } else if (kind < 2.5) {
    // Fan-lit orbit dust: same counterclockwise Keplerian orbits as the disc.
    // The left fan is a fixed light field; dust flares only while passing it.
    var phi0: f32 =  aA.x;
    var r0: f32 =  max(aA.y, 1.09);
    var life: f32 =  max(aB.z, 1.0);
    var twK: f32 =  aC.w;
    var age: f32 =  fract(t / life + aC.x);
    var env: f32 =  smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.86, 1.0, age));
    var driftRadius: f32 =  clamp(aC.y, 0.0, max(0.0, r0 - 1.045));
    var r: f32 =  max(r0 - driftRadius * age, 1.04);
    var K: f32 =  ROT_K * max(aB.w, 0.50) * life;
    var travel: f32 =  K * age * inverseSqrt(r0);
    if (driftRadius > 0.0002) {
      travel = K * (2.0 / driftRadius) * (inverseSqrt(r) - inverseSqrt(r0));
    }
    var phi: f32 =  phi0 - travel;
    phi += 0.026 * sin(3.0 * phi0 + seed * 17.0 + t * 0.034)
         + 0.012 * sin(5.0 * phi0 - seed * 31.0 - t * 0.049);
    r += 0.014 * sin(4.0 * phi0 + seed * 23.0 - t * 0.043)
       + 0.007 * sin(7.0 * phi0 + seed * 11.0 + t * 0.058);
    r = max(r, 1.038);
    var orbital: vec2f =  r * vec2f(cos(phi), sin(phi));
    pos = C + rotT(orbital * R);
    var fw: f32 =  fanField(orbital);
    var cw: f32 =  crescentWeight(phi);
    var lit: f32 =  clamp(1.20 * fw + 0.30 * cw, 0.0, 1.0);
    var tw: f32 =  0.84 + 0.16 * sin(t * twK + seed * TAU);
    alpha = aB.y * env * (0.05 + 1.00 * lit) * (0.90 + 0.45 * fw) * tw * 1.0;
    sizePx = aB.x * (0.88 + 0.20 * inverseSqrt(max(r, 1.0))) * (0.95 + 0.55 * fw);
  } else if (kind < 3.5) {
    // Inner disc dust: Keplerian orbit with a small, soft inward drift.
    var phi0: f32 =  aA.x;
    var r0: f32 =  max(aA.y, 1.09);
    var life: f32 =  max(aB.z, 1.0);
    var twK: f32 =  aC.w;
    var age: f32 =  fract(t / life + aC.x);
    var env: f32 =  smoothstep(0.0, 0.10, age) * (1.0 - smoothstep(0.86, 1.0, age));
    var driftRadius: f32 =  clamp(aC.y, 0.0, max(0.0, r0 - 1.045));
    var r: f32 =  max(r0 - driftRadius * age, 1.04);
    var K: f32 =  ROT_K * max(aB.w, 0.50) * life;
    var travel: f32 =  K * age * inverseSqrt(r0);
    if (driftRadius > 0.0002) {
      travel = K * (2.0 / driftRadius) * (inverseSqrt(r) - inverseSqrt(r0));
    }
    var phi: f32 =  phi0 - travel;
    phi += 0.022 * sin(3.0 * phi0 + seed * 19.0 + t * 0.038)
         + 0.010 * sin(5.0 * phi0 - seed * 29.0 - t * 0.051);
    r += 0.012 * sin(5.0 * phi0 + seed * 27.0 - t * 0.047);
    r = max(r, 1.038);
    var orbital: vec2f =  r * vec2f(cos(phi), sin(phi));
    pos = C + rotT(orbital * R);
    var cw: f32 =  crescentWeight(phi);
    var fw: f32 =  fanField(orbital);
    var lit: f32 =  clamp(max(cw, 1.25 * fw), 0.0, 1.0);
    var tw: f32 =  0.84 + 0.16 * sin(t * twK + seed * TAU + age * 9.0);
    alpha = aB.y * env * (0.22 + 0.78 * lit) * (0.86 + 0.14 * (1.0 - age)) * tw * 1.0;
    sizePx = aB.x * (0.82 + 0.26 * (1.0 - age));
  } else {
    // Sparse fixed stars.
    pos = vec2f(aA.x, aA.y);
    var tw: f32 =  0.72 + 0.28 * sin(t * aB.z + aC.x);
    alpha = aB.y * tw * 1.0;
    sizePx = aB.x * (0.95 + 0.08 * sin(t * aB.z * 0.7 + aC.x * 1.7));
    spike = aC.y;
  }
  let vCenter=pos;
  if(kind<3.5 && frame.fx.x>0.) {
    var strength: f32 = frame.fx.x;
    var rim: f32 = 1.-smoothstep(1.09,1.65,aA.y);
    alpha+=aB.y*strength*rim*(0.12+0.32*strength)*smoothstep(0.,0.024,alpha);
    sizePx*=1.+0.44*strength*rim;
  }
  if(frame.fx.y>0.) {
    var c: f32 = frame.fx.y;
    if (kind>3.5) { alpha*=1.-0.84*c; }
    else {
      var j: f32 = fract(seed*173.22+0.31);
      // Radially stratified collapse: sparse grains lag the inner knots.
      var k: f32 = c+c*(1.-c)*0.32*(j-0.5);
      var q: vec2f = localAt(pos);
      pos=designAt(fallIn(q,k));
      var live: f32 = smoothstep(0.,0.022,alpha);
      var compactness: f32 = smoothstep(0.50,1.,k);
      alpha*=1.-0.90*compactness;
      sizePx*=1.-0.62*compactness;
      if(frame.fx.z>0.) {
        var offset: vec3f = flight(q,seed,0.);
        pos+=offset.xy;
        var lift: f32 = smoothstep(0.,0.32,frame.fx.z);
        var visibility: f32 = live*aB.y*(0.38+0.62*j)*offset.z;
        alpha=mix(alpha,visibility,lift);
        sizePx=mix(sizePx,(1.2+1.4*j+4.8*pow(j,30.))*offset.z,lift);
      }
    }
  }

  var out: Point;
  if(alpha<0.0035) { out.position=vec4f(2.,2.,2.,1.); return out; }
  let pc=vec2f(f32(id & 1u), f32(id >> 1u))*2.-vec2f(1.);
  let px=clamp(sizePx,1.,40.);
  return Point(clip(pos+pc*(0.5*px)),vCenter,pc,px,clamp(alpha,0.,1.),spike,kind);
}
@fragment fn grain(In: Point) -> @location(0) vec4f {
  let pc=In.pc;
  var sceneP: vec2f =  In.center + pc * (In.px * 0.5);
  if (shadowSD(sceneP) < 0.006) { discard; }
  var d2: f32 =  dot(pc, pc);
  if (d2 > 1.0) { discard; }
  var core: f32 =  exp(-d2 * 8.5);
  var halo: f32 =  exp(-d2 * 2.7) * (1.0 - smoothstep(0.35, 1.0, d2)) * 0.42;
  var a: f32 =  (core * 0.86 + halo) * In.alpha;
  if (In.kind > 3.5) {
    var sx: f32 =  exp(-pc.y * pc.y * 46.0) * max(0.0, 1.0 - abs(pc.x));
    var sy: f32 =  exp(-pc.x * pc.x * 46.0) * max(0.0, 1.0 - abs(pc.y));
    a += (sx + sy) * In.spike * In.alpha * 0.8;
  }
  if (a < 0.0025) { discard; }
  return vec4f(1.0, 1.0, 1.0, clamp(a, 0.0, 1.0));
}

struct Ribbon {
  @builtin(position) position: vec4f,
  @location(0) scene: vec2f, @location(1) uv: vec3f, @location(2) alpha: f32,
}
@vertex fn ribbons(@builtin(vertex_index) id: u32,
              @location(0) aA: vec4f, @location(1) aB: vec4f, @location(2) aC: vec4f) -> Ribbon {
  var vScene: vec2f;
  var t: f32 =  max(frame.time, 0.0);
  var kind: f32 =  aA.w;
  var seed: f32 =  aA.z;
  var center: vec2f =  vec2f(0.0);
  var tang: vec2f =  vec2f(1.0, 0.0);
  var lenPx: f32 =  aB.x;
  var alpha: f32 =  0.0;
  if (kind < 2.5) {
    var phi0: f32 =  aA.x;
    var r0: f32 =  max(aA.y, 1.06);
    var life: f32 =  max(aB.z, 1.0);
    var age: f32 =  fract(t / life + aC.x);
    var env: f32 =  smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.82, 1.0, age));
    var driftRadius: f32 =  clamp(aC.y, 0.0, max(0.0, r0 - 1.045));
    var r: f32 =  max(r0 - driftRadius * age, 1.04);
    var K: f32 =  ROT_K * max(aB.w, 0.50) * life;
    var travel: f32 =  K * age * inverseSqrt(r0);
    if (driftRadius > 0.0002) {
      travel = K * (2.0 / driftRadius) * (inverseSqrt(r) - inverseSqrt(r0));
    }
    var phi: f32 =  phi0 - travel;
    phi += select(0.026,0.030,kind < 0.5) * sin(3.0 * phi0 + seed * 17.0 + t * 0.034)
         + select(0.012,0.014,kind < 0.5) * sin(5.0 * phi0 - seed * 31.0 - t * 0.049);
    r += 0.015 * sin(4.0 * phi0 + seed * 23.0 - t * 0.043);
    r = max(r, 1.038);
    var cs: f32 =  cos(phi); var sn =  sin(phi);
    var orbital: vec2f =  r * vec2f(cs, sn);
    center = C + rotT(orbital * R);
    tang = normalize(rotT(vec2f(-R.x * sn, R.y * cs)));
    var cw: f32 =  crescentWeight(phi);
    var fw: f32 =  fanField(orbital);
    var radial: f32 =  mix(1.0, 0.42, smoothstep(1.16, 1.56, r0));
    var lit: f32 =  clamp(1.20 * fw + 0.30 * cw, 0.0, 1.0);
    var weight: f32 =  (0.05 + 1.00 * lit) * (0.90 + 0.45 * fw);
    if(kind<0.5) {
      weight=mix(1.12, 0.50, smoothstep(1.16, 3.25, r0)) * mix(0.42, 1.0, clamp(cw + 0.85 * fw, 0.0, 1.0));
    } else if(kind<1.5) {
      weight=(0.004 + clamp(cw + 0.60 * fw, 0.0, 1.0)) * radial;
    }
    var tw: f32 =  0.84 + 0.16 * sin(t * aC.w + seed * TAU + age * 7.0);
    alpha = aB.y * env * weight * tw * 1.0;
    lenPx *= 0.90 + 0.15 * sin(seed * 23.0);
  } else {
    alpha = 0.0;
  }
  var side: f32 =  select(-1.,1.,(id & 1u) != 0u);
  var edge: f32 =  select(-1.,1.,(id & 2u) != 0u);
  var normal: vec2f =  vec2f(-tang.y, tang.x);
  var p: vec2f =  center + tang * (side * lenPx * 0.5) + normal * (edge * aC.z * 0.5);
  // A segmented strip follows the orbital ellipse, extending behind the
  // moving head. The original four-vertex path remains intact at rest.
  if(frame.fx.x>0.) {
    var f: f32 = f32(id/2u)/12.;
    edge=select(-1.,1.,(id & 1u) != 0u);
    side=2.*f-1.;
    var amount: f32 = frame.fx.x;
    var q: vec2f = turn(center-C,-0.1)/R;
    var r: f32 = length(q);
    var arc: f32 = (0.32+1.7*amount*amount)*amount*(0.45+0.8*seed)/pow(r,1.5);
    var bend: f32 = arc*f;
    var radial: vec2f = turn(q,bend);
    var width: f32 = aC.z*(1.+0.65*amount);
    var drift: f32 = 0.018*bend*(seed-0.25);
    var orbit: vec2f = C+rotT(radial*R*(1.+drift)+normalize(radial)*edge*width*0.5);
    // Blend to the curved strip continuously as the exposure grows.
    p=orbit+turn(tang,bend)*(side*lenPx*0.5);
    alpha*=1.-0.68*amount;
    alpha+=amount*aB.y*0.075*smoothstep(0.,0.028,alpha);
    // Side taper is applied after whole-strip culling below.
    vScene=p;
    if(frame.fx.y>0.) {
      var c: f32 = frame.fx.y;
      var trailTail: f32 = f*(0.55+0.45*seed);
      // Sample each section at an earlier radius. Tails stretch out during
      // infall and inside the orbit during recapture, then converge again.
      var k: f32 = c+c*(1.-c)*(frame.fx.w*2.-1.)*0.62*trailTail;
      var jet: f32 = smoothstep(0.,0.35,frame.fx.z);
      var squeeze: f32 = smoothstep(0.46,1.,c);
      var track: vec2f = fallIn(localAt(p),k);
      var head: vec2f = fallIn(q,c);
      var normalPx: vec2f = normalize(head*R)*edge*aC.z*(0.42+0.48*seed);
      p=mix(designAt(track),designAt(head)+rotT(normalPx),jet);
      var glint: f32 = 0.;
      if(frame.fx.z>0.) {
        var dust: vec3f = flight(q,seed,trailTail);
        var age: f32 = max(0.,frame.nova-2.65);
        // A sparse subset of the existing ribbons catches the outgoing light.
        // Keep the same width on both sides of the moving centre line.
        var flash: f32 = exp(-1.45*age)*pow(fract(79.28*seed),5.);
        var flying: f32 = smoothstep(0.,0.12,frame.fx.z);
        var crossDir: vec2f = vec2f(-dust.y,dust.x)/max(1.,length(dust.xy));
        var crossPx: vec2f = crossDir*edge*aC.z*dust.z*(0.74+1.84*flash);
        p+=dust.xy+jet*flying*(crossPx-rotT(normalPx));
        glint=flying*(0.32+4.8*flash);
      }
      alpha*=mix(1.-0.95*squeeze,(0.3+0.65*seed)*0.78+glint,jet);
    }
  } else {
    vScene=p;
  }

  if (alpha < 0.003) { return Ribbon(vec4f(2.,2.,2.,1.),vec2f(0.),vec3f(0.),0.); }
  alpha *= 1.0 - 0.36*side*frame.fx.x;
  return Ribbon(clip(p),vScene,vec3f(side,edge,seed),clamp(alpha,0.,1.));
}
@fragment fn filament(In: Ribbon) -> @location(0) vec4f {
  if (shadowSD(In.scene) < 0.006) { discard; }
  var along: f32 =  In.uv.x;
  var across: f32 =  In.uv.y;
  var seed: f32 =  In.uv.z;
  var taper: f32 =  pow(max(0.0, 1.0 - along * along), 1.12);
  var profile: f32 =  exp(-across * across * 3.4) * taper;
  var lumps: f32 =  0.50 + 0.50 * sin(along * 4.8 + seed * 37.0 + 1.7 * sin(along * 2.4 + seed * 19.0));
  var micro: f32 =  0.70 + 0.30 * sin(along * 21.0 + seed * 71.0 + across * 2.7);
  var a: f32 =  In.alpha * profile * (0.36 + 0.64 * lumps) * micro;
  if (a < 0.0022) { discard; }
  return vec4f(1.0, 1.0, 1.0, clamp(a, 0.0, 1.0));
}
