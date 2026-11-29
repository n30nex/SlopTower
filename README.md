# SlopTower

SlopTower is an original, free Windows tower-management game. Build an architectural cutaway above a commuter station or a waterfront market. Follow a tenant through the morning lift queue, the office, lunch and the trip home. Tomorrow's rent, sales, hotel bookings and construction budget depend on what happened inside the building today.

**Station House 0.7.0** puts construction, tenant inspection and lift traffic on the tower view. Drag out offices and their supporting floor in one purchase. Click a room to see who works there, follow someone into a queue, or use the map to find the longest waits across 220 floors. [Release notes](releases/station-house-0.7.0.md) · [Windows downloads](https://github.com/n30nex/SlopTower/releases)

Extract the whole ZIP and open **SlopTower.exe** to play offline. Choose **Rush hour** on the vacant lot. Office 05A has 15 workers who change lifts on floor 3. Open the day, click the office and follow a worker. The **Lift waits** overlay shows which landing is backing up. At dawn you can buy a second street car or open a direct stop on floor 5. Watch what each decision does to the next morning’s queue and to the office’s lease renewals.

![Office 05A and its occupants in the tower desk, with the condition map open](docs/benchmarks/station-house-0.7.0/rush-hour.jpg)

## Your first tower

1. Choose **Structure → Lobby** and place an entrance on the street. Use **Floor** to extend its deck. Each storey can have a different width within the 48-tile lot.
2. Choose **Tenants → Office** and click the row above the lobby. The estimate includes the office and any floor it needs. Drag across a wider supported row to buy several whole offices. The outline and cash total update before you release. Place a two-tile café beside the lobby for lunch trade.
3. Click the upper floor with **Stairs**, or drag **Street lift** up from the entrance. To serve an upper zone, drag **Lift bank** in another column, starting on a floor already served by the lower lift. Passengers change cars on a shared stop. **Service map** shows stops and transfer floors.
4. Open the day and follow a tenant to work and lunch. At the next dawn, inspect rents, sales and waits, then expand, adjust transport or undo a construction stroke. Career permits reach 220 floors. Creative mode gives you the same tools with unlimited construction money.

| Action | Control |
| --- | --- |
| Build and inspect | Choose a tool from the shelf. Left click or drag to place. B opens Structure. Esc returns to Inspect. Ctrl+Z undoes the last construction stroke. |
| See the whole tower | M opens the map. Click or drag the viewing frame. Choose Tenant condition, Prices, Hotel readiness or Lift waits to see that information on both views. |
| Edit an elevator timetable | Open Transit and choose Service map. Select a stop to edit it or an independent bank to set its opening and closing time in 15-minute steps. |
| Pan and zoom | Middle or right drag, WASD or arrows. Wheel or pinch to zoom at the pointer. |
| Focus a room or frame the whole tower | Double-click a bay or press F. Press Home to fit the tower. |
| Find a floor | Ctrl+G and Enter. Page Up / Page Down move one floor, or ten with Ctrl. |
| Open, pause or resume | Space |
| Choose clock speed or advance a period | 1, 2, 4, 8 or N |
| Fullscreen | F11 |
| Save a running tower | Choose a slot and Save. Loading restores the camera, passengers and clock, then waits for Resume. |
| Display and audio | Settings controls 3D detail, camera smoothing, volume and mute. |

## Development and performance

The management loop takes inspiration from *SimTower* and *Yoot Tower*. The [gameplay comparison](docs/gameplay-parity.md) records what is playable, what has been tested and what still needs work. The [production plan](docs/production-plan.md) and [development log](docs/development-log.md) follow the project from design through release.

The [Windows performance report](docs/benchmarks/station-house-0.2.0/results.md) includes full-day measurements at three, twelve and 220 floors on a GTX 1060 6 GB, with the rendering settings, frame traces and closing financial statements.

**Transit Lab** is a separate download for testing 12,000 scheduled travelers and 3,000 simultaneous trips across 220 floors. Run the same rush from lobby, room and skyline views or change the service layout. [Download Transit Lab](https://github.com/n30nex/SlopTower/releases/tag/transit-lab-v0.1.0) · [Benchmark controls](docs/transit-benchmark.md) · [GTX 1060 results](docs/benchmarks/transit-lab-0.1.0/results.md)

Build either Windows package from PowerShell with Godot 4.7.2 and its matching official Windows export templates. Run `./tools/Build-StationHouse.ps1 -Godot <path-to-console-editor>` or `./tools/Build-TransitLab.ps1 -Godot <path-to-console-editor>`. Each script exercises the offline simulation in the exported executable before producing the ZIP.
