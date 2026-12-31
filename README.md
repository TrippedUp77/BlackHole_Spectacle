# BlackHole_Spectacle

**Event Horizon — Cinematic Impact**

## Download wallpaper — stable v1.0.0

**[DOWNLOAD NATIVE DX12 ZIP (recommended, Windows x64)](https://github.com/TrippedUp77/BlackHole_Spectacle/releases/download/v1.0.0/EventHorizon-Native-DX12-Lively.zip)**

**[DOWNLOAD HTML / WEBGL2 ZIP](https://github.com/TrippedUp77/BlackHole_Spectacle/releases/download/v1.0.0/EventHorizon-HTML-Optimized-Lively.zip)**

Import the downloaded ZIP directly into Smiley or supported Lively Wallpaper. [View stable release, all assets, source, checksums and notices](https://github.com/TrippedUp77/BlackHole_Spectacle/releases/tag/v1.0.0).

![Hardware-rendered Event Horizon animation preview](https://github.com/TrippedUp77/BlackHole_Spectacle/releases/download/v1.0.0/BlackHole_Spectacle-Hardware-Preview.gif)

[Download animated GIF](https://github.com/TrippedUp77/BlackHole_Spectacle/releases/download/v1.0.0/BlackHole_Spectacle-Hardware-Preview.gif) | [Verified preview contact sheet](assets/preview-contact.png) | [Static thumbnail](assets/thumbnail.jpg)

Actual released WebGL2 renderer on Intel Arc hardware; 273 frames, 17.06 seconds, 800 x 500. Hover charge condensed 2x in this preview only.

A 4K procedural black-hole wallpaper: an asymmetric luminous accretion streak, counterclockwise dust and orbital filaments, with a five-second charge that detonates into a monochrome cinematic supernova and smoothly reforms. No video playback, no cursor-generated black hole. Two implementations of the same design: native Rust/DX12 and optimized HTML/WebGL2.

## Installation and compatibility

Version 1.0.0 is the first stable release after owner-reported acceptance testing. Import the ZIP directly into [Smiley.exe](https://github.com/TrippedUp77/smiley.exe) or the appropriate Lively Wallpaper Windows installer edition. Native package metadata and ZIP integrity were checked; both renderers were tested in Smiley.exe. The owner reports successful acceptance testing. The independently recorded renderer and benchmark tests here were conducted in Smiley; this is not a guarantee of compatibility on every Lively installation or hardware configuration. Lively's Microsoft Store edition does not support executable wallpapers. Only run native packages from sources you trust; the native executable is unsigned. Windows 11 x64 and a compatible DirectX 12 GPU are the intended native target. HTML requires hardware WebGL2 for full quality.

## Interaction

- Idle: bright asymmetric crescent remains in place while individual particles circulate counterclockwise.
- Single or double click away from the centre: smooth cinematic acceleration and deceleration.
- Hover continuously over the centre for about five seconds: charge, implosion, 85 ms impact hitstop, fast white rays, recapture and return to idle. Leave early to cancel; a committed supernova is not cancelled by moving the cursor.
- Native window uses transparent desktop hit testing. Pause/resume freezes active animation time and cancels stale charge.

## Verified performance — 3840 × 2400

Windows 11, Intel Core Ultra 7 258V and Arc 140V. Same visual design, one renderer at a time, Smiley 0.4.1 RC3, active idle scene.

| Metric | Native Rust/DX12 | Optimized HTML/WebView2 |
| --- | ---: | ---: |
| Renderer frame cadence | 60.00 FPS | 60.01 FPS |
| Mean renderer working set | 147.5 MiB | 591.7 MiB |
| Mean total CPU | 0.27% | 3.11% |
| Mean GPU 3D | 40.5% | 37.0% |

Native used approximately 75% less summed working-set RAM and 91% less total CPU in this sample, at effectively identical renderer FPS. GPU cost was slightly higher in this test, not a claimed win. HTML had an initial memory transient; the warmed last ten samples showed roughly 74% lower memory on native. Renderer frame counters are not independently verified monitor-displayed FPS. Short idle comparison only; no power, frame-time percentile, supernova or cross-hardware conclusions. [Methodology and raw results](BENCHMARK.md).

## Visual parity

33 matching reference and DX12 frames measured mean luma cosine similarity 0.999129; this is not a percentage of identical pixels.

![Matched idle and orbit comparisons](review/orbit.png)

![Matched cinematic impact states](review/impact.png)

## Source and build

Rust 2021, wgpu 24 / DX12, WGSL, Win32, fixed-step interaction and deterministic procedural seeds. HTML implementation is in [html/EventHorizon.html](html/EventHorizon.html). Original visual reference package is retained in reference/ for reproducible QA. Build with Rust x86_64-pc-windows-gnu and a Windows-compatible linker:

    cargo build --release --locked
    cargo test --release --locked

Optional pack script (Python):

    python qa/pack.py reference/EventHorizon-Cinematic-Impact-Lively.zip

Four Rust/WGSL tests passed; visual and input checks are documented in [VALIDATION.md](VALIDATION.md). The native and HTML release packages are unchanged from the tested candidate; source archive adds public documentation, exact optimized HTML, benchmark evidence, and third-party notices. QA scripts are optional and use isolated test folders. Avoid running heavy rendering tests concurrently.

## License

MIT, Copyright (c) 2026 TrippedUp77. Rust library dependencies retain their applicable licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and the release notice archive.
