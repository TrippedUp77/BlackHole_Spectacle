# Event Horizon 4K benchmark — 2026-12-28

Windows 11, Intel Core Ultra 7 258V (8 logical cores), Arc 140V, 3840x2400 display at 120Hz. Smiley 0.4.1 RC3; identical approved visual design; native executable hash 4691a7445c9b5d7f8572b855ab8f2788fb076148d01d7cefa0177481650f8494. Optimized original HTML uses hardware ANGLE/Arc D3D11 WebGL2 (176400 instances, 3 draws/frame), not software. One renderer at a time, desktop visible, idle scene, native user wallpaper restored. Native single process vs HTML web host and its six WebView2 descendants. Working sets summed, not necessarily unique physical pages. Windows GPU Engine process 3D busiest-engine counters summed across renderer tree, system normalized CPU (all 8 logical processors). 15 samples approximately 1s apart; CPU deltas 14 samples. Native 4K in-process successful present trace: 900 rows, 60.002 FPS, 14.983 s idle segment. HTML actual renderedFrames counter: 910 frames in 15.163 s = 60.014 FPS. These are renderer frame statistics, not independently verified displayed frames; PresentMon ETW capture access denied. Neither is a 1% low or supernova benchmark.

| Workload | Native DX12 | HTML/WebView2 |
| --- | ---: | ---: |
| Full sample mean CPU % total | 0.267 | 3.108 |
| Full sample mean working set MiB | 147.472 | 591.659 |
| Full sample mean private MiB | 140.028 | 343.664 |
| Full sample mean GPU 3D % | 40.495 | 37.016 |
| Last 10 samples, working set MiB | 147.576 | 563.582 |
| Last 10 samples, CPU % total | 0.282 | 3.072 |
| Last 10 samples, GPU 3D % | 38.961 | 37.116 |
| Successful native presents / HTML rendered draw cadence | 60.002 | 60.014 |

About 75% lower mean working set, 91% lower CPU; warmed last 10 sample memory reduction ~74%, CPU ~91%. GPU not lower in this comparison. HTML had startup working-set transient, so both all-sample and late-sample results reported. Single short run is not a universal power, performance, FPS-percentile or long-run reliability claim. Prior live native RC1 pass: 153.7 MiB renderer, 0.40% CPU and 32.7% GPU 3D during 16 active consecutive samples; load varies. The host and wallpaper selection were restored after the isolated comparison. Native trace (separate isolated RC3 run): benchmarks/native-trace.csv. HTML frame states and both counter CSVs are in benchmarks/.
