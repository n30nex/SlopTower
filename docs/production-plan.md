# SlopTower production plan

Working design dated November 28, 2026. “Confirmed” records the project owner’s choices. Numerical budgets, content quantities, technology choices, and release gates are proposals until measured or agreed.

## The game we are making

The owner named *SimTower* and *Yoot Tower* as the gameplay references. SlopTower's career opens on a small transit site. The player builds individual spaces in the cutaway, attracts tenants, watches the building over a day and spends its earnings on the next improvement. A successful building should feel different at breakfast, lunch and closing time.

### How a day plays

| Player decision | What the player sees | What changes in the next decision |
| --- | --- | --- |
| Extend a floor and place an office, apartment, café or hotel room | A specific unit takes floor space and cash. Its occupants use the entrance, lobby and vertical transport on their own schedules. | Offices create morning arrivals and lunchtime trips. Residents travel in the opposite direction. Hotel and retail peaks arrive later. |
| Choose rents and room rates | An inspector shows paying occupancy, vacancy, recent income and the reasons behind tenant satisfaction. | A higher asking price can improve income per occupied unit while delaying take-up or losing renewals. |
| Watch a queue, then change the building | Select a traveler to see their origin, destination and time spent waiting. Place stairs, change lift stops or add capacity. Cars dispatch automatically. | Replaying the same demand shows whether tenants arrived sooner, which businesses they reached and whether the improvement paid for itself. |
| Choose quiet and busy neighbours | Residents and guests react to late noise. Shops benefit from nearby pedestrian traffic. Staff need a route to the rooms they service. | Room placement and hours affect retention, bookings, footfall and operating costs. |
| Earn a higher tower rating | Show the next rating's population, service-quality and financial requirements in the building inspector. | Sustained occupancy and a well-run building unlock new facilities. Height alone has no rating reward. |

