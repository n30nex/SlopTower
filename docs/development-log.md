# Development log

## November 28, 2026 · Project kickoff

The owner requested an original modern tower management game, self-produced assets using ImageGen and other suitable tools, a GitHub repository on their account, and documentation from discovery through release. The working project name is SlopTower.

| Interview decision | Owner’s direction | Design consequence |
| --- | --- | --- |
| What causes the lobby problem? | An elevator or stair logistics issue. | Make trip diagnosis and both forms of vertical travel part of the first playable build. |
| What does late game look like? | A 200-plus-floor megatower where moving crowds is the challenge. | Test the population and rendering budgets early with a tall representative tower. |
| What does a room look like up close? | A 3D architectural diorama with materials, shadows, and depth. | Build a modular 3D kit and generate original artwork for its surfaces and visual direction. |
| How deep can the player build? | One room deep, with all rooms visible from the side. | Use a side-on cutaway and preserve the readability of the whole floor. |
| Who controls the cars? | The player places shafts and chooses stops. The dispatcher handles the cars. | Expose service patterns and wait times. Keep the scheduling logic in the simulation. |
| What gives the tower purpose? | An open-ended financial career and a separate creative mode. | Share the placement and traffic rules between modes and distinguish their financial rules. |
| Which other systems deserve depth? | Finances and leasing, hospitality and retail, and building operations. | Tie all three to travel and test them together with a hotel check-in scenario. |
| Where is the tower? | A dense modern international city with neon, transit, and nightlife. | Build an original transit district with distinct morning, evening, and late-night demand. |
| Who can follow the project? | Public from day one. | Publish the design and development record on the owner’s GitHub account. |
| How do players get it? | Free downloadable Windows game on GitHub. | Qualify a portable Windows package and publish it with the corresponding source tag. |
| How do players share? | Solo offline, with save files they can share. | Validate self-contained saves on a second offline installation. |
| How does the player manage staff? | Budgets, crew capacity, and locations, with automatic job assignments. | Track the service backlog and travel times for cleaning, maintenance, and supply jobs. |

