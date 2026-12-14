#!/usr/bin/env python3
"""Examine the index of a standalone, unencrypted Godot Windows PCK.

No game code is executed and no assets are extracted. This is a package check,
not a substitute for proof of rights or a native Windows playthrough.
"""
import argparse
from collections import Counter
import json
import re
from pathlib import Path, PurePosixPath
import struct
import sys

HEADER = struct.Struct("<4s5I2Q")
ENTRY = struct.Struct("<QQ16sI")
U32 = struct.Struct("<I")
SOURCE_SUFFIXES = {".zip", ".7z", ".rar", ".psd", ".ase", ".aseprite", ".kra", ".xcf", ".exe", ".msi"}
NO_RELEASE_PREFIXES = ("tools/", "tests/", "docs/", "data/debug/")
# Only LimeZu families covered by docs/art/limezu-inventory-2026-11-14.md.
# 'derived' is the game's palette/atlas directory, not a third-party pack.
REVIEWED_ART = {"derived", "modern_exteriors", "modern_interiors", "modern_farm", "modern_ui", "modern_office"}
REQUIRED = {"project.binary", "data/audio/score.json", "assets/original/greyford-item-icons.png.import"}


def read_exact(stream, length):
    data = stream.read(length)
    if len(data) != length:
        raise ValueError("truncated pack index")
    return data


def package_files(pack):
    with pack.open("rb") as stream:
        limit = pack.stat().st_size
        signature, fmt, major, minor, _patch, flags, base, index = HEADER.unpack(read_exact(stream, HEADER.size))
        if (signature, fmt, major, minor, flags) != (b"GDPC", 4, 4, 7, 2):
            raise ValueError("expected a standalone unencrypted Godot 4.7 pack (v4, relative file offsets)")
        if not HEADER.size <= base <= index <= limit - U32.size:
            raise ValueError("pack index points outside the file")
        stream.seek(index)
        count, = U32.unpack(read_exact(stream, U32.size))
        if count > (limit - stream.tell()) // (2 * U32.size + ENTRY.size):
            raise ValueError("impossible pack entry count")
        output = {}
        for _ in range(count):
            length, = U32.unpack(read_exact(stream, U32.size))
            if not 4 <= length <= 8192 or length % 4:
                raise ValueError("invalid index path length")
            name = read_exact(stream, length).rstrip(b"\0").decode("utf-8").removeprefix("res://")
            pos, size, _, entry_flags = ENTRY.unpack(read_exact(stream, ENTRY.size))
            if (not name or "\0" in name or "\\" in name
                    or any(part in {"", ".", ".."} for part in name.split("/")) or name in output):
                raise ValueError("invalid or duplicate pack path")
            if entry_flags or base + pos + size > index:
                raise ValueError(f"encrypted, special or out-of-range entry: {name}")
            output[name] = (base + pos, size)
        return output


def audit(pack, public):
    paths = package_files(pack)
    with pack.open("rb") as stream:
        positions = paths.get("data/audio/score.json")
        if positions is None or positions[1] > 65536:
            raise ValueError("missing or oversized score manifest")
        stream.seek(positions[0])
        score = json.loads(read_exact(stream, positions[1]))
        actual_audio = set()
        for path, (offset, size) in paths.items():
            if not (path.startswith("assets/music/release/") and path.endswith(".ogg.import")) or size > 4096:
                continue
            stream.seek(offset)
            match = re.search(rb'(?m)^path="res://([^"\n]+\.oggvorbisstr)"$', read_exact(stream, size))
            if match and paths.get(match[1].decode("utf-8"), (0, 0))[1] > 0:
                actual_audio.add(path)
    music = {path for path in paths if path.startswith("assets/music/release/") and path.endswith(".ogg.import")}
    required_music = {f"assets/music/release/{slug}.ogg.import" for slug in score["tracks"]}
    pack_art = Counter(name.split("/")[2] for name in paths if name.startswith("assets/limezu/") and name.count("/") >= 3)
    blocked = sorted(p for p in paths if p.startswith(NO_RELEASE_PREFIXES) or
                     PurePosixPath(p.removesuffix(".remap")).suffix.lower() in SOURCE_SUFFIXES)
    missing = sorted(REQUIRED - paths.keys())
    unknown_art = sorted(pack_art.keys() - REVIEWED_ART)
    print(f"{len(paths)} pack entries; {len(actual_audio)} score recordings; {sum(pack_art.values())} art paths")
    for group, n in sorted(pack_art.items()):
        print(f"  {group}: {n}")
    errors = []
    if blocked:
        errors.append("source/dev entries: " + ", ".join(blocked[:10]))
    if missing:
        errors.append("required entries missing: " + ", ".join(missing))
    if not music or music != required_music or actual_audio != required_music:
        errors.append("recordings do not match the shipped score manifest")
    if unknown_art:
        print("Art groups with no release rights record in this repo: " + ", ".join(unknown_art))
        if public:
            errors.append("confirm or replace the unreviewed art groups before publication")
    if public:
        if not {"modern_exteriors", "modern_interiors"}.issubset(pack_art):
            errors.append("the full art check requires the exterior and interior game assets")
        siblings = ("EchoesOfTheVeil.exe", "GODOT_LICENSE.txt", "GODOT_COPYRIGHT.txt", "ART_CREDITS.txt", "MUSIC_CREDITS.txt")
        for name in siblings:
            file = pack.with_name(name)
            if not file.is_file() or file.stat().st_size == 0:
                errors.append(f"missing release companion: {name}")
        # A present but empty/fake credits stub is not acceptable: verify the attribution fields.
        music_credits = pack.with_name("MUSIC_CREDITS.txt")
        if music_credits.is_file():
            text = music_credits.read_text(encoding="utf-8")
            required_words = [score["artist"], score["license_url"]]
            required_words += [v for track in score["tracks"].values() for v in (track["title"], track["page"])]
            if any(word not in text for word in required_words):
                errors.append("music credits are missing the creator, license, titles or source links")
    for error in errors:
        print("ERROR: " + error, file=sys.stderr)
    print(f"Package audit: {len(errors)} blocking findings ({'public' if public else 'private QA'}).")
    return bool(errors)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    parser.add_argument("--public", action="store_true", help="also require the release companions and reviewed art families")
    args = parser.parse_args()
    try:
        return int(audit(args.pack, args.public))
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
