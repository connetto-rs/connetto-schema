//! The known query list, one statement per file with its persona, its class
//! and the `{anchor}` placeholders it draws from the generated data, as in
//!
//! ```sql
//! -- persona: broad_admin
//! -- class: point read
//! SELECT * FROM resources WHERE namespace_id = {ownable_namespace} AND id = {ownable}
//! ```
//!
//! A `-- warm:` line names a statement the persona runs first in the same
//! transaction, uncounted and with the reachable anchors, so the plans
//! PL/pgSQL caches from it carry over to the measured statement.
//!
//! A `-- limit: 250 ms` line bounds the median round trip of the statement,
//! the checks deferred to its commit included, in every variant on every
//! database.

use std::{
    fs,
    path::{Path, PathBuf},
    time::Duration,
};

use serde::Serialize;

use crate::{
    database::literal,
    error::{Error, QueryFileError},
    generate::Anchor,
};

/// What a known query does, which decides how its cost may grow.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize)]
pub enum Class {
    PointRead,
    ListRead,
    ReachRead,
    SingleRowWrite,
    BulkWrite,
}

impl Class {
    fn parse(text: &str) -> Option<Self> {
        Some(match text {
            "point read" => Self::PointRead,
            "list read" => Self::ListRead,
            "reach read" => Self::ReachRead,
            "single-row write" => Self::SingleRowWrite,
            "bulk write" => Self::BulkWrite,
            _ => return None,
        })
    }

    /// Whether the class writes, leaving dead tuples behind once rolled back.
    #[must_use]
    pub const fn writes(self) -> bool {
        matches!(self, Self::SingleRowWrite | Self::BulkWrite)
    }

    /// Whether the class must cost the same however far the caller reaches.
    #[must_use]
    pub const fn reach_independent(self) -> bool {
        matches!(self, Self::PointRead | Self::SingleRowWrite)
    }

    /// Whether the class must never scan a large table sequentially.
    #[must_use]
    pub const fn forbids_sequential_scans(self) -> bool {
        matches!(
            self,
            Self::PointRead | Self::ReachRead | Self::SingleRowWrite | Self::BulkWrite
        )
    }
}

/// Which anchor values a statement draws.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize)]
pub enum Variant {
    Reachable,
    Unreachable,
    Single,
}

impl Variant {
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Reachable => "reachable",
            Self::Unreachable => "unreachable",
            Self::Single => "single",
        }
    }
}

/// One known query.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Query {
    pub name: String,
    pub persona: String,
    pub class: Class,
    pub template: String,
    /// The statement run uncounted before the measured one.
    pub warm: Option<String>,
    /// The longest median round trip the statement may take.
    pub limit: Option<Duration>,
}

fn parse_limit(text: &str) -> Result<Duration, QueryFileError> {
    text.strip_suffix("ms")
        .and_then(|number| number.trim().parse().ok())
        .map(Duration::from_millis)
        .ok_or_else(|| QueryFileError::Limit(text.to_owned()))
}

impl Query {
    /// Parses the file at `path`.
    ///
    /// # Errors
    ///
    /// Returns the error reading the file or a header it lacks.
    pub fn read(path: &Path) -> Result<Self, Error> {
        let text = fs::read_to_string(path).map_err(|source| Error::File {
            path: path.to_owned(),
            source,
        })?;
        let name = path
            .file_stem()
            .and_then(|stem| stem.to_str())
            .unwrap_or_default()
            .to_owned();
        Self::parse(&name, &text).map_err(|source| Error::QueryFile {
            path: path.to_owned(),
            source,
        })
    }

    fn parse(name: &str, text: &str) -> Result<Self, QueryFileError> {
        let mut limit = None;
        let mut persona = None;
        let mut class = None;
        let mut warm = None;
        let mut body = Vec::new();
        for line in text.lines() {
            if let Some(value) = line.strip_prefix("-- persona:") {
                persona = Some(value.trim().to_owned());
            } else if let Some(value) = line.strip_prefix("-- class:") {
                class = Some(
                    Class::parse(value.trim())
                        .ok_or_else(|| QueryFileError::UnknownClass(value.trim().to_owned()))?,
                );
            } else if let Some(value) = line.strip_prefix("-- limit:") {
                limit = Some(parse_limit(value.trim())?);
            } else if let Some(value) = line.strip_prefix("-- warm:") {
                warm = Some(value.trim().trim_end_matches(';').trim().to_owned());
            } else {
                body.push(line);
            }
        }
        let template = body
            .join("\n")
            .trim()
            .trim_end_matches(';')
            .trim()
            .to_owned();
        if template.is_empty() {
            return Err(QueryFileError::NoStatement);
        }
        Ok(Self {
            name: name.to_owned(),
            persona: persona.ok_or(QueryFileError::NoPersona)?,
            class: class.ok_or(QueryFileError::NoClass)?,
            template,
            warm,
            limit,
        })
    }

