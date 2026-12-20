//! The scoreboard for following a performance: every clip of a directory (WAV +
//! PieceData JSON, e.g. fixtures/real/maestro_pedal/tune), through the real
//! pipeline, in the three situations a practice run comes down to.
//!
//! cargo run --release --example bench -- <dir> [--only <clip name part>] [--perfect-clock] [--scenarios exact,decoys]
//!
//! `--perfect-clock` scores what hearing alone can do: the score is told exactly
//! when each note was played, and only `exact` runs. Whatever is still missed
//! there was not heard; the rest of what `exact` misses, the clock lost.
//!
//! A clip's JSON says when each key was really struck. The player never matches
//! the page, so the "written" times are those bent by a steady 10% tempo gap and
//! a slow wander (`written_ms`), and the tempo has to be followed, as in the app.
//!
//! - exact:   every note played.
//! - stumble: 2 s of audio cut out, from 10 s in. Those notes were not played, and
//!   the player carries on. How much comes back after it is the point.
//! - decoys:  1 note in 20 moved a semitone in the score, so it was never played.
//!
//! Columns: found = notes played that were credited; false = notes not played that
//! were; after = found in the last third of the clip (does it come back?);
//! streak = longest run of played notes missed; wild = found more than 400 ms from
//! where the note was written, so credited to the wrong strike; alerts = wrong keys
//! reported in a run with none.

#[allow(dead_code)]
mod common;

use native_ffi::models::{Notes, PieceData};
use std::collections::HashMap;

const STUMBLE_FROM_MS: f32 = 10_000.0;
const STUMBLE_MS: f32 = 2_000.0;
const DECOY_EVERY: usize = 20;
const SPLICE_MS: f32 = 20.0;
const WILD_MS: f32 = 400.0;

#[derive(Default, Clone, Copy)]
struct Tally {
    played: usize,
    found: usize,
    absent: usize,
    false_found: usize,
    late_played: usize,
    late_found: usize,
    streak: usize,
    wild: usize,
    alerts: usize,
}

impl Tally {
    fn add(&mut self, o: Tally) {
        self.played += o.played;
        self.found += o.found;
        self.absent += o.absent;
        self.false_found += o.false_found;
        self.late_played += o.late_played;
        self.late_found += o.late_found;
        self.streak = self.streak.max(o.streak);
        self.wild += o.wild;
        self.alerts += o.alerts;
    }

    fn row(&self, label: &str) -> String {
        let pct = |a: usize, b: usize| if b == 0 { "    -".to_string() } else { format!("{:>4.0}%", 100.0 * a as f32 / b as f32) };
        format!(
            "{label:<30} found {} false {} after {} streak {:>4} wild {} alerts {:>3}",
            pct(self.found, self.played),
            pct(self.false_found, self.absent),
            pct(self.late_found, self.late_played),
            self.streak,
            pct(self.wild, self.found),
            self.alerts,
        )
    }
}

/// The page's time for a moment of the performance: the player is ~10% quick
/// of the written tempo and wanders around that.
fn written_ms(played_ms: f32) -> f32 {
    played_ms * 1.1 + 200.0 * (std::f32::consts::TAU * played_ms / 9000.0).sin()
}

fn written_piece(played: &PieceData) -> PieceData {
    let mut piece = played.clone();
    piece.follow_tempo = true;
    for n in &mut piece.notes {
        n.start_time_ms = n.start_time_ms.map(written_ms);
        n.end_time_ms = n.end_time_ms.map(written_ms);
        n.duration_ms = n.end_time_ms.zip(n.start_time_ms).map(|(e, s)| e - s);
    }
    piece
}

/// The audio without [from_ms, from_ms + STUMBLE_MS), the join faded.
fn cut(mono: &[f32], rate: u32, from_ms: f32) -> Vec<f32> {
    let at = |ms: f32| ((ms * rate as f32 / 1000.0) as usize).min(mono.len());
    let (a, b) = (at(from_ms), at(from_ms + STUMBLE_MS));
    let fade = at(SPLICE_MS).min(a).min(mono.len() - b);
    let mut out = mono[..a].to_vec();
    for i in 0..fade {
        let w = i as f32 / fade.max(1) as f32;
        let tail = out.len() - fade + i;
        out[tail] = out[tail] * (1.0 - w) + mono[b + i] * w;
    }
    out.extend_from_slice(&mono[b + fade..]);
    out
}

/// Moves every DECOY_EVERY-th note up a semitone, unless that key was struck
/// nearby anyway. Returns the moved ids.
fn add_decoys(piece: &mut PieceData) -> Vec<u64> {
    let strikes: Vec<(f64, f32)> = piece.notes.iter().map(|n| (n.pitch_hz, n.start_time_ms.unwrap())).collect();
    let semitone = 2f64.powf(1.0 / 12.0);
    let mut moved = Vec::new();
    for (i, n) in piece.notes.iter_mut().enumerate() {
        if (i + 1) % DECOY_EVERY != 0 {
            continue;
        }
        let hz = n.pitch_hz * semitone;
        let start = n.start_time_ms.unwrap();
        if strikes.iter().any(|&(p, s)| (p / hz).log2().abs() < 0.02 && (s - start).abs() < 600.0) {
            continue;
        }
        n.pitch_hz = hz;
        moved.push(n.note_id);
    }
    moved
}

