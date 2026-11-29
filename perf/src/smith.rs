//! SQLsmith runs as one login role per persona, and `sqlreduce` shrinks a
//! statement that the timeout cancels on both sides.

use std::{
    fmt::Write as _,
    process::{Command, Output},
    time::Duration,
};

use postgres::Client;

use crate::{
    database::{literal, quote},
    error::Error,
    generate::Persona,
};

/// How to start SQLsmith and `sqlreduce` and where they reach the server.
#[derive(Clone, Debug)]
pub struct Smith {
    /// Words run before each tool, such as `docker exec -i <container>`.
    pub prefix: Vec<String>,
    /// The `libpq` connection words the tools use, without database and user.
    pub server: String,
    pub max_queries: u64,
    pub seconds: u64,
}

/// The login role SQLsmith uses for `persona`.
#[must_use]
pub fn login(persona: &Persona) -> String {
    format!("perf_{}", persona.name)
}

/// Creates a login role per persona that becomes `app` with the persona's
/// settings when it connects to `database`.
///
/// # Errors
///
/// Returns the first error of the server.
pub fn prepare(client: &mut Client, database: &str, personas: &[Persona]) -> Result<(), Error> {
    for persona in personas {
        let role = quote(&login(persona));
        let mut statements = format!(
            "DROP ROLE IF EXISTS {role}; CREATE ROLE {role} LOGIN IN ROLE app;
             ALTER ROLE {role} IN DATABASE {database} SET role = 'app';",
            database = quote(database)
        );
        for (name, value) in &persona.settings {
            let _ = write!(
                statements,
                "ALTER ROLE {role} IN DATABASE {} SET {} = {};",
                quote(database),
                quote(name),
                literal(value)
            );
        }
        client.batch_execute(&statements)?;
    }
    Ok(())
}

impl Smith {
    fn target(&self, database: &str, persona: &Persona) -> String {
        format!("{} dbname={database} user={}", self.server, login(persona))
    }

    fn command(&self, words: &[String]) -> Result<Output, Error> {
        let mut all = self.prefix.iter().chain(words);
        let program = all.next().expect("a command has a program");
        let mut command = Command::new(program);
        command.args(all);
        command.output().map_err(|source| Error::Command {
            command: format!("{command:?}"),
            source,
        })
    }

    /// Runs SQLsmith on `database` as `persona` and returns every statement
    /// it generated.
    ///
    /// # Errors
    ///
    /// Returns the error starting SQLsmith or its failure.
    pub fn run(&self, database: &str, persona: &Persona, seed: u64) -> Result<Vec<String>, Error> {
        let output = self.command(&[
            "timeout".to_owned(),
            self.seconds.to_string(),
            "sqlsmith".to_owned(),
            format!("--target={}", self.target(database, persona)),
            format!("--seed={seed}"),
            format!("--max-queries={}", self.max_queries),
            "--exclude-catalog".to_owned(),
            "--dump-all-queries".to_owned(),
        ])?;
        // `timeout` exits with 124 when the wall-clock bound ends the run.
        if !output.status.success() && output.status.code() != Some(124) {
            return Err(Error::Smith(output.status));
        }
        Ok(statements(&String::from_utf8_lossy(&output.stdout)))
    }

    /// Reduces `statement` with `sqlreduce` while it still raises the
    /// cancellation sqlstate.
    ///
    /// # Errors
    ///
    /// Returns the error starting `sqlreduce`.
    pub fn reduce(
        &self,
        database: &str,
        persona: &Persona,
        statement: &str,
        timeout: Duration,
    ) -> Result<String, Error> {
        let output = self.command(&[
            "sqlreduce".to_owned(),
            "--database".to_owned(),
            self.target(database, persona),
            "--sqlstate".to_owned(),
            "--timeout".to_owned(),
            format!("{}ms", timeout.as_millis()),
            statement.to_owned(),
        ])?;
        let report = String::from_utf8_lossy(&output.stdout);
        let minimal: Vec<&str> = report
            .lines()
            .skip_while(|line| !line.starts_with("Minimal query"))
            .skip(1)
            .take_while(|line| !line.trim().is_empty())
            .collect();
        Ok(if output.status.success() && !minimal.is_empty() {
            minimal.join("\n")
        } else {
            statement.to_owned()
        })
    }
}

/// The statements of SQLsmith's output, each ending at a line ending in `;`.
fn statements(output: &str) -> Vec<String> {
    let mut found = Vec::new();
    let mut current = String::new();
    for line in output.lines() {
        current.push_str(line);
        current.push('\n');
        if line.trim_end().ends_with(';') {
            found.push(current.trim().trim_end_matches(';').to_owned());
            current.clear();
        }
    }
    found
}

#[cfg(test)]
mod tests {
    use super::statements;

    #[test]
    fn output_splits_at_lines_ending_a_statement() {
        let output = "select\n  1 as c0;\ninsert into t values (\n';' , 2);\nselect";
        assert_eq!(
            statements(output),
            ["select\n  1 as c0", "insert into t values (\n';' , 2)"]
        );
    }
}
