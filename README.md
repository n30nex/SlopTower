# SlopTower

SlopTower is an original, free Windows tower-management game. Build an architectural cutaway above a commuter station or a waterfront market. Follow a tenant through the morning lift queue, the office, lunch and the trip home. Tomorrow's rent, sales, hotel bookings and construction budget depend on what happened inside the building today.

**Station House 0.3.0** opens on a vacant lot with a draggable construction grid. The Windows build script creates `dist/SlopTower-StationHouse-0.3.0-Windows-x64.zip`. [Published Windows releases](https://github.com/n30nex/SlopTower/releases)

Extract the entire ZIP and open **SlopTower.exe**. The game plays offline. **Tower → New tower** lets you choose a site, start a creative tower or explore a populated 220-floor example.

![A day inside Station House, captured from the Windows game](docs/benchmarks/station-house-0.2.0/station-house-1080p.jpg)

## Your first tower

1. Drag a four-tile lobby along the street. Drag **Floor** from the entrance to extend the ground floor, then lay a supported row one storey up. The plot has 48 horizontal tiles. Each floor can end at a different point.
2. Choose **Office** and click four free tiles upstairs. Put a two-tile café beside the lobby. Drag a tenant tool along a floor to place several rooms in one purchase. The outline shows the exact frontage and price before you release.
3. Click the upper floor with **Stairs**, or drag **Shaft** from the street up to open a local lift. An **Express** drag opens stops at its ends. You choose the columns for both shafts.
4. Open the day and follow a tenant to work and lunch. At the next dawn, inspect rents, sales and waits, then expand, adjust transport or undo a construction stroke. Career permits reach 220 floors. Creative mode gives you the same tools with unlimited construction money.

| Action | Control |
| --- | --- |
| Build and inspect | B opens the palette. Left click or drag to place. Esc cancels. Ctrl+Z undoes the last construction stroke. |
| Pan and zoom | Middle or right drag, WASD or arrows. Wheel or pinch to zoom at the pointer. |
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