fn score(piece: &PieceData, records: &[Notes], absent: &[u64]) -> Tally {
    // Starts are sent as a note begins and again when it ends: the first counts.
    let mut heard: HashMap<u64, f32> = HashMap::new();
    for r in records.iter().filter(|r| r.note_id != 0) {
        if let Some(s) = r.start_time_ms {
            heard.entry(r.note_id).or_insert(s);
        }
    }
    let mut order: Vec<&Notes> = piece.notes.iter().collect();
    order.sort_by(|a, b| a.start_time_ms.unwrap().total_cmp(&b.start_time_ms.unwrap()));
    let end = order.last().map_or(0.0, |n| n.start_time_ms.unwrap());

    let mut t = Tally::default();
    let mut run = 0;
    for n in order {
        let start = n.start_time_ms.unwrap();
        let got = heard.get(&n.note_id);
        if absent.contains(&n.note_id) {
            t.absent += 1;
            t.false_found += got.is_some() as usize;
            continue;
        }
        t.played += 1;
        t.found += got.is_some() as usize;
        t.wild += got.is_some_and(|s| (s - start).abs() > WILD_MS) as usize;
        if start > end * 2.0 / 3.0 {
            t.late_played += 1;
            t.late_found += got.is_some() as usize;
        }
        run = if got.is_some() { 0 } else { run + 1 };
        t.streak = t.streak.max(run);
    }
    t.alerts = records.iter().filter(|r| r.note_id == 0 && r.end_time_ms.is_none()).count();
    t
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let dir = args.get(1).expect("usage: bench <dir> [--only <clip name part>]");
    let only = common::flag(&args, "--only");
    let perfect_clock = args.iter().any(|a| a == "--perfect-clock");
    // Only some of the situations, e.g. `--scenarios exact,decoys`.
    let wanted = |name: &str| common::flag(&args, "--scenarios").is_none_or(|list| list.split(',').any(|s| s == name));
    let mut clips: Vec<_> = std::fs::read_dir(dir)
        .unwrap_or_else(|e| panic!("{dir}: {e}"))
        .map(|e| e.unwrap().path())
        .filter(|p| p.extension().is_some_and(|x| x == "wav"))
        .filter(|p| only.is_none_or(|o| p.to_string_lossy().contains(o)))
        .collect();
    clips.sort();

    let names = ["exact", "stumble", "decoys"];
    let mut totals = [Tally::default(); 3];
    for wav in &clips {
        let name = wav.file_stem().unwrap().to_string_lossy().to_string();
        let (mono, spec) = common::load_wav_mono(wav.to_str().unwrap());
        let played = common::load_piece(wav.with_extension("json").to_str().unwrap(), 0.0);
        let written = written_piece(&played);
        let rate = spec.sample_rate;
        println!("{name} ({} notes, {:.1} notes/s)", played.notes.len(), played.notes.len() as f32 * 1000.0 / (mono.len() as f32 * 1000.0 / rate as f32));
        if perfect_clock {
            let r = score(&played, &common::run_pipeline_raw(&mono, rate, &played), &[]);
            println!("  {}", r.row("perfect clock"));
            totals[0].add(r);
            continue;
        }

        let results = [
            wanted("exact").then(|| score(&written, &common::run_pipeline_raw(&mono, rate, &written), &[])),
            wanted("stumble").then(|| {
                let skipped: Vec<u64> = played
                    .notes
                    .iter()
                    .filter(|n| (STUMBLE_FROM_MS..STUMBLE_FROM_MS + STUMBLE_MS).contains(&n.start_time_ms.unwrap()))
                    .map(|n| n.note_id)
                    .collect();
                score(&written, &common::run_pipeline_raw(&cut(&mono, rate, STUMBLE_FROM_MS), rate, &written), &skipped)
            }),
            wanted("decoys").then(|| {
                let mut piece = written.clone();
                let moved = add_decoys(&mut piece);
                score(&piece, &common::run_pipeline_raw(&mono, rate, &piece), &moved)
            }),
        ];
        for (i, r) in results.iter().enumerate() {
            if let Some(r) = r {
                println!("  {}", r.row(names[i]));
                totals[i].add(*r);
            }
        }
    }
    println!("\nALL {} clips", clips.len());
    for (i, t) in totals.iter().enumerate() {
        if if perfect_clock { i == 0 } else { wanted(names[i]) } {
            println!("  {}", t.row(if perfect_clock { "perfect clock" } else { names[i] }));
        }
    }
}
