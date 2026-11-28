# 220-floor reference run

On November 28, 2026, the extracted Windows release build completed the morning rush on an Intel Core i5-4690K and GeForce GTX 1060 6 GB. All three camera views met the 16.7 ms p95 frame budget at normal speed. All 113 floor selections at 4× reached the requested floor and met the 100 ms p95 response budget in each view.

![The transit lobby, a furnished floor and the full tower in the Windows build](preview.jpg)

## Rendering and input

| View | 1× frames | Frame p95 | Viewport CPU p95 | Viewport GPU p95 | 4× click-to-draw p95 | Clicks received |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Lobby | 65,539 | 1.56 ms | 0.87 ms | 1.01 ms | 2.06 ms | 39/39 |
| Room | 73,019 | 1.39 ms | 0.81 ms | 0.87 ms | 2.17 ms | 39/39 |
| Skyline | 66,737 | 1.44 ms | 0.86 ms | 0.68 ms | 3.64 ms | 35/35 |

Both passes used a 1920 × 1080 render surface, fullscreen, 2× MSAA and uncapped VSync-off rendering with Godot 4.7.2 Compatibility. Driver 576.52 reported the NVIDIA adapter. The normal pass lasted 205.35 s and the 4× pass lasted 51.34 s. The p95 simulation tick took 0.141 ms at 1× and 0.148 ms at 4×. Windows sampled a peak working set of 206.8 MiB and peak private memory of 379.0 MiB across 341 process samples. The archive includes 234 complete adapter samples.

Frame times include simulation, rendering and transitions among views. The selection probe starts at a synthetic click through the regular viewport input path and ends when the selected-floor highlight and inspector reach the frame-post-draw signal. The game uses a shortened simulation clock and a fixed synthetic arrival pattern. The camera changes level of detail while all trips continue.

## The same commuters with different service

| Layout | Completed | Unreachable | Peak queued | Median wait | p95 wait | Used stairs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline lifts | 12,000 | 0 | 2,843 | 218 s | 728 s | 0 |
| Second low-rise bank | 12,000 | 0 | 2,756 | 153 s | 728 s | 0 |
| Two-floor stair link | 12,000 | 0 | 2,157 | 139 s | 728 s | 2,907 |
| Floor 003 closed | 10,519 | 1,481 | 2,514 | 204 s | 780 s | 0 |

Each layout accounted for all 12,000 travelers across four waves, with 3,000 simultaneously active trips at peak. Wait percentiles use completed journeys and include zero-wait stair users. The stair link diverted 2,907 journeys and shortened the median wait by 79 simulated seconds. The upper end of the wait distribution stayed at 728 seconds. Closing floor 003 made 1,481 journeys unreachable.

The headless baseline and both rendered speeds produced the same traveler digest, `d5b4f8d2bfb5de265d9095a662abcf83f3693e0669efc027095fee39a98d250f`. The geometry, crowd detail limits and workload are specific to this preview. The editable tower, production art, economy and operations will need their own measurements.

[Raw frame traces, summaries, hardware samples and three full-resolution views](SlopTower-TransitLab-0.1.0-Reference.zip) · [Fixture and capture methodology](../../transit-benchmark.md)
