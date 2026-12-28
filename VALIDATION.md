# Validation — 28 December 2026

## Visual parity, not a benchmark

Astra captured 33 corresponding 3840×2400 hardware WebGL2/DX12 reference states with the same procedural seeds and timeline. The native build uses the Intel Arc 140V DX12 adapter, no WebView layer. The supplied comparison.csv records luminance cosine similarity: minimum 0.997014, mean 0.999129. Temporal difference cosine: minimum 0.991465, mean 0.997549. These are image similarity metrics, not percentages of identical pixels or runtime throughput. The comparison contact sheets visibly preserve the asymmetric bright streak, peripheral dust, central black silhouette, charge, collapse, held impact frame, rays, shock ring, debris and reformation. The streak flow analysis matched displacement in both renderers at three sampled timestamps. The held frames were unchanged across the hitstop.

## Verification completed during handoff

- Rust release tests: 3 unit tests (timing, cancellation, seeds), 1 WGSL shader test; all passed.
- Native interactive preview (window-final.py): single and double click acceleration, rejected drag, resize at two distinct window sizes, cancelled charge on hide/resume, two pauses, resumed detonation, and capture-free Win32 mouse checks. Actual trace then stopped advancing when another foreground app covered the preview before final recovery; do not count this as a complete end-to-end trace.
- Independent focused native preview (recovery-final.py): all phases observed in order Idle → Charge → Wind → Crush → Hold → Release → Reassemble → Recovery → Idle, no mouse capture, consecutive successful presentation counters throughout, normal close. No changes to the renderer/shaders were necessary to complete these checks.
- Actual installed Smiley 0.4.1 RC1 lab host used a separate temporary data directory. Native process was reparented and attached at 3840×2400; its actual loaded modules included D3D12, no WebView2/Chromium. WM_NCHITTEST returned HTTRANSPARENT. Host pause hid the player and resume restored its visibility; lab host closed successfully. The foreground-covered renderer slept; no 4K continuous frame-rate claim.
- Original approved reference and Astra's release executable hashes remain unchanged. Both import ZIPs passed CRC/integrity and metadata checks. Optimized HTML retains the original interaction logic byte-for-byte, and every inline JS script passed syntax validation. The only diff is two redundant clears removed and a WebGL2 rendering cadence cap with pause reset.

## Owner acceptance and limitations

- Verify the actual animated wallpaper on the desktop: visually inspect orbit, five-second charge, impact, rapid rays and seamless return. Confirm click/selection/right-click still work with the desktop and repeat the charge after moving the cursor out of the centre.
- The owner subsequently reported successful acceptance testing (December 28, 2026). Independent Lively runtime coverage was not separately instrumented; the ZIP metadata and contents are verified, not a universal compatibility guarantee.
- Matched 4K idle renderer tests were subsequently completed in Smiley 0.4.1 RC3; see BENCHMARK.md and raw benchmarks/. Both renderers measured about 60 FPS; native reduced RAM and CPU substantially, but no GPU improvement is established. Displayed FPS was not independently measured; cinematic performance and long-run reliability remain untested.

Public v1.0.0 promotes the original tested RC1 import ZIPs unchanged; additional benchmark and compatibility evidence is presented separately. The owner applied the native build in Smiley, and the isolated tests restored the original wallpaper selection. Owner-reported acceptance is recorded separately from independently measured Smiley runtime evidence.
