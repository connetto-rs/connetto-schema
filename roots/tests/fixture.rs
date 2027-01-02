//! Generates the documents of the fixture application on a leased `PostgreSQL`
//! 18 cluster, compares them with the committed ones and lints the result.

use std::{
    collections::BTreeSet,
    error::Error,
    fs,
    num::NonZeroUsize,
    path::{Path, PathBuf},
};

use connetto_schema_lint::{
    SCHEMAS, constrainer, deployment, reader_bootstrap, reader_revokes,
    sql_traits::traits::{DatabaseLike, FunctionLike},
    sqlippy::prelude::*,
};
use connetto_schema_roots::{
    Declarations, Finding, LintFacts, ReadCarrying, Root, check, generate,
};
use connetto_schema_source::{bootstrap, slices};
use pg_diesel::{
    PgDieselDatabase,
    test_support::{ClusterSource, Lease, Pool, TestDatabase},
};

/// Tables of the fixture application whose rows belong to an organization.
const TENANT_TABLES: [&str; 16] = [
    "kitchens",
    "recipes",
    "baking_recipes",
    "parameters",
    "parameter_choices",
    "recipe_parameters",
    "recipe_steps",
    "recipe_step_orders",
    "recipe_step_recipes",
    "recipes_conflicts",
    "baking_recipes_conflicts",
    "parameters_conflicts",
    "parameter_choices_conflicts",
    "recipe_parameters_conflicts",
    "recipe_steps_conflicts",
    "recipe_step_recipes_conflicts",
];

fn declarations() -> Declarations {
    Declarations::default()
        .with_root(
            Root::new("public", "recipes")
                .with_freeze_check("public", "require_publishable_recipe"),
        )
        .with_read_carrying(ReadCarrying::new(
            "public",
            "recipe_step_recipes",
            "recipe_step_recipes_used_recipe_fkey",
        ))
}

/// The findings on `declarations` once `change` is applied to the fixture.
fn findings_after(
    lease: &Lease,
    fixture: &TestDatabase<'_>,
    change: &str,
    declarations: &Declarations,
) -> Result<Vec<Finding>, Box<dyn Error>> {
    let database = lease.create_database_from(fixture)?;
    database.apply(change)?;
    Ok(check(&database.read(SCHEMAS)?, declarations)?)
}

fn directory() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("fixture")
}

fn pool() -> Pool {
    Pool::new(
        ClusterSource::from_env(),
        std::env::temp_dir(),
        NonZeroUsize::MIN,
    )
}

/// The fixture application on the core, over a cluster holding its roles.
fn fixture(lease: &Lease) -> Result<TestDatabase<'_>, Box<dyn Error>> {
    let fixture = lease.create_database()?;
    fixture.apply(&(slices()? + &reader_revokes()))?;
    fixture.apply(&fs::read_to_string(directory().join("up.sql"))?)?;
    Ok(fixture)
}

/// Excuses the findings the tables and keys of the fixture keep on purpose.
fn allow(constrainer: &mut DefaultConstrainer<PgDieselDatabase>) {
    let table = |name| TargetName::new(name, false);
    // Choices without a rank stand beside one another.
    constrainer.allow_table("nullable_unique_column", table("parameter_choices"));
    // A live row is pinned as `ownable` in a key onto its own table.
    constrainer.allow_column("homogeneous_column", table("recipes"), "live_kind");
    // `pg2sqlite` refuses a `NUMERIC` without a scale.
    constrainer.allow_column("scaled_numeric", table("recipes"), "weight");
    for side in ["base_weight", "live_weight", "fork_weight"] {
        constrainer.allow_column("scaled_numeric", table("recipes_conflicts"), side);
    }
    // Only the key of a resource, a parameter's owner or a kitchen of the writer's organization is told.
    for (name, key) in [
        (
            "recipes",
            "recipes_organization_namespace_id_organization_id_live_nam_fkey",
        ),
        (
            "baking_recipes",
            "baking_recipes_organization_namespace_id_organization_id_n_fkey",
        ),
        (
            "parameters",
            "parameters_organization_namespace_id_organization_id_owner_fkey",
        ),
        ("parameter_choices", "parameter_choices_owner_fkey"),
        ("recipe_steps", "recipe_steps_kitchen_fkey"),
    ] {
        constrainer.allow_foreign_key("foreign_key_existence_oracle", table(name), key);
    }
    // Archiving a resource archives its rows, moving a recipe moves its copies, and changing
    // a step or a parameter changes what repeats its value.
    for (name, key) in [
        (
            "recipes",
            "recipes_organization_namespace_id_organization_id_live_nam_fkey",
        ),
        (
            "baking_recipes",
            "baking_recipes_organization_namespace_id_organization_id_n_fkey",
        ),
        ("recipe_steps", "recipe_steps_archived_fkey"),
        ("recipe_step_recipes", "recipe_step_recipes_position_fkey"),
    ] {
        constrainer.allow_foreign_key("copied_column_through_superkey", table(name), key);
    }
    for (name, key) in [
        (
            "recipes",
            "recipes_organization_namespace_id_organization_id_namespac_fkey",
        ),
        (
            "recipes",
            "recipes_organization_namespace_id_organization_id_live_nam_fkey",
        ),
        (
            "baking_recipes",
            "baking_recipes_organization_namespace_id_organization_id_n_fkey",
        ),
        ("recipe_steps", "recipe_steps_measured_fkey"),
        ("recipe_step_recipes", "recipe_step_recipes_position_fkey"),
    ] {
        constrainer.allow_referential_action(
            "cascade_into_row_level_security_table",
            table(name),
            key,
            ReferentialEvent::Update,
        );
    }
    // Deleting a row deletes the rows it owns.
    for (name, key) in [
        (
            "parameters",
            "parameters_organization_namespace_id_organization_id_owner_fkey",
        ),
        ("parameter_choices", "parameter_choices_owner_fkey"),
        ("parameter_choices", "parameter_choices_parameter_fkey"),
        ("recipe_parameters", "recipe_parameters_parameter_fkey"),
        (
            "recipe_step_orders",
            "recipe_step_orders_recipe_namespace_id_recipe_id_earlier_s_fkey",
        ),
        (
            "recipe_step_orders",
            "recipe_step_orders_recipe_namespace_id_recipe_id_later_ste_fkey",
        ),
        (
            "recipe_step_recipes",
            "recipe_step_recipes_recipe_namespace_id_recipe_id_step_nam_fkey",
        ),
    ] {
        constrainer.allow_referential_action(
            "cascade_into_row_level_security_table",
            table(name),
            key,
            ReferentialEvent::Delete,
        );
    }
}

