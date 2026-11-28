# Transit Lab

Transit Lab is a fixed tower for testing travel, visibility and input response on the reference PC. The project includes the scenario, a headless regression suite, the 3D inspection application and the capture harness.

[Reference PC measurements and raw captures](benchmarks/transit-lab-0.1.0/results.md)

## Inspect a rush

Extract the Windows ZIP and launch **SlopTower.exe**. The scenario starts at 08:45. The app starts in the lobby. All three views share the same simulation.

| Input | Action |
| --- | --- |
| 1, 2, 3 | Look through the lobby, a furnished floor or the full tower |
| Click a floor | Highlight its slab and inspect the number of travelers physically on the floor |
| Drag / mouse wheel | Pan / zoom |
| Minus and plus beside the floor number | Step to an adjacent floor |
| Space / 1× or 4× buttons | Pause / change simulation speed |
| Service layout menu / R | Start the selected layout / replay the current layout from its seed |
| B / Esc | Start the two-pass benchmark / cancel it |
| F11 | Toggle fullscreen |

Ten districts share the ground-floor concourse. Each has two 40-person shuttle cars. The dispatcher selects the oldest unreserved origin-and-direction queue in its district. A car boards a FIFO batch, then visits its destinations in order. The second-bank variant adds two cars beside the low-rise bank. The stair variant connects floors 001 through 003. The closed-stop variant marks travelers who need floor 003 as unreachable. Each comparison restarts the same origin, destination and walking-time schedule.

## Run the reference capture

On a 1920 × 1080 display, open PowerShell in the extracted folder and run the following command.

```powershell
.\Measure-Transit.ps1
```

The measurement window runs fullscreen, warms the three views, then replays two full baseline rushes. Each run takes 4,107 one-second simulation ticks. At 1× the app advances 20 simulated seconds per real second. At 4× it advances 80. Camera presets rotate every 140 simulated seconds. Measurement includes the transitions and the busiest waves. The app records actual render-surface dimensions and device identity in both reports.

Frame times are wall-clock intervals between frame callbacks, including simulation and presentation stalls. The reports give nearest-rank percentiles per view. Viewport CPU/GPU timings use the engine counters when supplied by the graphics driver. At 4× the runner injects floor clicks through the regular picking and HUD path and times them through the end-of-frame draw signal. The report includes attempts and successful selections. This measures application input-to-draw latency. Physical mouse and monitor latency require separate instruments.

The JSON summaries and raw frame CSVs go into a new folder under `%APPDATA%\SlopTower\TransitLab\captures`. The PowerShell runner also samples the game's working set, private bytes and process CPU time every 750 ms. On NVIDIA systems it collects adapter-wide utilization, memory and clock samples once per second. The app's **Run benchmark** button produces the frame and simulation reports directly.

From the source tree, run `python tools/check_capture.py CAPTURE_FOLDER` to recalculate frame percentiles from both CSV traces and check the reference budgets, click acknowledgments, viewport dimensions and traveler outcomes.

## Simulation and scene budgets

The 12,000 travelers have persistent integer IDs. Each wave starts 3,000 trips. The next wave starts 12 simulated seconds after its predecessor drains. This synthetic pulse makes the peak reproducible. Scheduled travelers consume no per-frame updates. Simulation keeps operating when the camera moves. At close range the renderer samples people from visible floors and draws up to 40 waiting figures per bank and floor. At skyline scale, floor activity bars summarize the crowd. Counts in the inspector and output include every traveler.

Floor structure, furnishings and facade geometry use ten-floor instancing groups. Room and lobby views include furnishings and directional shadows. Skyline switches to facade geometry. The benchmark uses an orthographic Godot 4.7.2 Compatibility renderer and disables VSync for capture.

## Build and verify

Install the official Godot 4.7.2 stable editor and its matching Windows x86-64 release template. Run the following command from the repository root with the path to the console editor on your machine.

```powershell
.\tools\Build-TransitLab.ps1 -Godot 'C:\Godot\Godot_v4.7.2-stable_win64_console.exe'
```

The script exports the project, runs all four layouts in the packaged executable, verifies their golden traveler digests, adds third-party notices, and creates a ZIP and SHA-256 file under `dist`. To repeat the regression on an extracted build, run `SlopTower.exe --headless -- --verify`. Verification checks queue and car membership, capacities, conservation, final outcomes, same-seed replay, a second seed and the effects of service changes. The fixture and golden digests live beside the simulation source.
