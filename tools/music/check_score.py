#!/usr/bin/env python3
"""Check all shipped score files against the catalogue and loop geometry.

Uses FFmpeg's decoded samples (not the pre-encoder render). Does not claim to
judge the score aesthetically or replace a listening pass.
"""
import json
from pathlib import Path
import re
import subprocess

import numpy as np

from compose import CHARTS, OUT, make_song
from synth import SR

ROOT = Path(__file__).resolve().parents[2]


def inspect(cue, path):
    options = ["-v", "error", "-select_streams", "a:0", "-show_streams", "-of", "json"]
    info = subprocess.check_output(["ffprobe", *options, str(path)])
    (stream,) = json.loads(info)["streams"]
    assert stream["codec_name"] == "vorbis", cue
    assert (int(stream["sample_rate"]), stream["channels"]) == (SR, 2), cue
    title = "Hiraeth" if cue == "title" else CHARTS[cue].title
    assert stream["tags"]["title"] == title, cue
    pcm = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                   "-acodec", "pcm_f32le", "-f", "f32le", "-"])
    audio = np.frombuffer(pcm, dtype="<f4").reshape(-1, 2)
    assert np.isfinite(audio).all(), cue
    seconds = 346.1986 if cue == "title" else make_song(cue).length
    if cue == "title":
        assert stream["tags"]["artist"] == "Scott Buckley"
        assert stream["tags"]["license"].startswith("CC BY 4.0")
    expected = round(seconds * SR)
    # Decoders may omit a small Vorbis pre-roll packet.
    assert abs(len(audio) - expected) < 2048, cue
    peak = float(np.abs(audio).max())
    rms = float(np.sqrt(np.mean(audio**2)))
    assert .35 < peak < .99, (cue, peak)
    assert .07 < rms < .17, (cue, rms)
    edge = float(np.abs(audio[0] - audio[-1]).max())
    nearby = max(np.abs(np.diff(segment, axis=0)).max()
                 for segment in (audio[:1024], audio[-1024:]))
    # Absolute cap and a signal-relative cap catch single seam pops.
    assert edge < .10 and edge < max(.04, float(nearby) * 2.5), (cue, edge)
    # 200 ms into the cue, a short slice should already be well off silence.
    intro = audio[: SR * 3] if cue == "title" else audio[: SR // 5]
    assert np.sqrt(np.mean(intro**2)) > .013, cue
    return len(audio) / SR, 20 * np.log10(rms), 20 * np.log10(peak), edge


def main():
    gd = (ROOT / "systems/audio/music.gd").read_text()
    table = re.search(r'const TRACKS[^=]*=\s*\[([^]]*)]', gd)
    registered = set(re.findall(r'"([a-z]+)"', table.group(1)))
    assert registered == set(CHARTS) == {p.stem for p in OUT.glob("*.ogg")}
    for cue in CHARTS:
        seconds, rms, peak, edge = inspect(cue, OUT / f"{cue}.ogg")
        print(f"{cue:9} {seconds:6.1f}s  RMS {rms:5.1f}  peak {peak:5.1f} dBFS  loop step {edge:.4f}")
    print(f"{len(CHARTS)}/{len(CHARTS)} score files passed")


if __name__ == "__main__":
    main()