#[test]
fn the_fixture_documents_are_generated_and_lint_clean() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    let cluster = lease.create_database()?;
    cluster.apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;

    let generated = generate(&fixture.read(SCHEMAS)?, &declarations())?;
    for (name, document) in [
        ("generated.sql", &generated.roots),
        ("generated_server_only.sql", &generated.server_only),
    ] {
        let committed = directory().join(name);
        if std::env::var_os("ROOTS_WRITE").is_some() {
            fs::write(&committed, document)?;
        }
        assert!(
            fs::read_to_string(&committed)? == *document,
            "roots/fixture/{name} is stale, rerun this test with ROOTS_WRITE=1"
        );
    }

    let applied = lease.create_database_from(&fixture)?;
    applied.apply(&generated.roots)?;
    applied.apply(&generated.server_only)?;
    let applied = applied.read(SCHEMAS)?;
    assert!(
        generate(&applied, &declarations())? == generated,
        "the applied documents change what is generated"
    );
    let mut deployment = deployment(&cluster.read(SCHEMAS)?);
    for table in TENANT_TABLES {
        deployment = deployment.with_tenant_key(
            "public",
            table,
            ["organization_namespace_id", "organization_id"],
        );
    }
    let facts = LintFacts::read(&applied, &declarations())?;
    assert_eq!(
        facts,
        LintFacts::read(&fixture.read(SCHEMAS)?, &declarations())?,
        "the applied documents change their own facts"
    );
    let mut constrainer = constrainer(facts.declare(deployment));
    facts.allow(&mut constrainer);
    allow(&mut constrainer);
    let reported: Vec<String> = constrainer
        .diagnostics(&applied)
        .iter()
        .map(ToString::to_string)
        .collect();
    assert!(reported.is_empty(), "{}", reported.join("\n"));
    lease.close()?;
    Ok(())
}

/// The functions `document` adds to `database`.
fn functions_added(
    database: &TestDatabase<'_>,
    document: &str,
) -> Result<BTreeSet<String>, Box<dyn Error>> {
    let names = || -> Result<BTreeSet<String>, Box<dyn Error>> {
        Ok(database
            .read(SCHEMAS)?
            .functions()
            .map(|function| function.name().to_owned())
            .collect())
    };
    let before = names()?;
    database.apply(document)?;
    Ok(names()?.difference(&before).cloned().collect())
}

/// The roots document applies without the other and adds only what its
/// policies and triggers call, so a replica never meets a request.
#[test]
fn the_requests_are_in_the_server_only_document() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    let generated = generate(&fixture.read(SCHEMAS)?, &declarations())?;
    assert_eq!(
        functions_added(&fixture, &generated.roots)?,
        BTreeSet::from(
            [
                "check_claimed_field",
                "check_stored_field",
                "held_baking_recipes",
                "held_baking_recipes_conflicts",
                "held_parameter_choices",
                "held_parameter_choices_conflicts",
                "held_parameters",
                "held_parameters_conflicts",
                "held_recipe_parameters",
                "held_recipe_parameters_conflicts",
                "held_recipe_step_orders",
                "held_recipe_step_recipes",
                "held_recipe_step_recipes_conflicts",
                "held_recipe_steps",
                "held_recipe_steps_conflicts",
                "held_recipes",
                "held_recipes_conflicts",
                "known_parameter_choices",
                "known_parameters",
                "known_recipe_parameters",
                "known_recipe_steps",
                "readable_recipes",
                "record_recipes_extension_audit_event",
                "record_recipes_extension_deletes",
                "text_recipe_steps",
                "text_recipes",
                "writable_recipes",
                "writable_recipes_forks",
            ]
            .map(str::to_owned)
        )
    );
    assert_eq!(
        functions_added(&fixture, &generated.server_only)?,
        BTreeSet::from(
            [
                "accept_recipes",
                "changed_recipes",
                "close_acceptance_recipes",
                "close_refresh_recipes",
                "connetto_accept",
                "connetto_dismiss",
                "connetto_fork",
                "connetto_publication",
                "connetto_publish",
                "connetto_refresh",
                "connetto_submit",
                "connetto_withdraw",
                "copy_recipes",
                "dismiss_recipes",
                "divergences_recipes",
                "fork_recipes",
                "freeze_recipes",
                "merge_recipes",
                "move_recipes",
                "open_acceptance_recipes",
                "open_publication",
                "open_refresh_recipes",
                "propose_recipes",
                "refresh_recipes",
                "submit_recipes",
                "used_roots",
                "wait_for_merge",
                "withdraw_recipes",
            ]
            .map(str::to_owned)
        )
    );
    lease.close()?;
    Ok(())
}

