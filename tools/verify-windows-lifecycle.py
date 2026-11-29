"""Exercise the shipped Windows game through its native window, then verify OS exit."""

import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import uuid
from contextlib import contextmanager
from ctypes import wintypes as w


CAPTION = 0x00C00000
CASES = ("mixed-windowed", "vacant-fullscreen", "mixed-fullscreen", "mixed-return-windowed", "mixed-maximized-return")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def wait_until(test, seconds, message):
    end = time.monotonic() + seconds
    while True:
        result = test()
        if result:
            return result
        if time.monotonic() >= end:
            raise RuntimeError(message)
        time.sleep(0.12)


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


@contextmanager
def isolated_profile():
    parent = Path(tempfile.gettempdir()).resolve()
    profile = parent / ("sloptower-lifecycle-" + uuid.uuid4().hex)
    profile.mkdir()
    try:
        yield profile
    finally:
        if profile.resolve().parent == parent:
            shutil.rmtree(profile, ignore_errors=True)


class MonitorInfo(ctypes.Structure):
    _fields_ = [("size", w.DWORD), ("monitor", w.RECT), ("work", w.RECT), ("flags", w.DWORD)]


class WindowPlacement(ctypes.Structure):
    _fields_ = [("size", w.UINT), ("flags", w.UINT), ("show", w.UINT),
                ("min_position", w.POINT), ("max_position", w.POINT), ("normal", w.RECT)]