The first site is an original urban interchange with office commuters, residents and a street café. A later waterfront market site should shift demand toward afternoon trade and overnight stays. The same room and transport rules should yield different profitable layouts at the two sites. The *SimTower* manual describes tenant inspection, transport and evaluation. Contemporary coverage of *Yoot Tower* describes how its locations reward different mixes of businesses. [SimTower manual](https://manuals.plus/m/a433f22aaf4c1fedd7d2cd5fdcf38572160626e08c2d600f073e684e3869ca5f.pdf) · [Yoot Tower review, GameSpot](https://www.gamespot.com/reviews/yoot-tower-review/1900-2532036/)

| Decision | Direction | Consequence for the player |
| --- | --- | --- |
| Building | Confirmed. One room deep, viewed from the side in 3D. | Every tenant frontage and vertical connection can be read in one cutaway. Materials, animated occupants, furniture, shadows, and light give the section depth. |
| Scale | Confirmed. One megatower with more than 200 floors. | Construction tools, navigation, and travel diagnostics must remain usable at both room and skyline scale. |
| Player authority | Confirmed. Place shafts, choose stops, and connect stairs. The dispatcher controls individual cars. | Express and local services can emerge from the stops the player chooses. The interface explains how that choice affected a trip. |
| Main challenge | Confirmed. Diagnose and fix elevator or stair logistics. | Queue, walk, ride, and transfer time appear separately. A short stair connection and a new lift bank should solve different problems. |
| Progression | Confirmed. Open-ended financial career and a separate creative mode. | Career makes the player weigh a service improvement against rent, lost floor area, and construction cost. Creative mode opens the same building and transit tools with unlimited funds. |
| Economy and operations | Confirmed. Model finance, hospitality and retail, and building operations in depth. | Each system changes something a player can see in the tower, measure on a report, and improve by building or setting a budget. |
| Staff | Confirmed. The player controls budgets, crew capacity, and work locations. Jobs are assigned automatically. | An understaffed hotel displays its backlog, nearest available crew, and expected room-ready time. |
| Place and time | Confirmed. A dense contemporary international city with neon, transit, and nightlife. | Street and station arrivals change by time of day. Hotels, restaurants, shows, shift workers, and residents give the tower an evening rush of its own. |
| Release and sharing | Confirmed. Free Windows download on GitHub, solo offline play, shareable save files, and a public repository from day one. | Installing, starting, saving, and opening a shared tower work offline. Each tagged release should carry a playable package, version information, and a checksum. |

### A decision worth playing

At 8:45 a.m., the lobby queue reaches the café entrance. A tempting fix is another car. Selecting a commuter reveals the real delay in this particular tower. Short trips are filling a bank that also serves an upper office cluster. The player can connect the short trips by stairs or use different stop patterns. The next morning, the same arrival pattern lets them compare waits, completed trips, stair use, and café visits. A different layout should sometimes make another car the right investment.

## What a full career contains

| System | Player decisions | Consequence to simulate |
| --- | --- | --- |
| Construction and travel | Buy floor area, arrange rooms, place stairs and lift shafts, choose served stops, and provide space for transfers. | Walking distance, car capacity, boarding time, and step-free access determine which rooms people can reach on time. |
| Leasing and financing | Set asking rents, accept lease terms, finance expansion, and hold operating reserves. | Occupancy, debt service, and tenant renewal change the cash available for the next addition. The ledger explains each income and expense category. |
| Hotels, retail, and dining | Choose rooms, amenities, shops, restaurants, and operating hours. | Bookings, check-in peaks, lunch traffic, and evening crowds compete for floor area, lift capacity, deliveries, and labour. |
| Building operations | Size crews, place service rooms and receiving points, budget utilities and upkeep. | Automatic jobs consume staff time, supplies, and travel. Cleaning releases rooms for guests. Late deliveries affect stock. Utility shortfalls and equipment downtime create visible disruptions. |
| Career and creative play | Grow through occupancy, service-quality, and financial milestones, or build freely with unlimited funds. | Career unlocks larger investments and gives the player a way to recover from debt. Creative mode makes it easy to test an unusual layout and share it. |

Use a hotel floor to test that these systems work together. A late train delivers guests while cleaners are stuck behind a service backlog. Unready rooms delay check-in, lost bookings reduce cash, and the player can compare adding crew, moving its base, or improving the route. Record wait time, labour cost, room readiness, bookings fulfilled, and the day’s operating profit for each intervention.

## First playable build

Build a 12-floor block with a street entrance, apartments, offices, a café, stairs, and an elevator bank. Give it a repeatable morning rush and a small operating budget. The player places or removes rooms, builds a stair link, edits lift stops, inspects an individual journey, and watches the next rush. A second save slot starts from the same morning for comparison.

Follow the morning through lunch and the evening close. A commuter takes a specific office, can visit an open café, and leaves through the station. Compare an expensive office behind a congested lift with a reasonably priced, well-served unit. The end-of-day ledger must reconcile rental income, café sales, upkeep and cash. The following day must expose a real lease, vacancy or rating consequence of the player's choice.

| What to prove | How to check it |
| --- | --- |
| Travel decisions have real consequences | Record baseline and edited runs from one seed. Compare median and 95th-percentile trip and wait times, completed trips, unmet trips, and café footfall. Count every traveler, including people still waiting. |
| The simulation explains itself | A new player can identify the congested connection, describe the cause, and improve it using only the in-game tools. Check a second seed for an accidental scripted solution. |
| Vertical transport behaves consistently | Test full cars, door dwell, mixed up/down traffic, transfers, disconnected stairs, step-free access, and stop removal during a trip. Cars obey capacity and people always have a recorded state. |
| Construction and money agree | A placement preview quotes price and upkeep. A completed change charges once. Cancelled or invalid construction leaves the ledger and floor plan intact. |
| A session survives interruption | Save while a car is moving and people are queued. On reload, verify car load, destinations, queues, clock, cash, and the outcome of the next simulation hour. |

## Path to release

| Milestone | Deliverable | Evidence to record before moving on |
| --- | --- | --- |
| 1. Prove the difficult parts | Build a headless travel simulation and a separate 220-floor 3D scene early. Try a closed stop, a second bank, and a two-floor stair connection. | Traveler accounting, a fixed-seed regression, and CPU/GPU captures from the reference PC at room, lobby, and skyline zoom. |
| 2. Play one working morning | Ship the 12-floor build above with original interior art, animation, audible lift arrivals, build controls, save/load, and route inspection. | A working Windows build, the before/after rush-hour report, and observations from a first-time player. |
| 3. Sustain a career | Add leases, occupancy, loans, construction and operating costs, financial milestones, and recovery rules. Implement guest bookings, retail demand, receiving, utility capacity, maintenance, and automatic crew assignments. Add creative mode. | Complete the hotel integration test above. Multiple layouts can fund expansion. Both modes survive a save/load round trip. |
| 4. Fill the tower | Expand residential, workplace, hospitality, retail, and service spaces. Give tenants distinct schedules. Add transit arrivals, nightlife peaks, day/night art, sound, onboarding, and diagnostics. | A content ledger identifies each room’s purpose, demands, economics, art, sound, and test status. A player can predict why a space succeeds or fails. |
| 5. Reach megatower scale | Play a populated tower beyond 200 floors. Tune offscreen simulation, camera detail, overlays, copying floor layouts, floor search, and bookmarks. | Repeatable late-game benchmark and soak results, including fast-forward, busiest lobby, mass rerouting, and save/reload. |
| 6. Qualify the release | Package the Windows build, settings, accessibility options, migration and recovery flow, credits, and release notes. | Fresh install and upgrade checks, successful recovery of the previous save after an interrupted write, an external playtest, verified downloadable package, and no open release-blocking defects. |

## Simulation and performance

Use a fixed simulation clock and stable traveler, room, and car IDs. Walking links, stair landings, and served lift stops form the travel network. Track destinations, queue order, capacity, and simulated time independently of the camera. Reroute people affected by an edit and expose unreachable destinations to the player. Key financial transactions and asset definitions need stable identities across saves.

Give the dispatcher a measurable fairness rule that prevents lightly used stops from waiting indefinitely. Track interrupted, abandoned, queued, and completed trips as distinct outcomes. At large scales, schedule dormant occupants by their next event and instantiate close-up animation for people in view. A camera move must preserve every trip already in progress.

Start with a Godot 4 3D client as the candidate and benchmark it before committing to engine-specific production tooling. Render repeated geometry in floor groups and reduce interior detail at skyline zoom. Keep the trip simulation running at every zoom level. Godot documents group-level culling for instanced geometry and distance-based changes in scene detail. [MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) · [Visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html)

The reference PC has an Intel Core i5-4690K and a GeForce GTX 1060 6 GB. The proposed benchmark is a fixed 220-floor save with 12,000 scheduled occupants and a peak of 3,000 simultaneous trips. Measure a full rush at 1920 × 1080 in a release build. Target 60 fps with 95% of frames at or below 16.7 ms at normal speed and a 95th-percentile response under 100 ms for selecting a floor at 4× speed. Record frame times, simulation time per tick, memory, and actual queued and traveling population. Raise or revise these budgets using measured results.

## Original asset production

1. Make an architectural reference image with ImageGen after settling the setting. Use the lobby, apartment, and elevator core to establish scale, materials, lighting, and silhouette at gameplay zoom.
2. Author reusable 3D pieces for floor slabs, walls, glazing, stairs, doors, cars, and room furnishings. Build them on a common grid with shared pivots and material slots. Use original generated images for appropriate surface artwork, signage illustrations, posters, and material studies.
3. Test the kit by building two different floors from it. Review seams, foot contact, shadows, repeated patterns, and silhouettes at room, floor, and skyline zoom. Add day/night states and visual signals for lift direction, closed stops, and queues.
4. Produce original ambient loops and interaction sounds. Pair meaningful audio cues with visible feedback. Track source files, generation prompts or authoring scripts, revisions, dimensions, import settings, and occurrences in the game in the asset ledger.

## Release standards

- Save safely through a temporary file, validate the result, and retain a recoverable prior save. Keep a fixture for every publicly shipped save schema.
- Export a self-contained tower save and include the schema and content versions. Test opening it on a second offline Windows installation, including an older compatible save; show a readable message for damaged or newer unsupported files.
- Make the first build, first lease, and first transport fix playable through the tutorial. Support remappable controls, UI scaling, readable text, reduced camera motion, and direction indicators distinguishable without colour.
- Test commuter schedules, dispatch fairness, stair routing, cash accounting, invalid construction, and upgrade paths in automation. Play the busiest saved tower through several simulated days and check memory growth and stranded trips.
- Keep build instructions and versioned releases reproducible. Each candidate records its revision, performance results, tested hardware, known defects, and package checksum.

## Keeping a record

Use the [development log](development-log.md) for milestones, owner decisions, alternatives that materially affected the design, and unresolved questions. Link implementation changes to their issue and verification evidence. Store art recipes with source assets, benchmark results with the test saves that produced them, and release notes with each tagged build.