#[test]
fn rows_waiting_for_a_unique_value_are_selected_minimally() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    fixture.apply(
        "CREATE TABLE recipe_sections (
           recipe_namespace_id UUID NOT NULL, recipe_id UUID NOT NULL, namespace_id UUID NOT NULL, id UUID NOT NULL,
           root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
           organization_namespace_id UUID NOT NULL, organization_id UUID NOT NULL,
           title TEXT NOT NULL CHECK (title <> '' AND length(title) <= 255),
           previous_namespace_id UUID, previous_id UUID,
           PRIMARY KEY (recipe_namespace_id, recipe_id, namespace_id, id),
           UNIQUE (recipe_namespace_id, recipe_id, title),
           FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
             REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
           FOREIGN KEY (recipe_namespace_id, recipe_id, previous_namespace_id, previous_id) REFERENCES recipe_sections);
         CREATE UNIQUE INDEX ON recipe_sections (recipe_namespace_id, recipe_id, previous_namespace_id, previous_id)
           WHERE previous_id IS NOT NULL AND title <> 'appendix';
         ALTER TABLE recipe_sections ENABLE ROW LEVEL SECURITY;
         ALTER TABLE recipe_sections FORCE ROW LEVEL SECURITY;
         GRANT SELECT, INSERT, UPDATE (title, previous_namespace_id, previous_id), DELETE ON recipe_sections TO authenticated;
         ALTER TABLE recipe_steps ADD UNIQUE (recipe_namespace_id, recipe_id, instruction)",
    )?;
    let generated = generate(&fixture.read(SCHEMAS)?, &declarations())?;
    fixture.apply(&(generated.roots + &generated.server_only))?;
    let database = fixture.read(SCHEMAS)?;
    let constrainers: [GenericConstrainer<PgDieselDatabase>; 2] = [
        NonminimalBooleanExpression::default().into(),
        RedundantTerm::default().into(),
    ];
    let reported: Vec<String> = constrainers
        .iter()
        .flat_map(|constrainer| constrainer.diagnostics(&database))
        .map(|diagnostic| diagnostic.to_string())
        .collect();
    assert!(reported.is_empty(), "{}", reported.join("\n"));
    lease.close()?;
    Ok(())
}

/// Read carries from a root of one schema through a revision of another root to
/// the revision that one names, and a writer names a row of another root that
/// someone else minted.
#[test]
fn references_reach_across_roots() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    fixture.apply(&fs::read_to_string(directory().join("menus.sql"))?)?;
    let declarations = declarations()
        .with_root(Root::new("Menus", "order"))
        .with_read_carrying(ReadCarrying::new("Menus", "courses", "courses_recipe_fkey"));
    let schemas = SCHEMAS.iter().copied().chain(["Menus"]);
    let generated = generate(&fixture.read(schemas)?, &declarations)?;
    fixture.apply(&(generated.roots + &generated.server_only))?;
    let helpers = directory().join("../../tests/fixture.sql");
    fixture.apply(
        &(fs::read_to_string(helpers)? + &fs::read_to_string(directory().join("menus_check.sql"))?),
    )?;
    lease.close()?;
    Ok(())
}

/// A claim on either owner refuses to move a row between two, and two tables
/// of one name cannot share the function that checks it.
#[test]
fn a_held_owner_neither_loses_nor_gains_a_row() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    fixture.apply(&fs::read_to_string(directory().join("shelves.sql"))?)?;
    let generated = generate(&fixture.read(SCHEMAS)?, &declarations())?;
    fixture.apply(&generated.roots)?;
    let helpers = directory().join("../../tests/fixture.sql");
    fixture.apply(
        &(fs::read_to_string(helpers)?
            + &fs::read_to_string(directory().join("shelves_check.sql"))?),
    )?;
    fixture.apply(
        r#"CREATE SCHEMA "Menus";
        CREATE TABLE "Menus".shelves (namespace_id UUID, id UUID, kitchen_namespace_id UUID, kitchen_id UUID,
          PRIMARY KEY (namespace_id, id),
          FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
        GRANT INSERT ON "Menus".shelves TO authenticated"#,
    )?;
    let schemas = SCHEMAS.iter().copied().chain(["Menus"]);
    assert_eq!(
        check(&fixture.read(schemas)?, &declarations())?,
        [Finding::SameName {
            name: "shelves".to_owned()
        }]
    );
    lease.close()?;
    Ok(())
}

/// A root `table` of the schema `Menus` that holds only text.
fn text_root(table: &str) -> String {
    format!(
        r#"CREATE TABLE "Menus"."{table}" (
          namespace_id UUID NOT NULL, id UUID NOT NULL, kind authz.resource_kind NOT NULL DEFAULT 'ownable',
          organization_namespace_id UUID NOT NULL, organization_id UUID NOT NULL,
          live_namespace_id UUID NOT NULL, live_id UUID NOT NULL,
          live_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
          title TEXT NOT NULL,
          PRIMARY KEY (namespace_id, id), UNIQUE (namespace_id, id, kind, organization_namespace_id, organization_id),
          FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, kind)
            REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
          FOREIGN KEY (live_namespace_id, live_id, live_kind, organization_namespace_id, organization_id)
            REFERENCES "Menus"."{table}" (namespace_id, id, kind, organization_namespace_id, organization_id) DEFERRABLE INITIALLY DEFERRED);
        ALTER TABLE "Menus"."{table}" ENABLE ROW LEVEL SECURITY;
        ALTER TABLE "Menus"."{table}" FORCE ROW LEVEL SECURITY;
        GRANT SELECT, INSERT, UPDATE (title) ON "Menus"."{table}" TO authenticated;"#
    )
}

/// A root whose table stands alone and one that owns a table, neither read
/// through a reference nor holding a float, beside the root that has it all.
#[test]
fn the_facts_of_a_root_name_only_what_it_raises() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    let cluster = lease.create_database()?;
    cluster.apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    fixture.apply(&format!(
        r#"CREATE SCHEMA "Menus"; GRANT USAGE ON SCHEMA "Menus" TO authenticated; {} {}
        CREATE TABLE "Menus"."Card lines" (
          card_namespace_id UUID NOT NULL, card_id UUID NOT NULL, namespace_id UUID NOT NULL, id UUID NOT NULL,
          root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
          organization_namespace_id UUID NOT NULL, organization_id UUID NOT NULL, line TEXT NOT NULL,
          PRIMARY KEY (card_namespace_id, card_id, namespace_id, id),
          FOREIGN KEY (card_namespace_id, card_id, root_kind, organization_namespace_id, organization_id)
            REFERENCES "Menus"."Card" (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE);
        ALTER TABLE "Menus"."Card lines" ENABLE ROW LEVEL SECURITY;
        ALTER TABLE "Menus"."Card lines" FORCE ROW LEVEL SECURITY;
        GRANT SELECT, INSERT, UPDATE (line), DELETE ON "Menus"."Card lines" TO authenticated;"#,
        text_root("Dish"),
        text_root("Card"),
    ))?;
    let declarations = declarations()
        .with_root(Root::new("Menus", "Dish"))
        .with_root(Root::new("Menus", "Card"));
    let schemas = || SCHEMAS.iter().copied().chain(["Menus"]);
    let generated = generate(&fixture.read(schemas())?, &declarations)?;
    fixture.apply(&(generated.roots + &generated.server_only))?;
    let applied = fixture.read(schemas())?;
    let facts = LintFacts::read(&applied, &declarations)?;
    let mut constrainer = constrainer(facts.declare(deployment(&cluster.read(SCHEMAS)?)));
    facts.allow(&mut constrainer);
    // The tables here state nothing else about themselves, so only what the facts answer for counts.
    let reported: Vec<String> = constrainer
        .diagnostics(&applied)
        .iter()
        .map(ToString::to_string)
        .filter(|finding| {
            let first = finding.lines().next().unwrap_or_default();
            [
                "Unused allowance",
                "lookup failed",
                "exposed_definer_over_protected_table",
                "unused_cte",
                "float_equality",
                "existence_oracle] Card lines",
            ]
            .iter()
            .any(|answered| first.contains(answered))
        })
        .collect();
    assert!(reported.is_empty(), "{}", reported.join("\n"));
    lease.close()?;
    Ok(())
}