Created the public [n30nex/SlopTower repository](https://github.com/n30nex/SlopTower) with `main` as the default branch. The reference hardware profile is an Intel Core i5-4690K and GeForce GTX 1060 6 GB. The [production plan](production-plan.md) proposes a 12-floor first playable and a separate 220-floor performance test.

## November 28, 2026 · Transit Lab

The owner chose the 220-floor crowd and rendering benchmark for the first hands-on review. Built a standalone Windows inspection app and a camera-independent simulation with 12,000 scheduled travelers. The four service layouts use the same demand fixture. The headless suite checks the final digest of each layout, passenger and queue accounting, car capacity, and repeatability across runs.

The prototype uses Godot 4.7.2 with an orthographic 3D cutaway, ten-floor instancing groups and three camera scales. The two-pass capture compares frame pacing at 1× and selection response at 4× while completing every trip. [Benchmark notes](transit-benchmark.md)

The extracted release build completed both 1080p rushes on the i5-4690K and GTX 1060 6 GB. The highest per-view p95 frame time was 1.56 ms at normal speed. All 113 fast-forward floor selections reached the intended floor, with a highest per-view p95 input-to-draw latency of 3.64 ms. Adding the two-floor stair link cut median wait from 218 to 139 simulated seconds. All four layouts retained a final outcome for every traveler. [Reference measurements and traces](benchmarks/transit-lab-0.1.0/results.md)

## November 28, 2026 · Career gameplay direction

The owner identified *SimTower* and *Yoot Tower* as references for the management loop. The updated first playable follows a tower through morning arrivals, lunch trade, closing time and the next leasing decision. Room placement, rent, traffic, tenant satisfaction and tower rating connect to visible people and individual units. Original sites give the player different demand patterns. [Production plan](production-plan.md)

## November 28, 2026 · Station House 0.2.0

Station House and Harbour Market now run a full operating day. Travelers commute, buy lunch, work a cleaning shift, shop, book a room or attend an evening concert. Local and express cars keep passengers through a physical interchange. Paired escalators handle short public journeys. Hotel guests with luggage need a lift.

The first career test started with the ordinary three-floor tower and its starting funds. It earned five stars by expanding rooms, improving lift and stair service, choosing rents and supplying electricity. It saved enough operating income to construct floor 220, then saved, reloaded and delivered workers to a new office there. A second fixture at Harbour Market sold 30 concert tickets. Closing the venue connections cost the tower its shop and ticket sales. [Growth and save regression](../benchmark/career/check_growth.gd) · [Venue regression](../benchmark/career/check_venues.gd)

The cutaway uses original furnishings, animated occupants, moving sun and moon shadows, and local room lighting. The camera supports pointer-anchored zoom, drag, room focus and floor-number navigation. Clock controls pause, change speed or advance a period while preserving the same tenant journeys and daily accounts. The Windows build and public download run financial, transport, calendar and interaction regressions. [Coverage and open work](gameplay-parity.md)

## November 28, 2026 · Station House 0.3.0 and 0.4.0

The vacant-lot builder introduced 48-tile floor plans, variable room widths, drag placement, quoted costs and demolition. A saved two-bay starter can expand into the same grid. [Construction release](../releases/station-house-0.3.0.md)

The next build lets a high-rise split passenger traffic across independent lift banks. A transfer requires a common open stop and takes longer when the shafts are farther apart. The night shift scenario ties the timetable to hotel earnings. Its day-one comparison records actual boardings, housekeeping, evening check-ins, extra running costs and profit. [Night shift comparison](../benchmark/career/check_night_shift.gd) · [Dispatcher regression](../benchmark/career/check_banks.gd)

Mid-day saves restore the running clock, people, lift queues and room turnover. The 220-floor test resumed 379 people from a 30 KB save, then matched cash and the complete next-day statement. A separate stereo test recorded the construction cue and verified its direction and the timing of actual car-stop sounds. [Mid-day save tests](../benchmark/career/check_midday.gd) · [Sound tests](../tools/verify-tower-sound.gd)

## November 28, 2026 · Station House 0.5.0

In Open house, the fifth-floor street lift stop determines whether a buyer can sign that evening. The sale pays once and the household moves in at dawn. The inspector exposes all three asking prices, the owner's dues and a confirmed buyback. During a seven-day 220-floor test, 18 viewings led to eight sales, 17 residents and $52,100 in closing proceeds. All 106 owner commute legs completed. Whole-building cash and expenses reconciled each day, including the loss-making days. [Property model checks](../benchmark/career/check_condos.gd) · [Open house checks](../benchmark/career/check_open_house.gd)

The stock high-rise lost $44,067 over that week. A second career run paid for 31 ground-area rental apartments, a fourth housekeeper, stairs and enough electrical capacity. Recurring income covered operating costs all seven days, the week ended $139,397 ahead including seven condo sales, and the busiest day included 600 travelers. A 35,302-byte mid-day save restored 392 travelers and four deeds to the same closing state.

## Station House 0.6.0 · Service call

An occupied tenant can develop a ventilation fault during weekly inspections. Scheduling a technician costs $120 for the day. The technician travels from the street and needs 90 minutes on site to restore the room. An unreachable floor keeps its open order. In Office 03A one shift recovered $322 in rent at Station House and $198 at Harbour Market. The sound and animation follow the technician's arrival and the fan's restart. [District comparison](../benchmark/career/check_service_call.gd) · [Maintenance model checks](../benchmark/career/check_maintenance.gd)

An eight-day comparison ran through 220 floors with up to 637 travelers. The crews completed all three initial faults on day one, including the office on floor 220, and the next scheduled inspection produced another call. A mid-day save restored all 482 travelers while two repairs were underway and reproduced the closing cash, deeds and accounts. Four older saves from 0.5 also passed a comparison of their original travelers and receipts. [Player controls](../tools/verify-maintenance-controls.gd) · [Animation checks](../tools/verify-maintenance-art.gd)

## Station House 0.7.0 — The tower desk

A player can place the first entrance and upstairs office in two clicks for $5,500. The frontage preview separates room fit-out, floor tiles and the new storey. In an occupied tower the same view supports room and person queries, camera follow, independent lift timetables and a navigable floor map. An original construction crane marks the vacant site. The overlay shader reads room frontage, service conditions and queue data from the running game.

At Rush hour’s Office 05A, 15 workers spent a combined 670 seconds waiting in the original Station House layout. Opening the fifth-floor stop shifted demand onto the street car and raised that total to 723 seconds. Adding a second car to the direct service took it down to 362. The map also located a 149-second wait in a multi-bank tower. Four operating saves produced by the 0.6 Windows executable restored the same passengers, funds, repairs and dispatch state through the next 24 simulation ticks. [Morning commute](../benchmark/career/check_tenant_query.gd) · [Windows interaction test](../tools/verify-tower-desk.gd)

## Station House 0.8.0 — Transit exchange

The building can now extend three levels below the street. Each successive deck needs frontage above it. A passenger walks the actual distance between passages, transfers into the tower’s public lift system and returns to their gate. Parking stays occupied during an appointment and rail passengers wait for a return train. The 220-floor construction check includes 144 basement tiles and 30 separately addressable facilities.

The first working exchange earned $264 from 17 completed visits at Station House and $300 from 19 at Harbour Market. A lift that went off shift before the visitors returned produced 17 completed appointments and no gate receipts. Six operating and planning saves created by the 0.7 package passed 148 compatibility checks. [Passenger model](../benchmark/career/check_concourse_traffic.gd) · [Player controls](../tools/verify-concourse-desk.gd) · [Original platform and barrier sound synthesis](../tools/make-concourse-audio.py)

An independent three-day run put a garage, railway platform and passage on each of three basement levels below an occupied 220-floor tower. Up to 297 travelers used the combined building. Nineteen visitors returned each day, producing $300 in receipts against $606 in daily underground upkeep. All three operating checkpoints restored to identical balances, financial statements and complete planning saves.
