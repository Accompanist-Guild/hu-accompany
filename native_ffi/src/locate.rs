//! Where in the score the player is, from the keys they strike.
//!
//! The tracker (tracker.rs) asks "is this note sounding?" for the notes due near
//! its clock, and moves the clock to whatever it hears. In dense or pedalled
//! music that loses the player for good: one note credited to the wrong strike
//! moves the clock to the wrong place, the next window opens where the player
//! isn't, and a stumble leaves it waiting for notes that never come. With a
//! clock that knows where the player is, the same hearing finds ~88% of real
//! pedalled piano notes; on its own clock, ~60% (examples/bench.rs).
//!
//! So this keeps odds for every place in the score at once, and updates them on
//! each strike the pitch network hears (run_onnx::Strikes): how well the struck
//! keys match each chord, and how well the time since the last strike fits the
//! written gap at the player's tempo. Wherever the odds settle, the clock goes
//! (`Fix`, NoteTracker::locate). A wrong key or a stray click mostly matches
//! nothing and leaves the odds where they were; a skipped bar or a restart is a
//! jump the odds allow for, so the player is found again.

use crate::run_onnx::key_index;
use crate::models::Notes;

/// Keys struck within this long of the first are one event (a chord, both hands).
const EVENT_MS: f32 = 35.0;
/// Notes starting within this long of each other are one chord of the score.
const CHORD_MS: f32 = 50.0;
/// Where the next event lands, from the chord the player is expected at:
/// that chord, the next ones (a chord not heard, a note left out), or the
/// last one again (the rest of a rolled chord, a repeat).
const STEPS: [(i64, f64); 6] = [(0, 0.80), (1, 0.08), (2, 0.04), (3, 0.02), (4, 0.01), (-1, 0.02)];
/// Odds of being anywhere else in the score (a skipped passage, a restart).
const JUMP: f64 = 0.002;
/// How far, as a log ratio, the time since the last event may stray from the
/// written gap at the player's tempo (one standard deviation).
const TIMING_SIGMA: f64 = 0.45;
/// Score per struck key the chord has, per key it has that wasn't struck, and per
/// struck key it doesn't have (other than an overtone of one it has).
const HIT: f64 = 2.5;
const MISS: f64 = 0.8;
const EXTRA: f64 = 0.4;
/// A chord none of whose keys was struck.
const NO_MATCH: f64 = 0.02;
/// An event that belongs nowhere: a wrong key, a click, a key the network
/// heard twice. It leaves the odds where they were.
const NOISE: f64 = 0.05;
/// Overtones the network sometimes hears as strikes of their own.
const OVERTONES: [i64; 4] = [12, -12, 19, 24];
/// The clock goes where the odds are at least this sure.
const SURE: f64 = 0.5;
/// The tempo is read from the latest matches over at most this long.
const TEMPO_POINTS: usize = 12;
const TEMPO_SPAN_MS: f32 = 5000.0;
const MIN_RATE: f32 = 0.5;
const MAX_RATE: f32 = 2.0;
/// Without a new strike the clock runs on to the next chord, and this far past it.
const RUN_ON_MS: f32 = 100.0;

/// Where the player was found: score time `score_ms` at stream time `stream_ms`,
/// moving at `rate` score ms per stream ms, and not to run past `limit_ms`
/// (score) until something more is heard.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fix {
    pub stream_ms: f32,
    pub score_ms: f32,
    pub rate: f32,
    pub limit_ms: f32,
}

struct Chord {
    start_ms: f32,
    keys: Vec<usize>,
}

pub struct Locator {
    chords: Vec<Chord>,
    /// odds[c] = the next chord to be played is c; odds[chords.len()] = past the end.
    odds: Vec<f64>,
    /// The event being gathered: when it began, and its keys.
    pending: Option<(f32, Vec<usize>)>,
    /// Stream time of the last event that matched something.
    last_ms: Option<f32>,
    /// Recent sure matches (stream ms, score ms), for the tempo.
    matches: Vec<(f32, f32)>,
    rate: f32,
}

impl Locator {
    /// For the notes of a score (as the tracker gets them). The player is
    /// expected to start at its first chord.
    pub fn new(notes: &[Notes]) -> Self {
        let mut timed: Vec<(f32, usize)> =
            notes.iter().filter_map(|n| Some((n.start_time_ms?, key_index(n.pitch_hz)?))).collect();
        timed.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut chords: Vec<Chord> = Vec::new();
        for (start_ms, key) in timed {
            match chords.last_mut() {
                Some(c) if start_ms - c.start_ms <= CHORD_MS => {
                    if !c.keys.contains(&key) {
                        c.keys.push(key);
                    }
                }
                _ => chords.push(Chord { start_ms, keys: vec![key] }),
            }
        }
        let mut odds = vec![0.0; chords.len() + 1];
        odds[0] = 1.0;
        Self { chords, odds, pending: None, last_ms: None, matches: Vec::new(), rate: 1.0 }
    }

