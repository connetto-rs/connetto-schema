//! Snapshots of the keys each persona reaches, and the policies and views
//! rewritten to read them, which admit the same rows at the cost of one
//! hashed probe.

use std::{fmt::Write as _, io::Read as _, ops::ControlFlow};

use postgres::Client;
use sqlparser::{
    ast::{TableFactor, Visit, Visitor},
    dialect::PostgreSqlDialect,
    parser::Parser,
};

use crate::{
    database::{literal, quote},
    error::Error,
    generate::Persona,
};

/// A command a policy applies to.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Command {
    Select,
    Insert,
    Update,
    Delete,
}

impl Command {
    const ALL: [Self; 4] = [Self::Select, Self::Insert, Self::Update, Self::Delete];

    const fn keyword(self) -> &'static str {
        match self {
            Self::Select => "SELECT",
            Self::Insert => "INSERT",
            Self::Update => "UPDATE",
            Self::Delete => "DELETE",
        }
    }

    const fn snapshotted(self) -> bool {
        !matches!(self, Self::Insert)
    }
}

/// One caller policy.
#[derive(Clone, Debug)]
pub struct Policy {
    pub name: String,
    pub permissive: bool,
    pub roles: Vec<String>,
    pub commands: Vec<Command>,
    pub using: Option<String>,
    pub check: Option<String>,
}

/// A table under row security with its caller policies.
#[derive(Clone, Debug)]
pub struct Table {
    pub schema: String,
    pub name: String,
    pub key: Vec<String>,
    pub policies: Vec<Policy>,
}

impl Table {
    #[must_use]
    pub fn qualified(&self) -> String {
        format!("{}.{}", self.schema, self.name)
    }

    fn quoted(&self) -> String {
        format!("{}.{}", quote(&self.schema), quote(&self.name))
    }

    /// The combined `USING` clause the server applies for `command`, or
    /// `None` when no permissive policy admits a row.
    fn combined(&self, command: Command, role: &str) -> Option<String> {
        let applying = || {
            self.policies
                .iter()
                .filter(move |policy| policy.commands.contains(&command))
                .filter(move |policy| {
                    policy
                        .roles
                        .iter()
                        .any(|applies| applies == role || applies == "public")
                })
        };
        let permissive: Vec<String> = applying()
            .filter(|policy| policy.permissive)
            .filter_map(|policy| policy.using.as_ref().map(|using| format!("({using})")))
            .collect();
        if permissive.is_empty() {
            return None;
        }
        let mut combined = format!("({})", permissive.join(" OR "));
        for using in applying()
            .filter(|policy| !policy.permissive)
            .filter_map(|policy| policy.using.as_ref())
        {
            let _ = write!(combined, " AND ({using})");
        }
        Some(combined)
    }
}

/// A view its callers read with its owner's rights.
#[derive(Clone, Debug)]
pub struct View {
    pub schema: String,
    pub name: String,
    pub owner: String,
    pub options: Vec<String>,
    pub columns: Vec<String>,
    pub definition: String,
    pub table: Table,
}

impl View {
    #[must_use]
    pub fn qualified(&self) -> String {
        format!("{}.{}", self.schema, self.name)
    }
}

/// What a localization swaps to its snapshot form.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Unit {
    Policy { table: usize, policy: usize },
    View(usize),
}

/// The tables and views a comparator rewrites in one database.
#[derive(Clone, Debug, Default)]
pub struct Catalog {
    pub tables: Vec<Table>,
    pub views: Vec<View>,
}

const TABLES: &str = "
SELECT namespace.nspname::text, class.relname::text,
  coalesce((SELECT array_agg(attribute.attname::text ORDER BY position.ordinality)
    FROM pg_index item CROSS JOIN unnest(item.indkey::int2[]) WITH ORDINALITY position (number, ordinality)
    JOIN pg_attribute attribute ON attribute.attrelid = item.indrelid AND attribute.attnum = position.number
    WHERE item.indrelid = class.oid AND item.indisprimary), '{}')
FROM pg_class class JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
WHERE class.relkind IN ('r', 'p') AND class.relrowsecurity
ORDER BY 1, 2";

