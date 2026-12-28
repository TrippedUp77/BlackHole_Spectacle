#[test]
fn shaders() {
    for part in [
        include_str!("../src/disk.wgsl"),
        include_str!("../src/particles.wgsl"),
    ] {
        let source = format!("{}\n{}", include_str!("../src/projection.wgsl"), part);
        let module = naga::front::wgsl::parse_str(&source)
            .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
        naga::valid::Validator::new(
            naga::valid::ValidationFlags::all(),
            naga::valid::Capabilities::PUSH_CONSTANT,
        )
        .validate(&module)
        .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
    }
}