    /// One network frame starting at `frame_ms` (stream time), with the keys
    /// struck in it. Returns where the player is, once an event has been
    /// gathered and placed with enough certainty.
    pub fn update(&mut self, frame_ms: f32, struck: &[usize]) -> Option<Fix> {
        let mut fix = None;
        if let Some((start, _)) = &self.pending {
            if frame_ms - *start > EVENT_MS {
                let (start, keys) = self.pending.take().unwrap();
                fix = self.place(start, &keys);
            }
        }
        if !struck.is_empty() {
            match &mut self.pending {
                Some((_, keys)) => keys.extend(struck.iter().filter(|k| !keys.contains(k)).collect::<Vec<_>>()),
                None => self.pending = Some((frame_ms, struck.to_vec())),
            }
        }
        fix
    }

    fn place(&mut self, at_ms: f32, keys: &[usize]) -> Option<Fix> {
        let n = self.chords.len();
        if n == 0 {
            return None;
        }
        let since = self.last_ms.map(|t| (at_ms - t).max(30.0) as f64);
        // Where the player could be now: from each place, the next few chords,
        // weighed by whether the time since the last event fits the written gap.
        let mut prior = vec![0.0f64; n + 1];
        for (from, &p) in self.odds.iter().enumerate() {
            if p < 1e-12 {
                continue;
            }
            for (step, w) in STEPS {
                let to = from as i64 + step;
                if to < 0 || to > n as i64 {
                    continue;
                }
                let to = to as usize;
                prior[to] += p * w * self.timing(from, to, since);
            }
        }
        let anywhere = JUMP / (n + 1) as f64;
        prior.iter_mut().for_each(|p| *p += anywhere);

        // How well the keys match each chord.
        let mut matched = vec![0.0f64; n + 1];
        for c in 0..n {
            matched[c] = prior[c] * self.likelihood(c, keys);
        }
        matched[n] = prior[n] * NO_MATCH;
        let match_total: f64 = matched.iter().sum();
        let total = match_total + NOISE;

        // A chord played: the next one is due. Noise: nothing moved.
        let mut odds = vec![0.0f64; n + 1];
        for c in 0..n {
            odds[c + 1] += matched[c];
        }
        odds[n] += matched[n];
        for (o, &p) in odds.iter_mut().zip(&self.odds) {
            *o += p * NOISE;
        }
        odds.iter_mut().for_each(|o| *o /= total);
        self.odds = odds;

        let (best, &best_mass) = matched[..n].iter().enumerate().max_by(|a, b| a.1.total_cmp(b.1))?;
        if match_total <= NOISE {
            return None; // more likely nothing of the score
        }
        self.last_ms = Some(at_ms);
        if best_mass / total < SURE {
            return None;
        }
        let score_ms = self.chords[best].start_ms;
        self.read_tempo(at_ms, score_ms);
        let limit_ms = self.chords.get(best + 1).map_or(f32::INFINITY, |c| c.start_ms + RUN_ON_MS);
        Some(Fix { stream_ms: at_ms, score_ms, rate: self.rate, limit_ms })
    }

    /// How well `since` (stream ms since the last event) fits moving from
    /// expecting chord `from` to playing chord `to`: the written gap from the
    /// chord before `from` (the last one played), at the player's tempo.
    fn timing(&self, from: usize, to: usize, since: Option<f64>) -> f64 {
        let (Some(since), true, true) = (since, from > 0, to < self.chords.len()) else { return 1.0 };
        let written = (self.chords[to].start_ms - self.chords[from - 1].start_ms).max(30.0) as f64;
        let ratio = (written / (since * self.rate as f64)).ln();
        (-ratio * ratio / (2.0 * TIMING_SIGMA * TIMING_SIGMA)).exp()
    }

    fn likelihood(&self, c: usize, keys: &[usize]) -> f64 {
        let chord = &self.chords[c].keys;
        let hits = keys.iter().filter(|k| chord.contains(k)).count();
        if hits == 0 {
            return NO_MATCH;
        }
        let misses = chord.len() - hits;
        let related = |k: usize| OVERTONES.iter().any(|&o| chord.iter().any(|&h| h as i64 + o == k as i64));
        let extras = keys.iter().filter(|&&k| !chord.contains(&k) && !related(k)).count();
        (HIT * hits as f64 - MISS * misses as f64 - EXTRA * extras as f64).exp()
    }

