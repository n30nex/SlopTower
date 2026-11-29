# Station House 0.7.0 — The tower desk

Choose **Rush hour** from the vacant lot and open the day. Fifteen employees share Office 05A. Click the office, select a worker under **Occupants** and press **Follow**. The camera goes with that person to the landing, into the car and through the transfer. Their record shows the live queue position, accumulated waiting time and missed trips. Panning, focusing a room or pressing Home gives you back the camera.

Open **Map → Lift waits** to see the number waiting at each landing and the age of its oldest wait. The map also shows tenant condition, prices and ready hotel rooms. Click a room to inspect it or drag to move the camera. **Floor lens** gives individual floors more space in a tall building. The selected overlay also appears on the cutaway.

## What happens to Office 05A

In Station House the original street car hands passengers to an upper bank on floor 3. A direct stop on floor 5 costs $250. Opening it shifts trips onto the same street car. A second car costs $2,700.

| Day-one morning, same 15 workers | Original service | Add F05 stop | Add F05 stop and second car |
| --- | ---: | ---: | ---: |
| Station House, combined queue time | 670 s | 723 s | 362 s |
| Harbour Market, combined queue time | 375 s | 442 s | 182 s |

A second street car also works with the original transfer. In that comparison it reduced Office 05A’s day-one 95th-percentile wait from 58 to 40 seconds. Seven of its 15 workers finished the day highly stressed, down from 15. Next-dawn occupancy rose from 14 to 16 and the tower’s day-two office rent rose from $3,364 to $3,712. You can save the original morning in a second slot and compare the decisions yourself.

## Building and running the tower

- A click on vacant land buys a four-tile lobby for $1,600. Click **Tenants → Office** on the supported row above and the $3,900 quote includes the office, four new floor tiles and the first-storey fee. A longer drag fits whole units. Undo restores the rooms, structure and cash together.
- The construction tools, funds, population and clock remain visible while you inspect the building. You can select a room, traveler or lift directly in the cutaway. Save and reload during a journey to resume from that queue or car.
- In **Transit → Service map**, select a landing to open or close its doors. Independent lift banks can run a custom shift across midnight. In **The night shift**, a closing time of 17:15 misses the hotel group. Extending it to 17:30 delivers all 14 guests. The quarter-hour costs $1 more and the guests pay $1,330.
- **Service call**, **Open house**, both districts, the 220-floor example and free construction remain available. Extract the entire Windows ZIP and start **SlopTower.exe** to play offline.

[Inspect Office 05A](https://github.com/n30nex/SlopTower/blob/station-house-v0.7.0/docs/benchmarks/station-house-0.7.0/rush-hour.jpg) · [Follow a queued commuter](https://github.com/n30nex/SlopTower/blob/station-house-v0.7.0/docs/benchmarks/station-house-0.7.0/lobby-queue.jpg) · [First office cost preview](https://github.com/n30nex/SlopTower/blob/station-house-v0.7.0/docs/benchmarks/station-house-0.7.0/build-quote.jpg) · [Tenant condition overlay](https://github.com/n30nex/SlopTower/blob/station-house-v0.7.0/docs/benchmarks/station-house-0.7.0/tower-survey.jpg)

Release qualification checks the Windows export, then downloads the public ZIP and runs the same career, controls and save tests on a fresh extraction.
