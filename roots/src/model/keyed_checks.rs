//! The checks the values of a text column pass because a foreign key holds
//! them equal to another column's.

use pg_diesel::PgDieselDatabase;
use sql_traits::{errors::LookupError, prelude::*};
use sqlparser::{
    ast::{Expr, Ident, IsNotNullSyntax, IsNullSyntax},
    dialect::PostgreSqlDialect,
    parser::Parser,
};

use super::{own_equality, with_columns};

type Table = <PgDieselDatabase as DatabaseLike>::Table;
type Column = <PgDieselDatabase as DatabaseLike>::Column;
type ForeignKey = <PgDieselDatabase as DatabaseLike>::ForeignKey;

/// Adds to `checks`, those of `column` alone, the checks of every column its
/// values equal through a chain of foreign keys, each unless the others imply
/// it.
pub(super) fn add_keyed_checks(
    table: &Table,
    column: &Column,
    checks: &mut Vec<Expr>,
    database: &PgDieselDatabase,
) -> Result<(), LookupError> {
    if !equal_text_is_identical(column, database)? {
        return Ok(());
    }
    let mut reached = vec![column];
    let mut position = 0;
    while let Some(&current) = reached.get(position) {
        position += 1;
        for key in current.foreign_keys(database)? {
            if !checks_every_value(key, current, database)? {
                continue;
            }
            for (host, referenced) in key
                .host_columns(database)?
                .zip(key.referenced_columns(database)?)
            {
                if host != current
                    || reached.contains(&referenced)
                    || !equal_text_is_identical(referenced, database)?
                    || referenced.collation(database)? != column.collation(database)?
                {
                    continue;
                }
                reached.push(referenced);
                for check in checks_of(referenced, database)? {
                    let check = with_columns(&check, &|_| identifier(column));
                    if !implied(table, &check, checks, database)? {
                        checks.push(check);
                    }
                }
            }
        }
    }
    Ok(())
}

/// The checks reading `column` alone that every stored value passes.
pub(super) fn own_checks(
    column: &Column,
    database: &PgDieselDatabase,
) -> Result<Vec<Expr>, LookupError> {
    let mut checks = Vec::new();
    for check in column.check_constraints(database)? {
        if check.number_of_columns(database)? == 1 && check.is_enforced() && check.is_validated() {
            checks.push(check.expression().clone());
        }
    }
    Ok(checks)
}

/// The checks reading `column` alone, then the lengths its type, its
/// generation expression and its other checks leave its text.
fn checks_of(column: &Column, database: &PgDieselDatabase) -> Result<Vec<Expr>, LookupError> {
    let mut checks = own_checks(column, database)?;
    if let Some(lengths) = column.text_lengths(database, CheckedRows::Stored)? {
        if lengths.shortest > 0 {
            checks.push(parsed("value <> ''"));
        }
        if let Some(longest) = lengths.longest {
            checks.push(parsed(&format!("length(value) <= {longest}")));
        }
    }
    Ok(checks)
}

fn parsed(check: &str) -> Expr {
    Parser::new(&PostgreSqlDialect {})
        .try_with_sql(check)
        .and_then(|mut parser| parser.parse_expr())
        .expect("a length check is an expression")
}

/// Whether `column` holds text whose `=` tells any two different values apart,
/// so that a check true of one value is true of each equal one.
fn equal_text_is_identical(
    column: &Column,
    database: &PgDieselDatabase,
) -> Result<bool, LookupError> {
    let data_type = column.data_type(database);
    Ok(data_type.is_textual(database)
        && !own_equality(data_type, database)
        && match column.collation(database)? {
            ColumnCollation::DatabaseDefault => true,
            ColumnCollation::Named(named) => named.postgres_deterministic() == Some(true),
            _ => false,
        })
}

/// Whether every stored value of `column` passes `key`, which skips a row
/// holding `NULL` in another of its columns unless it is `MATCH FULL`.
fn checks_every_value(
    key: &ForeignKey,
    column: &Column,
    database: &PgDieselDatabase,
) -> Result<bool, LookupError> {
    if !key.is_enforced() || !key.is_validated() {
        return Ok(false);
    }
    if key.match_full(database) {
        return Ok(true);
    }
    let table = key.host_table(database);
    let held = Expr::IsNotNull {
        expr: Box::new(Expr::Identifier(identifier(column))),
        syntax: IsNotNullSyntax::IsNotNull,
    };
    let mut assumptions = vec![Assumption::Expression {
        expression: &held,
        outcomes: Outcomes::TRUE,
    }];
    for check in table.check_constraints(database)? {
        if check.is_enforced() && check.is_validated() {
            assumptions.push(Assumption::Check(check));
        }
    }
    for host in key.host_columns(database)? {
        if host == column || !host.is_nullable(database)? {
            continue;
        }
        let null = Expr::IsNull {
            expr: Box::new(Expr::Identifier(identifier(host))),
            syntax: IsNullSyntax::IsNull,
        };
        if table
            .truth_under(database, &null, IdentifierCase::AsWritten, &assumptions)?
            .outcomes
            .truth
        {
            return Ok(false);
        }
    }
    Ok(true)
}

fn identifier(column: &Column) -> Ident {
    Ident::with_quote('"', column.stored_column_name())
}

/// Whether no row of `table` passing `checks` fails `check`.
fn implied(
    table: &Table,
    check: &Expr,
    checks: &[Expr],
    database: &PgDieselDatabase,
) -> Result<bool, LookupError> {
    let assumptions: Vec<_> = checks
        .iter()
        .map(|expression| Assumption::Expression {
            expression,
            outcomes: Outcomes::NOT_FALSE,
        })
        .collect();
    let truth = table.truth_under(database, check, IdentifierCase::AsWritten, &assumptions)?;
    Ok(!truth.outcomes.falsity)
}
