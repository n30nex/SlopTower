SlopTower Transit Lab 0.1.0

Extract the entire ZIP and open SlopTower.exe. Keep SlopTower.pck beside it.
The benchmark runs offline.

1 Lobby     2 Room     3 Skyline      F11 Full screen
Click a floor to inspect it. Drag the cutaway to pan. Use the wheel to zoom.
Space pauses. R repeats the current service layout with the same travelers.
Use the service layout menu to compare the baseline, a second low-rise lift
bank, a stair link between floors 001-003, and the closure of floor 003.

Run benchmark plays the same complete rush at 1x and 4x, cycling all three
views. Allow about four and a half minutes. The results folder button opens
the frame traces and JSON reports. Use full screen on a 1920 x 1080 display
to repeat the reference run. Esc cancels a capture.

For process memory and GPU samples as well, run Measure-Transit.ps1 from
PowerShell. Its default output is a new folder under
%APPDATA%\SlopTower\TransitLab\captures.

Source and benchmark notes: https://github.com/n30nex/SlopTower
Engine and third-party notices: Godot-Licenses.txt
