//! The connetto-schema SQL, read from the checkout this crate is built in.
//!
//! [`bootstrap()`] is `cluster/roles.sql`, [`slices()`] every `up.sql` under
//! `sql/` in the order `tests/run.sh` applies them, and [`schema()`] both.
//! The connetto layer applies on top of the core, its roles in
//! [`layer_bootstrap()`] and its migrations in [`layer_slices()`], and
//! [`schema_with_layer()`] is the core followed by the layer. The layer's
//! privileged deployment script is [`layer_install()`].

use std::{fs, io, path::Path};

/// The repository directory holding `cluster/`, `sql/` and `layers/`.
///
/// # Panics
///
/// Panics if the crate manifest has no parent directory, which a checkout
/// of this repository always has.
#[must_use]
pub fn root() -> &'static Path {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .expect("repository root")
}

/// The cluster bootstrap in `cluster/roles.sql`.
///
/// # Errors
///
/// Returns the error reading `cluster/roles.sql`.
pub fn bootstrap() -> io::Result<String> {
    fs::read_to_string(root().join("cluster/roles.sql"))
}

/// The `up.sql` files of the slice directories under `sql/`, each after a
/// newline, in their application order.
///
/// # Errors
///
/// Returns the error of the first directory or file that cannot be read.
pub fn slices() -> io::Result<String> {
    up_slices(&root().join("sql"), &[])
}

/// The cluster bootstrap followed by every slice.
///
/// # Errors
///
/// Returns the error of the first file that cannot be read.
pub fn schema() -> io::Result<String> {
    Ok(bootstrap()? + &slices()?)
}

/// The roles of the connetto layer in `layers/connetto/roles.sql`.
///
/// # Errors
///
/// Returns the error reading `layers/connetto/roles.sql`.
pub fn layer_bootstrap() -> io::Result<String> {
    fs::read_to_string(root().join("layers/connetto/roles.sql"))
}

/// The `up.sql` files of the connetto layer's migration directories, each
/// after a newline, in their application order. The privileged deployment
/// scripts are not among them.
///
/// # Errors
///
/// Returns the error of the first directory or file that cannot be read.
pub fn layer_slices() -> io::Result<String> {
    up_slices(&root().join("layers/connetto"), &["privileged"])
}

/// The connetto layer's privileged deployment script in
/// `layers/connetto/privileged/install.sql`.
///
/// # Errors
///
/// Returns the error reading `layers/connetto/privileged/install.sql`.
pub fn layer_install() -> io::Result<String> {
    fs::read_to_string(root().join("layers/connetto/privileged/install.sql"))
}

/// The cluster and layer bootstraps, then every core slice and every layer
/// slice.
///
/// # Errors
///
/// Returns the error of the first file that cannot be read.
pub fn schema_with_layer() -> io::Result<String> {
    Ok(bootstrap()? + &layer_bootstrap()? + &slices()? + &layer_slices()?)
}

/// The `up.sql` of every directory under `directory` but those named in
/// `excluded`, each after a newline, in directory name order.
fn up_slices(directory: &Path, excluded: &[&str]) -> io::Result<String> {
    let mut paths = Vec::new();
    for entry in fs::read_dir(directory)? {
        let entry = entry?;
        if entry.file_type()?.is_dir() && !excluded.iter().any(|name| entry.file_name() == *name) {
            paths.push(entry.path().join("up.sql"));
        }
    }
    paths.sort();
    let mut slices = String::new();
    for path in paths {
        slices.push('\n');
        slices.push_str(&fs::read_to_string(path)?);
    }
    Ok(slices)
}
