//! A recorded reference of a decode and the comparison of another run against it.
//!
//! `RECIPE_REFERENCE_WRITE=<path>` records every step's full logits; `RECIPE_REFERENCE=<path>`
//! reads such a file and checks each step of the current run against it under the
//! profile's tolerance. The two are exclusive. A comparison hands back the reference's
//! winning token at every step so the caller can feed it forward and keep later steps
//! comparable after a flip. A record hands back its own winner for the same reason, so
//! the recorded run walks the greedy path whatever the sampler would have done.
//!
//! A teacher-forced scoring pass uses the same two variables: `Scored` records the
//! logits of every scored position, or measures how far they are from a recorded run.
//!
//! File: the magic `RCPREF01`, a u32 format version, a u32 vocabulary, a u64 step count
//! written at close, then per step a u64 step index, a u32 winner, and the vocabulary's
//! f64 logits as little-endian bits. Bits are preserved, so an `exact` comparison is a
//! bit comparison. A record always starts a fresh file; nothing is appended to an old run.

use std::fs::File;
use std::io::{BufReader, BufWriter, Read, Seek, SeekFrom, Write};

const MAGIC: &[u8; 8] = b"RCPREF01";
const VERSION: u32 = 1;
const HEADER: u64 = 8 + 4 + 4 + 8;

/// The outcome of one compared step.
#[derive(Clone, Debug, PartialEq)]
pub enum Verdict {
	/// Within tolerance and the same winner.
	Pass,
	/// Within tolerance, a different winner, and the reference scored its own winner
	/// and the actual winner within the tolerance of each other: reported, not failed.
	Flip { reference: usize, actual: usize, gap: f64 },
	/// Over the tolerance, or a different winner whose gap exceeds it.
	Fail(String),
}

/// What a finished comparison amounts to.
#[derive(Clone, Debug, Default)]
pub struct Summary {
	pub steps: usize,
	pub worst: f64,
	pub flips: Vec<(usize, usize, usize, f64)>,
	pub failures: Vec<(usize, String)>,
}

impl Summary {
	pub fn ok(&self) -> bool {
		self.failures.is_empty()
	}
}

enum Mode {
	Off,
	Record { file: BufWriter<File>, count: u64 },
	Compare { winners: Vec<u32>, logits: Vec<f64>, next: usize },
}

pub struct Reference {
	mode: Mode,
	vocabulary: usize,
	tolerance: f64,
	exact: bool,
	summary: Summary,
}

fn read_u32(bytes: &[u8], at: usize) -> Result<u32, String> {
	bytes.get(at..at + 4).map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]])).ok_or_else(|| "reference file is truncated".to_owned())
}

fn read_u64(bytes: &[u8], at: usize) -> Result<u64, String> {
	bytes.get(at..at + 8).map(|b| u64::from_le_bytes([b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]])).ok_or_else(|| "reference file is truncated".to_owned())
}

fn winner(logits: &[f64]) -> usize {
	let mut best = 0;
	for (index, value) in logits.iter().enumerate() {
		if *value > logits[best] {
			best = index;
		}
	}
	best
}

/// The files the environment names: the one to record into and the one to compare with.
fn environment() -> Result<(Option<String>, Option<String>), String> {
	let named = |name: &str| std::env::var(name).ok().filter(|path| !path.is_empty());
	match (named("RECIPE_REFERENCE_WRITE"), named("RECIPE_REFERENCE")) {
		(Some(_), Some(_)) => Err("RECIPE_REFERENCE and RECIPE_REFERENCE_WRITE are both set; a run records or compares, not both".to_owned()),
		named => Ok(named),
	}
}

/// A recorded run, read one step at a time.
struct Recorded {
	path: String,
	file: BufReader<File>,
	vocabulary: usize,
	steps: usize,
	next: usize,
	row: Vec<u8>,
}

