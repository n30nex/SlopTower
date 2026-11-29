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


class NativeWindow:
    def __init__(self, game):
        self.game = game
        self.api = ctypes.WinDLL("user32", use_last_error=True)
        self.callback_type = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
        signatures = {
            "EnumWindows": (w.BOOL, [self.callback_type, w.LPARAM]),
            "IsWindowVisible": (w.BOOL, [w.HWND]),
            "IsZoomed": (w.BOOL, [w.HWND]),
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
        return {"bounds": edges(frame), "client": [client.right, client.bottom], "monitor": edges(monitor.monitor),
                "work_area": edges(monitor.work), "style": style, "maximized": bool(self.api.IsZoomed(self.hwnd))}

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


def confirm_gameplay(window, profile, fixture, output, timeout, mixed):
    buttons = read_json(fixture / "mixed-inputs.json")["buttons"]
    slot = profile / "SlopTower" / "StationHouse" / "saves" / "tower-a.json"
    # A real save from the startup desk proves it finished loading, even on a cold software GPU.
    def save_from_desk():
        window.click(buttons["save"])
        time.sleep(0.20)
        return slot.exists()
    wait_until(save_from_desk, timeout, "The startup Save button never wrote Slot A.")
    require(read_json(slot).get("schema") == 5, "An isolated profile should begin with a planning tower.")
    if not mixed:
        return {"vacant_slot_written": True}

    source = fixture / "mixed-occupied.json"
    expected = read_json(source)
    metrics = read_json(fixture / "mixed-inputs.json")
    require(expected.get("schema") == 6 and metrics["depth"] == 3 and metrics["parked"] > 0 and
            metrics["underground_people"] > 0 and metrics["people"] >= metrics["underground_people"],
            "The seed must contain an occupied B3 operating checkpoint.")
    shutil.copyfile(source, slot)
    original_write = slot.stat().st_mtime_ns
    window.click(buttons["load"])
    time.sleep(0.8)
    window.click(buttons["save"])
    backup = slot.with_suffix(".json.bak")
    wait_until(lambda: slot.exists() and slot.stat().st_mtime_ns != original_write and backup.exists(),
               timeout, "The real game did not rewrite the loaded Slot A.")
    require(backup.read_bytes() == source.read_bytes(), "The normal Save path did not back up the fixture.")
    saved = read_json(slot)
    require(saved.get("dawn") == expected["dawn"] and saved.get("checksum") == expected["checksum"] and
            saved.get("elapsed_ticks") == expected["elapsed_ticks"] == metrics["elapsed_ticks"],
            "The operating checkpoint changed during the paused Load/Save round trip.")
    for key in ("basement_floor", "basement_column", "map_open", "map_mode"):
        require(saved["view"].get(key) == expected["view"].get(key), f"The restored view changed {key}.")
    require(saved["view"]["map_open"] and saved["view"]["basement_floor"] < 0, "The occupied basement and map must be visible.")
    shutil.copyfile(slot, output / "roundtrip.json")
    return {key: metrics[key] for key in ("depth", "parked", "people", "underground_people", "clock_minute", "elapsed_ticks")}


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
        environment = {**os.environ, "APPDATA": str(profile)}
        with (output / "native.log").open("wb") as log:
            game = subprocess.Popen(command, cwd=executable.parent, env=environment, stdout=log,
                                    stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)
            try:
                window = NativeWindow(game)
                wait_until(window.find, args.startup_timeout, "No visible, correctly titled game HWND appeared for the launched PID.")
                trace.update({"pid": game.pid, "hwnd": int(window.hwnd)})
                original = prepare_window(window, trace, read_json(args.fixture_directory / "mixed-inputs.json")["buttons"],
                                          args.require_reference_size)
                trace["initial_geometry"] = original
                trace["loaded_state"] = confirm_gameplay(window, profile, args.fixture_directory, output,
                                                         args.startup_timeout, args.case != "vacant-fullscreen")
                trace["gameplay_geometry"] = window.geometry()
                require(trace["gameplay_geometry"]["client"] == original["client"], "The physical client changed while operating the game desk.")
                returning = args.case in ("mixed-return-windowed", "mixed-maximized-return")
                maximized = args.case == "mixed-maximized-return"
                if maximized:
                    window.post(0x0112, 0xF030)  # WM_SYSCOMMAND / SC_MAXIMIZE
                    trace["maximized_geometry"] = wait_geometry(window, lambda g: g["maximized"] and bool(g["style"] & CAPTION),
                                                                 "Windows did not maximize the game.")
                if args.case != "mixed-windowed":
                    window.f11()
                    trace["fullscreen_geometry"] = wait_geometry(window, fullscreen, "F11 did not cover the current monitor.")
                    time.sleep(1)
                if returning:
                    window.f11()
                    target = trace["maximized_geometry"] if maximized else original
                    def original_geometry(current):
                        return bool(current["style"] & CAPTION) and current["maximized"] == target["maximized"] and all(
                            abs(a-b) <= 2 for a, b in zip(current["bounds"], target["bounds"]))
                    restored = wait_geometry(window, original_geometry, f"F11 did not restore the original game window: {target}.")
                    trace["restored_geometry"] = restored
                    time.sleep(1)
                if args.settle_seconds:
                    time.sleep(args.settle_seconds)
                start = time.monotonic()
                window.post(0x0010)  # WM_CLOSE
                try:
                    trace["exit_code"] = game.wait(timeout=args.close_timeout)
                except subprocess.TimeoutExpired as exc:
                    trace["timed_out"] = True
                    raise RuntimeError(f"The game was still running {args.close_timeout:g}s after WM_CLOSE.") from exc
                finally:
                    trace["seconds_after_close"] = round(time.monotonic() - start, 3)
                require(trace["exit_code"] == 0, f"The game exited with code {trace['exit_code']}.")
            finally:
                if game.poll() is None:
                    game.kill()
                    game.wait(timeout=10)
                    trace["forced_cleanup"] = True
    raw = (output / "native.log").read_text(encoding="utf-8", errors="replace")
    driver = re.search(r"^.*Forward\+.*Using Device.*$", raw, re.MULTILINE)
    require(driver, "The shipped game did not report its Forward+ rendering device.")
    trace["renderer"] = driver.group(0).strip()
    issues = [line for line in raw.splitlines() if any(term in line for term in (
        "SCRIPT ERROR", "SHADER ERROR", "ObjectDB instances were leaked", "resources still in use", "RID allocations of type"))]
    require(not issues, "The game reported engine errors during the run: " + " | ".join(issues[:4]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-directory", required=True, type=Path)
    parser.add_argument("--fixture-directory", required=True, type=Path)
    parser.add_argument("--output-directory", required=True, type=Path)
    parser.add_argument("--case", required=True, choices=CASES)
    parser.add_argument("--rendering-driver", choices=("vulkan", "d3d12"))
    parser.add_argument("--audio-driver")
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
        if logfile.exists() and "renderer" not in trace:
            for line in logfile.read_text(encoding="utf-8", errors="replace").splitlines():
                if "Forward+" in line and "Using Device" in line:
                    trace["renderer"] = line.strip()
                    break
        (output / "lifecycle.json").write_text(json.dumps(trace, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(trace), flush=True)
        print(f"Native lifecycle evidence: {output}")
    return 0 if trace["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())

