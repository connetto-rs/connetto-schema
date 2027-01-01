//! What `SQLippy` needs to know of the generated documents.

use pg_diesel::PgDieselDatabase;
use sqlippy::prelude::{Constrainer, DefaultConstrainer, Deployment, TargetName};

use crate::{
    Declarations, Error, checked,
    model::{Column, Name, RootModel},
    sql::{admits_readers, has_extensions, object, reached_by},
};

/// Requests of each root that run as their owner. Each refuses a caller
/// without its role on the resource it names.
const OWNER_RIGHTS: [&str; 9] = [
    "fork_",
    "propose_",
    "dismiss_",
    "withdraw_",
    "open_acceptance_",
    "close_acceptance_",
    "open_refresh_",
    "close_refresh_",
    "freeze_",
];

/// Functions of each root that compare a stored value with a copy of it, so
/// exact equality tells whether the value changed.
const COMPARING: [&str; 4] = ["changed_", "merge_", "divergences_", "close_refresh_"];

/// The declarations and allowances a linter of the applied documents needs,
/// read from the declarations that generate them.
///
/// The findings an application's own tables and keys raise stay with the
/// application.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LintFacts {
    /// Each narrower set beside the wider one.
    sets_within: Vec<(String, String)>,
    /// Each rule beside a function it is allowed on.
    allowed: Vec<(&'static str, Name)>,
}

impl LintFacts {
    /// The facts of the documents [`generate()`](crate::generate()) writes for
    /// `declarations`, read from `database` with or without them.
    ///
    /// # Errors
    ///
    /// Returns what [`generate()`](crate::generate()) returns on the same
    /// arguments.
    pub fn read(database: &PgDieselDatabase, declarations: &Declarations) -> Result<Self, Error> {
        let model = checked(database, declarations)?;
        let mut facts = Self {
            sets_within: Vec::new(),
            allowed: Vec::new(),
        };
        for root in &model.roots {
            facts.add(root, &model.roots);
        }
        // Both answer only roots the caller reads, and refuse any other.
        if model.roots.iter().any(|root| !reached_by(root).is_empty()) {
            for function in ["connetto_publication", "open_publication"] {
                facts.allowed.push((
                    "exposed_definer_over_protected_table",
                    ("public".to_owned(), function.to_owned()),
                ));
            }
        }
        Ok(facts)
    }

    fn add(&mut self, root: &RootModel, roots: &[RootModel]) {
        let set = |prefix, suffix| format!("{}()", object(&root.name, prefix, suffix));
        // Whoever writes a root reads it, and its forks are among what they write.
        self.sets_within
            .push((set("writable_", ""), set("readable_", "")));
        if has_extensions(root) {
            self.sets_within
                .push((set("writable_", "_forks"), set("writable_", "")));
        }
        let mut allow = |rule, prefix: &str| {
            let (schema, table) = &root.name;
            self.allowed
                .push((rule, (schema.clone(), format!("{prefix}{table}"))));
        };
        if !reached_by(root).is_empty() {
            // The function limits its rows to those its caller's grants and read-carrying references reach.
            if admits_readers(root, roots) {
                allow("exposed_definer_over_protected_table", "readable_");
            }
            for request in OWNER_RIGHTS {
                allow("exposed_definer_over_protected_table", request);
            }
        }
        // Each item writes one table, so that one statement copies them all from one snapshot.
        if root.members.len() > 1 {
            allow("unused_cte", "copy_");
        }
        if root
            .members
            .iter()
            .flat_map(|member| &member.data)
            .any(Column::is_float)
        {
            for function in COMPARING {
                allow("float_equality", function);
            }
        }
    }

    /// `deployment` with what the sets of the documents hold of one another.
    ///
    /// # Panics
    ///
    /// Panics if a call of a generated function cannot be parsed.
    #[must_use]
    pub fn declare(&self, mut deployment: Deployment) -> Deployment {
        for (narrower, wider) in &self.sets_within {
            deployment = deployment
                .with_set_within(narrower, wider)
                .expect("a call of a generated function parses");
        }
        deployment
    }

    /// Excuses the findings the functions of the documents keep on purpose.
    pub fn allow(&self, constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
        for (rule, (schema, function)) in &self.allowed {
            constrainer.allow_function(
                rule,
                TargetName::new(function, true).with_schema(schema, true),
            );
        }
    }
}
