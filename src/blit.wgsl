// Linear UNORM throughout. The golden shader already performed its transfer.
struct Screen { @builtin(position) pos: vec4f, @location(0) uv: vec2f }
@vertex fn screen(@builtin(vertex_index) i:u32) -> Screen {
    let uv = vec2f(f32((i<<1u)&2u),f32(i&2u));
    return Screen(vec4f(uv*vec2f(2.,-2.)+vec2f(-1.,1.),0.,1.),uv);
}
@vertex fn triangle(@builtin(vertex_index) i:u32) -> @builtin(position) vec4f {
    return vec4f(f32((i<<2u)&4u)-1.,1.-f32((i<<1u)&4u),0.,1.);
}
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var linear: sampler;
@fragment fn blit(v:Screen) -> @location(0) vec4f {
    return vec4f(textureSample(src,linear,v.uv).rgb,1.);
}
