//! Identifiers derived from integers, as the behaviour tests spell them, so a
//! failing query names rows that exist in every run with the same seed.

use std::fmt::{self, Display};

/// What an identifier names, spelled as its first byte.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum Kind {
    User,
    UserNamespace,
    Organization,
    Team,
    Link,
    Resource,
    App,
    Installation,
    InstallationNamespace,
    Invitation,
    Persona,
    PersonaNamespace,
    New,
    Claim,
}

impl Kind {
    const fn code(self) -> u8 {
        match self {
            Self::User => 0x01,
            Self::UserNamespace => 0x02,
            Self::Organization => 0x03,
            Self::Team => 0x04,
            Self::Link => 0x05,
            Self::Resource => 0x06,
            Self::App => 0x07,
            Self::Installation => 0x08,
            Self::InstallationNamespace => 0x09,
            Self::Invitation => 0x0a,
            Self::Persona => 0x0b,
            Self::PersonaNamespace => 0x0c,
            Self::New => 0x0d,
            Self::Claim => 0x0e,
        }
    }
}

/// A UUID spelled from its kind, the organization group it belongs to and a
/// number local to that group.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct Id {
    kind: Kind,
    group: u32,
    local: u64,
}

impl Id {
    /// The identifier of `kind` numbered `local` inside `group`.
    ///
    /// # Panics
    ///
    /// Panics when `group` exceeds six hexadecimal digits or `local` twelve,
    /// since the spelling would no longer be a UUID.
    #[must_use]
    pub fn new(kind: Kind, group: u32, local: u64) -> Self {
        assert!(
            group <= 0x00ff_ffff,
            "group {group} exceeds six hexadecimal digits"
        );
        assert!(
            local <= 0xffff_ffff_ffff,
            "local {local} exceeds twelve hexadecimal digits"
        );
        Self { kind, group, local }
    }
}

impl Display for Id {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            formatter,
            "{:02x}{:06x}-0000-7000-8000-{:012x}",
            self.kind.code(),
            self.group,
            self.local
        )
    }
}

/// A seeded `SplitMix64` stream, so the same seed writes the same data.
#[derive(Clone, Debug)]
pub struct Random(u64);

impl Random {
    /// The stream for `seed` mixed with every part of `stream`.
    #[must_use]
    pub fn new(seed: u64, stream: &[u64]) -> Self {
        let mut random = Self(seed);
        for part in stream {
            random.0 ^= random.draw() ^ part.wrapping_mul(0x9e37_79b9_7f4a_7c15);
        }
        random
    }

    /// The next value of the stream.
    pub fn draw(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut mixed = self.0;
        mixed = (mixed ^ (mixed >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        mixed = (mixed ^ (mixed >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        mixed ^ (mixed >> 31)
    }

    /// A value in `0..bound`.
    ///
    /// # Panics
    ///
    /// Panics when `bound` is zero.
    pub fn below(&mut self, bound: usize) -> usize {
        assert!(bound > 0, "an empty range has no value");
        let bound = u64::try_from(bound).expect("usize fits u64");
        usize::try_from(self.draw() % bound).expect("a value below a usize fits usize")
    }

    /// True with probability `numerator / denominator`.
    pub fn chance(&mut self, numerator: u64, denominator: u64) -> bool {
        self.draw() % denominator < numerator
    }
}

#[cfg(test)]
mod tests {
    use super::{Id, Kind, Random};

    #[test]
    fn identifiers_spell_valid_distinct_uuids() {
        assert_eq!(
            Id::new(Kind::Resource, 0x12, 0x345).to_string(),
            "06000012-0000-7000-8000-000000000345"
        );
        assert_ne!(
            Id::new(Kind::User, 1, 1).to_string(),
            Id::new(Kind::UserNamespace, 1, 1).to_string()
        );
    }

    #[test]
    fn streams_repeat_per_seed_and_differ_per_stream() {
        let first: Vec<u64> = (0..4)
            .map({
                let mut random = Random::new(7, &[1, 2]);
                move |_| random.draw()
            })
            .collect();
        let again: Vec<u64> = (0..4)
            .map({
                let mut random = Random::new(7, &[1, 2]);
                move |_| random.draw()
            })
            .collect();
        let other: Vec<u64> = (0..4)
            .map({
                let mut random = Random::new(7, &[1, 3]);
                move |_| random.draw()
            })
            .collect();
        assert_eq!(first, again);
        assert_ne!(first, other);
    }
}
