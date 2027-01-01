# connetto-schema

[![Schema lint](https://github.com/connetto-rs/connetto-schema/actions/workflows/lint.yml/badge.svg)](https://github.com/connetto-rs/connetto-schema/actions/workflows/lint.yml)
[![Schema tests](https://github.com/connetto-rs/connetto-schema/actions/workflows/tests.yml/badge.svg)](https://github.com/connetto-rs/connetto-schema/actions/workflows/tests.yml)
[![Generated crates](https://github.com/connetto-rs/connetto-schema/actions/workflows/crates.yml/badge.svg)](https://github.com/connetto-rs/connetto-schema/actions/workflows/crates.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A PostgreSQL core schema for multi-tenant applications whose access rules live in row-level security. [pg2sqlite](https://github.com/connetto-rs/pg2sqlite) turns the schema into the SQLite replica a client holds offline. Application schemas are applied on top of it.

```mermaid
erDiagram
    namespaces ||--o{ grantees : "holds"
    grantees ||--o| organizations : "is"
    grantees ||--o| teams : "is"
    grantees ||--o| share_links : "is"
    grantees ||--o| app_installations : "is"
    namespaces ||--o| users : "created in by"
    namespaces ||--o| app_installations : "created in by"
    users ||--o| platform_operators : "is"

    users ||--o{ organizations : "founds"
    organizations ||--o{ invitations : "sends"
    organizations ||--o{ memberships : "has"
    users ||--o{ memberships : "holds"
    invitations |o--o| memberships : "accepted as"
    organizations ||--o{ teams : "has"
    teams |o--o{ teams : "parents"
    teams ||--o{ team_members : "has"
    memberships ||--o{ team_members : "joins"

    organizations ||--o{ resources : "owns"
    resources |o--o{ resources : "parents"
    resources ||--o{ grants : "shared by"
    grantees ||--o{ grants : "receives"
    resources ||--o{ user_grants : "shared by"
    users ||--o{ user_grants : "receives"
    organizations ||--o{ share_links : "issues"
    organizations ||--o{ user_blocks : "blocks"
    users ||--o{ user_blocks : "blocked"
    app_installations ||--o| installation_blocks : "blocked"

    organizations ||--o{ apps : "publishes"
    apps ||--o{ app_installations : "installed as"
    organizations ||--o{ app_installations : "installs"
    app_installations ||--o{ installation_permissions : "allowed"

    grantees {
        uuid namespace_id PK, FK
        uuid id PK
        grantee_kind kind "installation, team, organization, everyone, signed_in, link"
    }
    resources {
        uuid namespace_id PK
        uuid id PK
        resource_kind kind "organization, folder, project, ownable, fork, savepoint, submission, proposal, revision"
        uuid organization_id FK
        uuid parent_namespace_id FK
        uuid parent_id FK
        uuid created_by_id FK
        timestamptz archived_at
    }
    grants {
        uuid resource_namespace_id PK, FK
        uuid resource_id PK, FK
        uuid grantee_namespace_id PK, FK
        uuid grantee_id PK, FK
        role role "reader, writer, admin"
        timestamptz expires_at
    }
    user_grants {
        uuid resource_namespace_id PK, FK
        uuid resource_id PK, FK
        uuid user_id PK, FK
        role role "reader, writer, admin"
        timestamptz expires_at
    }
    memberships {
        uuid organization_id PK, FK
        uuid user_id PK, FK
        membership_state state "active, deactivated"
    }
    audit_events {
        bigint id PK
        uuid organization_id
        text table_name
        audit_operation operation
    }
    platform_audit_events {
        bigint id PK
        text table_name
        audit_operation operation
    }
```

Users receive access through `user_grants` and other principals through `grants`, each giving one role on one resource. Clients create resources, apps, invitations and grantees inside the acting user's or installation's namespace. Resources form a tree through `(parent_namespace_id, parent_id)`, moves update that pair through `resource_moves`, and deleting a folder or project removes its subtree.

## Layout

| Path | Holds |
|---|---|
| [`sql/`](sql) | The schema, one slice per directory, applied in name order after [`cluster/roles.sql`](cluster/roles.sql) |
| [`layers/connetto/`](layers/connetto) | The optional storage of the connetto sync server, slices applied after the core with their roles in [`roles.sql`](layers/connetto/roles.sql), and in [`privileged/`](layers/connetto/privileged) the publication a superuser installs |
| [`crates/`](crates) | The [synql](https://github.com/connetto-rs/synql) crates written by [`generate/`](generate), `connetto-schema` for the core and `connetto-schema-sync` for the connetto layer on top of it. The default `models` feature holds the Diesel models of every table and enum, `sqlite` adds their SQLite conversions, and with `default-features = false` a crate holds only the `DESCRIPTION` a schema generated on top of it reads and the `SQL` it applies on top of its base. `connetto-schema-sync` also holds the `PUBLISHED_TABLES` that `privileged/install.sql` publishes |
| [`lint/`](lint) | The SQLippy configuration this schema is written for, which a schema built on top of it extends |
| [`roots/`](roots) | The generator an application runs on its applied schema to write the policies, freeze guards, live views, conflict tables, audit triggers, copy functions and fork, merge and publication requests of its versioned roots, the copy functions and requests in a server-only document that no replica reads |
| [`perf/`](perf) | The performance check, which finds policies and helpers whose cost grows with unrelated tenants or with the caller's reach, run before every pull request as [`CONTRIBUTING.md`](CONTRIBUTING.md) describes |
| [`tests/`](tests) | pgTAP behaviour tests, isolation specs, and scenarios run on PostgreSQL and on the SQLite replica side by side |