const KEYED_COLUMNS: &str = r#"
    CREATE COLLATION caseless (provider = icu, locale = 'und-u-ks-level2', deterministic = false);
    CREATE TABLE units (id TEXT PRIMARY KEY CHECK (id <> '' AND length(id) <= 63), code TEXT NOT NULL CHECK (code <> ''), UNIQUE (id, code));
    CREATE TABLE scales (id TEXT PRIMARY KEY REFERENCES units (id));
    CREATE TABLE caseless_units (id TEXT COLLATE caseless PRIMARY KEY CHECK (id <> ''));
    CREATE TABLE unchecked_units (id TEXT PRIMARY KEY);
    ALTER TABLE unchecked_units ADD CHECK (id <> '') NOT VALID;
    CREATE TABLE sized_units (id VARCHAR(31) PRIMARY KEY);
    CREATE TABLE derived_units (code TEXT CHECK (code <> '' AND length(code) <= 20), id TEXT GENERATED ALWAYS AS (coalesce(code, 'none')) STORED PRIMARY KEY);
    ALTER TABLE parameters
      ADD COLUMN sized TEXT REFERENCES sized_units (id),
      ADD COLUMN derived TEXT REFERENCES derived_units (id),
      ADD COLUMN direct TEXT REFERENCES units (id),
      ADD COLUMN "Chained" TEXT REFERENCES scales (id),
      ADD COLUMN shorter TEXT REFERENCES units (id) CHECK (shorter <> '' AND length(shorter) <= 31),
      ADD COLUMN paired TEXT, ADD COLUMN paired_code TEXT,
      ADD CHECK ((paired IS NULL) = (paired_code IS NULL)),
      ADD FOREIGN KEY (paired, paired_code) REFERENCES units (id, code),
      ADD COLUMN loose TEXT, ADD COLUMN loose_code TEXT,
      ADD FOREIGN KEY (loose, loose_code) REFERENCES units (id, code),
      ADD COLUMN full_match TEXT, ADD COLUMN full_match_code TEXT,
      ADD FOREIGN KEY (full_match, full_match_code) REFERENCES units (id, code) MATCH FULL,
      ADD COLUMN caseless TEXT COLLATE caseless REFERENCES caseless_units (id),
      ADD COLUMN unchecked TEXT REFERENCES unchecked_units (id),
      ADD COLUMN unvalidated TEXT,
      ADD FOREIGN KEY (unvalidated) REFERENCES units (id) NOT VALID,
      ADD COLUMN own_unvalidated TEXT,
      ADD CONSTRAINT own_unvalidated_check CHECK (own_unvalidated <> '') NOT VALID,
      ADD COLUMN own_unenforced TEXT CHECK (own_unenforced <> '') NOT ENFORCED,
      ADD COLUMN own_unvalidated_unit TEXT REFERENCES units (id),
      ADD CONSTRAINT own_unvalidated_unit_check CHECK (own_unvalidated_unit <> '' AND length(own_unvalidated_unit) <= 63) NOT VALID;
    CREATE TABLE parameter_tags (
      owner_namespace_id UUID NOT NULL,
      owner_id UUID NOT NULL,
      tag TEXT COLLATE "C" NOT NULL CHECK (tag <> ''),
      owner_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
      organization_namespace_id UUID NOT NULL,
      organization_id UUID NOT NULL,
      parameter_namespace_id UUID NOT NULL,
      parameter_id UUID NOT NULL,
      PRIMARY KEY (owner_namespace_id, owner_id, tag),
      FOREIGN KEY (organization_namespace_id, organization_id, owner_namespace_id, owner_id, owner_kind)
        REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
      FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters ON DELETE CASCADE);"#;

/// Two tables of parameter rows, one keyed by two text columns and one by a
/// pair of a domain over `UUID`.
const PAIRED_KEYS: &str = r"
    CREATE DOMAIN row_uuid AS UUID;
    CREATE TABLE parameter_labels (
      owner_namespace_id UUID NOT NULL,
      owner_id UUID NOT NULL,
      language TEXT NOT NULL,
      label TEXT NOT NULL,
      owner_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
      organization_namespace_id UUID NOT NULL,
      organization_id UUID NOT NULL,
      parameter_namespace_id UUID NOT NULL,
      parameter_id UUID NOT NULL,
      PRIMARY KEY (owner_namespace_id, owner_id, language, label),
      FOREIGN KEY (organization_namespace_id, organization_id, owner_namespace_id, owner_id, owner_kind)
        REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
      FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters ON DELETE CASCADE);
    CREATE TABLE parameter_notes (
      owner_namespace_id UUID NOT NULL,
      owner_id UUID NOT NULL,
      namespace_id row_uuid NOT NULL,
      id row_uuid NOT NULL,
      owner_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
      organization_namespace_id UUID NOT NULL,
      organization_id UUID NOT NULL,
      parameter_namespace_id UUID NOT NULL,
      parameter_id UUID NOT NULL,
      PRIMARY KEY (owner_namespace_id, owner_id, namespace_id, id),
      FOREIGN KEY (organization_namespace_id, organization_id, owner_namespace_id, owner_id, owner_kind)
        REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
      FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters ON DELETE CASCADE);
    GRANT SELECT, INSERT ON parameter_labels, parameter_notes TO authenticated;";

