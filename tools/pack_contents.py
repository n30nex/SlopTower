"""Fingerprint the resource payloads of a Godot 4.7 unencrypted Windows pack."""
import argparse
import hashlib
import json
import struct
from pathlib import Path


def contents(path):
    data = path.read_bytes()
    if data[:4] != b"GDPC" or struct.unpack_from("<I", data, 4)[0] != 4:
        raise ValueError("Expected a Godot pack, format version 4")
    base, directory = struct.unpack_from("<QQ", data, 24)
    count = struct.unpack_from("<I", data, directory)[0]
    offset = directory + 4
    resources = {}
    for _ in range(count):
        width = struct.unpack_from("<I", data, offset)[0]
        offset += 4
        name = data[offset:offset + width].rstrip(b"\0").decode("utf-8")
        offset += width
        start, size = struct.unpack_from("<QQ", data, offset)
        offset += 36
        resources[name] = hashlib.sha256(data[base + start:base + start + size]).hexdigest()
    return resources


def write_reference(pack, resources, destination):
    required = {"SlopTower.exe", "SlopTower.pck", "README.txt", "Godot-Licenses.txt"}
    if {item.name for item in pack.parent.iterdir()} != required:
        raise ValueError("Unexpected Windows package layout")
    scenes = [key for key in resources if key.startswith(".godot/exported/") and key.endswith("-station.scn")]
    if len(scenes) != 1:
        raise ValueError("Expected exactly one compiled Station House entry scene")
    files = {name: hashlib.sha256((pack.parent / name).read_bytes()).hexdigest() for name in sorted(required)}
    manifest = {"files": files, "entry_scene": scenes[0], "resources": dict(sorted(resources.items()))}
    destination.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--expected", type=Path)
    mode.add_argument("--write-reference", type=Path)
    args = parser.parse_args()
    hashes = contents(args.pack)
    if args.write_reference:
        write_reference(args.pack, hashes, args.write_reference)
    elif args.expected:
        manifest = json.loads(args.expected.read_text(encoding="utf-8"))
        expected = manifest["resources"]
        # The one-node entry scene is also loaded and checked by Godot in the workflow.
        # A separately exported scene can contain a different generated node ID.
        entry = manifest["entry_scene"]
        differences = [key for key in sorted(hashes.keys() | expected.keys()) if hashes.get(key) != expected.get(key)
                       and not (key == entry and key in hashes and key in expected)]
        for key in differences:
            print(f"Different resource {key}: {hashes.get(key)}")
        if differences:
            raise SystemExit(1)
        print(f"Verified {len(hashes) - 1} exact resource hashes and the entry scene's presence.")
    else:
        print(json.dumps(hashes, indent=2))
