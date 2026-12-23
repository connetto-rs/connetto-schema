//! The PostgreSQL 18 cluster the harness leases from `pg_diesel`'s pool.
//!
//! `PG_DIESEL_TESTDB_BIN` and `PG_DIESEL_TESTDB_IMAGE` select another cluster.

use std::{num::NonZeroUsize, sync::LazyLock};

use connetto_schema_lint::pg_diesel::test_support::{
    ClusterSource, Lease, Pool, TestDatabase, TestDbError,
};

use crate::SELECTION;

/// Leases a cluster holding no database and no role of an earlier holder.
///
/// The pool holds one cluster, so a thread holding a lease must not take a
/// second.
///
/// # Errors
///
/// Returns an error when no cluster comes free or it cannot start.
pub fn lease() -> Result<Lease, TestDbError> {
    static POOL: LazyLock<Pool> = LazyLock::new(|| {
        Pool::new(
            ClusterSource::from_env(),
            std::env::temp_dir(),
            NonZeroUsize::MIN,
        )
    });
    POOL.lease()
}

/// What `run` answers over an empty database of a leased cluster, whose
/// databases and roles are dropped afterwards.
///
/// # Errors
///
/// Returns an error when no cluster comes free, or its database cannot be
/// created or dropped.
pub fn with_database<T>(run: impl FnOnce(&TestDatabase<'_>) -> T) -> Result<T, TestDbError> {
    let lease = lease()?;
    let answer = run(&lease.create_database()?);
    lease.close()?;
    Ok(answer)
}

/// The database holding the [`SELECTION`] source, which every scenario's
/// database is created from.
pub struct Template<'lease> {
    lease: &'lease Lease,
    database: TestDatabase<'lease>,
}

impl<'lease> Template<'lease> {
    /// Runs the [`SELECTION`] source on a database of `lease`.
    ///
    /// # Errors
    ///
    /// Returns an error when the database cannot be created or refuses the
    /// source.
    pub fn create(lease: &'lease Lease) -> Result<Self, TestDbError> {
        let database = lease.create_database()?;
        database.apply(&SELECTION.source())?;
        Ok(Self { lease, database })
    }

    /// A copy of this database.
    pub(crate) fn copy(&self) -> Result<TestDatabase<'lease>, TestDbError> {
        self.lease.create_database_from(&self.database)
    }
}
