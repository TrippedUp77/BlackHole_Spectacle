// The inverse lens used in the density pass and forward lens used for dust
// must share the exact contraction, tide, and differential shear.
struct Frame {
  fx: vec4f, // trail exposure, compression, ejecta radius, winding
  time: f32, nova: f32,
}
var<push_constant> frame: Frame;
const origin: vec2f = vec2f(2050.,1090.);
const axes: vec2f = vec2f(518.,432.);
fn turn(p: vec2f, a: f32) -> vec2f {
  var c: f32 = cos(a); var s = sin(a);
  return vec2f(c*p.x-s*p.y,s*p.x+c*p.y);
}
fn localAt(p: vec2f) -> vec2f { return turn(p-origin,-0.1)/axes; }
fn designAt(q: vec2f) -> vec2f { return origin+turn(q*axes,0.1); }

// Non-homologous infall. The solution r' = A*r + B*r*r is monotone,
// keeping the inner stream ahead of the outer ones, even at compression.
fn contraction(c: f32) -> vec2f {
  return vec2f(1.-c*(1.40-0.45*c),c*(0.340*(1.-c)+0.007));
}
fn orbitalShear(r: f32, c: f32) -> f32 {
  var wind: f32 = (2.35+10.45*c)*c/(0.37+r*sqrt(r));
  // Wind forward through the release, then unwind towards a whole number
  // of turns on the way out. Both halves travel counterclockwise.
  return mix(wind,25.13274123-wind,frame.fx.w);
}
fn tide(n: vec2f, c: f32) -> f32 {
  var n2: vec2f = vec2f(n.x*n.x-n.y*n.y,2.*n.x*n.y);
  var n3: vec2f = vec2f(n2.x*n.x-n2.y*n.y,n2.x*n.y+n2.y*n.x);
  var a: f32 = frame.nova;
  return 1.+c*(1.-0.65*c)*(0.24*turn(n2,3.7*a).y+0.12*turn(n3,6.4*a).x);
}
fn fallIn(q: vec2f, c: f32) -> vec2f {
  var r: f32 = max(length(q),0.0001);
  var k: vec2f = contraction(c); var n = turn(q/r,-orbitalShear(r,c));
  return n*(r*(k.x+k.y*r)*tide(n,c));
}
fn traceBack(q: vec2f, c: f32) -> vec2f {
  var len: f32 = max(length(q),0.0001);
  var n: vec2f = q/len; var k = contraction(c);
  var d: f32 = len/tide(n,c);
  var r: f32 = 2.*d/(k.x+sqrt(k.x*k.x+4.*k.y*d));
  return r*turn(n,orbitalShear(r,c));
}
