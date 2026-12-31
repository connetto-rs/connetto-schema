//! Finds connetto-schema policies and definer helpers that keep results
//! correct and make queries slow, on generated data, from a known query list
//! and from SQLsmith.

pub mod assess;
pub mod cli;
pub mod compare;
pub mod database;
pub mod error;
pub mod generate;
pub mod measure;
pub mod plan;
pub mod progress;
pub mod queries;
pub mod reach;
pub mod report;
pub mod revision;
pub mod run;
pub mod smith;
pub mod sql;
pub mod timing;
