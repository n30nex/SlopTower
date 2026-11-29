# Tower gameplay parity

Closing an office floor’s only lift stop in Station House costs the café customers and reduces rent. Adding stairs to the starter tower improves satisfaction and attracts tenants, at an ongoing cost.

Station House 0.7 connects that decision to a particular room and person. Select an employee, follow the camera into their queue, see the bank’s headcount, change its service at dawn and read the next renewal in the room inspector. The player can also sell condos, schedule technicians and resume the tower during a trip.

## Building during service

The construction shelf works while the tower runs or pauses. New rooms, supported deck extensions, public stairs and reopened street lift stops appear immediately. The day's existing passengers keep their car, queue and itinerary. Later passenger groups can use the changed connections, and new tenants open the next morning. In a matched run, a $250 stop purchased while the city inspector was riding recovered a return journey at 14:06. The unchanged tower reported no return route. [Player controls and financial results](../releases/station-house-0.11.0.md) · [Operating construction model checks](../benchmark/career/check_live_building.gd)

## The tower desk

| Player action | What the game now does | Reproducible check |
| --- | --- | --- |
| Start building directly on an empty site | A click places a four-tile entrance. Placing an office one floor up includes the supported deck in one purchase. A horizontal drag fits multiple tenants. | The first two clicks spend $5,500. Undo restores the cash and frontage together. |
| Survey a large building | The floor map shows tenant condition, prices, live lift waits, hotel readiness and the camera’s current framing. The same diagnostic marks each actual frontage or landing in the cutaway. | Select an offset upper-floor room in a 220-floor build. Compare the queue at each shaft against its dispatcher. |
| Query a person and make a leasing decision | The room roster identifies attending workers. Follow tracks a particular person across a transfer. Accumulated waits and missed journeys affect renewal decisions. | In Rush hour, a second street car brought the next-day Office 05A roster from 14 to 16 with the original stops. |
| Set the last departure | Banks accept quarter-hour shifts, including overnight windows. The service diagram edits the actual stop and quotes the bank’s daily operating cost. | Moving the upper bank’s close from 17:15 to 17:30 admits 14 hotel guests for $1 additional upkeep. |

Three basement levels now support excavation, passages, garages and railway platforms. A scheduled train lets visitors into the same tower simulation as the street entrance. A garage visitor keeps a parking space until the return trip. On a Harbour Market Saturday, a second garage raised completed trips from 23 to 25 under the same demand and increased parking receipts by $48. Extra operating expense was $68. The railway timetable belongs to the district.

In Fourth night, a music hall’s previous performances affect the audience for its next bill. In Station House, changing a fourth performance to a new show gained ten tickets and $138 after its booking fee. Each production has its own stage lighting and positional music. A booked city inspection now tests the public trip in both directions and checks the health of the specific tenant. Larger building emergencies and the late-game rating ceremony remain open. The game has two districts, five rating thresholds and repairable equipment faults. Its sites, art, sound and interface are original. [Basement model](../benchmark/career/check_substructure.gd) · [Passenger accounting](../benchmark/career/check_concourse_traffic.gd) · [Tower desk tests](../tools/verify-tower-desk.gd) · [Map tests](../tools/verify-tower-overview.gd)

## City inspection

Players can book a visit to an occupied upstairs office or apartment, follow the named inspector, and read the decision in the tower’s accounts. Reopening a $250 stop in **Inspection day** gave Mara Vale a 12-second lift wait at Station House and Ivo Bell an 18-second wait at Harbour Market. Both scored 88/100 and qualified for a single $1,500 payment. A morning-only lift in the return-route test reached the office and left the inspector upstairs. A busy twelve-floor bank missed the visit deadline after 1,103 seconds of queueing. [Player results](../releases/station-house-0.10.0.md) · [Inspection and save checks](../benchmark/career/check_civic_inspection.gd)

## Operating three basement levels for a season

The same 220-floor tower ran for 28 days with a B1 garage and platform. All three excavated levels already had an open passage. Each expansion changed one facility. Residents, tenants and visitors used the normal operating clock. Eighteen mid-journey saves replayed to the same closing cash, ledger and tower state.