const POLICIES: &str = "
SELECT policyname::text, permissive = 'PERMISSIVE', roles::text[], cmd, qual, with_check
FROM pg_policies
WHERE schemaname = $1 AND tablename = $2 AND (roles && ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated', 'public']::name[])
ORDER BY policyname";

const VIEWS: &str = "
SELECT namespace.nspname::text, class.relname::text, coalesce(class.reloptions, '{}'),
  (SELECT array_agg(attribute.attname::text ORDER BY attribute.attnum) FROM pg_attribute attribute
    WHERE attribute.attrelid = class.oid AND attribute.attnum > 0 AND NOT attribute.attisdropped),
  (SELECT array_agg(format('%s.%s', usage.table_schema, usage.table_name)) FROM information_schema.view_table_usage usage
    JOIN pg_namespace used_namespace ON used_namespace.nspname = usage.table_schema
    JOIN pg_class used ON used.relnamespace = used_namespace.oid AND used.relname = usage.table_name
    WHERE usage.view_schema = namespace.nspname AND usage.view_name = class.relname AND used.relkind IN ('r', 'p')),
  pg_get_viewdef(class.oid), pg_get_userbyid(class.relowner)::text
FROM pg_class class JOIN pg_namespace namespace ON namespace.oid = class.relnamespace
WHERE class.relkind = 'v'
  AND namespace.nspname NOT IN ('pg_catalog', 'information_schema')
  AND EXISTS (SELECT 1 FROM unnest(ARRAY['anon', 'authenticated', 'bot_installation', 'bot', 'delegated']) caller(role)
    WHERE has_table_privilege(caller.role, class.oid, 'SELECT'))
  AND NOT coalesce('security_invoker=true' = ANY (class.reloptions), false)
  AND NOT EXISTS (SELECT FROM pg_depend member
    WHERE member.classid = 'pg_class'::regclass AND member.objid = class.oid AND member.deptype = 'e')
ORDER BY 1, 2";

impl Catalog {
    /// Reads the tables under row security and the views read with their
    /// owner's rights.
    ///
    /// # Errors
    ///
    /// Returns a catalog read error, a table or view with no key, or an
    /// `UPDATE` or `DELETE` policy that reads its own table.
    pub fn read(client: &mut Client) -> Result<Self, Error> {
        let mut catalog = Self::default();
        for row in client.query(TABLES, &[])? {
            let table = table(client, row.get(0), row.get(1), row.get(2))?;
            if !table.policies.is_empty() {
                catalog.tables.push(table);
            }
        }
        for row in client.query(VIEWS, &[])? {
            let schema: String = row.get(0);
            let name: String = row.get(1);
            let relation = format!("{schema}.{name}");
            let columns: Vec<String> = row.get(3);
            let underlying: Vec<String> = row.get::<_, Option<Vec<String>>>(4).unwrap_or_default();
            let [underlying] = underlying.as_slice() else {
                return Err(Error::NoKey { relation });
            };
            let Some((table_schema, table_name)) = underlying.split_once('.') else {
                return Err(Error::NoKey { relation });
            };
            let key = primary_key(client, table_schema, table_name)?;
            if key.is_empty() || !key.iter().all(|column| columns.contains(column)) {
                return Err(Error::NoKey { relation });
            }
            catalog.views.push(View {
                schema,
                name,
                owner: row.get(6),
                options: row.get(2),
                columns,
                definition: row.get(5),
                table: Table {
                    schema: table_schema.to_owned(),
                    name: table_name.to_owned(),
                    key,
                    policies: Vec::new(),
                },
            });
        }
        Ok(catalog)
    }

    /// Every unit a localization may swap.
    #[must_use]
    pub fn units(&self) -> Vec<Unit> {
        let policies = self.tables.iter().enumerate().flat_map(|(table, entry)| {
            (0..entry.policies.len()).map(move |policy| Unit::Policy { table, policy })
        });
        policies
            .chain((0..self.views.len()).map(Unit::View))
            .collect()
    }

    /// The name a report gives `unit`.
    #[must_use]
    pub fn name(&self, unit: &Unit) -> String {
        match unit {
            Unit::Policy { table, policy } => {
                let table = &self.tables[*table];
                format!(
                    "policy {} on {}",
                    table.policies[*policy].name,
                    table.qualified()
                )
            }
            Unit::View(view) => format!("view {}", self.views[*view].qualified()),
        }
    }

    /// Whether an expression of `unit` calls the schema-qualified `function`
    /// itself, as opposed to through another helper.
    #[must_use]
    pub fn calls(&self, unit: &Unit, function: &str) -> bool {
        match unit {
            Unit::Policy { table, policy } => {
                let policy = &self.tables[*table].policies[*policy];
                [&policy.using, &policy.check]
                    .into_iter()
                    .flatten()
                    .any(|expression| names_call(expression, function))
            }
            Unit::View(view) => names_call(&self.views[*view].definition, function),
        }
    }

    /// The name of the relation whose scans in a plan make `unit` a
    /// candidate, unqualified as plans without `VERBOSE` name it.
    #[must_use]
    pub fn relation(&self, unit: &Unit) -> &str {
        match unit {
            Unit::Policy { table, .. } => &self.tables[*table].name,
            Unit::View(view) => &self.views[*view].table.name,
        }
    }

    /// Writes the keys every persona reaches into the `reach` schema, as a
    /// superuser so that `authenticated` never sees the schema.
    ///
    /// # Errors
    ///
    /// Returns the first error of the server.
    pub fn snapshot(&self, client: &mut Client, personas: &[Persona]) -> Result<(), Error> {
        client.batch_execute("DROP SCHEMA IF EXISTS reach CASCADE; CREATE SCHEMA reach")?;
        for table in &self.tables {
            for command in Command::ALL
                .into_iter()
                .filter(|command| command.snapshotted())
            {
                let reach = reach_table(&table.schema, &table.name, command);
                create(client, &reach, table)?;
                for persona in personas {
                    let Some(combined) = table.combined(command, persona.role()) else {
                        continue;
                    };
                    let privilege = client.query_one(
                        "SELECT CASE WHEN $3 = 'UPDATE' THEN has_any_column_privilege($1, $2, $3) ELSE has_table_privilege($1, $2, $3) END",
                        &[&persona.role(), &table.qualified(), &command.keyword()],
                    )?;
                    if !privilege.get::<_, bool>(0) {
                        continue;
                    }
                    let (setup, select) = if command == Command::Select {
                        (
                            format!("GRANT SELECT ON {} TO {};", table.quoted(), persona.role()),
                            format!(
                                "SELECT {{persona}}, {} FROM {}",
                                keys(&table.key),
                                table.quoted()
                            ),
                        )
                    } else {
                        (
                            format!(
                                "ALTER TABLE {0} DISABLE ROW LEVEL SECURITY; GRANT SELECT ON {0} TO {1};",
                                table.quoted(),
                                persona.role()
                            ),
                            format!(
                                "SELECT {{persona}}, {} FROM {} WHERE {combined}",
                                keys(&table.key),
                                table.quoted()
                            ),
                        )
                    };
                    copy(client, persona, &setup, &select, &reach)?;
                }
                finish(client, &reach, &table.key)?;
            }
        }
        for view in &self.views {
            let reach = reach_table(&view.schema, &view.name, Command::Select);
            create(client, &reach, &view.table)?;
            for persona in personas {
                let privilege = client.query_one(
                    "SELECT has_table_privilege($1, $2, 'SELECT')",
                    &[&persona.role(), &format!("{}.{}", view.schema, view.name)],
                )?;
                if !privilege.get::<_, bool>(0) {
                    continue;
                }
                let select = format!(
                    "SELECT {{persona}}, {} FROM {}.{}",
                    keys(&view.table.key),
                    quote(&view.schema),
                    quote(&view.name)
                );
                copy(client, persona, "", &select, &reach)?;
            }
            finish(client, &reach, &view.table.key)?;
        }
        Ok(())
    }

    /// Statements that give `units` their snapshot form, for a rolled-back
    /// transaction or for the comparator database.
    #[must_use]
    pub fn swap(&self, units: &[Unit]) -> Vec<String> {
        let mut statements = vec![
            "GRANT USAGE ON SCHEMA reach TO anon, authenticated, bot_installation, bot, delegated, authz_writer; GRANT SELECT ON ALL TABLES IN SCHEMA reach TO anon, authenticated, bot_installation, bot, delegated, authz_writer"
                .to_owned(),
        ];
        for unit in units {
            match unit {
                Unit::Policy { table, policy } => {
                    let table = &self.tables[*table];
                    statements.push(Self::swap_policy(table, &table.policies[*policy]));
                }
                Unit::View(view) => statements.push(swap_view(&self.views[*view])),
            }
        }
        statements
    }

    fn swap_policy(table: &Table, policy: &Policy) -> String {
        let mut statement = format!("DROP POLICY {} ON {};", quote(&policy.name), table.quoted());
        let roles: Vec<String> = policy
            .roles
            .iter()
            .map(|role| {
                if role == "public" {
                    role.clone()
                } else {
                    quote(role)
                }
            })
            .collect();
        for command in &policy.commands {
            let using = command.snapshotted().then(|| {
                format!(
                    " USING ({})",
                    member(
                        &table.key,
                        &reach_table(&table.schema, &table.name, *command)
                    )
                )
            });
            let check = matches!(command, Command::Insert | Command::Update)
                .then_some(" WITH CHECK (true)");
            let _ = write!(
                statement,
                "CREATE POLICY {} ON {} AS {} FOR {} TO {}{}{};",
                quote(&format!(
                    "{} {}",
                    policy.name,
                    command.keyword().to_lowercase()
                )),
                table.quoted(),
                if policy.permissive {
                    "PERMISSIVE"
                } else {
                    "RESTRICTIVE"
                },
                command.keyword(),
                roles.join(", "),
                using.unwrap_or_default(),
                check.unwrap_or_default(),
            );
        }
        statement
    }
}

/// Whether `expression` calls the schema-qualified `function`, whose schema
/// the server leaves out when it is on the search path.
fn names_call(expression: &str, function: &str) -> bool {
    let bare = function.rsplit_once('.').map_or(function, |(_, name)| name);
    expression.contains(&format!("{function}("))
        || expression
            .match_indices(&format!("{bare}("))
            .any(|(at, _)| {
                !expression[..at].ends_with(|before: char| {
                    before.is_alphanumeric() || matches!(before, '_' | '$' | '.' | '"')
                })
            })
}

fn table(
    client: &mut Client,
    schema: String,
    name: String,
    key: Vec<String>,
) -> Result<Table, Error> {
    let mut policies = Vec::new();
    for row in client.query(POLICIES, &[&schema, &name])? {
        let command: String = row.get(3);
        let commands = match command.as_str() {
            "ALL" => Command::ALL.to_vec(),
            other => Command::ALL
                .into_iter()
                .filter(|candidate| candidate.keyword() == other)
                .collect(),
        };
        policies.push(Policy {
            name: row.get(0),
            permissive: row.get(1),
            roles: row.get(2),
            commands,
            using: row.get(4),
            check: row.get(5),
        });
    }
    let relation = format!("{schema}.{name}");
    if !policies.is_empty() && key.is_empty() {
        return Err(Error::NoKey { relation });
    }
    for policy in &policies {
        if policy
            .commands
            .iter()
            .any(|command| matches!(command, Command::Update | Command::Delete))
            && let Some(using) = &policy.using
            && mentions(&name, using)?
        {
            return Err(Error::SelfReference {
                policy: policy.name.clone(),
                relation,
            });
        }
    }
    Ok(Table {
        schema,
        name,
        key,
        policies,
    })
}

/// Whether an expression reads a table with the given unqualified name.
fn mentions(word: &str, text: &str) -> Result<bool, Error> {
    struct OwnTable<'a>(&'a str);
    impl Visitor for OwnTable<'_> {
        type Break = ();

        /// Stops at a read of the policy's table.
        fn pre_visit_table_factor(&mut self, table: &TableFactor) -> ControlFlow<()> {
            if let TableFactor::Table {
                name, args: None, ..
            } = table
                && let Some(name) = name.0.last().and_then(|part| part.as_ident())
                && if name.quote_style.is_some() {
                    name.value == self.0
                } else {
                    name.value.eq_ignore_ascii_case(self.0)
                }
            {
                return ControlFlow::Break(());
            }
            ControlFlow::Continue(())
        }
    }
    let expression = Parser::new(&PostgreSqlDialect {})
        .try_with_sql(text)?
        .parse_expr()?;
    Ok(expression.visit(&mut OwnTable(word)).is_break())
}