impl Recorded {
	fn open(path: &str) -> Result<Self, String> {
		let file = File::open(path).map_err(|error| format!("cannot read reference {path}: {error}"))?;
		let bytes = file.metadata().map_err(|error| format!("cannot read reference {path}: {error}"))?.len();
		let (mut file, mut head) = (BufReader::new(file), [0u8; HEADER as usize]);
		if file.read_exact(&mut head).is_err() || &head[..8] != MAGIC {
			return Err(format!("{path} is not a recipe reference file"));
		}
		let version = read_u32(&head, 8)?;
		if version != VERSION {
			return Err(format!("{path} is reference format version {version}; this build reads {VERSION}"));
		}
		let vocabulary = read_u32(&head, 12)? as usize;
		let steps = usize::try_from(read_u64(&head, 16)?).map_err(|_| format!("{path} claims more steps than this machine can address"))?;
		if vocabulary == 0 || steps == 0 {
			return Err(format!("{path} records no steps"));
		}
		// The header is untrusted: every size is checked before it sizes anything.
		let stride = vocabulary.checked_mul(8).and_then(|bytes| bytes.checked_add(12)).ok_or_else(|| format!("{path} names a vocabulary too large to lay out"))?;
		let expected = steps.checked_mul(stride).and_then(|bytes| bytes.checked_add(HEADER as usize)).ok_or_else(|| format!("{path} names more steps than can be laid out"))?;
		if bytes != expected as u64 {
			return Err(format!("{path} holds {bytes} bytes; {steps} steps of {vocabulary} logits need {expected}"));
		}
		Ok(Self { path: path.to_owned(), file, vocabulary, steps, next: 0, row: vec![0; stride] })
	}

	/// Reads the next step's logits in place of `logits` and returns the step's winner.
	fn read(&mut self, logits: &mut Vec<f64>) -> Result<usize, String> {
		let (path, step) = (&self.path, self.next);
		self.file.read_exact(&mut self.row).map_err(|error| format!("cannot read reference {path} step {step}: {error}"))?;
		let index = read_u64(&self.row, 0)? as usize;
		if index != step {
			return Err(format!("{path} step {step} is labelled {index}"));
		}
		logits.clear();
		for (k, b) in self.row[12..].chunks_exact(8).enumerate() {
			let value = f64::from_le_bytes([b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]]);
			if !value.is_finite() {
				return Err(format!("{path} step {step} logit {k} is {value}"));
			}
			logits.push(value);
		}
		let (recorded, best) = (read_u32(&self.row, 8)? as usize, winner(logits));
		if recorded != best {
			return Err(format!("{path} step {step} records winner {recorded}, its logits say {best}"));
		}
		self.next += 1;
		Ok(best)
	}
}

impl Reference {
	/// Opens from the environment. `tolerance` is the profile's absolute logit
	/// tolerance; `exact` asks for a bit comparison and ignores the tolerance.
	pub fn open(tolerance: f64, exact: bool) -> Result<Self, String> {
		if !(tolerance.is_finite() && tolerance >= 0.0) {
			return Err(format!("reference tolerance {tolerance} is not a finite non-negative number"));
		}
		let mode = match environment()? {
			(Some(path), _) => return Self::record(&path),
			(None, Some(path)) => Self::load(&path)?,
			(None, None) => Mode::Off,
		};
		Ok(Self { mode, vocabulary: 0, tolerance, exact, summary: Summary::default() })
	}

	/// Starts a fresh file at `path` for this run's logits.
	fn record(path: &str) -> Result<Self, String> {
		let file = File::create(path).map_err(|error| format!("cannot create reference {path}: {error}"))?;
		let mut file = BufWriter::new(file);
		file.write_all(MAGIC).and_then(|()| file.write_all(&VERSION.to_le_bytes())).and_then(|()| file.write_all(&0u32.to_le_bytes())).and_then(|()| file.write_all(&0u64.to_le_bytes())).map_err(|error| format!("cannot write reference {path}: {error}"))?;
		Ok(Self { mode: Mode::Record { file, count: 0 }, vocabulary: 0, tolerance: 0.0, exact: false, summary: Summary::default() })
	}

	fn load(path: &str) -> Result<Mode, String> {
		let mut recorded = Recorded::open(path)?;
		let values = recorded.steps.checked_mul(recorded.vocabulary).ok_or_else(|| format!("{path} names more logits than can be counted"))?;
		let (mut winners, mut logits, mut row) = (Vec::with_capacity(recorded.steps), Vec::with_capacity(values), Vec::new());
		for _ in 0..recorded.steps {
			winners.push(recorded.read(&mut row)? as u32);
			logits.extend_from_slice(&row);
		}
		Ok(Mode::Compare { winners, logits, next: 0 })
	}

