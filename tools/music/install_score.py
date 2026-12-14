#!/usr/bin/env python3
"""Build the licensed release score. No downloads or synthesis at game runtime."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "data/audio/score.json"
OUT = ROOT / "assets/music/release"


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def credits(data):
    lines = ["Echoes of the Veil · Music credits",
             f'{data["artist"]} · {data["license"]} · {data["license_url"]}', "",
             "Full compositions. Changes: level matching, brief fades, resampling, Vorbis encoding.", ""]
    lines += [f'{t["title"]} — {t["page"]}' for t in data["tracks"].values()]
    return "\n".join(lines) + "\n"


def metadata(file):
    return json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "a:0", "-show_streams", "-of", "json", str(file)
    ]))["streams"][0]


def verify(file, track, data):
    stream = metadata(file)
    tags = {k.lower(): v for k, v in stream.get("tags", {}).items()}
    assert stream["codec_name"] == "vorbis" and stream["channels"] == 2, file
    assert abs(float(stream["duration"]) - track["duration"]) < 0.18, file
    assert (tags.get("title"), tags.get("artist"), tags.get("license")) == (
        track["title"], data["artist"], data["license_url"]), file
    assert tags.get("source_sha256") == track["sha256"], file


def get_source(slug, track, cache, offline):
    source = cache / f"{slug}.mp3"
    if source.is_file() and digest(source) == track["sha256"]:
        return source
    if offline:
        raise RuntimeError(f"No verified offline source: {source}")
    if not track["download"].startswith("https://www.scottbuckley.com.au/library/wp-content/uploads/"):
        raise ValueError(f"{slug}: MP3 is not on the verified composer's domain")
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        download = Path(tmp) / source.name
        subprocess.run(["curl", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
                        "--proto-redir", "=https", "--retry", "2", "--max-time", "75",
                        "--max-filesize", str(40_000_000), track["download"], "-o", str(download)], check=True)
        if digest(download) != track["sha256"]:
            raise RuntimeError(f"{slug}: official source bytes changed; verify before updating the catalogue")
        download.replace(source)
    return source


def build(slug, track, data, cache, offline, check):
    if not re.fullmatch(r"[a-z0-9-]+", slug):
        raise ValueError(slug)
    target = OUT / f"{slug}.ogg"
    if check:
        verify(target, track, data)
        return
    source = get_source(slug, track, cache, offline)
    measured = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-i", str(source), "-vn",
                               "-af", "loudnorm=print_format=json", "-f", "null", "-"],
                              capture_output=True, text=True, check=True).stderr
    measure = json.loads(measured[measured.rfind("{"):measured.rfind("}") + 1])
    gain = min(-20.0 - float(measure["input_i"]), -2.0 - float(measure["input_tp"]), 9.0)
    # Keep the music's dynamic shape; no limiter or hard cuts. Brief curved edges
    # reach digital silence at the reset point of a complete composition.
    duration = track["duration"]
    filt = f"volume={gain:.2f}dB,afade=in:d=0.16:curve=qsin,afade=out:st={duration-0.8:.3f}:d=0.76:curve=qsin"
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        staged = Path(tmp) / target.name
        subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", str(source), "-map", "0:a:0",
                        "-map_metadata", "-1", "-af", filt, "-c:a", "libvorbis", "-q:a", "3.5",
                        "-ar", "44100", "-ac", "2", "-metadata", f'title={track["title"]}',
                        "-metadata", f'artist={data["artist"]}', "-metadata", f'license={data["license_url"]}',
                        "-metadata", f'url={track["page"]}', "-metadata", f'source_sha256={track["sha256"]}',
                        str(staged)], check=True)
        verify(staged, track, data)
        staged.replace(target)
    print(f"{track['title']}: {duration:.1f} s, {gain:+.1f} dB", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=ROOT / "build/music-sources")
    parser.add_argument("--offline", action="store_true", help="use only previously verified local masters")
    parser.add_argument("--check", action="store_true", help="verify the installed Godot OGGs without downloading")
    parser.add_argument("--credits", type=Path, help="optionally write attribution for a packaged build")
    args = parser.parse_args()
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    if set(data["cues"].values()) != set(data["tracks"]):
        raise ValueError("Unassigned or missing recordings in the cue map")
    if not args.check:
        OUT.mkdir(exist_ok=True, parents=True)
        args.cache.mkdir(exist_ok=True, parents=True)
    with ThreadPoolExecutor(4) as pool:
        for job in [pool.submit(build, slug, item, data, args.cache, args.offline, args.check)
                    for slug, item in data["tracks"].items()]:
            job.result()
    if args.credits:
        args.credits.write_text(credits(data), encoding="utf-8")
    print(f'{len(data["tracks"])} recordings / {len(data["cues"])} cues verified')


if __name__ == "__main__":
    main()