fn primary_key(client: &mut Client, schema: &str, name: &str) -> Result<Vec<String>, Error> {
    let row = client.query_one(
        "SELECT coalesce((SELECT array_agg(attribute.attname::text ORDER BY position.ordinality)
           FROM pg_index item CROSS JOIN unnest(item.indkey::int2[]) WITH ORDINALITY position (number, ordinality)
           JOIN pg_attribute attribute ON attribute.attrelid = item.indrelid AND attribute.attnum = position.number
           WHERE item.indrelid = format('%I.%I', $1::text, $2::text)::regclass AND item.indisprimary), '{}')",
        &[&schema, &name],
    )?;
    Ok(row.get(0))
}

fn reach_table(schema: &str, name: &str, command: Command) -> String {
    format!(
        "reach.{}",
        quote(&format!(
            "{schema}.{name}.{}",
            command.keyword().to_lowercase()
        ))
    )
}

fn keys(key: &[String]) -> String {
    key.iter()
        .map(|column| quote(column))
        .collect::<Vec<_>>()
        .join(", ")
}

fn member(key: &[String], reach: &str) -> String {
    format!(
        "({}) IN (SELECT {} FROM {reach} WHERE persona = current_setting('perf.persona'))",
        keys(key),
        keys(key)
    )
}

