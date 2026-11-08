#!/usr/bin/env python3
"""Fetch the hard real piano clips: dense, with the sustain pedal down much of the time.

fetch_maestro.py keeps only pedal-free windows, so a note sounds exactly while its
key is held. Those are good for measuring note ends, and they leave out what real
pieces do. This set is for following a performance (examples/bench.rs): the same
MAESTRO recordings, but only windows that are busy and pedalled. The Disklavier's
MIDI is the ground truth for when each key was struck.

Clips cover a range of difficulty (DENSITIES): each level gets one clip in tune/
and one in heldout/. Tune the detector on tune/ only; heldout/ is the exam, run
once a change is settled.

usage: python3 fixtures/real/fetch_maestro_pedal.py [--max-end-s S] [--out DIR]
writes: fixtures/real/maestro_pedal/{tune,heldout}/<clip>.{wav,json} (PieceData)
  cargo run --release --example bench -- fixtures/real/maestro_pedal/tune
"""

import argparse
import bisect
import io
import json
import wave
import zipfile
from pathlib import Path

from fetch_guitarset import HttpRangeFile
from fetch_maestro import (
    AUDIO_ZIP, CACHE, METADATA, MIDI_ZIP, fetch, onset_alignment_ms, parse_midi, pedal_down_intervals,
    piece_json, read_wav_window,
)

HERE = Path(__file__).parent
OUT_DIR = HERE / "maestro_pedal"
WINDOW_S = 30.0
LEAD_S = 0.1
# Notes per second to find clips at: from a Chopin nocturne's pace to a virtuoso étude's.
DENSITIES = (6, 8, 10, 13, 16, 20)
MIN_PEDAL_SHARE = 0.4


def pedal_share(spans, t0, t1):
    """Share of [t0, t1] with a sustaining pedal down."""
    return sum(max(0.0, min(e, t1) - max(s, t0)) for s, e in spans) / (t1 - t0)


def find_windows(notes, pedal, max_end_s):
    """For each of DENSITIES, the window nearest it (within 15%) that ends by max_end_s,
    is pedalled enough and opens with no key held.
    Returns {density: (t0, audio_end, notes, notes per second, pedal share)}."""
    notes = [n for n in notes if n[1] < max_end_s]
    onsets = [n[1] for n in notes]
    prefix_max_off = [0.0]
    for n in notes:
        prefix_max_off.append(max(prefix_max_off[-1], n[2]))
    spans = pedal_down_intervals(pedal)
    best = {}
    for on in onsets:
        t0 = max(0.0, on - LEAD_S)
        t1 = t0 + WINDOW_S
        first, last = bisect.bisect_left(onsets, t0), bisect.bisect_left(onsets, t1)
        if t1 > max_end_s or prefix_max_off[first] > t0:
            continue
        density = (last - first) / WINDOW_S
        share = pedal_share(spans, t0, t1)
        if share < MIN_PEDAL_SHARE:
            continue
        for target in DENSITIES:
            near = abs(density - target)
            if near <= 0.15 * target and (target not in best or near < abs(best[target][3] - target)):
                best[target] = (t0, t1, [(p, s, min(e, t1), v) for p, s, e, v in notes[first:last]], density, share)
    return best


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--max-end-s", type=float, default=120.0, help="skip windows ending later (download cost)")
    parser.add_argument("--out", type=Path, default=OUT_DIR)
    args = parser.parse_args()

    meta = json.loads(fetch(METADATA, CACHE / "maestro-v3.0.0.json").read_text())
    rows = sorted(
        ({k: meta[k][i] for k in ("canonical_composer", "canonical_title", "midi_filename", "audio_filename")}
         for i in meta["midi_filename"]),
        key=lambda r: r["midi_filename"],
    )
    midi_zip = zipfile.ZipFile(fetch(MIDI_ZIP, CACHE / "maestro-v3.0.0-midi.zip"))
    midi_names = {Path(n).name: n for n in midi_zip.namelist()}

    print(f"scanning {len(rows)} performances for busy, pedalled windows ending by {args.max_end_s:.0f} s...")
    candidates = []
    for r in rows:
        notes, pedal = parse_midi(midi_zip.read(midi_names[Path(r["midi_filename"]).name]))
        candidates.append((r, find_windows(notes, pedal, args.max_end_s)))

    # Two clips per level, from composers not used yet: a spread of writing, not one style.
    picks, composers, used = [], set(), set()
    for target in DENSITIES:
        have = [c for c in candidates if target in c[1]]
        print(f"  {target} notes/s: {len(have)} candidates")
        for fresh_only in (True, False):
            for r, windows in have:
                level = [p for p in picks if p[0] == target]
                if len(level) == 2:
                    break
                composer = r["canonical_composer"]
                if r["audio_filename"] in used or (fresh_only and composer in composers):
                    continue
                composers.add(composer)
                used.add(r["audio_filename"])
                picks.append((target, r, windows[target]))

    audio_zip = zipfile.ZipFile(io.BufferedReader(HttpRangeFile(AUDIO_ZIP), buffer_size=4 << 20))
    audio_names = {Path(n).name: n for n in audio_zip.namelist()}
    credits = []
    for n, (target, r, (t0, t1, notes, density, share)) in enumerate(picks):
        split = "tune" if n % 2 == 0 else "heldout"
        composer = r["canonical_composer"].split()[-1].split("/")[0]
        name = f"{target:02d}nps_{composer}"
        folder = args.out / split
        folder.mkdir(parents=True, exist_ok=True)
        wav_out, json_out = folder / f"{name}.wav", folder / f"{name}.json"
        credits.append(f"{split}/{name}: {r['canonical_composer']} - {r['canonical_title']} "
                       f"({r['audio_filename']}, {t0:.2f}-{t1:.2f} s, {density:.1f} notes/s, pedal {share:.0%})")
        if wav_out.exists() and json_out.exists():
            print(f"  have {name}")
            continue
        print(f"  fetching {split}/{name}: {r['canonical_title'][:48]} ({density:.1f} notes/s, pedal {share:.0%})", flush=True)
        with audio_zip.open(audio_names[Path(r["audio_filename"]).name]) as member:
            pcm, channels, rate, bits = read_wav_window(member, t0, t1)
        lag = onset_alignment_ms(pcm, channels, rate, bits, [on - t0 for _, on, _, _ in notes])
        assert lag is not None and abs(lag) <= 20, f"{name}: audio/score misaligned by {lag} ms"
        with wave.open(str(wav_out), "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(bits // 8)
            w.setframerate(rate)
            w.writeframes(pcm)
        json_out.write_text(json.dumps(piece_json(name, notes, t0), indent=1))

    (args.out / "ATTRIBUTION.txt").write_text(
        "MAESTRO v3.0.0: C. Hawthorne et al., 'Enabling Factorized Piano Music Modeling and "
        "Generation with the MAESTRO Dataset', ICLR 2019.\n"
        "https://magenta.tensorflow.org/datasets/maestro  License: CC BY-NC-SA 4.0\n\n"
        + "\n".join(credits) + "\n"
    )
    print(f"done -> {args.out}")


if __name__ == "__main__":
    main()