/// Two key columns name a row callers mint only when both hold a `UUID`.
#[test]
fn only_uuid_pairs_are_minted_keys() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let database = fixture(&lease)?;
    database.apply(PAIRED_KEYS)?;
    let generated = generate(&database.read(SCHEMAS)?, &declarations())?.roots;
    database.apply(&generated)?;
    assert!(!generated.contains("known_parameter_labels"));
    assert!(generated.contains("CREATE FUNCTION public.known_parameter_notes("));
    lease.close()?;
    Ok(())
}

/// The type, collation and constraints `generated` declares for `column` of
/// `table`.
fn declaration<'a>(generated: &'a str, table: &str, column: &str) -> Option<&'a str> {
    let (_, rest) = generated.split_once(&format!("CREATE TABLE public.{table} ("))?;
    let (columns, _) = rest.split_once("\n);")?;
    columns
        .lines()
        .find_map(|line| line.trim().strip_prefix(column)?.strip_prefix(' '))
        .map(|declared| declared.trim_end_matches(','))
}

/// A conflict column takes the checks its values pass through foreign keys,
/// and none a stored value can break.
#[test]
fn conflict_columns_keep_the_checks_of_their_keys() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let database = fixture(&lease)?;
    database.apply(KEYED_COLUMNS)?;
    let documents = generate(&database.read(SCHEMAS)?, &declarations())?;
    let generated = documents.roots;
    database.apply(&generated)?;
    database.apply(&documents.server_only)?;
    for side in ["base", "live", "fork"] {
        let declared = |column: &str| {
            declaration(&generated, "parameters_conflicts", column)
                .and_then(|declared| declared.strip_prefix("TEXT"))
                .map(|checks| checks.trim().to_owned())
        };
        let bounded = |column: &str, length: u32| {
            format!("CHECK ((({column} <> ''::TEXT) AND (length({column}) <= {length})))")
        };
        for (column, length) in [
            ("direct", 63),
            ("shorter", 31),
            ("paired", 63),
            ("full_match", 63),
            ("own_unvalidated_unit", 63),
        ] {
            let column = format!("{side}_{column}");
            assert_eq!(declared(&column), Some(bounded(&column, length)));
        }
        let chained = format!("\"{side}_Chained\"");
        assert_eq!(declared(&chained), Some(bounded(&chained, 63)));
        for column in ["paired_code", "full_match_code"] {
            let column = format!("{side}_{column}");
            assert_eq!(
                declared(&column),
                Some(format!("CHECK (({column} <> ''::TEXT))"))
            );
        }
        assert_eq!(
            declared(&format!("{side}_sized")),
            Some(format!("CHECK (length({side}_sized) <= 31)"))
        );
        let derived = format!("{side}_derived");
        assert_eq!(
            declared(&derived),
            Some(format!(
                "CHECK ({derived} <> '') CHECK (length({derived}) <= 20)"
            ))
        );
        for column in [
            "loose",
            "loose_code",
            "unchecked",
            "unvalidated",
            "own_unvalidated",
            "own_unenforced",
        ] {
            assert_eq!(declared(&format!("{side}_{column}")), Some(String::new()));
        }
        let caseless = declared(&format!("{side}_caseless")).expect("a data column");
        assert!(!caseless.contains("CHECK"), "{caseless}");
    }
    assert_eq!(
        declaration(&generated, "parameter_tags_conflicts", "tag"),
        Some(r#"TEXT COLLATE "pg_catalog"."C" NOT NULL CHECK ((tag <> ''::TEXT))"#)
    );
    lease.close()?;
    Ok(())
}