fn create(client: &mut Client, reach: &str, table: &Table) -> Result<(), Error> {
    client.batch_execute(&format!(
        "CREATE TABLE {reach} WITH (autovacuum_enabled = false) AS SELECT NULL::text AS persona, {} FROM {} WITH NO DATA",
        keys(&table.key),
        table.quoted()
    ))?;
    Ok(())
}

fn finish(client: &mut Client, reach: &str, key: &[String]) -> Result<(), Error> {
    client.batch_execute(&format!("CREATE INDEX ON {reach} (persona, {})", keys(key)))?;
    Ok(())
}

/// Copies the persona's visible rows into `reach` within a rolled-back transaction.
fn copy(
    client: &mut Client,
    persona: &Persona,
    setup: &str,
    select: &str,
    reach: &str,
) -> Result<(), Error> {
    let mut rows = Vec::new();
    {
        let mut transaction = client.transaction()?;
        transaction.batch_execute(setup)?;
        transaction.batch_execute(persona.set_role_statement())?;
        for (name, value) in &persona.settings {
            transaction.batch_execute(&format!(
                "SELECT set_config({}, {}, true)",
                literal(name),
                literal(value)
            ))?;
        }
        let select = select.replace("{persona}", &literal(&persona.name));
        transaction
            .copy_out(&format!("COPY ({select}) TO STDOUT"))?
            .read_to_end(&mut rows)
            .map_err(|source| Error::Command {
                command: format!("COPY ({select}) TO STDOUT"),
                source,
            })?;
        transaction.rollback()?;
    }
    let mut writer = client.copy_in(&format!("COPY {reach} FROM STDIN"))?;
    std::io::Write::write_all(&mut writer, &rows).map_err(|source| Error::Command {
        command: format!("COPY {reach} FROM STDIN"),
        source,
    })?;
    writer.finish()?;
    Ok(())
}

