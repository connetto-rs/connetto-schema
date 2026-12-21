//! Progress of a run on standard error, each line led by the seconds since
//! the first one.

use std::{fmt::Display, sync::LazyLock, time::Instant};

static START: LazyLock<Instant> = LazyLock::new(Instant::now);

/// Writes `message` to standard error after the seconds since the first line.
pub fn line(message: impl Display) {
    let elapsed = START.elapsed().as_secs_f64();
    eprintln!("{elapsed:>9.1}s {message}");
}

/// Runs `work`, then writes `label` with the seconds it took.
pub fn timed<T>(label: impl Display, work: impl FnOnce() -> T) -> T {
    let begun = Instant::now();
    let result = work();
    line(format_args!(
        "{label} in {:.2}s",
        begun.elapsed().as_secs_f64()
    ));
    result
}