/// Delete actions on foreign keys leaving a recipe beside the finding each adds.
fn leaving_delete_actions() -> [(&'static str, Finding); 3] {
    let finding = |table: &str, foreign_key: &str| Finding::DeleteActionLeavingRoot {
        table: table.to_owned(),
        foreign_key: foreign_key.to_owned(),
    };
    [
        (
            "ALTER TABLE recipe_steps DROP CONSTRAINT recipe_steps_kitchen_fkey, ADD CONSTRAINT recipe_steps_kitchen_fkey
               FOREIGN KEY (kitchen_namespace_id, kitchen_id, organization_namespace_id, organization_id)
               REFERENCES kitchens (namespace_id, id, organization_namespace_id, organization_id)
               ON DELETE SET NULL (kitchen_namespace_id, kitchen_id)",
            finding("public.recipe_steps", "recipe_steps_kitchen_fkey"),
        ),
        (
            "ALTER TABLE recipe_step_recipes DROP CONSTRAINT recipe_step_recipes_used_recipe_fkey,
               ADD CONSTRAINT recipe_step_recipes_used_recipe_fkey
               FOREIGN KEY (used_recipe_namespace_id, used_recipe_id, used_recipe_kind, organization_namespace_id, organization_id)
               REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE",
            finding(
                "public.recipe_step_recipes",
                "recipe_step_recipes_used_recipe_fkey",
            ),
        ),
        (
            "ALTER TABLE parameters ADD COLUMN kitchen_namespace_id UUID, ADD COLUMN kitchen_id UUID,
               ADD CONSTRAINT parameters_kitchen_fkey
               FOREIGN KEY (kitchen_namespace_id, kitchen_id, organization_namespace_id, organization_id)
               REFERENCES kitchens (namespace_id, id, organization_namespace_id, organization_id) ON DELETE CASCADE",
            finding("public.parameters", "parameters_kitchen_fkey"),
        ),
    ]
}

/// Changes of the fixture beside the finding each adds.
fn unusable_keys() -> [(&'static str, Finding); 11] {
    let table = || "public.recipe_steps".to_owned();
    let root = || "public.recipes".to_owned();
    [
        (
            "ALTER TABLE recipe_steps DROP CONSTRAINT recipe_steps_root_fkey",
            Finding::OwnershipWithoutKind {
                table: table(),
                root: root(),
            },
        ),
        (
            "ALTER TABLE recipe_steps ADD CONSTRAINT second_root_fkey
               FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind) REFERENCES recipes (namespace_id, id, kind)",
            Finding::SeveralOwners {
                table: table(),
                foreign_keys: vec![
                    "recipe_steps_root_fkey".to_owned(),
                    "second_root_fkey".to_owned(),
                ],
            },
        ),
        (
            "CREATE TABLE recipe_notes (namespace_id UUID, id UUID, recipe_namespace_id UUID NOT NULL, recipe_id UUID NOT NULL,
               root_kind authz.resource_kind NOT NULL, PRIMARY KEY (namespace_id, id),
               CONSTRAINT recipe_notes_root_fkey FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind)
                 REFERENCES recipes (namespace_id, id, kind))",
            Finding::KeyWithoutRoot {
                table: "public.recipe_notes".to_owned(),
                foreign_key: "recipe_notes_root_fkey".to_owned(),
            },
        ),
        (
            "ALTER TABLE recipe_steps DROP COLUMN organization_id CASCADE;
             ALTER TABLE recipe_steps ADD CONSTRAINT recipe_steps_root_fkey
               FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind) REFERENCES recipes (namespace_id, id, kind)",
            Finding::WithoutOrganization { table: table() },
        ),
        (
            "ALTER TABLE parameters DROP CONSTRAINT parameters_organization_namespace_id_organization_id_owner_fkey",
            Finding::SharedWithoutKind {
                table: "public.parameters".to_owned(),
            },
        ),
        (
            "ALTER TABLE recipe_steps ADD CONSTRAINT cyclic_fkey FOREIGN KEY
               (recipe_namespace_id, recipe_id, namespace_id, id, kitchen_namespace_id, kitchen_id)
               REFERENCES recipe_step_orders",
            Finding::Cycle {
                tables: vec![
                    "public.recipe_step_orders".to_owned(),
                    "public.recipe_step_recipes".to_owned(),
                    table(),
                ],
            },
        ),
        (
            "ALTER TABLE recipe_steps ADD COLUMN after_namespace_id UUID, ADD COLUMN after_id UUID,
               ADD CONSTRAINT recipe_steps_after_fkey FOREIGN KEY (recipe_namespace_id, recipe_id, after_namespace_id, after_id)
               REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) ON DELETE CASCADE",
            Finding::DeleteActionWithinTable {
                table: table(),
                foreign_key: "recipe_steps_after_fkey".to_owned(),
            },
        ),
        (
            "DROP FUNCTION require_publishable_recipe",
            Finding::MissingFreezeCheck {
                root: root(),
                function: "public.require_publishable_recipe".to_owned(),
            },
        ),
        (
            "ALTER TABLE recipes DROP CONSTRAINT recipes_live_fkey",
            Finding::IncompleteRoot {
                root: root(),
                missing: "a foreign key onto the key, kind and organization of its live row through a constant `ownable` kind",
            },
        ),
        (
            "ALTER TABLE recipe_steps ADD COLUMN a_column_whose_name_leaves_no_room_for_the_prefix_of_a_side INTEGER",
            Finding::LongName {
                name: "base_a_column_whose_name_leaves_no_room_for_the_prefix_of_a_side".to_owned(),
            },
        ),
        (
            "ALTER TABLE recipe_steps ADD COLUMN present BOOLEAN",
            Finding::RepeatedConflictColumn {
                table: table(),
                column: "base_present".to_owned(),
            },
        ),
    ]
}

/// Tables under `parameters` or its choices beside the finding each adds.
fn unusable_children() -> [(&'static str, Finding); 4] {
    let without_kind = |table: &str| Finding::SharedWithoutKind {
        table: table.to_owned(),
    };
    [
        (
            "ALTER TABLE parameter_choices DROP CONSTRAINT parameter_choices_owner_fkey",
            without_kind("public.parameter_choices"),
        ),
        (
            "CREATE TABLE choice_notes (owner_namespace_id UUID, owner_id UUID, namespace_id UUID, id UUID, choice_namespace_id UUID, choice_id UUID,
               PRIMARY KEY (owner_namespace_id, owner_id, namespace_id, id),
               FOREIGN KEY (owner_namespace_id, owner_id, choice_namespace_id, choice_id) REFERENCES parameter_choices)",
            without_kind("public.choice_notes"),
        ),
        (
            "CREATE TABLE early_notes (owner_namespace_id UUID, owner_id UUID, id UUID, parameter_namespace_id UUID, parameter_id UUID, late_id UUID,
               PRIMARY KEY (owner_namespace_id, owner_id, id),
               FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters);
             CREATE TABLE late_notes (owner_namespace_id UUID, owner_id UUID, id UUID, early_id UUID,
               PRIMARY KEY (owner_namespace_id, owner_id, id),
               FOREIGN KEY (owner_namespace_id, owner_id, early_id) REFERENCES early_notes);
             ALTER TABLE early_notes ADD FOREIGN KEY (owner_namespace_id, owner_id, late_id) REFERENCES late_notes",
            without_kind("public.early_notes"),
        ),
        (
            "CREATE TABLE parameter_notes (namespace_id UUID, id UUID, owner_namespace_id UUID, owner_id UUID, parameter_namespace_id UUID, parameter_id UUID,
               PRIMARY KEY (namespace_id, id),
               FOREIGN KEY (owner_namespace_id, owner_id) REFERENCES resources (namespace_id, id) ON DELETE CASCADE,
               CONSTRAINT parameter_notes_parameter_fkey FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id)
                 REFERENCES parameters)",
            Finding::SharedWithoutOwnerKey {
                table: "public.parameter_notes".to_owned(),
                foreign_key: "parameter_notes_parameter_fkey".to_owned(),
            },
        ),
    ]
}

