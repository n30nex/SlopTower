# SlopTower

SlopTower is an original, free Windows tower-management game. Build an architectural cutaway above a commuter station or a waterfront market. Follow a tenant through the morning lift queue, the office, lunch and the trip home. Tomorrow's rent, sales, hotel bookings and construction budget depend on what happened inside the building today.

**[Download Station House for Windows](https://github.com/n30nex/SlopTower/releases/download/station-house-v0.2.0/SlopTower-StationHouse-0.2.0-Windows-x64.zip)** · [Release notes and checksum](https://github.com/n30nex/SlopTower/releases/tag/station-house-v0.2.0)

Extract the entire ZIP and open **SlopTower.exe**. The game plays offline. **Tower → New tower** lets you choose a site, start a creative tower or explore a populated 220-floor example.

![A day inside Station House, captured from the Windows game](docs/benchmarks/station-house-0.2.0/station-house-1080p.jpg)

## Your first tower

1. Click a bay to place a tenant, choose a rent or see how its occupants fared. Use the Transit tab to build a stair link, add a lift car or change local and express stops.
2. Open the day. Watch the sunlight move across the cutaway, click someone waiting and follow their trip. A cleaner who misses the hotel can cost a room booking. A late concertgoer can cost a ticket.
3. At the next dawn, compare sales, rents, expenses and satisfaction. Earn up to five ratings, finance more floors, copy successful layouts and run the next day. Save into either slot or share its JSON file with another player.

| Action | Control |
| --- | --- |
| Pan and zoom | Drag or use WASD / arrows. Wheel or pinch to zoom at the pointer. |
| Focus a room or frame the whole tower | Double-click a bay or press F. Press Home to fit the tower. |
| Find a floor | Ctrl+G and Enter. Page Up / Page Down move one floor, or ten with Ctrl. |
| Open, pause or resume | Space |
| Choose clock speed or advance a period | 1, 2, 4, 8 or N |
| Fullscreen | F11 |

## Development and performance

The management loop takes inspiration from *SimTower* and *Yoot Tower*. The [gameplay comparison](docs/gameplay-parity.md) records what is playable, what has been tested and what still needs work. The [production plan](docs/production-plan.md) and [development log](docs/development-log.md) follow the project from design through release.

The [Windows performance report](docs/benchmarks/station-house-0.2.0/results.md) includes full-day measurements at three, twelve and 220 floors on a GTX 1060 6 GB, with the rendering settings, frame traces and closing financial statements.

**Transit Lab** is a separate download for testing 12,000 scheduled travelers and 3,000 simultaneous trips across 220 floors. Run the same rush from lobby, room and skyline views or change the service layout. [Download Transit Lab](https://github.com/n30nex/SlopTower/releases/tag/transit-lab-v0.1.0) · [Benchmark controls](docs/transit-benchmark.md) · [GTX 1060 results](docs/benchmarks/transit-lab-0.1.0/results.md)

Build either Windows package from PowerShell with Godot 4.7.2 and its matching official Windows export templates. Run `./tools/Build-StationHouse.ps1 -Godot <path-to-console-editor>` or `./tools/Build-TransitLab.ps1 -Godot <path-to-console-editor>`. Each script exercises the offline simulation in the exported executable before producing the ZIP.