    /// The variants the statement runs in, reachable and unreachable when it
    /// draws anchors.
    #[must_use]
    pub fn variants(&self) -> &'static [Variant] {
        if self.template.contains('{') {
            &[Variant::Reachable, Variant::Unreachable]
        } else {
            &[Variant::Single]
        }
    }

    /// The statement with every placeholder replaced by the anchor value of
    /// `variant` as a string literal.
    ///
    /// # Errors
    ///
    /// Returns the first placeholder with no anchor for the persona.
    pub fn statement(&self, variant: Variant, anchors: &[Anchor]) -> Result<String, Error> {
        self.render(&self.template, variant, anchors)
    }

    /// The warm-up statement with the reachable anchor values.
    ///
    /// # Errors
    ///
    /// Returns the first placeholder with no anchor for the persona.
    pub fn warm_statement(&self, anchors: &[Anchor]) -> Result<Option<String>, Error> {
        self.warm
            .as_deref()
            .map(|warm| self.render(warm, Variant::Reachable, anchors))
            .transpose()
    }

    fn render(
        &self,
        template: &str,
        variant: Variant,
        anchors: &[Anchor],
    ) -> Result<String, Error> {
        let mut statement = String::with_capacity(template.len());
        let mut rest = template;
        while let Some(start) = rest.find('{') {
            statement.push_str(&rest[..start]);
            let end = rest[start..]
                .find('}')
                .map(|end| start + end)
                .ok_or_else(|| Error::QueryFile {
                    path: PathBuf::from(&self.name),
                    source: QueryFileError::UnclosedPlaceholder,
                })?;
            let name = &rest[start + 1..end];
            let anchor = anchors
                .iter()
                .find(|anchor| anchor.persona == self.persona && anchor.name == name)
                .ok_or_else(|| Error::MissingAnchor {
                    persona: self.persona.clone(),
                    anchor: name.to_owned(),
                })?;
            let value = if variant == Variant::Unreachable {
                &anchor.unreachable
            } else {
                &anchor.reachable
            };
            statement.push_str(&literal(value));
            rest = &rest[end + 1..];
        }
        statement.push_str(rest);
        Ok(statement)
    }
}

/// Every `.sql` file under each of `directories`, sorted by name.
///
/// # Errors
///
/// Returns the first file that cannot be read or parsed.
pub fn read_all(directories: &[PathBuf]) -> Result<Vec<Query>, Error> {
    let mut paths = Vec::new();
    for directory in directories {
        let entries = fs::read_dir(directory).map_err(|source| Error::File {
            path: directory.clone(),
            source,
        })?;
        for entry in entries {
            let path = entry
                .map_err(|source| Error::File {
                    path: directory.clone(),
                    source,
                })?
                .path();
            if path.extension().is_some_and(|extension| extension == "sql") {
                paths.push(path);
            }
        }
    }
    paths.sort();
    paths.iter().map(|path| Query::read(path)).collect()
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use super::{Class, Query, Variant};
    use crate::{error::QueryFileError, generate::Anchor};

    #[test]
    fn placeholders_become_quoted_anchor_values_per_variant() {
        let query = Query::parse(
            "resource",
            "-- persona: broad_admin\n-- class: point read\nSELECT * FROM resources\nWHERE namespace_id = {ownable_namespace} AND id = {ownable};\n",
        )
        .expect("a complete file");
        assert_eq!(query.class, Class::PointRead);
        assert_eq!(query.variants(), [Variant::Reachable, Variant::Unreachable]);
        let anchors = [
            Anchor {
                persona: "broad_admin".into(),
                name: "ownable_namespace".into(),
                reachable: "creator".into(),
                unreachable: "other".into(),
            },
            Anchor {
                persona: "broad_admin".into(),
                name: "ownable".into(),
                reachable: "a".into(),
                unreachable: "b'c".into(),
            },
        ];
        assert_eq!(
            query
                .statement(Variant::Reachable, &anchors)
                .expect("anchor exists"),
            "SELECT * FROM resources\nWHERE namespace_id = 'creator' AND id = 'a'"
        );
        assert_eq!(
            query
                .statement(Variant::Unreachable, &anchors)
                .expect("anchor exists"),
            "SELECT * FROM resources\nWHERE namespace_id = 'other' AND id = 'b''c'"
        );
        assert!(query.statement(Variant::Reachable, &[]).is_err());
    }

    #[test]
    fn a_limit_is_read_in_milliseconds_and_refused_in_anything_else() {
        let limited = |limit: &str| {
            Query::parse(
                "x",
                &format!("-- persona: a\n-- class: reach read\n-- limit: {limit}\nSELECT 1"),
            )
            .map(|query| query.limit)
        };
        assert_eq!(limited("250 ms"), Ok(Some(Duration::from_millis(250))));
        for refused in ["250", "1 s", "ms", "-1 ms"] {
            assert_eq!(
                limited(refused),
                Err(QueryFileError::Limit(refused.to_owned()))
            );
        }
    }

    #[test]
    fn files_without_headers_are_refused() {
        assert!(Query::parse("x", "SELECT 1").is_err());
        assert!(Query::parse("x", "-- persona: a\n-- class: sometimes\nSELECT 1").is_err());
        let single =
            Query::parse("x", "-- persona: a\n-- class: reach read\nSELECT 1").expect("complete");
        assert_eq!(single.variants(), [Variant::Single]);
    }
}