	/// Records or compares one step. The winner to feed forward comes back: the
	/// reference's in a comparison, this step's own in a record; `None` when off.
	pub fn step(&mut self, step: usize, logits: &[f64]) -> Result<Option<usize>, String> {
		if logits.is_empty() {
			return Err(format!("step {step} has no logits"));
		}
		if let Some(bad) = logits.iter().position(|value| !value.is_finite()) {
			return Err(format!("step {step} logit {bad} is {}", logits[bad]));
		}
		match &mut self.mode {
			Mode::Off => Ok(None),
			Mode::Record { file, count } => {
				if *count == 0 {
					self.vocabulary = logits.len();
				} else if logits.len() != self.vocabulary {
					return Err(format!("step {step} has {} logits; the record began with {}", logits.len(), self.vocabulary));
				}
				if step as u64 != *count {
					return Err(format!("step {step} recorded out of order; expected {count}"));
				}
				let best = winner(logits);
				let mut row = Vec::with_capacity(12 + logits.len() * 8);
				row.extend_from_slice(&(step as u64).to_le_bytes());
				row.extend_from_slice(&(best as u32).to_le_bytes());
				for value in logits {
					row.extend_from_slice(&value.to_bits().to_le_bytes());
				}
				file.write_all(&row).map_err(|error| format!("cannot write reference step {step}: {error}"))?;
				*count += 1;
				// A record hands back its own winner so the recorded run walks the greedy path
				// a comparison will walk, whatever the sampler's temperature.
				Ok(Some(best))
			}
			Mode::Compare { winners, logits: recorded, next } => {
				let vocabulary = recorded.len() / winners.len();
				if step != *next {
					return Err(format!("step {step} compared out of order; expected {next}"));
				}
				if *next >= winners.len() {
					return Err(format!("step {step} is past the reference's {} steps", winners.len()));
				}
				if logits.len() != vocabulary {
					return Err(format!("step {step} has {} logits; the reference has {vocabulary}", logits.len()));
				}
				let expected = &recorded[*next * vocabulary..(*next + 1) * vocabulary];
				let reference = winners[*next] as usize;
				let actual = winner(logits);
				let mut worst = 0.0f64;
				let mut first_bit_mismatch = None;
				for (k, (a, b)) in expected.iter().zip(logits).enumerate() {
					let delta = (a - b).abs();
					if delta > worst {
						worst = delta;
					}
					if first_bit_mismatch.is_none() && a.to_bits() != b.to_bits() {
						first_bit_mismatch = Some(k);
					}
				}
				if worst > self.summary.worst {
					self.summary.worst = worst;
				}
				let verdict = if self.exact {
					match first_bit_mismatch {
						None => Verdict::Pass,
						Some(k) => Verdict::Fail(format!("logit {k} differs: reference {:e}, actual {:e} (exact profile)", expected[k], logits[k])),
					}
				} else if worst > self.tolerance {
					Verdict::Fail(format!("max |delta| {worst:e} exceeds tolerance {:e}", self.tolerance))
				} else if actual != reference {
					let gap = expected[reference] - expected[actual];
					if gap <= self.tolerance { Verdict::Flip { reference, actual, gap } } else { Verdict::Fail(format!("winner {actual} instead of {reference}; the reference scores them {gap:e} apart, over tolerance {:e}", self.tolerance)) }
				} else {
					Verdict::Pass
				};
				match verdict {
					Verdict::Pass => {}
					Verdict::Flip { reference, actual, gap } => self.summary.flips.push((step, reference, actual, gap)),
					Verdict::Fail(why) => self.summary.failures.push((step, why)),
				}
				self.summary.steps += 1;
				*next += 1;
				Ok(Some(reference))
			}
		}
	}