    /// The tempo, from the latest sure matches: the median slope between them
    /// (one misplaced match doesn't bend it), half-way from the last estimate.
    fn read_tempo(&mut self, at_ms: f32, score_ms: f32) {
        self.matches.push((at_ms, score_ms));
        self.matches.retain(|&(t, _)| t >= at_ms - TEMPO_SPAN_MS);
        let keep = self.matches.len().saturating_sub(TEMPO_POINTS);
        self.matches.drain(..keep);
        let mut slopes = Vec::new();
        for (i, a) in self.matches.iter().enumerate() {
            for b in &self.matches[i + 1..] {
                if b.0 - a.0 >= 150.0 && b.1 > a.1 {
                    slopes.push((b.1 - a.1) / (b.0 - a.0));
                }
            }
        }
        if slopes.len() >= 3 {
            slopes.sort_by(f32::total_cmp);
            let slope = slopes[slopes.len() / 2].clamp(MIN_RATE, MAX_RATE);
            self.rate += 0.5 * (slope - self.rate);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::run_onnx::LOWEST_MIDI;

    fn note(id: u64, midi: i32, start_ms: f32) -> Notes {
        Notes {
            note_id: id,
            pitch_hz: 440.0 * 2f64.powf((midi - 69) as f64 / 12.0),
            start_time_ms: Some(start_ms),
            end_time_ms: Some(start_ms + 200.0),
            duration_ms: Some(200.0),
            is_end: false,
            vibrato_depth: None,
            pedal_action: None,
            has_accent: None,
            markings: None,
            volume: None,
        }
    }

    fn key(midi: i32) -> usize {
        (midi - LOWEST_MIDI) as usize
    }

    /// A scale C4..C5 then down again, a note every 250 ms: pitches repeat, so
    /// only the order and the timing say which time through it is.
    fn scale() -> Vec<Notes> {
        let up = [60, 62, 64, 65, 67, 69, 71, 72];
        let line: Vec<i32> = up.iter().chain(up.iter().rev().skip(1)).copied().collect();
        line.iter().enumerate().map(|(i, &m)| note(i as u64 + 1, m, i as f32 * 250.0)).collect()
    }

    /// Plays `midis` at the given stream times through the locator, frame by frame.
    fn play(loc: &mut Locator, strikes: &[(f32, i32)]) -> Vec<Fix> {
        let end = strikes.last().map_or(0.0, |s| s.0) + 200.0;
        let mut fixes = Vec::new();
        let mut t = 0.0;
        while t < end {
            let keys: Vec<usize> = strikes.iter().filter(|s| s.0 >= t && s.0 < t + 11.6).map(|s| key(s.1)).collect();
            fixes.extend(loc.update(t, &keys));
            t += 11.6;
        }
        fixes
    }

    #[test]
    fn test_follows_a_player_slower_than_written() {
        let notes = scale();
        let mut loc = Locator::new(&notes);
        // 20% slower, starting 1 s into the stream.
        let strikes: Vec<(f32, i32)> =
            notes.iter().map(|n| (1000.0 + n.start_time_ms.unwrap() * 1.2, (69.0 + 12.0 * (n.pitch_hz / 440.0).log2()).round() as i32)).collect();
        let fixes = play(&mut loc, &strikes);
        assert_eq!(fixes.len(), notes.len(), "{fixes:?}");
        for (f, n) in fixes.iter().zip(&notes) {
            assert_eq!(f.score_ms, n.start_time_ms.unwrap(), "{fixes:?}");
        }
        let rate = fixes.last().unwrap().rate;
        assert!((rate - 1.0 / 1.2).abs() < 0.08, "tempo read as {rate}");
    }

    #[test]
    fn test_finds_the_player_again_after_skipping_ahead() {
        // Plays the first three notes, then carries on from the 9th (C5 at the
        // top) and down: notes 4-8 are left out.
        let notes = scale();
        let mut loc = Locator::new(&notes);
        let mut strikes = vec![(0.0, 60), (250.0, 62), (500.0, 64)];
        for (i, m) in [72, 71, 69, 67, 65, 64, 62, 60].into_iter().enumerate() {
            strikes.push((750.0 + i as f32 * 250.0, m));
        }
        let fixes = play(&mut loc, &strikes);
        let last = fixes.last().expect("found");
        assert_eq!(last.score_ms, 14.0 * 250.0, "{fixes:?}");
        // Within a few notes of the jump it knows where the player is.
        let found_again = fixes.iter().position(|f| f.score_ms >= 8.0 * 250.0).expect("found again");
        assert!(fixes[found_again..].windows(2).all(|w| w[1].score_ms > w[0].score_ms), "{fixes:?}");
    }

    #[test]
    fn test_a_wrong_key_does_not_move_it() {
        let notes = scale();
        let mut loc = Locator::new(&notes);
        // C, D, then an F# (in no chord near here), then E as written.
        let fixes = play(&mut loc, &[(0.0, 60), (250.0, 62), (400.0, 66), (500.0, 64), (750.0, 65)]);
        let at: Vec<f32> = fixes.iter().map(|f| f.score_ms).collect();
        assert_eq!(at, vec![0.0, 250.0, 500.0, 750.0]);
    }

    #[test]
    fn test_a_chord_is_one_event_and_its_overtones_do_not_count_against_it() {
        let notes = vec![note(1, 48, 0.0), note(2, 55, 0.0), note(3, 64, 0.0), note(4, 62, 500.0)];
        let mut loc = Locator::new(&notes);
        // The chord's keys arrive over 23 ms, with C4 (C3's octave) heard as struck too.
        let fixes = play(&mut loc, &[(0.0, 48), (12.0, 55), (12.0, 60), (23.0, 64), (500.0, 62)]);
        let at: Vec<f32> = fixes.iter().map(|f| f.score_ms).collect();
        assert_eq!(at, vec![0.0, 500.0]);
    }
}