/// Tables under a kitchen whose rows no edit claim covers beside the finding
/// each adds.
fn unclaimable() -> [(&'static str, Finding); 4] {
    [
        (
            "CREATE TABLE shelves (namespace_id UUID, id UUID, kitchen_namespace_id UUID, kitchen_id UUID,
               PRIMARY KEY (namespace_id, id),
               FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
             CREATE TABLE jars (namespace_id UUID, id UUID, shelf_namespace_id UUID, shelf_id UUID,
               PRIMARY KEY (namespace_id, id),
               FOREIGN KEY (shelf_namespace_id, shelf_id) REFERENCES shelves (namespace_id, id) ON DELETE CASCADE);
             GRANT INSERT ON shelves, jars TO authenticated",
            Finding::UnnamedOwner {
                table: "public.jars".to_owned(),
            },
        ),
        (
            "CREATE TABLE deliveries (namespace_id UUID, id UUID, from_namespace_id UUID, from_id UUID, to_namespace_id UUID, to_id UUID,
               PRIMARY KEY (namespace_id, id),
               FOREIGN KEY (from_namespace_id, from_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE,
               FOREIGN KEY (to_namespace_id, to_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
             GRANT DELETE ON deliveries TO delegated",
            Finding::AmbiguousOwner {
                table: "public.deliveries".to_owned(),
                owners: vec![
                    "from_namespace_id, from_id".to_owned(),
                    "to_namespace_id, to_id".to_owned(),
                ],
            },
        ),
        (
            "CREATE TABLE notices (namespace_id UUID, id UUID, body authz.co_edited_text, PRIMARY KEY (namespace_id, id));
             GRANT UPDATE ON notices TO authenticated",
            Finding::UnclaimableField {
                table: "public.notices".to_owned(),
                column: "body".to_owned(),
            },
        ),
        (
            "CREATE TABLE shelves (kitchen_namespace_id UUID, kitchen_id UUID, position INTEGER, label authz.co_edited_text,
               PRIMARY KEY (kitchen_namespace_id, kitchen_id, position),
               FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
             GRANT UPDATE ON shelves TO authenticated",
            Finding::UnnamedField {
                table: "public.shelves".to_owned(),
                column: "label".to_owned(),
            },
        ),
    ]
}

/// Tables under a kitchen or a fork that name their owner, and tables callers
/// never write or that hang under a revision.
fn claimable_or_unwritten() -> [&'static str; 4] {
    [
        "CREATE TABLE shelves (namespace_id UUID, id UUID, kitchen_namespace_id UUID, kitchen_id UUID, supplier_namespace_id UUID, supplier_id UUID,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE,
           FOREIGN KEY (supplier_namespace_id, supplier_id) REFERENCES kitchens (namespace_id, id));
         GRANT INSERT, UPDATE, DELETE ON shelves TO authenticated",
        "CREATE TABLE shelves (namespace_id UUID, id UUID, kitchen_namespace_id UUID, kitchen_id UUID,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
         CREATE TABLE jars (namespace_id UUID, id UUID, shelf_namespace_id UUID, shelf_id UUID,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (shelf_namespace_id, shelf_id) REFERENCES shelves (namespace_id, id) ON DELETE CASCADE);
         GRANT SELECT ON jars TO authenticated",
        "CREATE TABLE fork_notes (namespace_id UUID, id UUID, fork_namespace_id UUID, fork_id UUID,
           fork_kind authz.resource_kind GENERATED ALWAYS AS ('fork'::authz.resource_kind) STORED,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (fork_namespace_id, fork_id, fork_kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE);
         GRANT INSERT ON fork_notes TO authenticated",
        "CREATE TABLE revision_notes (namespace_id UUID, id UUID, revision_namespace_id UUID, revision_id UUID,
           revision_kind authz.resource_kind GENERATED ALWAYS AS ('revision'::authz.resource_kind) STORED,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (revision_namespace_id, revision_id, revision_kind) REFERENCES resources (namespace_id, id, kind) ON DELETE CASCADE);
         GRANT INSERT ON revision_notes TO authenticated",
    ]
}

/// Changes of the fixture beside a table declared unowned after each and the
/// findings that leaves.
fn declared_unowned() -> [(String, &'static str, Vec<Finding>); 8] {
    let deliveries = |columns: &str, rest: &str| {
        format!(
            "CREATE TABLE deliveries (namespace_id UUID, id UUID, from_namespace_id UUID, from_id UUID, to_namespace_id UUID, to_id UUID, {columns}
               PRIMARY KEY (namespace_id, id),
               FOREIGN KEY (from_namespace_id, from_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE,
               FOREIGN KEY (to_namespace_id, to_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE);
             {rest}"
        )
    };
    let owned = |table: &str| {
        vec![Finding::OwnedUnowned {
            table: table.to_owned(),
        }]
    };
    let unused = |table: &str| {
        vec![Finding::UnusedUnowned {
            table: table.to_owned(),
        }]
    };
    [
        (
            deliveries("", "GRANT INSERT ON deliveries TO authenticated"),
            "deliveries",
            Vec::new(),
        ),
        (
            deliveries(
                "",
                "CREATE TABLE delivery_lines (namespace_id UUID, id UUID, delivery_namespace_id UUID, delivery_id UUID,
                   PRIMARY KEY (namespace_id, id),
                   FOREIGN KEY (delivery_namespace_id, delivery_id) REFERENCES deliveries (namespace_id, id) ON DELETE CASCADE);
                 GRANT INSERT ON deliveries, delivery_lines TO authenticated",
            ),
            "deliveries",
            Vec::new(),
        ),
        (
            deliveries(
                "note authz.co_edited_text,",
                "GRANT UPDATE ON deliveries TO authenticated",
            ),
            "deliveries",
            vec![Finding::UnclaimableField {
                table: "public.deliveries".to_owned(),
                column: "note".to_owned(),
            }],
        ),
        (
            deliveries("", "GRANT SELECT ON deliveries TO authenticated"),
            "deliveries",
            unused("public.deliveries"),
        ),
        (
            "CREATE TABLE notices (namespace_id UUID, id UUID, PRIMARY KEY (namespace_id, id));
             GRANT INSERT ON notices TO authenticated"
                .to_owned(),
            "notices",
            unused("public.notices"),
        ),
        (String::new(), "absent", unused("public.absent")),
        (String::new(), "recipe_steps", owned("public.recipe_steps")),
        (String::new(), "kitchens", owned("public.kitchens")),
    ]
}

/// Tables referencing `parameters` whose rows belong to no copy of a recipe.
fn tables_outside_copies() -> [&'static str; 4] {
    [
        "CREATE TABLE kitchen_parameters (kitchen_namespace_id UUID, kitchen_id UUID, namespace_id UUID, id UUID,
           PRIMARY KEY (kitchen_namespace_id, kitchen_id, namespace_id, id),
           FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id),
           FOREIGN KEY (kitchen_namespace_id, kitchen_id, namespace_id, id) REFERENCES parameters);
         CREATE TABLE kitchen_parameter_notes (kitchen_namespace_id UUID, kitchen_id UUID, namespace_id UUID, id UUID, note TEXT,
           PRIMARY KEY (kitchen_namespace_id, kitchen_id, namespace_id, id, note),
           FOREIGN KEY (kitchen_namespace_id, kitchen_id, namespace_id, id) REFERENCES kitchen_parameters,
           FOREIGN KEY (kitchen_namespace_id, kitchen_id, namespace_id, id) REFERENCES parameters)",
        "CREATE TABLE live_notes (namespace_id UUID, id UUID, owner_namespace_id UUID, owner_id UUID, parameter_namespace_id UUID, parameter_id UUID,
           owner_kind authz.resource_kind GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (owner_namespace_id, owner_id, owner_kind) REFERENCES resources (namespace_id, id, kind),
           FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters)",
        "CREATE TABLE live_choices (owner_namespace_id UUID, owner_id UUID, id UUID, parameter_namespace_id UUID, parameter_id UUID,
           owner_kind authz.resource_kind GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
           PRIMARY KEY (owner_namespace_id, owner_id, id),
           FOREIGN KEY (owner_namespace_id, owner_id, owner_kind) REFERENCES resources (namespace_id, id, kind),
           FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters)",
        "CREATE TABLE measurements (namespace_id UUID, id UUID, parameter_owner_namespace_id UUID, parameter_owner_id UUID, parameter_namespace_id UUID, parameter_id UUID,
           PRIMARY KEY (namespace_id, id),
           FOREIGN KEY (parameter_owner_namespace_id, parameter_owner_id, parameter_namespace_id, parameter_id) REFERENCES parameters)",
    ]
}