	/// Closes a record (writing the step count) or ends a comparison, checking that every
	/// reference step was reached, and prints one summary line to stderr. The summary's
	/// `ok` is false when any step failed.
	pub fn finish(self) -> Result<Summary, String> {
		let mut summary = self.summary;
		match self.mode {
			Mode::Off => Ok(summary),
			Mode::Record { mut file, count } => {
				if count == 0 {
					return Err("reference record ends with no steps".to_owned());
				}
				file.flush().map_err(|error| format!("cannot flush reference: {error}"))?;
				let mut inner = file.into_inner().map_err(|error| format!("cannot close reference: {error}"))?;
				inner.seek(SeekFrom::Start(12)).and_then(|_| inner.write_all(&(self.vocabulary as u32).to_le_bytes())).and_then(|()| inner.write_all(&count.to_le_bytes())).and_then(|()| inner.flush()).map_err(|error| format!("cannot finalize reference: {error}"))?;
				eprintln!("reference: recorded {count} steps of {} logits", self.vocabulary);
				summary.steps = count as usize;
				Ok(summary)
			}
			Mode::Compare { winners, next, .. } => {
				if next < winners.len() {
					summary.failures.push((next, format!("run ended at step {next}; the reference has {}", winners.len())));
				}
				let flips = if summary.flips.is_empty() { String::new() } else { format!(" at {}", summary.flips.iter().map(|(step, r, a, gap)| format!("{step}({r}->{a} gap {gap:.2e})")).collect::<Vec<_>>().join(" ")) };
				let mode = if self.exact { "exact".to_owned() } else { format!("tolerance {:e}", self.tolerance) };
				eprintln!("reference: {} steps compared, {mode}, max |delta| {:e}, {} flips reported{flips}, {} failures", summary.steps, summary.worst, summary.flips.len(), summary.failures.len());
				for (step, why) in &summary.failures {
					eprintln!("reference: step {step}: {why}");
				}
				Ok(summary)
			}
		}
	}
}

/// What a teacher-forced scoring pass does with the files the environment names: nothing,
/// record every scored position's logits, or compare them with a recorded run's.
pub enum Scored {
	Off,
	Record(Reference),
	Compare(Comparison),
}

impl Scored {
	/// Opens the reference for a pass that scores `positions` positions.
	pub fn open(positions: usize, bounds: LogitBounds) -> Result<Self, String> {
		Ok(match environment()? {
			(Some(path), _) => Self::Record(Reference::record(&path)?),
			(None, Some(path)) => Self::Compare(Comparison::open(&path, positions, bounds)?),
			(None, None) => Self::Off,
		})
	}

	/// Takes the logits of the next position, which the text continues with `target`.
	pub fn step(&mut self, position: usize, logits: &[f64], target: u32) -> Result<(), String> {
		match self {
			Self::Off => Ok(()),
			Self::Record(reference) => reference.step(position, logits).map(|_| ()),
			Self::Compare(comparison) => comparison.step(position, logits, target),
		}
	}

	pub fn finish(self) -> Result<Option<LogitComparison>, String> {
		match self {
			Self::Off => Ok(None),
			Self::Record(reference) => reference.finish().map(|_| None),
			Self::Compare(comparison) => comparison.finish().map(Some),
		}
	}
}

/// What a comparison may measure before it fails, as shares of the reference's logit
/// range (largest less smallest logit) at each position.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct LogitBounds {
	/// The largest error of any logit.
	pub error: f64,
	/// The largest rise of the fitted per-position error from the first position to the last.
	pub growth: f64,
	/// The fewest positions whose growth is judged; a shorter text only reports it.
	pub growth_positions: usize,
}

/// How a measure spreads over the compared positions.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Spread {
	pub mean: f64,
	pub median: f64,
	pub p99: f64,
	pub min: f64,
	pub max: f64,
}

impl Spread {
	fn of(mut values: Vec<f64>) -> Self {
		let count = values.len();
		let mean = values.iter().sum::<f64>() / count as f64;
		values.sort_by(f64::total_cmp);
		let median = (values[(count - 1) / 2] + values[count / 2]) / 2.0;
		Self { mean, median, p99: values[(count * 99).div_ceil(100) - 1], min: values[0], max: values[count - 1] }
	}
}

/// One position's logits against the reference's.
#[derive(Clone, Debug, PartialEq)]
pub struct PositionDelta {
	/// KL divergence of this run's next-token distribution from the reference's, in nats.
	pub kl: f64,
	/// Pearson correlation of the two logit vectors.
	pub pearson: f64,
	/// Spearman rank correlation over the reference's top 100 tokens.
	pub spearman: f64,
	/// The largest difference of any logit.
	pub max_abs: f64,
	/// `max_abs` as a share of the reference's logit range.
	pub max_relative: f64,
	/// Whether the reference's top token is this run's top token.
	pub top1: bool,
	/// Whether the reference's top token is among this run's top five.
	pub top5: bool,
	/// Log probability of the token the text continues with, in each run.
	pub logprob: f64,
	pub reference_logprob: f64,
}

