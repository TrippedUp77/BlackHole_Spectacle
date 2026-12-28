use crate::seeds;
use raw_window_handle::{
    RawDisplayHandle, RawWindowHandle, Win32WindowHandle, WindowsDisplayHandle,
};
use std::num::NonZeroIsize;
use wgpu::{
    util::{BufferInitDescriptor, DeviceExt},
    *,
};

const FORMAT: TextureFormat = TextureFormat::Bgra8Unorm;
pub const W: u32 = 3840;
pub const H: u32 = 2400;
const STAGES: ShaderStages = ShaderStages::VERTEX_FRAGMENT;
const ATTR: [VertexAttribute; 3] = vertex_attr_array![0=>Float32x4,1=>Float32x4,2=>Float32x4];

pub fn fit(w: u32, h: u32) -> [f32; 4] {
    let (w, h) = (w as f32, h as f32);
    let scale = (w / W as f32).min(h / H as f32);
    let (a, b) = ((W as f32 * scale).min(w), (H as f32 * scale).min(h));
    [(w - a) * 0.5, (h - b) * 0.5, a, b]
}

struct Batch {
    pipeline: RenderPipeline,
    buffer: Buffer,
    count: u32,
}
struct Layer {
    view: TextureView,
    group: BindGroup,
}
struct Display {
    surface: Surface<'static>,
    config: SurfaceConfiguration,
}
pub struct Gpu {
    display: Option<Display>,
    device: Device,
    queue: Queue,
    backdrop: Layer,
    scaled: Option<Layer>,
    density: RenderPipeline,
    blit: RenderPipeline,
    points: Batch,
    ribbons: Batch,
    pub adapter: String,
}
fn texture(device: &Device, w: u32, h: u32, usage: TextureUsages) -> Texture {
    device.create_texture(&TextureDescriptor {
        label: None,
        size: Extent3d {
            width: w,
            height: h,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: TextureDimension::D2,
        format: FORMAT,
        usage: TextureUsages::RENDER_ATTACHMENT | usage,
        view_formats: &[],
    })
}
fn layer(device: &Device, blit: &RenderPipeline, w: u32, h: u32) -> Layer {
    let view =
        texture(device, w, h, TextureUsages::TEXTURE_BINDING).create_view(&Default::default());
    let sampler = device.create_sampler(&SamplerDescriptor {
        mag_filter: FilterMode::Linear,
        min_filter: FilterMode::Linear,
        ..Default::default()
    });
    let group = device.create_bind_group(&BindGroupDescriptor {
        label: None,
        layout: &blit.get_bind_group_layout(0),
        entries: &[
            BindGroupEntry {
                binding: 0,
                resource: BindingResource::TextureView(&view),
            },
            BindGroupEntry {
                binding: 1,
                resource: BindingResource::Sampler(&sampler),
            },
        ],
    });
    Layer { view, group }
}
fn pass<'a>(e: &'a mut CommandEncoder, target: &TextureView) -> RenderPass<'a> {
    e.begin_render_pass(&RenderPassDescriptor {
        color_attachments: &[Some(RenderPassColorAttachment {
            view: target,
            resolve_target: None,
            ops: Operations {
                load: LoadOp::Clear(Color::BLACK),
                store: StoreOp::Store,
            },
        })],
        ..Default::default()
    })
}
impl Gpu {
    /// The main thread owns hwnd for the entire lifetime of the surface.
    pub async unsafe fn new(hwnd: isize) -> Self {
        let instance = Instance::new(&InstanceDescriptor {
            backends: Backends::DX12,
            ..Default::default()
        });
        let surface = NonZeroIsize::new(hwnd).map(|h| {
            instance
                .create_surface_unsafe(SurfaceTargetUnsafe::RawHandle {
                    raw_display_handle: RawDisplayHandle::Windows(WindowsDisplayHandle::new()),
                    raw_window_handle: RawWindowHandle::Win32(Win32WindowHandle::new(h)),
                })
                .expect("DX12 surface")
        });
        let adapter = instance
            .request_adapter(&RequestAdapterOptions {
                power_preference: PowerPreference::HighPerformance,
                compatible_surface: surface.as_ref(),
                force_fallback_adapter: false,
            })
            .await
            .expect("DX12 adapter");
        let info = adapter.get_info();
        assert!(
            matches!(
                info.device_type,
                DeviceType::IntegratedGpu | DeviceType::DiscreteGpu
            ) && info.backend == Backend::Dx12,
            "Hardware DX12 GPU required"
        );
        let (device, queue) = adapter
            .request_device(
                &DeviceDescriptor {
                    required_features: Features::PUSH_CONSTANTS,
                    required_limits: Limits {
                        max_push_constant_size: 32,
                        ..Default::default()
                    },
                    memory_hints: MemoryHints::MemoryUsage,
                    ..Default::default()
                },
                None,
            )
            .await
            .expect("DX12 device");
        let display = surface.map(|surface| {
            let mut config = surface.get_default_config(&adapter, 1, 1).unwrap();
            config.format = FORMAT;
            config.present_mode = PresentMode::Fifo;
            config.desired_maximum_frame_latency = 1;
            config.width = 0;
            config.height = 0;
            Display { surface, config }
        });
        let module = |s: &'static str| {
            device.create_shader_module(ShaderModuleDescriptor {
                label: None,
                source: ShaderSource::Wgsl(s.into()),
            })
        };
        let flat = module(include_str!("blit.wgsl"));
        let cloud = module(concat!(
            include_str!("projection.wgsl"),
            "\n",
            include_str!("disk.wgsl")
        ));
        let particles = module(concat!(
            include_str!("projection.wgsl"),
            "\n",
            include_str!("particles.wgsl")
        ));
        let layout = device.create_pipeline_layout(&PipelineLayoutDescriptor {
            label: None,
            bind_group_layouts: &[],
            push_constant_ranges: &[PushConstantRange {
                stages: STAGES,
                range: 0..32,
            }],
        });
        let buffers = [VertexBufferLayout {
            array_stride: 48,
            step_mode: VertexStepMode::Instance,
            attributes: &ATTR,
        }];
        let blend = BlendState {
            color: BlendComponent {
                src_factor: BlendFactor::SrcAlpha,
                dst_factor: BlendFactor::One,
                operation: BlendOperation::Add,
            },
            alpha: BlendComponent::OVER,
        };
        let make = |vs, vert, fs, frag, batch: bool| {
            device.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(frag),
                layout: if frag == "blit" { None } else { Some(&layout) },
                vertex: VertexState {
                    module: vs,
                    entry_point: Some(vert),
                    buffers: if batch { &buffers } else { &[] },
                    compilation_options: Default::default(),
                },
                primitive: PrimitiveState {
                    topology: if batch {
                        PrimitiveTopology::TriangleStrip
                    } else {
                        PrimitiveTopology::TriangleList
                    },
                    ..Default::default()
                },
                depth_stencil: None,
                multisample: Default::default(),
                fragment: Some(FragmentState {
                    module: fs,
                    entry_point: Some(frag),
                    targets: &[Some(ColorTargetState {
                        format: FORMAT,
                        blend: batch.then_some(blend),
                        write_mask: ColorWrites::ALL,
                    })],
                    compilation_options: Default::default(),
                }),
                multiview: None,
                cache: None,
            })
        };
        let blit = make(&flat, "screen", &flat, "blit", false);
        let density = make(&flat, "triangle", &cloud, "density", false);
        let batch = |vert, frag, data: Vec<[f32; 12]>| Batch {
            pipeline: make(&particles, vert, &particles, frag, true),
            count: data.len() as u32,
            buffer: device.create_buffer_init(&BufferInitDescriptor {
                label: Some(vert),
                contents: bytemuck::cast_slice(&data),
                usage: BufferUsages::VERTEX,
            }),
        };
        let points = batch("points", "grain", seeds::points());
        let ribbons = batch("ribbons", "filament", seeds::ribbons());
        let backdrop = layer(&device, &blit, W / 2, H / 2);
        Self {
            display,
            device,
            queue,
            backdrop,
            scaled: None,
            density,
            blit,
            points,
            ribbons,
            adapter: info.name,
        }
    }
    fn encode(&self, e: &mut CommandEncoder, out: &TextureView, frame: &[f32; 8]) {
        let push = bytemuck::bytes_of(frame);
        {
            let mut p = pass(e, &self.backdrop.view);
            p.set_pipeline(&self.density);
            p.set_push_constants(STAGES, 0, push);
            p.draw(0..3, 0..1);
        }
        {
            let mut p = pass(e, self.scaled.as_ref().map_or(out, |s| &s.view));
            p.set_pipeline(&self.blit);
            p.set_bind_group(0, &self.backdrop.group, &[]);
            p.draw(0..3, 0..1);
            for (batch, n) in [
                (&self.points, 4),
                (&self.ribbons, if frame[0] > 0. { 26 } else { 4 }),
            ] {
                p.set_pipeline(&batch.pipeline);
                p.set_vertex_buffer(0, batch.buffer.slice(..));
                p.set_push_constants(STAGES, 0, push);
                p.draw(0..n, 0..batch.count);
            }
        }
        if let Some(layer) = &self.scaled {
            let cfg = &self.display.as_ref().unwrap().config;
            let [x, y, w, h] = fit(cfg.width, cfg.height);
            let mut p = pass(e, out);
            p.set_viewport(x, y, w, h, 0., 1.);
            p.set_pipeline(&self.blit);
            p.set_bind_group(0, &layer.group, &[]);
            p.draw(0..3, 0..1);
        }
    }
    pub fn present(&mut self, w: u32, h: u32, frame: &[f32; 8]) -> bool {
        let display = self.display.as_mut().unwrap();
        let cfg = &mut display.config;
        if (cfg.width, cfg.height) != (w, h) {
            cfg.width = w;
            cfg.height = h;
            display.surface.configure(&self.device, cfg);
            if (w, h) == (W, H) {
                self.scaled = None
            } else if self.scaled.is_none() {
                self.scaled = Some(layer(&self.device, &self.blit, W, H))
            }
        }
        let output = match display.surface.get_current_texture() {
            Ok(f) => f,
            Err(SurfaceError::Timeout) => return false,
            Err(SurfaceError::Outdated | SurfaceError::Lost) => {
                cfg.width = 0;
                return false;
            }
            Err(e) => panic!("Presentation failed: {e}"),
        };
        let view = output.texture.create_view(&Default::default());
        let mut e = self.device.create_command_encoder(&Default::default());
        self.encode(&mut e, &view, frame);
        self.queue.submit([e.finish()]);
        output.present();
        true
    }
    // Diagnostic path only. Production presentation does not copy or map a frame.
    pub fn capture(&self, frame: &[f32; 8], path: &std::path::Path) {
        assert!(self.display.is_none());
        let tex = texture(&self.device, W, H, TextureUsages::COPY_SRC);
        let dst = self.device.create_buffer(&BufferDescriptor {
            label: None,
            size: (W * H * 4) as u64,
            usage: BufferUsages::COPY_DST | BufferUsages::MAP_READ,
            mapped_at_creation: false,
        });
        let mut e = self.device.create_command_encoder(&Default::default());
        self.encode(&mut e, &tex.create_view(&Default::default()), frame);
        e.copy_texture_to_buffer(
            tex.as_image_copy(),
            TexelCopyBufferInfo {
                buffer: &dst,
                layout: TexelCopyBufferLayout {
                    offset: 0,
                    bytes_per_row: Some(W * 4),
                    rows_per_image: None,
                },
            },
            tex.size(),
        );
        self.queue.submit([e.finish()]);
        let slice = dst.slice(..);
        slice.map_async(MapMode::Read, |r| r.unwrap());
        self.device.poll(Maintain::Wait);
        let pixels = slice.get_mapped_range();
        let gray: Vec<u8> = pixels
            .chunks_exact(4)
            .map(|p| {
                assert_eq!(p[0], p[2]);
                p[0]
            })
            .collect();
        std::fs::write(path, gray).unwrap();
        drop(pixels);
        dst.unmap();
    }
}