class NativeWindow:
    def __init__(self, game):
        self.game = game
        self.api = ctypes.WinDLL("user32", use_last_error=True)
        self.callback_type = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
        signatures = {
            "EnumWindows": (w.BOOL, [self.callback_type, w.LPARAM]),
            "IsWindowVisible": (w.BOOL, [w.HWND]),
            "IsZoomed": (w.BOOL, [w.HWND]),
            "IsIconic": (w.BOOL, [w.HWND]),
            "GetWindowPlacement": (w.BOOL, [w.HWND, ctypes.POINTER(WindowPlacement)]),
            "GetWindowThreadProcessId": (w.DWORD, [w.HWND, ctypes.POINTER(w.DWORD)]),
            "GetClassNameW": (ctypes.c_int, [w.HWND, w.LPWSTR, ctypes.c_int]),
            "GetWindowTextW": (ctypes.c_int, [w.HWND, w.LPWSTR, ctypes.c_int]),
            "GetClientRect": (w.BOOL, [w.HWND, ctypes.POINTER(w.RECT)]),
            "GetWindowRect": (w.BOOL, [w.HWND, ctypes.POINTER(w.RECT)]),
            "GetWindowLongW": (w.LONG, [w.HWND, ctypes.c_int]),
            "GetSystemMetrics": (ctypes.c_int, [ctypes.c_int]),
            "SetWindowPos": (w.BOOL, [w.HWND, w.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, w.UINT]),
            "MonitorFromWindow": (w.HANDLE, [w.HWND, w.DWORD]),
            "GetMonitorInfoW": (w.BOOL, [w.HANDLE, ctypes.POINTER(MonitorInfo)]),
            "PostMessageW": (w.BOOL, [w.HWND, w.UINT, w.WPARAM, w.LPARAM]),
            "MapVirtualKeyW": (w.UINT, [w.UINT, w.UINT]),
            "ClientToScreen": (w.BOOL, [w.HWND, ctypes.POINTER(w.POINT)]),
            "GetCursorPos": (w.BOOL, [ctypes.POINTER(w.POINT)]),
            "SetCursorPos": (w.BOOL, [ctypes.c_int, ctypes.c_int]),
        }
        for name, (result, arguments) in signatures.items():
            function = getattr(self.api, name)
            function.restype, function.argtypes = result, arguments
        self.api.SetProcessDPIAware()
        self.hwnd = None

    def pid_for(self, hwnd):
        pid = w.DWORD()
        self.api.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        return pid.value

    def find(self):
        require(self.game.poll() is None, f"The game exited during startup with code {self.game.returncode}.")
        found = []

        @self.callback_type
        def visit(hwnd, unused):
            if self.pid_for(hwnd) == self.game.pid and self.api.IsWindowVisible(hwnd):
                kind, title = ctypes.create_unicode_buffer(256), ctypes.create_unicode_buffer(512)
                self.api.GetClassNameW(hwnd, kind, len(kind))
                self.api.GetWindowTextW(hwnd, title, len(title))
                if kind.value == "Engine" and title.value == "SlopTower Station House":
                    found.append(hwnd)
            return True

        self.api.EnumWindows(visit, 0)
        if found:
            self.hwnd = found[0]
        return self.hwnd

    def owns_window(self):
        require(self.game.poll() is None and self.pid_for(self.hwnd) == self.game.pid, "The game no longer owns this window.")

    def geometry(self):
        self.owns_window()
        frame, client = w.RECT(), w.RECT()
        monitor = MonitorInfo()
        monitor.size = ctypes.sizeof(monitor)
        require(self.api.GetWindowRect(self.hwnd, ctypes.byref(frame)), "Could not read the game window bounds.")
        require(self.api.GetClientRect(self.hwnd, ctypes.byref(client)), "Could not read the game client size.")
        monitor_handle = self.api.MonitorFromWindow(self.hwnd, 2)
        require(self.api.GetMonitorInfoW(monitor_handle, ctypes.byref(monitor)), "Could not read the game monitor bounds.")
        def edges(rect):
            return [rect.left, rect.top, rect.right, rect.bottom]
        style = self.api.GetWindowLongW(self.hwnd, -16) & 0xFFFFFFFF
        observed = {"bounds": edges(frame), "client": [client.right, client.bottom], "monitor": edges(monitor.monitor),
                    "work_area": edges(monitor.work), "style": style, "caption": bool(style & CAPTION),
                    "maximized": bool(self.api.IsZoomed(self.hwnd)), "minimized": bool(self.api.IsIconic(self.hwnd)),
                    "visible": bool(self.api.IsWindowVisible(self.hwnd))}
        placement = WindowPlacement()
        placement.size = ctypes.sizeof(placement)
        if self.api.GetWindowPlacement(self.hwnd, ctypes.byref(placement)):
            observed["show_command"] = placement.show
            # WINDOWPLACEMENT normal bounds use work-area coordinates; GetWindowRect above uses screen coordinates.
            observed["normal_work_bounds"] = edges(placement.normal)
        return observed

    def desktop(self):
        metric = self.api.GetSystemMetrics
        return {"primary_size": [metric(0), metric(1)], "virtual_origin": [metric(76), metric(77)],
                "virtual_size": [metric(78), metric(79)], "monitors": metric(80), "remote_session": bool(metric(0x1000))}

    def screen_point(self, point):
        mapped = w.POINT(*point)
        require(self.api.ClientToScreen(self.hwnd, ctypes.byref(mapped)), "Could not map a client point to the desktop.")
        return [mapped.x, mapped.y]

    def request_client(self, size, current):
        self.owns_window()
        left, top, right, bottom = current["bounds"]
        work = current["work_area"]
        width = size[0] + (right - left) - current["client"][0]
        height = size[1] + (bottom - top) - current["client"][1]
        # A window may extend off a small service desktop. Keep the footer beside its lower-right edge.
        x = min(max(left, work[0]), work[2] - width)
        y = min(max(top, work[1]), work[3] - height)
        if not self.api.SetWindowPos(self.hwnd, None, x, y, width, height, 0x0014):  # SWP_NOZORDER | SWP_NOACTIVATE
            raise ctypes.WinError(ctypes.get_last_error())
        return {"client": list(size), "frame": [x, y, width, height]}

    def post(self, message, flags=0, value=0):
        self.owns_window()
        if not self.api.PostMessageW(self.hwnd, message, flags, value):
            raise ctypes.WinError(ctypes.get_last_error())

    def click(self, fraction):
        width, height = self.geometry()["client"]
        x, y = round(fraction[0] * width), round(fraction[1] * height)
        require(0 <= x < width and 0 <= y < height, "The fixture HUD location is outside the game.")
        previous, target = w.POINT(), w.POINT(x, y)
        cursor_known = bool(self.api.GetCursorPos(ctypes.byref(previous)))
        if self.api.ClientToScreen(self.hwnd, ctypes.byref(target)):
            self.api.SetCursorPos(target.x, target.y)
        try:
            for event, flags in ((0x0200, 0), (0x0201, 1), (0x0202, 0)):
                self.post(event, flags, x | (y << 16))
                time.sleep(0.10)
        finally:
            if cursor_known:
                self.api.SetCursorPos(previous.x, previous.y)

    def f11(self):
        key = 0x7A
        code = 1 | (self.api.MapVirtualKeyW(key, 0) << 16)
        self.post(0x0100, key, code)
        time.sleep(0.12)
        self.post(0x0101, key, code | 0xC0000000)