/// Changes of the references to a revision beside the finding each adds.
fn unusable_references() -> [(&'static str, Finding); 3] {
    [
        (
            "ALTER TABLE recipe_step_recipes ALTER COLUMN used_recipe_kind DROP EXPRESSION",
            Finding::ReferenceNotFrozen {
                table: "public.recipe_step_recipes".to_owned(),
                foreign_key: "recipe_step_recipes_used_recipe_fkey".to_owned(),
            },
        ),
        (
            "ALTER TABLE recipe_step_recipes DROP CONSTRAINT recipe_step_recipes_used_recipe_fkey",
            Finding::MissingReference {
                table: "public.recipe_step_recipes".to_owned(),
                foreign_key: "recipe_step_recipes_used_recipe_fkey".to_owned(),
            },
        ),
        (
            "CREATE TABLE used_recipe_notes (recipe_namespace_id UUID, recipe_id UUID, step_namespace_id UUID, step_id UUID,
               used_recipe_namespace_id UUID, used_recipe_id UUID, CONSTRAINT used_recipe_notes_fkey FOREIGN KEY
               (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id)
               REFERENCES recipe_step_recipes)",
            Finding::MovedTarget {
                table: "public.used_recipe_notes".to_owned(),
                foreign_key: "used_recipe_notes_fkey".to_owned(),
            },
        ),
    ]
}

#[test]
fn each_unusable_key_is_reported() -> Result<(), Box<dyn Error>> {
    let pool = pool();
    let lease = pool.lease()?;
    lease
        .create_database()?
        .apply(&(bootstrap()? + &reader_bootstrap()))?;
    let fixture = fixture(&lease)?;
    for (change, expected) in unusable_keys()
        .into_iter()
        .chain(unusable_references())
        .chain(unusable_children())
        .chain(leaving_delete_actions())
        .chain(unclaimable())
    {
        let found = findings_after(&lease, &fixture, change, &declarations())?;
        assert!(found.contains(&expected), "{expected:?} not in {found:?}");
    }
    for change in tables_outside_copies()
        .into_iter()
        .chain(claimable_or_unwritten())
    {
        assert_eq!(
            findings_after(&lease, &fixture, change, &declarations())?,
            [],
            "{change}"
        );
    }
    let documents = generate(&fixture.read(SCHEMAS)?, &declarations())?;
    for (change, table, expected) in declared_unowned() {
        let database = lease.create_database_from(&fixture)?;
        if !change.is_empty() {
            database.apply(&change)?;
        }
        let database = database.read(SCHEMAS)?;
        let declarations = declarations().with_unowned("public", table);
        assert_eq!(check(&database, &declarations)?, expected, "{change}");
        if expected.is_empty() {
            assert!(
                generate(&database, &declarations)? == documents,
                "the unowned {table} changes what is generated"
            );
        }
    }
    // The order of another recipe's steps closes no cycle with the steps of this one.
    let onto_another_root = "ALTER TABLE recipe_steps
        ADD COLUMN other_recipe_namespace_id UUID, ADD COLUMN other_recipe_id UUID,
        ADD COLUMN other_earlier_namespace_id UUID, ADD COLUMN other_earlier_id UUID,
        ADD COLUMN other_later_namespace_id UUID, ADD COLUMN other_later_id UUID,
        ADD CONSTRAINT recipe_steps_other_order_fkey FOREIGN KEY (other_recipe_namespace_id, other_recipe_id,
          other_earlier_namespace_id, other_earlier_id, other_later_namespace_id, other_later_id)
        REFERENCES recipe_step_orders";
    assert_eq!(
        findings_after(&lease, &fixture, onto_another_root, &declarations())?,
        []
    );
    let undeclared = Declarations::default().with_root(Root::new("public", "menus"));
    assert_eq!(
        check(&fixture.read(SCHEMAS)?, &undeclared)?,
        [Finding::MissingRoot {
            root: "public.menus".to_owned()
        }]
    );
    let twice = declarations().with_root(Root::new("Menus", "recipes"));
    assert!(
        check(&fixture.read(SCHEMAS)?, &twice)?.contains(&Finding::SameName {
            name: "recipes".to_owned()
        })
    );
    lease.close()?;
    Ok(())
}