| District | Added facility | Gate arrivals | Completed returns | Parking fees | Rail receipts | Underground upkeep |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Station House | Existing B1 service | 460 | 386 | $3,048 | $3,108 | $8,568 |
| Station House | B2 garage | 460 | 393 | $3,216 | $3,108 | $10,248 |
| Station House | B3 platform | 460 | 386 | $3,048 | $3,108 | $11,088 |
| Harbour Market | Existing B1 service | 580 | 423 | $3,024 | $3,564 | $8,568 |
| Harbour Market | B2 garage | 580 | 435 | $3,312 | $3,564 | $10,248 |
| Harbour Market | B3 platform | 580 | 423 | $3,024 | $3,564 | $11,088 |

The second Harbour garage earned $288 from 12 additional returns and cost $1,680 in extra upkeep during the season. The second platform split existing rail demand. Its $2,520 of additional upkeep brought no additional receipts at either site. These figures cover operating costs. The comparison starts with the facilities in place. [Season simulation](../tools/measure-concourse-season.gd)

## What the references ask of the player

In *SimTower*, the player could inspect a person’s destination and stress, schedule elevators by time of day and carry housekeeping staff to vacated rooms. Express lifts connected transfer lobbies, while escalators served public and commercial floors. Offices, condo sales, hotel stays and shops brought in money on different terms. See printed pages 16–21, 48–55 and 60–65. [Maxis, *SimTower* manual](https://manuals.plus/m/a433f22aaf4c1fedd7d2cd5fdcf38572160626e08c2d600f073e684e3869ca5f.pdf)

*Yoot Tower* gave the player sites with different space constraints, starting capital and demand. The player chose lift stops, operated shops and restaurants, and could inspect individual businesses’ daily gains and losses. Time of day and season changed as the simulation ran. Theater attendance could fall when the same film played too long. [GameSpot, *Yoot Tower* review](https://www.gamespot.com/reviews/yoot-tower-review/1900-2532036/) · [Macs Only!, hands-on review](https://macsonly.com/article/1998/review-of-sega-s-yoot-tower) · [ATPM, *Yoot Tower* review](https://www.atpm.com/5.02/page15.shtml)

## Remaining build and management goals

Today each storey has one connected deck. Independent lift banks already exchange passengers where their public stops overlap. Multi-wing layouts still need separate frontages, a buildable transfer lobby or skybridge, and a way to see the resulting passenger paths and cost. The existing repair crew handles tenant equipment. A building-wide emergency with a response crew, affected rooms and a recoverable outcome is a separate open system. Five ratings and a voluntary city grant are playable. A late-game rating inspection and a tower-top project remain open.

## Coverage and acceptance tests

| System | Current evidence | Next acceptance test |
| --- | --- | --- |
| Construction and scale | Career and Creative can start on vacant land. Up to 48 tiles per storey accommodate rooms, a street lift, an express lift, three additional banks, stairs and escalators. A bank can start on an upper floor. Tests build and operate a custom tower, restore its layout from JSON and extend an older two-bay save. The career height test earns the 220-floor permit. | The three-deck season test recorded 168 operating days across six towers, with daily rosters up to 330 and 18 matching save replays. |
| People and inspection | Workers, residents, guests, housekeepers and outside visitors have separate itineraries. Clicking a traveler opens their route, destination, state and queue time. Unit inspection reports lost trips and café noise. | From a quiet café’s accounts, find a delayed customer and repair the connection. Replay the morning and match the shorter journey to the unit’s visit count and cash. |
| Vertical transport | In a three-bank test, 24 step-free passengers completed 72 boardings and 48 transfers. In a 120-person rush, two parallel banks cut the 95th-percentile wait from 430 to 214 simulated seconds. Banks can serve public riders or housekeeping staff. The service map shows open stops, transfers and operating hours. | Compare peak waits and first room-ready time across several staffed hotels sharing a dedicated lift. |
| Property and finance | A buyer must afford the home and complete a viewing. Three days of mixed use earned $7,000 on one condo closing, $156 in later dues and $162 in condo upkeep. The same tower collected separate office rent, apartment rent and hotel receipts. Owners commute and can sell their title back to the operator. | Measure how changes to neighbouring shops, longer commutes and district demand affect take-up across a full season. |
| Retail and entertainment | A Harbour Market Saturday produced 18 shop sales ($342) and 30 evening tickets ($810). Closing access cut both to zero. The attended show reduced the adjacent apartment’s satisfaction by 18 points. | Changing the fourth bill increased paid seats from 8 to 18 at Station House and 9 to 24 at Harbour Market. A further test would follow departing concertgoers into nearby shops. |
| Hotels and services | In The night shift, two housekeepers change lifts on floor 3 and clean eight rooms. Changing the upper bank from daytime to all day admits 14 evening guests, earns $1,330 and adds $35 in lift expense. The same change increases day-one operating profit by $1,295 in both districts. | Compare a delayed housekeeper, a larger crew and a dedicated service lift. Record the first room-ready time, check-ins, refusals and profit. |
| Power and public services | A six-floor fixture needed 188 kW from a 160 kW supply. The top floor reported 26% service. A $2,400 expansion restored $237 in daily revenue, cost $85 per day and raised the upper office’s satisfaction from 67 to 86. | Add waste collection or first aid. Trace a service call from the affected floor to a crew, disrupt its route and verify that restoring access clears the backlog. |
| Maintenance | Weekly inspections can report an air-handler fault at an active tenant. A paid technician travels to the room and spends 90 minutes there. In Service call, one $120 shift recovered $322 in Station House office rent. Blocking the sole route left the order open after payroll. An in-progress repair resumed with its original worker and finish time. | Extend the system to shared building equipment and measure the effect on multiple tenants. |
| Sites and calendar | Four 28-day seasons change demand. Station House's design fair brought 14 customers and $196 to an upstairs café. Harbour Market's book fair raised Saturday visitors from 24 to 40. Both districts offer custom floor plans and the original furnished scenarios. | In paired 28-day runs, a second garage served 7 more returns at Station House and 12 more at Harbour Market. Each extra parking deck added $1,680 in upkeep. |
| Progression | Five ratings grant higher construction permits and lift capacity. Reinvesting from the starter budget earned five stars on day 19 at 15 floors, with 389 occupants and $17,503 in daily operating profit. | The voluntary public-access inspection paid $1,500 once to Office 03A’s tower in each district. Leave the floor disconnected and it pays $0. A rating-gated capstone is still open. |
| Camera | Input checks cover anchored wheel and pinch zoom, drag and keyboard pan, bay focus and tower framing. The overview includes a selectable 220th-floor bay. Floor entry focuses it directly, and keyboard shortcuts step one or ten floors. | At maximum occupancy, click a moving traveler in a crowded upper room, follow both lift legs and return to the original floor. Measure selection latency while fast-forwarding. |
| Lighting and animation | GTX 1060 runs showed day and night shadows, ambient occlusion and glow. Ten character activities include cleaning, browsing and performing. Lift doors slide at stops, riders walk inside, and escalator treads carry standing passengers. An attended hall draws up to 30 named ticket holders in individual seats. Inspectors carry a field book through public transit and write in it on site. | Follow a traveler through the lobby, lift and destination. Repeat at noon and midnight. Review door timing, foot and seat contact, and lit rooms from the skyline. |
| Time and persistence | The clock runs dawn to dawn with pause, 1×, 2×, 4×, 8× and next-period controls. A 220-floor, 379-person tower restored mid-day from a 30,082-byte save in a median 97 ms over five local runs. Queues, riders and the closing ledger matched uninterrupted play. | Measure save and restore time across fully occupied mixed-use towers and different computer configurations. |

The release measurements cover three playable tower sizes. Transit Lab has a separate fixed-rush workload. [Station House GTX 1060 measurements](benchmarks/station-house-0.2.0/results.md) · [Transit Lab results](benchmarks/transit-lab-0.1.0/results.md)

[Career model](../benchmark/career/station_house.gd) · [Day regressions](../benchmark/career/check_day.gd) · [Growth](../benchmark/career/check_growth.gd) · [Credit](../benchmark/career/check_credit.gd) · [Transport](../benchmark/career/check_transport.gd) · [Utilities](../benchmark/career/check_utilities.gd) · [Venues](../benchmark/career/check_venues.gd) · [Calendar](../benchmark/career/check_calendar.gd) · [Controls](../tools/verify-station-controls.gd) · [Lighting](../benchmark/career/lighting.gd)