fn swap_view(view: &View) -> String {
    let columns = view
        .columns
        .iter()
        .map(|column| quote(column))
        .collect::<Vec<_>>()
        .join(", ");
    let options = if view.options.is_empty() {
        String::new()
    } else {
        format!(" WITH ({})", view.options.join(", "))
    };
    let reach = reach_table(&view.schema, &view.name, Command::Select);
    format!(
        "GRANT USAGE ON SCHEMA reach TO {owner}; GRANT SELECT ON {reach} TO {owner}; CREATE OR REPLACE VIEW {}.{}{options} AS SELECT {columns} FROM {} WHERE {}",
        quote(&view.schema),
        quote(&view.name),
        view.table.quoted(),
        member(&view.table.key, &reach),
        owner = quote(&view.owner),
    )
}

#[cfg(test)]
mod tests {
    use super::{Catalog, Command, Policy, Table, Unit, mentions, names_call};

    fn policy(name: &str, permissive: bool, commands: &[Command], using: Option<&str>) -> Policy {
        Policy {
            name: name.to_owned(),
            permissive,
            roles: vec!["authenticated".to_owned()],
            commands: commands.to_vec(),
            using: using.map(str::to_owned),
            check: None,
        }
    }

    #[test]
    fn helpers_called_in_with_check_belong_to_the_policy() {
        let insert = Policy {
            check: Some(
                "(organization_namespace_id, organization_id, parent_kind) IN (SELECT * FROM authz.organization_kinds_with('admin'))"
                    .to_owned(),
            ),
            ..policy("resources_insert", true, &[Command::Insert], None)
        };
        let catalog = Catalog {
            tables: vec![Table {
                schema: "public".to_owned(),
                name: "resources".to_owned(),
                key: vec!["id".to_owned()],
                policies: vec![insert],
            }],
            views: Vec::new(),
        };
        let unit = Unit::Policy {
            table: 0,
            policy: 0,
        };
        assert!(catalog.calls(&unit, "authz.organization_kinds_with"));
        assert!(!catalog.calls(&unit, "public.organization_kinds_with"));
        assert!(!catalog.calls(&unit, "authz.resources_select"));
    }