def fullscreen(geometry):
    return not (geometry["style"] & CAPTION) and all(abs(a-b) <= 3 for a, b in zip(geometry["bounds"], geometry["monitor"]))


def wait_geometry(window, predicate, message):
    def get():
        current = window.geometry()
        return current if predicate(current) else None
    return wait_until(get, 12, message)


def hud_on_desktop(window, geometry, buttons):
    work = geometry["work_area"]
    points = {}
    for name in ("save", "load"):
        x, y = buttons[name]
        points[name] = window.screen_point([round(x * geometry["client"][0]), round(y * geometry["client"][1])])
    visible = points["save"] != points["load"] and all(work[0] <= x < work[2] and work[1] <= y < work[3] for x, y in points.values())
    return visible, points


def prepare_window(window, trace, buttons, strict_size):
    reference = [1280, 720]
    trace["desktop"] = window.desktop()
    trace["startup_geometry"] = window.geometry()
    current = wait_geometry(window, lambda g: g["style"] & CAPTION and min(g["client"]) > 0,
                            "A decorated game window with a positive client area never appeared.")
    attempts = []
    trace["size_requests"] = attempts
    def request(size):
        nonlocal current
        before = current
        visible, _ = hud_on_desktop(window, current, buttons)
        attempt = {"before": before, "requested_client": list(size)}
        attempts.append(attempt)
        if current["client"] != size or not visible:
            attempt["set_window_pos"] = window.request_client(size, current)
            end = time.monotonic() + 3
            while True:
                current = window.geometry()
                visible, _ = hud_on_desktop(window, current, buttons)
                if (current["client"] == size and visible) or time.monotonic() >= end:
                    break
                time.sleep(0.12)
        time.sleep(0.30)
        current = window.geometry()
        attempt["after"] = current
        visible, attempt["hud_screen_points"] = hud_on_desktop(window, current, buttons)
        return current["client"] == size and visible
    if request(reference):
        trace["reference_client"] = True
        return current
    # Repeat once using the new non-client dimensions if Windows changed the border for the new display.
    if request(reference):
        trace["reference_client"] = True
        return current
    require(not strict_size, f"Windows did not grant the required 1280x720 client: {current}.")
    # At the same 16:9 aspect, Godot scales the 1920x1080 logical HUD to the measured physical viewport.
    left, top, right, bottom = current["bounds"]
    work = current["work_area"]
    border_x = right - left - current["client"][0]
    border_y = bottom - top - current["client"][1]
    units = min((work[2] - work[0] - border_x) // 16, (work[3] - work[1] - border_y) // 9, 80)
    require(units > 0, f"No usable 16:9 game client fits in the measured work area: {current}.")
    fitted = [16 * units, 9 * units]
    require(request(fitted), f"Windows could not present the reference or fitted 16:9 HUD with reachable controls: {current}.")
    trace["reference_client"] = False
    return current


def slot_a(profile):
    return profile / "SlopTower" / "StationHouse" / "saves" / "tower-a.json"


def load_from_desk(window, button, timeout, trace):
    # A slow frame can miss a click made during the splash. Only the idempotent Load action is retried.
    # When AccessKit exposes the actual HUD, its Resume button proves the operating checkpoint is paused.
    shell = shutil.which("powershell.exe")
    probe = None
    if shell:
        expression = r"""
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
$game = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]__HWND__)
if ($game.Current.ProcessId -ne __PID__) { exit 4 }
$property = [System.Windows.Automation.AutomationElement]::NameProperty
$scope = [System.Windows.Automation.TreeScope]::Descendants
$resume = [System.Windows.Automation.PropertyCondition]::new($property, 'Resume')
$open = [System.Windows.Automation.PropertyCondition]::new($property, 'Open day')
$sawOpen = $false
$timer = [Diagnostics.Stopwatch]::StartNew()
do {
    if ($game.FindFirst($scope, $resume)) { exit 0 }
    if ($game.FindFirst($scope, $open)) { $sawOpen = $true }
    Start-Sleep -Milliseconds 200
} while ($timer.Elapsed.TotalSeconds -lt 8)
if ($sawOpen) { exit 2 }
exit 3
"""
        expression = expression.replace("__HWND__", str(int(window.hwnd))).replace("__PID__", str(window.game.pid))
        probe = subprocess.Popen([shell, "-NoProfile", "-NonInteractive", "-Command", expression],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=subprocess.CREATE_NO_WINDOW)
    start = time.monotonic()
    last_click = -2.0
    receipt = trace["load_input"] = {"click_seconds": []}
    try:
        while True:
            elapsed = time.monotonic() - start
            if elapsed - last_click >= 2:
                window.click(button)
                receipt["click_seconds"].append(round(elapsed, 3))
                last_click = elapsed
            status = probe.poll() if probe is not None else None
            if status == 0:
                receipt["accessibility"] = "Resume"
                break
            if status == 2:
                receipt["accessibility"] = "Open day"
                break  # The ensuing single Save records the exact checkpoint even if the accessible label stayed stale.
            if elapsed >= min(timeout, 12) or (elapsed >= 8 and (probe is None or status is not None)):
                receipt["accessibility"] = "clock unavailable"
                break
            time.sleep(0.12)
    finally:
        if probe is not None and probe.poll() is None:
            probe.kill()
            probe.wait(timeout=5)
    time.sleep(0.65)


def checkpoint_differences(expected, actual):
    differences = []
    missing = object()
    def summary(value):
        if value is missing:
            return "<missing>"
        if isinstance(value, (list, dict)):
            return {"type": type(value).__name__, "items": len(value)}
        return value
    def compare(path, left, right):
        if isinstance(left, dict) and isinstance(right, dict):
            for key in sorted(left.keys() | right.keys()):
                compare(f"{path}.{key}" if path else key, left.get(key, missing), right.get(key, missing))
        elif isinstance(left, list) and isinstance(right, list):
            for i in range(max(len(left), len(right))):
                compare(f"{path}[{i}]", left[i] if i < len(left) else missing, right[i] if i < len(right) else missing)
        elif left != right:
            differences.append({"field": path, "expected": summary(left), "actual": summary(right)})
    compare("", {k:v for k,v in expected.items() if k != "view"}, {k:v for k,v in actual.items() if k != "view"})
    for key in ("basement_floor", "basement_column", "map_open", "map_mode"):
        compare("view." + key, expected.get("view", {}).get(key, missing), actual.get("view", {}).get(key, missing))
    return differences


def confirm_gameplay(window, profile, fixture, output, timeout, mixed, trace):
    metrics = read_json(fixture / "mixed-inputs.json")
    buttons = metrics["buttons"]
    slot = slot_a(profile)
    if not mixed:
        def save_vacant():
            if not slot.exists():
                window.click(buttons["save"])
                time.sleep(0.65)
            return slot.is_file()
        wait_until(save_vacant, timeout, "The startup Save button never wrote Slot A.")
        require(read_json(slot).get("schema") == 5, "An isolated profile should begin with a planning tower.")
        return {"vacant_slot_written": True}

    source = output / "expected.json"
    expected = read_json(source)
    require(expected.get("schema") == 6 and expected["elapsed_ticks"] == metrics["elapsed_ticks"] and
            metrics["depth"] == 3 and metrics["parked"] > 0 and metrics["underground_people"] > 0 and
            metrics["people"] >= metrics["underground_people"], "The seed must contain an occupied B3 operating checkpoint.")
    backup = slot.with_suffix(".json.bak")
    require(slot.read_bytes() == source.read_bytes() and not backup.exists(), "Slot A changed before the Load action.")
    original_write = slot.stat().st_mtime_ns
    load_from_desk(window, buttons["load"], timeout, trace)
    require(slot.stat().st_mtime_ns == original_write and not backup.exists(), "The real Load action unexpectedly modified the seed.")
    trace["occupied_save_clicks"] = 1
    window.click(buttons["save"])
    try:
        wait_until(lambda: slot.is_file() and slot.stat().st_mtime_ns != original_write and backup.is_file(),
                   timeout, "The single native Save click did not rewrite the operating slot with a backup.")
    finally:
        if slot.is_file():
            shutil.copyfile(slot, output / "roundtrip.json")
        if backup.is_file():
            shutil.copyfile(backup, output / "backup.json")
    saved = read_json(slot)
    differences = checkpoint_differences(expected, saved)
    (output / "checkpoint-diff.json").write_text(json.dumps(differences, indent=2) + "\n", encoding="utf-8")
    trace["checkpoint"] = {"expected_sha256": sha256(source), "actual_sha256": sha256(slot), "backup_sha256": sha256(backup),
                           "difference_count": len(differences), "first_differences": differences[:8]}
    require(backup.read_bytes() == source.read_bytes(), "The normal Save path did not back up the exact original fixture.")
    require(not differences, "The paused Load/Save checkpoint has differing fields: " + ", ".join(d["field"] for d in differences[:8]))
    require(saved["view"]["map_open"] and saved["view"]["basement_floor"] < 0, "The occupied basement and map must be visible.")
    return {key: metrics[key] for key in ("depth", "parked", "people", "underground_people", "clock_minute", "elapsed_ticks")}


def restore_conditions(current, target):
    return {"visible": current["visible"], "not_minimized": not current["minimized"], "decorated": current["caption"],
            "maximized_matches": current["maximized"] == target["maximized"], "monitor_matches": current["monitor"] == target["monitor"],
            "client_matches": current["client"] == target["client"],
            "bounds_match": all(abs(a - b) <= 2 for a, b in zip(current["bounds"], target["bounds"]))}


def observe_transition(window, trace, command, requested, action, checks):
    before = window.geometry()
    event = {"command": command, "requested": requested, "before": before, "posted": False, "samples": [], "passed": False}
    trace.setdefault("transitions", []).append(event)
    start = time.monotonic()
    action()
    event["posted"] = True
    stable_since = None
    while True:
        current = window.geometry()
        valid = checks(current)
        elapsed = time.monotonic() - start
        history = event["samples"]
        if not history or history[-1]["geometry"] != current:
            history.append({"first_s": round(elapsed, 3), "geometry": current})
            stable_since = None
        history[-1]["last_s"] = round(elapsed, 3)
        event["last_observed"] = current
        event["last_conditions"] = valid
        if all(valid.values()):
            if stable_since is None:
                stable_since = elapsed
            if elapsed - stable_since >= 0.35:
                event["passed"] = True
                return current
        else:
            stable_since = None
        if elapsed >= 12:
            unmet = ", ".join(key for key, ok in valid.items() if not ok) or "stable observations"
            raise RuntimeError(f"{command} did not reach {requested['mode']} ({unmet}); last observed {current}.")
        time.sleep(0.12)


def exercise_modes(window, trace, case):
    trace["geometry_passed"] = False
    if case == "mixed-windowed":
        trace["geometry_passed"] = True
        return
    if case == "mixed-maximized-return":
        def maximized(current):
            return {"visible": current["visible"], "not_minimized": not current["minimized"],
                    "decorated": current["caption"], "maximized": current["maximized"]}
        trace["maximized_geometry"] = observe_transition(window, trace, "WM_SYSCOMMAND/SC_MAXIMIZE", {"mode": "maximized"},
                                                         lambda: window.post(0x0112, 0xF030), maximized)
    # Capture the real window immediately before asking for fullscreen. No harness resize is performed on return.
    prior = window.geometry()
    trace["pre_fullscreen_geometry"] = prior
    baseline = trace["maximized_geometry"] if case == "mixed-maximized-return" else trace["initial_geometry"]
    original_conditions = restore_conditions(prior, baseline)
    require(all(original_conditions.values()), f"Window changed before F11: {original_conditions}, observed {prior}.")
    def entered(current):
        return {"visible": current["visible"], "not_minimized": not current["minimized"], "no_caption": not current["caption"],
                "same_monitor": current["monitor"] == prior["monitor"], "covers_monitor": fullscreen(current)}
    trace["fullscreen_geometry"] = observe_transition(window, trace, "F11 keydown/keyup", {"mode": "fullscreen", "monitor": prior["monitor"]},
                                                      window.f11, entered)
    time.sleep(1)
    if case in ("mixed-return-windowed", "mixed-maximized-return"):
        target_mode = "maximized" if prior["maximized"] else "windowed"
        trace["restored_geometry"] = observe_transition(window, trace, "second F11 keydown/keyup",
                                                        {"mode": target_mode, "geometry": prior}, window.f11,
                                                        lambda current: restore_conditions(current, prior))
        time.sleep(1)
    trace["geometry_passed"] = True


def close_game(window, game, timeout, trace):
    result = trace["native_close"] = {"requested": "WM_CLOSE", "posted": False, "passed": False}
    if game.poll() is not None:
        trace["exit_code"] = game.returncode
        result["error"] = f"The process exited before WM_CLOSE with code {game.returncode}."
        return
    if window is None or not window.hwnd:
        result["error"] = "No verified game HWND was available for WM_CLOSE."
        return
    try:
        result["before"] = window.geometry()
    except (OSError, RuntimeError) as exc:
        result["geometry_error"] = str(exc)
    start = time.monotonic()
    try:
        # post verifies that the original child PID still owns the window, even if the geometry check failed.
        window.post(0x0010)
        result["posted"] = True
        trace["exit_code"] = game.wait(timeout=timeout)
        if trace["exit_code"] != 0:
            result["error"] = f"The game exited with code {trace['exit_code']}."
        else:
            result["passed"] = True
    except subprocess.TimeoutExpired:
        trace["timed_out"] = True
        result["error"] = f"The game was still running {timeout:g}s after WM_CLOSE."
    except (OSError, RuntimeError) as exc:
        result["error"] = str(exc)
        if game.poll() is not None:
            trace["exit_code"] = game.returncode
    finally:
        if result["posted"]:
            trace["seconds_after_close"] = round(time.monotonic() - start, 3)


def run(args, output, trace):
    executable = (args.game_directory / "SlopTower.exe").resolve(strict=True)
    pack = executable.with_suffix(".pck")
    require(pack.is_file(), "The extracted SlopTower.pck must be next to SlopTower.exe.")
    trace["executable_sha256"] = sha256(executable)
    trace["pack_sha256"] = sha256(pack)
    command = [str(executable), "--windowed", "--resolution", "1280x720", "--rendering-method", "forward_plus",
               "--verbose", "--log-file", str(output / "engine.log")]
    if args.rendering_driver:
        command.extend(["--rendering-driver", args.rendering_driver])
    if args.audio_driver:
        command.extend(["--audio-driver", args.audio_driver])
    with isolated_profile() as profile:
        if args.case != "vacant-fullscreen":
            slot = slot_a(profile)
            slot.parent.mkdir(parents=True)
            shutil.copyfile(args.fixture_directory / "mixed-occupied.json", output / "expected.json")
            shutil.copyfile(output / "expected.json", slot)
        environment = {**os.environ, "APPDATA": str(profile)}
        with (output / "native.log").open("wb") as log:
            game = subprocess.Popen(command, cwd=executable.parent, env=environment, stdout=log,
                                    stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)
            window = None
            try:
                window = NativeWindow(game)
                wait_until(window.find, args.startup_timeout, "No visible, correctly titled game HWND appeared for the launched PID.")
                trace.update({"pid": game.pid, "hwnd": int(window.hwnd)})
                original = prepare_window(window, trace, read_json(args.fixture_directory / "mixed-inputs.json")["buttons"],
                                          args.require_reference_size)
                trace["initial_geometry"] = original
                trace["loaded_state"] = confirm_gameplay(window, profile, args.fixture_directory, output,
                                                         args.startup_timeout, args.case != "vacant-fullscreen", trace)
                trace["gameplay_geometry"] = window.geometry()
                require(trace["gameplay_geometry"]["client"] == original["client"], "The physical client changed while operating the game desk.")
                exercise_modes(window, trace, args.case)
                if args.settle_seconds:
                    time.sleep(args.settle_seconds)
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
                trace["activity_error"] = str(exc)
            finally:
                try:
                    close_game(window, game, args.close_timeout, trace)
                finally:
                    if game.poll() is None:
                        game.kill()
                        trace["forced_cleanup_exit_code"] = game.wait(timeout=10)
                        trace["forced_cleanup"] = True
    raw = (output / "native.log").read_text(encoding="utf-8", errors="replace")
    driver = re.search(r"^.*Forward\+.*Using Device.*$", raw, re.MULTILINE)
    errors = [error for error in (trace.get("activity_error"), trace["native_close"].get("error")) if error]
    if driver:
        trace["renderer"] = driver.group(0).strip()
    else:
        errors.append("The shipped game did not report its Forward+ rendering device.")
    retirement = re.findall(r"^.*?STATION_AUDIO_RETIRED (\{[^\r\n]+\})\s*$", raw, re.MULTILINE)
    if retirement:
        if len(retirement) != 1:
            errors.append(f"Expected a single audio retirement report, found {len(retirement)}.")
        report = json.loads(retirement[-1])
        trace["audio_retirement"] = report
        if report.get("remaining") != 0 or not isinstance(report.get("tracked"), int):
            errors.append(f"The audio engine retained a game playback: {report}.")
        if args.expect_active_audio and report.get("tracked", 0) < 1:
            errors.append("The active-audio case closed without witnessing a playing sound.")
    elif args.require_audio_drain or args.expect_active_audio:
        errors.append("The real Windows close supplied no audio retirement report.")
    issues = [line for line in raw.splitlines() if any(term in line for term in (
        "SCRIPT ERROR", "SHADER ERROR", "ObjectDB instances were leaked", "resources still in use", "RID allocations of type"))]
    trace["engine_errors"] = issues
    if issues:
        errors.append("The game reported engine errors during the run: " + " | ".join(issues[:4]))
    require(not errors, " | ".join(errors))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-directory", required=True, type=Path)
    parser.add_argument("--fixture-directory", required=True, type=Path)
    parser.add_argument("--output-directory", required=True, type=Path)
    parser.add_argument("--case", required=True, choices=CASES)
    parser.add_argument("--rendering-driver", choices=("vulkan", "d3d12"))
    parser.add_argument("--audio-driver")
    parser.add_argument("--require-audio-drain", action="store_true", help="Verify the live mixer has released the tower’s audio playbacks.")
    parser.add_argument("--expect-active-audio", action="store_true", help="Require the close test to witness at least one playing sound.")
    parser.add_argument("--require-reference-size", action="store_true", help="Require an actual 1280x720 client even on small desktops.")
    parser.add_argument("--startup-timeout", type=float, default=90)
    parser.add_argument("--close-timeout", type=float, default=28)
    parser.add_argument("--settle-seconds", type=float, default=0, help="Let the restored view render for this long before closing.")
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("This check requires a Windows desktop.")
    if min(args.startup_timeout, args.close_timeout) <= 0 or args.settle_seconds < 0:
        parser.error("Timeouts must be positive, and settling time must be nonnegative.")
    parent = args.output_directory.resolve()
    parent.mkdir(parents=True, exist_ok=True)
    output = parent / (args.case + "-" + uuid.uuid4().hex[:12])
    output.mkdir()
    trace = {"case": args.case, "passed": False, "timed_out": False, "forced_cleanup": False, "exit_code": None,
             "settle_seconds": args.settle_seconds}
    try:
        run(args, output, trace)
        trace["passed"] = True
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        trace["error"] = str(exc)
    finally:
        logfile = output / "native.log"
        if logfile.exists():
            log_lines = logfile.read_text(encoding="utf-8", errors="replace").splitlines()
            trace["leak_details"] = [line.strip() for line in log_lines if any(term in line for term in (
                "ObjectDB instances were leaked", "resources still in use", "RID allocations of type",
                "Leaked instance:", "Resource still in use:", "Orphan StringName:"))]
            if "renderer" not in trace:
                for line in log_lines:
                    if "Forward+" in line and "Using Device" in line:
                        trace["renderer"] = line.strip()
                        break
        (output / "lifecycle.json").write_text(json.dumps(trace, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(trace), flush=True)
        print(f"Native lifecycle evidence: {output}")
    return 0 if trace["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())

