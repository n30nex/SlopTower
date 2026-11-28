# Station House 0.2.0 on GeForce GTX 1060

The Windows release completed a 24-hour operating day on three playable towers at 1920 × 1080. The GTX 1060 6 GB and Core i5-4690K recorded 7,426 frame intervals across the three runs with the game's 60 FPS cap active. Every measured frame finished within 33.33 ms.

![Station House rendered by the Windows release at 1920 × 1080](station-house-1080p.jpg)

| Tower | Game speed | Frames | Seconds | Mean FPS | Frame p50, ms | Frame p95, ms | Frame p99, ms | Slowest frame, ms | GPU p95, ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Starter, 3 floors | 1× | 5,400 | 90.00 | 60.00 | 16.67 | 16.69 | 16.97 | 18.85 | 5.90 |
| Paid mixed-use tower, 12 floors | 4× | 1,351 | 22.52 | 60.00 | 16.67 | 16.70 | 16.97 | 18.31 | 6.71 |
| Built-in creative example, 220 floors | 8× | 675 | 11.25 | 60.00 | 16.66 | 16.73 | 18.63 | 31.61 | 8.09 |

| Floors | Starting occupants | Peak actors drawn | Peak waiting | Peak riding | Closing occupants | Day net | Peak draw calls |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 3 | 38 | 38 | 34 | 6 | 41 | $2,153 | 185 |
| 12 | 162 | 165 | 87 | 32 | 160 | $6,445 | 224 |
| 220 | 243 | 18 | 316 | 46 | 119 | $1,781 | 226 |

At dawn the camera framed the entire tower. At 11:40 it focused on the selected bay, on floor 3 of the smaller towers and floor 220 of the example. At 19:20 it returned to the whole-building view. The 220-floor layout has 107 developed bays and 333 empty bays. The renderer limits visible character detail at skyline zoom. Its occupancy and visible actor count describe different workloads.

The day-to-night transition reached both ends of the game's daylight scale in all three runs. Directional sun and moon shadows activated during their respective periods. For the starter, mixed-use tower and 220-floor example, daytime/nighttime GPU p95 measured 6.00/5.67 ms, 6.82/5.03 ms, 9.20/2.80 ms, respectively. The subsets cover 07:00–17:59 and 21:00–04:59. The archive contains the operating ledgers, time-of-day and camera subsets, and every raw frame sample. [Download the traces](gtx1060-traces.zip)

A separate GPU check observed all ten character poses across one day, including idle movement, walking, climbing, desk work, dining, sleeping, cleaning, browsing, attending a concert and performing. Two 07:10 frames with the camera, travelers, lifts and lighting fixed had identical PNG hashes. Advancing only character motion by 0.22 seconds changed 62,983 pixels by more than eight channel levels in a fixed 1,166 × 818 gameplay crop. The archive includes both distinct full-resolution images, all three hashes and the pixel counts.


## Reproduce

The reference machine ran Windows 10 Home 22H2 (19045.7846), NVIDIA driver 576.52 and Godot 4.7.2 stable. The fullscreen Forward+ Vulkan renderer used 2× MSAA, the 4096-pixel directional shadow setting, soft-shadow quality 2, SSAO, ACES tonemapping and HDR glow. VSync was disabled. A decoded render readback confirmed 1920 × 1080 for each trace.

Open PowerShell at the source repository with the matching Godot editor and the extracted Windows release available. Run the supplied measurement wrapper with their paths. The helper copies the shipped executable and mounts the supplied game content in that release runtime. It writes `run.json`, `frames.csv`, `statistics.json` and `engine.log` for each case. [PowerShell wrapper](../../../tools/Measure-StationHouse.ps1) · [Measurement script](../../../tools/measure-station-house.gd)

```powershell
.\tools\Measure-StationHouse.ps1 -Godot 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe' -GameExecutable '.\dist\SlopTower-StationHouse-0.2.0-Windows-x64\SlopTower.exe' -OutputDirectory '.\build\station-results'
```

Each case used a separate process. Sampling began after at least 120 rendered frames and 2.5 seconds of warm-up. Frame intervals use a monotonic clock between successive game-process callbacks. They include capped waiting, simulation, HUD updates, camera travel and rendering. GPU values come from Godot's viewport timing counters. Percentiles use nearest rank. The final screenshot readback and CSV write occur after the last measured interval.

Use the [gallery capture script](../../../tools/Capture-StationHouse.ps1) to reproduce the four 1080p dawn, noon, dusk and night views. It starts a separate game process, verifies the four saved images and the completed operating day, and closes its capture process. On the reference PC the bare screenshot switch can linger in graphics shutdown after all files are complete. Normal window close exits successfully.

Each configuration was sampled once after warm-up. Startup and first-time shader compilation fall outside these measurements. The traces cover one graphics card, one mixed-use career layout and the shipped 220-floor example. The cap limits observations of maximum throughput. Display scanout latency requires separate instrumentation.

Game PCK SHA-256 `443df3f350137e2afac036327ea93ed752d38cc55a9f1f2836cc8a33c49d06e4`. Shipped Windows x64 executable SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`.