/// The positions `first..=last` of a comparison.
#[derive(Clone, Debug, PartialEq)]
pub struct PositionBucket {
	pub first: usize,
	pub last: usize,
	/// Means over the positions.
	pub kl: f64,
	pub pearson: f64,
	pub relative: f64,
	/// The largest `max_relative` of the positions.
	pub max_relative: f64,
	/// Share of the positions whose top token agrees.
	pub top1: f64,
}

/// One run's teacher-forced logits against a recorded run's over the same text.
#[derive(Clone, Debug)]
pub struct LogitComparison {
	pub positions: Vec<PositionDelta>,
	pub kl: Spread,
	pub pearson: Spread,
	pub spearman: Spread,
	pub max_abs: Spread,
	pub max_relative: Spread,
	/// Share of positions whose reference top token is this run's top token.
	pub top1: f64,
	/// Share of positions whose reference top token is among this run's top five.
	pub top5: f64,
	/// The error of every logit of every position as a share of its position's range.
	pub relative_max: f64,
	pub relative_p99: f64,
	/// The text's log probability and perplexity in each run.
	pub logprob: f64,
	pub reference_logprob: f64,
	pub perplexity: f64,
	pub reference_perplexity: f64,
	/// Rise of the line fitted through `max_relative` from the first position to the last.
	pub growth: f64,
	pub bounds: LogitBounds,
	/// Every bound the run missed.
	pub failures: Vec<String>,
}

const RANKED: usize = 100;
const ERROR_BINS: usize = 1 << 20;

/// Counts every logit's relative error in fine bins. Each bin keeps the largest error it
/// took, so the maximum is exact and a percentile is exact to the width of a bin.
struct ErrorHistogram {
	bins: Vec<(u64, f64)>,
	total: u64,
}

impl ErrorHistogram {
	fn new() -> Self {
		Self { bins: vec![(0, 0.0); ERROR_BINS + 1], total: 0 }
	}

	/// The last bin takes every error of a whole range or more.
	fn add(&mut self, error: f64) {
		let (count, largest) = &mut self.bins[((error * ERROR_BINS as f64) as usize).min(ERROR_BINS)];
		*count += 1;
		*largest = largest.max(error);
		self.total += 1;
	}

	fn percentile(&self, share: f64) -> f64 {
		let wanted = ((self.total as f64 * share).ceil() as u64).clamp(1, self.total);
		let mut seen = 0;
		self.bins.iter().find(|(count, _)| { seen += count; seen >= wanted }).map_or(0.0, |(_, largest)| *largest)
	}
}

fn log_softmax(logits: &[f64]) -> Vec<f64> {
	let max = logits.iter().copied().fold(f64::NEG_INFINITY, f64::max);
	let sum = logits.iter().map(|value| (value - max).exp()).sum::<f64>().ln();
	logits.iter().map(|value| (value - max) - sum).collect()
}

fn pearson(left: &[f64], right: &[f64]) -> f64 {
	let mean = |values: &[f64]| values.iter().sum::<f64>() / values.len() as f64;
	let (mean_left, mean_right) = (mean(left), mean(right));
	let (covariance, variance_left, variance_right) = left.iter().zip(right).fold((0.0, 0.0, 0.0), |(both, own, other), (a, b)| {
		let (a, b) = (a - mean_left, b - mean_right);
		(both + a * b, own + a * a, other + b * b)
	});
	let scale = variance_left.sqrt() * variance_right.sqrt();
	// A constant vector correlates with nothing but itself.
	if scale == 0.0 { f64::from(left == right) } else if left == right { 1.0 } else { (covariance / scale).clamp(-1.0, 1.0) }
}

/// The rank of each value, where equal values share the mean of their ranks.
fn ranks(values: &[f64]) -> Vec<f64> {
	let mut order = (0..values.len()).collect::<Vec<_>>();
	order.sort_by(|a, b| values[*a].total_cmp(&values[*b]));
	let mut ranks = vec![0.0; values.len()];
	let mut start = 0;
	for run in order.chunk_by(|a, b| values[*a] == values[*b]) {
		let rank = start as f64 + (run.len() - 1) as f64 / 2.0;
		run.iter().for_each(|index| ranks[*index] = rank);
		start += run.len();
	}
	ranks
}