    #[test]
    fn a_helper_on_the_search_path_is_found_without_its_schema() {
        let expression = "((id IN ( SELECT readable_runs.id FROM readable_runs() readable_runs)))";
        assert!(names_call(expression, "public.readable_runs"));
        assert!(!names_call(expression, "public.runs"));
    }

    #[test]
    fn combined_clauses_follow_the_server_rules() {
        let table = Table {
            schema: "public".to_owned(),
            name: "grants".to_owned(),
            key: vec!["id".to_owned()],
            policies: vec![
                policy("a", true, &[Command::Select, Command::Update], Some("x")),
                policy("b", true, &[Command::Update], Some("y")),
                policy("c", false, &[Command::Update], Some("z")),
                policy("d", true, &[Command::Delete], None),
            ],
        };
        assert_eq!(
            table.combined(Command::Select, "authenticated").as_deref(),
            Some("((x))")
        );
        assert_eq!(
            table.combined(Command::Update, "authenticated").as_deref(),
            Some("((x) OR (y)) AND (z)")
        );
        assert_eq!(table.combined(Command::Delete, "authenticated"), None);
        assert_eq!(table.combined(Command::Select, "delegated"), None);
    }

    /// A table name passed as a literal does not read the policy's table.
    #[test]
    fn policy_table_name_in_a_string_is_not_a_self_reference() {
        let deletion = policy(
            "app_installations_bot_delete",
            true,
            &[Command::Delete],
            Some("authz.list_allows('app_installations', 'delete')"),
        );
        assert!(!mentions("app_installations", deletion.using.as_deref().unwrap()).unwrap());
    }

    #[test]
    fn own_table_names_are_found_only_as_whole_relation_names() {
        assert!(mentions("grants", "EXISTS (SELECT 1 FROM grants g)").unwrap());
        assert!(mentions("grants", "id IN (SELECT id FROM public.grants)").unwrap());
        assert!(mentions("grants", "EXISTS (SELECT 1 FROM \"grants\")").unwrap());
        assert!(!mentions("grants", "x IN (SELECT resource_id FROM user_grants)").unwrap());
        assert!(!mentions("grants", "authz.grants(id)").unwrap());
        assert!(!mentions("grants", "EXISTS (SELECT 1 FROM authz.grants())").unwrap());
    }
}
