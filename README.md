# SlopTower

SlopTower is an original, free Windows tower-management game. Build an architectural cutaway above a commuter station or a waterfront market. Follow a tenant through the morning lift queue, the office, lunch and the trip home. Tomorrow's rent, sales, hotel bookings and construction budget depend on what happened inside the building today.

**[Download Live Construction for Windows x64](https://github.com/n30nex/SlopTower/releases/download/station-house-v0.11.0-playtest.1/SlopTower-StationHouse-0.11.0-Playtest-1-Windows-x64.zip)** · [Hardware-tested 0.7 download](https://github.com/n30nex/SlopTower/releases/download/station-house-v0.7.0/SlopTower-StationHouse-0.7.0-Windows-x64.zip)

Extract the full ZIP and run **SlopTower.exe**. You can play solo offline and share your tower by sending its save file.

**Build during the rush.** Start **Rush hour**, press **Space** and watch the commuters leave. Choose **Structure** or **Tenants** to extend a deck or place an office while the clock runs. The preview shows exactly what your stroke buys. New rooms open the next morning. Reopen a closed street lift stop to give later passengers a return route. [Operating construction controls and results](releases/station-house-0.11.0.md)

![Building a new office as commuters queue and the clock runs](docs/benchmarks/station-house-0.11.0/live-build-preview.jpg)

**Inspect the tower.** Open **Manage → New tower → Inspection day**, book Office 03A and follow the city inspector into the morning queue. Read the route, service score and grant in Accounts. In **Fourth night**, run a second-floor hall after three actual concerts. Select a production, pay its booking fee and follow the ticket holders to their seats. [Inspection day results](releases/station-house-0.10.0.md) · [Music hall results](releases/station-house-0.9.0.md)

**Station House 0.8.0** adds three buildable basement levels. Excavate under your lot, connect the decks to the lobby, and operate parking garages and rail platforms. Visitors walk through the basement and use the same upstairs transport as your tenants. They pay when they make it back. [Release notes](releases/station-house-0.8.0.md) · [Windows downloads](https://github.com/n30nex/SlopTower/releases)

Choose **Transit exchange** on the vacant lot. The garage and train station beneath the offices share a closed passage on B1. Open one day with it closed, then try the same morning with it open. Follow a visitor from their arrival to the office and back. Accounts shows how many completed the round trip and what they paid.

![The underground exchange beneath the occupied tower](docs/benchmarks/station-house-0.8.0/transit-exchange.jpg)

Try **Rush hour** to run the upstairs tower desk. Office 05A’s employees change lifts on floor 3. Open the day, click the office and follow a worker. Use **Map → Lift waits** to find a busy landing. At dawn compare a new direct stop with adding a second car.

## Your first tower

1. Choose **Structure → Lobby** and place an entrance on the street. Use **Floor** to extend its deck. Each storey can have a different width within the 48-tile lot.
2. Choose **Tenants → Office** and click the row above the lobby. The estimate includes the office and any floor it needs. Drag across a wider supported row to buy several whole offices. The outline and cash total update before you release. Place a two-tile café beside the lobby for lunch trade.
3. Click the upper floor with **Stairs**, or drag **Street lift** up from the entrance. To serve an upper zone, drag **Lift bank** in another column, starting on a floor already served by the lower lift. Passengers change cars on a shared stop. **Service map** shows stops and transfer floors.
4. Open the day and follow a tenant to work and lunch. At the next dawn, inspect rents, sales and waits, then expand, adjust transport or undo a construction stroke. Career permits reach 220 floors. Creative mode gives you the same tools with unlimited construction money.

| Action | Control |
| --- | --- |
| Build and inspect | Choose a tool from the shelf. Left click or drag to place. B opens Structure during planning or service. Esc returns to Inspect. During planning, Ctrl+Z undoes the last construction stroke. |
| See the whole tower | M opens the map. Click or drag the viewing frame. Choose Tenant condition, Prices, Hotel readiness or Lift waits to see that information on both views. |
| Edit an elevator timetable | Open Transit and choose Service map. Select a stop to edit it or an independent bank to set its opening and closing time in 15-minute steps. |
| Pan and zoom | Middle or right drag, WASD or arrows. Wheel or pinch to zoom at the pointer. |
| Focus a room or frame the whole tower | Double-click a bay or press F. Press Home to fit the tower. |
| Find a floor | Ctrl+G, enter F5 or B2, then press Enter. Page Up / Page Down step through the street boundary. Hold Ctrl to move ten floors. |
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