/// The indices of the `count` largest logits, the lower index first among equals.
fn top(logits: &[f64], count: usize) -> Vec<usize> {
	let by = |a: &usize, b: &usize| logits[*b].total_cmp(&logits[*a]).then(a.cmp(b));
	let mut order = (0..logits.len()).collect::<Vec<_>>();
	if count < order.len() {
		order.select_nth_unstable_by(count, by);
		order.truncate(count);
	}
	order.sort_by(by);
	order
}

/// A comparison under way: the recorded run is read as this run's positions arrive, so
/// neither run's logits are held for more than one position.
pub struct Comparison {
	recorded: Recorded,
	bounds: LogitBounds,
	reference: Vec<f64>,
	positions: Vec<PositionDelta>,
	errors: ErrorHistogram,
}

impl Comparison {
	fn open(path: &str, positions: usize, bounds: LogitBounds) -> Result<Self, String> {
		let recorded = Recorded::open(path)?;
		if recorded.steps != positions {
			return Err(format!("{path} holds {} positions; this run scores {positions}", recorded.steps));
		}
		Ok(Self { recorded, bounds, reference: Vec::new(), positions: Vec::with_capacity(positions), errors: ErrorHistogram::new() })
	}

	fn step(&mut self, position: usize, logits: &[f64], target: u32) -> Result<(), String> {
		if position != self.recorded.next {
			return Err(format!("position {position} compared out of order; expected {}", self.recorded.next));
		}
		if logits.len() != self.recorded.vocabulary {
			return Err(format!("position {position} has {} logits; the reference has {}", logits.len(), self.recorded.vocabulary));
		}
		let target = target as usize;
		if target >= logits.len() {
			return Err(format!("token id {target} is outside the {} logits", logits.len()));
		}
		let best = self.recorded.read(&mut self.reference)?;
		let reference = &self.reference;
		let (low, high) = reference.iter().fold((f64::INFINITY, f64::NEG_INFINITY), |(low, high), value| (low.min(*value), high.max(*value)));
		let relative = |delta: f64| if delta == 0.0 { 0.0 } else { delta / (high - low) };
		let mut max_abs = 0.0f64;
		for (a, b) in reference.iter().zip(logits) {
			let delta = (a - b).abs();
			max_abs = max_abs.max(delta);
			self.errors.add(relative(delta));
		}
		let (log_reference, log_run) = (log_softmax(reference), log_softmax(logits));
		let (ranked, leaders) = (top(reference, RANKED), top(logits, 5));
		let of = |values: &[f64]| ranks(&ranked.iter().map(|index| values[*index]).collect::<Vec<_>>());
		self.positions.push(PositionDelta {
			kl: log_reference.iter().zip(&log_run).map(|(r, v)| r.exp() * (r - v)).sum::<f64>().max(0.0),
			pearson: pearson(reference, logits),
			spearman: pearson(&of(reference), &of(logits)),
			max_abs,
			max_relative: relative(max_abs),
			top1: leaders[0] == best,
			top5: leaders.contains(&best),
			logprob: log_run[target],
			reference_logprob: log_reference[target],
		});
		Ok(())
	}

	fn finish(self) -> Result<LogitComparison, String> {
		let (positions, bounds, count) = (self.positions, self.bounds, self.recorded.steps);
		if positions.len() != count {
			return Err(format!("run ended at position {}; the reference has {count}", positions.len()));
		}
		let column = |value: fn(&PositionDelta) -> f64| positions.iter().map(value).collect::<Vec<_>>();
		let share = |agrees: fn(&PositionDelta) -> bool| positions.iter().filter(|position| agrees(position)).count() as f64 / count as f64;
		let relative = column(|position| position.max_relative);
		// The least squares line through the per-position error, over positions measured from their middle.
		let middle = (count - 1) as f64 / 2.0;
		let (slope, weight) = relative.iter().enumerate().fold((0.0, 0.0), |(slope, weight), (index, value)| {
			let distance = index as f64 - middle;
			(slope + distance * value, weight + distance * distance)
		});
		let growth = if weight == 0.0 { 0.0 } else { slope / weight * (count - 1) as f64 };
		let (logprob, reference_logprob) = (column(|position| position.logprob).iter().sum::<f64>(), column(|position| position.reference_logprob).iter().sum::<f64>());
		let max_relative = Spread::of(relative);
		let mut failures = Vec::new();
		if max_relative.max > bounds.error {
			failures.push(format!("a logit is off by {:.6} of the reference's range at its position; the bound is {}", max_relative.max, bounds.error));
		}
		if count >= bounds.growth_positions && growth > bounds.growth {
			failures.push(format!("the error rises by {growth:.6} of the range over {count} positions; the bound is {}", bounds.growth));
		}
		Ok(LogitComparison {
			kl: Spread::of(column(|position| position.kl)),
			pearson: Spread::of(column(|position| position.pearson)),
			spearman: Spread::of(column(|position| position.spearman)),
			max_abs: Spread::of(column(|position| position.max_abs)),
			max_relative,
			top1: share(|position| position.top1),
			top5: share(|position| position.top5),
			relative_max: max_relative.max,
			relative_p99: self.errors.percentile(0.99),
			logprob,
			reference_logprob,
			perplexity: (-logprob / count as f64).exp(),
			reference_perplexity: (-reference_logprob / count as f64).exp(),
			growth,
			bounds,
			failures,
			positions,
		})
	}
}

impl LogitComparison {
	/// Whether every bound held.
	pub fn ok(&self) -> bool {
		self.failures.is_empty()
	}

	/// The positions in `rows` consecutive runs of nearly equal length.
	pub fn buckets(&self, rows: usize) -> Vec<PositionBucket> {
		let count = self.positions.len();
		let rows = rows.clamp(1, count);
		(0..rows)
			.map(|row| {
				let (first, end) = (row * count / rows, (row + 1) * count / rows);
				let run = &self.positions[first..end];
				let mean = |value: fn(&PositionDelta) -> f64| run.iter().map(value).sum::<f64>() / run.len() as f64;
				PositionBucket {
					first,
					last: end - 1,
					kl: mean(|position| position.kl),
					pearson: mean(|position| position.pearson),
					relative: mean(|position| position.max_relative),
					max_relative: run.iter().map(|position| position.max_relative).fold(0.0, f64::max),
					top1: mean(|position| f64::from(position.top1)),
				}
			})
			.collect()
	}
}

/// The report, one line for each measure, the positions in eight runs, and the verdict.
impl std::fmt::Display for LogitComparison {
	fn fmt(&self, out: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
		writeln!(out, "compare positions {}", self.positions.len())?;
		for (name, spread) in [("kl", self.kl), ("pearson", self.pearson), ("spearman", self.spearman), ("max-abs", self.max_abs), ("max-relative", self.max_relative)] {
			writeln!(out, "compare {name} mean {:.6e} median {:.6e} p99 {:.6e} min {:.6e} max {:.6e}", spread.mean, spread.median, spread.p99, spread.min, spread.max)?;
		}
		writeln!(out, "compare top1 {:.6} top5 {:.6}", self.top1, self.top5)?;
		writeln!(out, "compare every-logit max {:.6e} p99 {:.6e}", self.relative_max, self.relative_p99)?;
		writeln!(out, "compare logprob {:.6} reference {:.6} change {:.6e}", self.logprob, self.reference_logprob, self.logprob - self.reference_logprob)?;
		writeln!(out, "compare perplexity {:.6} reference {:.6} change {:.6e}", self.perplexity, self.reference_perplexity, self.perplexity - self.reference_perplexity)?;
		for run in self.buckets(8) {
			writeln!(out, "compare positions {}..={} kl {:.6e} pearson {:.9} max-relative mean {:.6e} max {:.6e} top1 {:.4}", run.first, run.last, run.kl, run.pearson, run.relative, run.max_relative, run.top1)?;
		}
		writeln!(out, "compare growth {:.6e} over {} positions, judged from {}", self.growth, self.positions.len(), self.bounds.growth_positions)?;
		for failure in &self.failures {
			writeln!(out, "compare FAIL {failure}")?;
		}
		write!(out, "compare {} error bound {} growth bound {}", if self.ok() { "PASS" } else { "FAIL" }, self.bounds.error, self.bounds.growth)
	}
}
