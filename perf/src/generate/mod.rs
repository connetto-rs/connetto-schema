//! A seeded generator of tenants, personas and their reach, written as `COPY`
//! input in a base pass and one pass per grown axis.

pub mod copy;
pub mod id;
pub mod organization;

use std::collections::BTreeSet;

use postgres::Client;

use crate::{database::Revision, error::Error};
use copy::{Batch, Table, Value};
use id::{Id, Kind};
use organization::{
    Clock, FUTURE, Grant, Organization, PAST, Resource, Shape, UserGrant, emit_grant,
    emit_resource, emit_user_grant, local,
};

/// The local numbers persona rows take inside a tenant group, above every
/// number the tenant itself uses.
const PERSONA_LOCAL: usize = 1_000_000;
/// The local numbers rows of the reach pass take inside a base group.
const REACH_LOCAL: usize = 2_000_000;
/// The first group of the organizations the reach pass adds.
const REACH_GROUP: u32 = 0x0080_0000;
/// How many reach orgs the tenants pass flushes at once.
const FLUSH_ORGANIZATIONS: usize = 20;

/// Which database a pass writes.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, serde::Serialize)]
pub enum Pass {
    Base,
    Tenants,
    Reach,
}

impl Pass {
    pub const ALL: [Self; 3] = [Self::Base, Self::Tenants, Self::Reach];

    /// The name the pass's database and report use.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Base => "base",
            Self::Tenants => "tenants",
            Self::Reach => "reach",
        }
    }
}

/// The volumes the generator writes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Sizes {
    pub organizations: u32,
    pub users: u64,
    pub resources: u64,
    pub broad_admin_organizations: u32,
    pub factor: u32,
    pub team_wide_organizations: u32,
    pub blocked_organizations: u32,
    pub deactivated_organizations: u32,
    pub wide_children: u32,
    pub team_deep_grants: u32,
    pub scattered_grants: u32,
    pub links: u32,
    pub installation_grants: u32,
    pub audience_grants: u32,
    pub expired_grants: u32,
}

impl Sizes {
    /// The first base the design names.
    #[must_use]
    pub const fn full() -> Self {
        Self {
            organizations: 1_000,
            users: 100_000,
            resources: 1_000_000,
            broad_admin_organizations: 100,
            factor: 10,
            team_wide_organizations: 10,
            blocked_organizations: 10,
            deactivated_organizations: 10,
            wide_children: 20_000,
            team_deep_grants: 10,
            scattered_grants: 100,
            links: 10,
            installation_grants: 10,
            audience_grants: 10,
            expired_grants: 1_000,
        }
    }

    /// A base small enough to load in seconds, for the check's own tests.
    #[must_use]
    pub const fn smoke() -> Self {
        Self {
            organizations: 20,
            users: 400,
            resources: 2_000,
            broad_admin_organizations: 3,
            factor: 10,
            team_wide_organizations: 3,
            blocked_organizations: 3,
            deactivated_organizations: 2,
            wide_children: 200,
            team_deep_grants: 3,
            scattered_grants: 10,
            links: 3,
            installation_grants: 3,
            audience_grants: 3,
            expired_grants: 50,
        }
    }

    /// Checks that the persona layout fits the organizations.
    ///
    /// # Errors
    ///
    /// Returns which size is too small.
    pub fn validate(&self) -> Result<(), Error> {
        let needed = Layout::new(self).plain + 1;
        if self.organizations < needed {
            return Err(Error::TooFewOrganizations {
                needed,
                organizations: self.organizations,
            });
        }
        let shape = self.shape();
        if shape.users < 20 {
            return Err(Error::TooSmall {
                field: "users per organization",
                minimum: 20,
            });
        }
        if shape.resources < 30 {
            return Err(Error::TooSmall {
                field: "resources per organization",
                minimum: 30,
            });
        }
        if self.factor < 2 {
            return Err(Error::TooSmall {
                field: "factor",
                minimum: 2,
            });
        }
        if self.broad_admin_organizations < 3 {
            return Err(Error::TooSmall {
                field: "broad admin organizations",
                minimum: 3,
            });
        }
        Ok(())
    }

    fn shape(&self) -> Shape {
        let organizations = u64::from(self.organizations.max(1));
        Shape {
            users: usize::try_from(self.users / organizations)
                .expect("users per organization fit usize"),
            resources: usize::try_from(self.resources / organizations)
                .expect("resources per organization fit usize"),
        }
    }
}

/// Where each persona's base organizations sit among the base groups.
#[derive(Clone, Copy, Debug)]
struct Layout {
    broad: u32,
    member: u32,
    team_deep: u32,
    installation: u32,
    team_wide: u32,
    blocked: u32,
    deactivated: u32,
    plain: u32,
}

impl Layout {
    fn new(sizes: &Sizes) -> Self {
        let broad = 1;
        let member = broad + sizes.broad_admin_organizations;
        let team_deep = member + 1;
        let installation = team_deep + 1;
        let team_wide = installation + 1;
        let blocked = team_wide + sizes.team_wide_organizations;
        let deactivated = blocked + sizes.blocked_organizations;
        let plain = deactivated + sizes.deactivated_organizations;
        Self {
            broad,
            member,
            team_deep,
            installation,
            team_wide,
            blocked,
            deactivated,
            plain,
        }
    }
}

/// The grantee rows `everyone` and `signed_in`, which the schema inserts
/// with random identifiers.
#[derive(Clone, Debug)]
pub struct Audiences {
    pub namespace: String,
    pub everyone: String,
    pub signed_in: String,
}

/// A persona the check runs statements as, with the request settings its
/// sessions carry.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Persona {
    pub name: String,
    pub settings: Vec<(String, String)>,
}

impl Persona {
    /// The caller kind selected by the bound identities.
    #[must_use]
    pub fn role(&self) -> &'static str {
        let mut user = "";
        let mut installation = "";
        for (setting, value) in &self.settings {
            match setting.as_str() {
                "app.user_id" => user = value,
                "app.installation_id" => installation = value,
                _ => {}
            }
        }
        match (user, installation) {
            ("", "") => "anon",
            (_, "") => "authenticated",
            _ if user == installation => "bot_installation",
            _ => "delegated",
        }
    }

    /// The transaction-local role switch for this caller.
    #[must_use]
    pub fn set_role_statement(&self) -> &'static str {
        match self.role() {
            "anon" => "SET LOCAL ROLE anon",
            "bot_installation" => "SET LOCAL ROLE bot_installation",
            "delegated" => "SET LOCAL ROLE delegated",
            _ => "SET LOCAL ROLE authenticated",
        }
    }
}

/// A value a known query draws for one persona, reachable and unreachable.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Anchor {
    pub persona: String,
    pub name: String,
    pub reachable: String,
    pub unreachable: String,
}

/// The core personas, in the order of their identifiers.
const PERSONAS: [(&str, bool); 11] = [
    ("member", true),
    ("broad_admin", true),
    ("team_deep", true),
    ("team_wide", true),
    ("grantee_many", true),
    ("link_holder", false),
    ("installation", false),
    ("installation_user", true),
    ("blocked", true),
    ("anonymous", false),
    ("operator", true),
];

fn persona_index(name: &str) -> usize {
    PERSONAS
        .iter()
        .position(|(persona, _)| *persona == name)
        .expect("a core persona")
}

fn persona_user(name: &str) -> Id {
    Id::new(Kind::Persona, 0, local(persona_index(name)))
}

fn persona_namespace(name: &str) -> Id {
    Id::new(Kind::PersonaNamespace, 0, local(persona_index(name)))
}

/// A schema built on the core, writing its own rows onto the core data.
///
/// A comparison loads both of its sides through the same extension and names
/// the side in `revision`. Rows of a batch leave out the tables and columns
/// the schema of [`Revision::Earlier`] lacks.
pub trait Extension {
    /// Writes the extension's rows for `organizations`, which `pass` has
    /// just written, into `batch`.
    fn organizations(
        &self,
        revision: Revision,
        pass: Pass,
        organizations: &[Organization],
        batch: &mut Batch,
    );

    /// Writes the extension's rows after the core personas of `pass`, and
    /// returns its own personas and anchors.
    fn finish(
        &self,
        revision: Revision,
        pass: Pass,
        generator: &Generator,
        batch: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>);

    /// Writes rows a `COPY` cannot carry, such as those the extension's own
    /// triggers derive, and returns further personas and anchors.
    ///
    /// Runs as the loading superuser once every row of `pass` is loaded and
    /// analyzed, with the audit triggers of the core off.
    ///
    /// # Errors
    ///
    /// Returns the first error of the server.
    fn populate(
        &self,
        _revision: Revision,
        _pass: Pass,
        _generator: &Generator,
        _client: &mut Client,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        Ok((Vec::new(), Vec::new()))
    }
}

/// The core alone.
#[derive(Clone, Copy, Debug, Default)]
pub struct Core;

impl Extension for Core {
    fn organizations(&self, _: Revision, _: Pass, _: &[Organization], _: &mut Batch) {}

    fn finish(
        &self,
        _: Revision,
        _: Pass,
        _: &Generator,
        _: &mut Batch,
    ) -> (Vec<Persona>, Vec<Anchor>) {
        (Vec::new(), Vec::new())
    }
}

/// The generator for one seed and one set of sizes.
#[derive(Clone, Debug)]
pub struct Generator {
    seed: u64,
    sizes: Sizes,
    layout: Layout,
    audiences: Audiences,
}

impl Generator {
    /// The generator for `seed` and `sizes`, granting to `audiences`.
    ///
    /// # Errors
    ///
    /// Returns which size is too small for the persona layout.
    pub fn new(seed: u64, sizes: Sizes, audiences: Audiences) -> Result<Self, Error> {
        sizes.validate()?;
        Ok(Self {
            seed,
            sizes,
            layout: Layout::new(&sizes),
            audiences,
        })
    }

    /// The tenant organization of `group`.
    #[must_use]
    pub fn organization(&self, group: u32) -> Organization {
        let shape = if group == self.layout.member {
            Shape {
                users: 20,
                resources: 50,
            }
        } else {
            self.sizes.shape()
        };
        Organization::generate(self.seed, group, shape)
    }

    fn reach_organizations(&self) -> u32 {
        (self.sizes.factor - 1) * self.sizes.broad_admin_organizations
    }

    fn reach_organization(&self, position: usize) -> Organization {
        let count = usize::try_from(self.reach_organizations()).expect("u32 fits usize");
        let offset =
            u32::try_from(position % count).expect("a position below a u32 count fits u32");
        self.organization(REACH_GROUP + offset)
    }

    fn plain_organization(&self, position: usize) -> Organization {
        let count =
            usize::try_from(self.sizes.organizations - self.layout.plain).expect("u32 fits usize");
        let offset =
            u32::try_from(position % count).expect("a position below a u32 count fits u32");
        self.organization(self.layout.plain + offset)
    }

    /// Writes `pass` of the side `revision` through `sink`, one batch at a
    /// time, each batch holding every row its foreign keys need besides rows
    /// of earlier batches.
    ///
    /// # Errors
    ///
    /// Returns the first error `sink` returns.
    pub fn write(
        &self,
        revision: Revision,
        pass: Pass,
        extension: &dyn Extension,
        sink: &mut dyn FnMut(Batch) -> Result<(), Error>,
    ) -> Result<(Vec<Persona>, Vec<Anchor>), Error> {
        let mut clock = Clock::default();
        let groups: Vec<u32> = match pass {
            Pass::Base => (0..self.sizes.organizations).collect(),
            Pass::Tenants => {
                (self.sizes.organizations..self.sizes.organizations * self.sizes.factor).collect()
            }
            Pass::Reach => (REACH_GROUP..REACH_GROUP + self.reach_organizations()).collect(),
        };
        for chunk in groups.chunks(FLUSH_ORGANIZATIONS) {
            let mut batch = Batch::default();
            let organizations: Vec<Organization> = chunk
                .iter()
                .map(|&group| self.organization(group))
                .collect();
            for organization in &organizations {
                organization.emit(&mut batch, &mut clock);
            }
            extension.organizations(revision, pass, &organizations, &mut batch);
            sink(batch)?;
        }
        let mut batch = Batch::default();
        match pass {
            Pass::Base => self.base_personas(&mut batch, &mut clock),
            Pass::Reach => self.reach_personas(&mut batch),
            Pass::Tenants => {}
        }
        let (mut personas, mut anchors) = extension.finish(revision, pass, self, &mut batch);
        sink(batch)?;
        personas.splice(0..0, self.personas(pass));
        anchors.splice(0..0, self.anchors());
        Ok((personas, anchors))
    }

    #[expect(
        clippy::too_many_lines,
        reason = "one block per persona, in persona order"
    )]
    fn base_personas(&self, batch: &mut Batch, clock: &mut Clock) {
        for (name, has_user) in PERSONAS {
            if has_user {
                batch.push(
                    Table::Users,
                    &[persona_user(name).into(), persona_namespace(name).into()],
                );
                batch.push(
                    Table::PlatformAuditEvents,
                    &[
                        Value::Text(&clock.tick()),
                        persona_user(name).into(),
                        "users".into(),
                        "INSERT".into(),
                        Value::Text(&format!("{{\"id\": \"{}\"}}", persona_user(name))),
                    ],
                );
            }
        }
        batch.push(Table::PlatformOperators, &[persona_user("operator").into()]);
        let layout = self.layout;

        let member = self.organization(layout.member);
        membership(batch, &member, persona_user("member"), "active");
        user_grant(
            batch,
            &member,
            member_project(&member),
            persona_user("member"),
            "reader",
            false,
        );

        let broad = persona_user("broad_admin");
        for group in layout.broad..layout.member {
            let organization = self.organization(group);
            membership(batch, &organization, broad, "active");
            user_grant(batch, &organization, organization.id, broad, "admin", false);
        }
        self.adversarial_trees(batch);
        let mut expired = BTreeSet::new();
        for position in 0..as_usize(self.sizes.expired_grants) {
            let organization = self.plain_organization(position);
            let containers = containers(&organization);
            let resource = containers[position / self.plain_count() % containers.len()];
            if expired.insert(resource) {
                user_grant(batch, &organization, resource, broad, "reader", true);
            }
        }
        for group in layout.deactivated..layout.plain {
            let organization = self.organization(group);
            membership(batch, &organization, broad, "deactivated");
            for resource in containers(&organization).into_iter().take(10) {
                user_grant(batch, &organization, resource, broad, "reader", false);
            }
        }

        let deep = self.organization(layout.team_deep);
        membership(batch, &deep, persona_user("team_deep"), "active");
        let chain: Vec<Id> = (0..20)
            .map(|team| Id::new(Kind::Team, deep.group, local(PERSONA_LOCAL + team)))
            .collect();
        for (position, team) in chain.iter().enumerate() {
            let parent = position.checked_sub(1).map(|parent| chain[parent]);
            batch.push(
                Table::Teams,
                &[
                    deep.namespace.into(),
                    (*team).into(),
                    deep.namespace.into(),
                    deep.id.into(),
                    parent.map(|_| deep.namespace).into(),
                    parent.into(),
                ],
            );
        }
        team_member(batch, &deep, chain[19], persona_user("team_deep"));
        for resource in containers(&deep)
            .into_iter()
            .take(as_usize(self.sizes.team_deep_grants))
        {
            grant(
                batch,
                &deep,
                resource,
                (deep.namespace, chain[0], "team"),
                "reader",
            );
        }

        for group in layout.team_wide..layout.blocked {
            let organization = self.organization(group);
            membership(batch, &organization, persona_user("team_wide"), "active");
            team_member(
                batch,
                &organization,
                organization.teams[0].id,
                persona_user("team_wide"),
            );
        }

        let mut scattered = BTreeSet::new();
        for position in 0..as_usize(self.sizes.scattered_grants) {
            let organization = self.plain_organization(position);
            let ownable =
                organization.ownables[position / self.plain_count() % organization.ownables.len()];
            if scattered.insert(ownable) {
                user_grant(
                    batch,
                    &organization,
                    ownable,
                    persona_user("grantee_many"),
                    "reader",
                    false,
                );
            }
        }

        for link in self.persona_links(Pass::Base) {
            let organization = self.plain_organization(link.position);
            Self::link(batch, &organization, &link);
        }

        let installation = self.organization(layout.installation);
        batch.push(
            Table::AgentConsents,
            &[
                persona_user("installation_user").into(),
                installation.namespace.into(),
                installation.installation.into(),
                installation.namespace.into(),
                installation.id.into(),
            ],
        );
        membership(
            batch,
            &installation,
            persona_user("installation_user"),
            "active",
        );
        for resource in containers(&installation)
            .into_iter()
            .take(as_usize(self.sizes.installation_grants))
        {
            grant(
                batch,
                &installation,
                resource,
                (
                    installation.namespace,
                    installation.installation,
                    "installation",
                ),
                "reader",
            );
            user_grant(
                batch,
                &installation,
                resource,
                persona_user("installation_user"),
                "reader",
                false,
            );
        }

        for group in layout.blocked..layout.deactivated {
            let organization = self.organization(group);
            membership(batch, &organization, persona_user("blocked"), "active");
            if group - layout.blocked < Self::blocked_count(self.sizes.blocked_organizations) {
                block(batch, &organization, persona_user("blocked"));
            }
        }

        let mut audiences = BTreeSet::new();
        for position in 0..as_usize(self.sizes.audience_grants) {
            let organization = self.plain_organization(position);
            self.audience(batch, &organization, position, &mut audiences);
        }
    }

    #[expect(clippy::too_many_lines, reason = "one block per adversarial shape")]
    fn adversarial_trees(&self, batch: &mut Batch) {
        let deep = self.organization(self.layout.broad);
        let mut parent = deep.id;
        for level in 0..20 {
            let id = Id::new(Kind::Resource, deep.group, local(PERSONA_LOCAL + level));
            let kind = if level == 19 { "project" } else { "folder" };
            emit_resource(
                batch,
                deep.namespace,
                deep.id,
                &Resource {
                    namespace: deep.namespace,
                    id,
                    kind,
                    parent: Some(parent),
                    created_by: None,
                    archived: false,
                    writers_can_share: false,
                },
            );
            parent = id;
        }
        for ownable in 0..5 {
            let id = Id::new(
                Kind::Resource,
                deep.group,
                local(PERSONA_LOCAL + 20 + ownable),
            );
            emit_resource(
                batch,
                deep.namespace,
                deep.id,
                &Resource {
                    namespace: deep.namespace,
                    id,
                    kind: "ownable",
                    parent: Some(parent),
                    created_by: Some(deep.founder()),
                    archived: false,
                    writers_can_share: false,
                },
            );
        }

        let wide = self.organization(self.layout.broad + 1);
        let folder = wide_folder(&wide);
        emit_resource(
            batch,
            wide.namespace,
            wide.id,
            &Resource {
                namespace: wide.namespace,
                id: folder,
                kind: "folder",
                parent: Some(wide.id),
                created_by: None,
                archived: false,
                writers_can_share: false,
            },
        );
        for child in 0..as_usize(self.sizes.wide_children) {
            let id = Id::new(Kind::Resource, wide.group, local(PERSONA_LOCAL + 1 + child));
            emit_resource(
                batch,
                wide.namespace,
                wide.id,
                &Resource {
                    namespace: wide.namespace,
                    id,
                    kind: "project",
                    parent: Some(folder),
                    created_by: None,
                    archived: false,
                    writers_can_share: false,
                },
            );
        }

        let archived = self.organization(self.layout.broad + 2);
        let folder = archived_folder(&archived);
        emit_resource(
            batch,
            archived.namespace,
            archived.id,
            &Resource {
                namespace: archived.namespace,
                id: folder,
                kind: "folder",
                parent: Some(archived.id),
                created_by: None,
                archived: true,
                writers_can_share: false,
            },
        );
        for project in 0..5 {
            let id = Id::new(
                Kind::Resource,
                archived.group,
                local(PERSONA_LOCAL + 1 + project),
            );
            emit_resource(
                batch,
                archived.namespace,
                archived.id,
                &Resource {
                    namespace: archived.namespace,
                    id,
                    kind: "project",
                    parent: Some(folder),
                    created_by: None,
                    archived: false,
                    writers_can_share: false,
                },
            );
            for ownable in 0..4 {
                let child = Id::new(
                    Kind::Resource,
                    archived.group,
                    local(PERSONA_LOCAL + 100 + project * 4 + ownable),
                );
                emit_resource(
                    batch,
                    archived.namespace,
                    archived.id,
                    &Resource {
                        namespace: archived.namespace,
                        id: child,
                        kind: "ownable",
                        parent: Some(id),
                        created_by: Some(archived.founder()),
                        archived: false,
                        writers_can_share: false,
                    },
                );
            }
        }
    }

    #[expect(
        clippy::too_many_lines,
        reason = "one block per persona whose reach grows"
    )]
    fn reach_personas(&self, batch: &mut Batch) {
        let more = |count: u32| as_usize((self.sizes.factor - 1) * count);
        for position in 0..as_usize(self.reach_organizations()) {
            let organization = self.reach_organization(position);
            membership(batch, &organization, persona_user("broad_admin"), "active");
            user_grant(
                batch,
                &organization,
                organization.id,
                persona_user("broad_admin"),
                "admin",
                false,
            );
        }
        for position in 0..more(1) {
            let organization = self.reach_organization(position);
            user_grant(
                batch,
                &organization,
                organization.projects[0],
                persona_user("member"),
                "reader",
                false,
            );
        }
        let deep = self.organization(self.layout.team_deep);
        let root = Id::new(Kind::Team, deep.group, local(PERSONA_LOCAL));
        let mut granted = BTreeSet::new();
        for position in 0..more(self.sizes.team_deep_grants) {
            let organization = self.reach_organization(position);
            let containers = containers(&organization);
            let resource =
                containers[position / as_usize(self.reach_organizations()) % containers.len()];
            if granted.insert(resource) {
                grant(
                    batch,
                    &organization,
                    resource,
                    (deep.namespace, root, "team"),
                    "reader",
                );
            }
        }
        let mut joined = BTreeSet::new();
        let mut teams = BTreeSet::new();
        for position in 0..more(self.sizes.team_wide_organizations) {
            let organization = self.reach_organization(position);
            if joined.insert(organization.group) {
                membership(batch, &organization, persona_user("team_wide"), "active");
            }
            let team = organization.teams
                [position / as_usize(self.reach_organizations()) % organization.teams.len()]
            .id;
            if teams.insert(team) {
                team_member(batch, &organization, team, persona_user("team_wide"));
            }
        }
        let mut scattered = BTreeSet::new();
        for position in 0..more(self.sizes.scattered_grants) {
            let organization = self.reach_organization(position);
            let ownable = organization.ownables
                [position / as_usize(self.reach_organizations()) % organization.ownables.len()];
            if scattered.insert(ownable) {
                user_grant(
                    batch,
                    &organization,
                    ownable,
                    persona_user("grantee_many"),
                    "reader",
                    false,
                );
            }
        }
        for link in self
            .persona_links(Pass::Reach)
            .into_iter()
            .filter(|link| link.in_reach)
        {
            let organization = self.reach_organization(link.position);
            Self::link(batch, &organization, &link);
        }
        let installation = self.organization(self.layout.installation);
        for position in 0..more(self.sizes.installation_grants) {
            let id = Id::new(
                Kind::Resource,
                installation.group,
                local(REACH_LOCAL + position),
            );
            emit_resource(
                batch,
                installation.namespace,
                installation.id,
                &Resource {
                    namespace: installation.namespace,
                    id,
                    kind: "project",
                    parent: Some(installation.id),
                    created_by: None,
                    archived: false,
                    writers_can_share: false,
                },
            );
            emit_grant(
                batch,
                installation.namespace,
                installation.id,
                &Grant {
                    resource_namespace: installation.namespace,
                    resource: id,
                    resource_kind: "project",
                    grantee_namespace: installation.namespace,
                    grantee: installation.installation,
                    grantee_kind: "installation",
                    role: "reader",
                    expired: false,
                },
            );
            emit_user_grant(
                batch,
                installation.namespace,
                installation.id,
                &UserGrant {
                    resource_namespace: installation.namespace,
                    resource: id,
                    resource_kind: "project",
                    user: persona_user("installation_user"),
                    role: "reader",
                    expired: false,
                },
            );
        }
        let blocked = more(self.sizes.blocked_organizations);
        let mut members = BTreeSet::new();
        for position in 0..blocked {
            let organization = self.reach_organization(position);
            if members.insert(organization.group) {
                membership(batch, &organization, persona_user("blocked"), "active");
                if position
                    < as_usize(Self::blocked_count(
                        u32::try_from(blocked).expect("fits u32"),
                    ))
                {
                    block(batch, &organization, persona_user("blocked"));
                }
            }
        }
        let mut audiences = BTreeSet::new();
        for position in 0..more(self.sizes.audience_grants) {
            let organization = self.reach_organization(position);
            self.audience(batch, &organization, position, &mut audiences);
        }
    }

    fn plain_count(&self) -> usize {
        as_usize(self.sizes.organizations - self.layout.plain)
    }

    fn blocked_count(organizations: u32) -> u32 {
        (organizations * 4)
            .div_ceil(5)
            .min(organizations.saturating_sub(1))
            .max(1)
    }

    /// The links the link holder presents in `pass`, half of the base ones
    /// revoked.
    fn persona_links(&self, pass: Pass) -> Vec<PersonaLink> {
        let base = as_usize(self.sizes.links);
        let mut links = Vec::new();
        for position in 0..base * 2 {
            let organization = self.plain_organization(position);
            let id = Id::new(
                Kind::Link,
                organization.group,
                local(PERSONA_LOCAL + position),
            );
            links.push(PersonaLink {
                position,
                in_reach: false,
                namespace: organization.namespace,
                id,
                revoked: position >= base,
            });
        }
        if pass == Pass::Reach {
            for position in 0..as_usize((self.sizes.factor - 1) * self.sizes.links) {
                let organization = self.reach_organization(position);
                let id = Id::new(
                    Kind::Link,
                    organization.group,
                    local(REACH_LOCAL + position),
                );
                links.push(PersonaLink {
                    position,
                    in_reach: true,
                    namespace: organization.namespace,
                    id,
                    revoked: false,
                });
            }
        }
        links
    }

    fn link(batch: &mut Batch, organization: &Organization, link: &PersonaLink) {
        batch.push(
            Table::ShareLinks,
            &[
                organization.namespace.into(),
                link.id.into(),
                organization.namespace.into(),
                organization.id.into(),
                Value::Null,
                if link.revoked {
                    PAST.into()
                } else {
                    Value::Null
                },
                organization.founder().into(),
            ],
        );
        grant(
            batch,
            organization,
            organization.folders[0],
            (organization.namespace, link.id, "link"),
            "reader",
        );
    }

    fn audience(
        &self,
        batch: &mut Batch,
        organization: &Organization,
        position: usize,
        granted: &mut BTreeSet<(Id, &'static str)>,
    ) {
        for (grantee, kind, resource, resource_kind) in [
            (
                &self.audiences.everyone,
                "everyone",
                organization.folders[position % organization.folders.len()],
                "folder",
            ),
            (
                &self.audiences.signed_in,
                "signed_in",
                organization.projects[position % organization.projects.len()],
                "project",
            ),
        ] {
            if !granted.insert((resource, kind)) {
                continue;
            }
            batch.push(
                Table::Grants,
                &[
                    organization.namespace.into(),
                    resource.into(),
                    resource_kind.into(),
                    organization.namespace.into(),
                    organization.id.into(),
                    Value::Text(&self.audiences.namespace),
                    Value::Text(grantee),
                    kind.into(),
                    "reader".into(),
                    Value::Null,
                ],
            );
        }
    }

    /// The core personas with the settings their sessions carry in `pass`.
    #[must_use]
    pub fn personas(&self, pass: Pass) -> Vec<Persona> {
        let installation = self.organization(self.layout.installation);
        let links: Vec<String> = self
            .persona_links(pass)
            .into_iter()
            .map(|link| {
                format!(
                    "{{\"namespace_id\": \"{}\", \"id\": \"{}\"}}",
                    link.namespace, link.id
                )
            })
            .collect();
        PERSONAS
            .iter()
            .map(|&(name, has_user)| {
                let mut settings = Vec::new();
                if has_user {
                    settings.push(("app.user_id".to_owned(), persona_user(name).to_string()));
                    settings.push((
                        "app.verified_email".to_owned(),
                        format!("{name}@example.com"),
                    ));
                }
                if name == "installation" || name == "installation_user" {
                    settings.push((
                        "app.installation_namespace_id".to_owned(),
                        installation.namespace.to_string(),
                    ));
                    settings.push((
                        "app.installation_id".to_owned(),
                        installation.installation.to_string(),
                    ));
                    settings.push((
                        "app.app_namespace_id".to_owned(),
                        installation.namespace.to_string(),
                    ));
                    settings.push(("app.app_id".to_owned(), installation.app.to_string()));
                    settings.push((
                        "app.bot_list".to_owned(),
                        concat!(
                            "namespaces:read,namespaces:insert,namespaces:update,namespaces:delete,",
                            "grantees:read,grantees:insert,grantees:update,grantees:delete,",
                            "users:read,users:insert,users:update,users:delete,",
                            "organizations:read,organizations:insert,organizations:update,organizations:delete,",
                            "memberships:read,memberships:insert,memberships:update,memberships:delete,",
                            "teams:read,teams:insert,teams:update,teams:delete,",
                            "team_members:read,team_members:insert,team_members:update,team_members:delete,",
                            "resources:read,resources:insert,resources:update,resources:delete,",
                            "edit_claims:read,edit_claims:insert,edit_claims:update,edit_claims:delete,",
                            "field_claims:read,field_claims:insert,field_claims:update,field_claims:delete,",
                            "co_edited_states:read,co_edited_states:insert,co_edited_states:update,co_edited_states:delete,",
                            "grants:read,grants:insert,grants:update,grants:delete,",
                            "user_grants:read,user_grants:insert,user_grants:update,user_grants:delete,",
                            "user_blocks:read,user_blocks:insert,user_blocks:update,user_blocks:delete,",
                            "installation_blocks:read,installation_blocks:insert,installation_blocks:update,installation_blocks:delete,",
                            "audit_events:read,audit_events:insert,audit_events:update,audit_events:delete,",
                            "apps:read,apps:insert,apps:update,apps:delete,",
                            "app_installations:read,app_installations:insert,app_installations:update,app_installations:delete,",
                            "app_list_versions:read,app_list_versions:insert,app_list_versions:update,app_list_versions:delete,",
                            "app_list_entries:read,app_list_entries:insert,app_list_entries:update,app_list_entries:delete,",
                            "installation_optional_tables:read,installation_optional_tables:insert,installation_optional_tables:update,installation_optional_tables:delete",
                        ).to_owned(),
                    ));
                    if name == "installation" {
                        settings.push((
                            "app.user_id".to_owned(),
                            installation.installation.to_string(),
                        ));
                    }
                }
                if name == "link_holder" {
                    settings.push(("app.link_ids".to_owned(), format!("[{}]", links.join(", "))));
                }
                Persona {
                    name: name.to_owned(),
                    settings,
                }
            })
            .collect()
    }

    /// The values the known queries draw for every core persona, with every
    /// unreachable value in organization 0, which no persona reaches.
    #[must_use]
    pub fn anchors(&self) -> Vec<Anchor> {
        let unreachable = entities(&self.organization(0));
        let layout = self.layout;
        let mut anchors = Vec::new();
        for (name, _) in PERSONAS {
            let home = match name {
                "member" => layout.member,
                "team_deep" => layout.team_deep,
                "team_wide" => layout.team_wide,
                "installation" | "installation_user" => layout.installation,
                "blocked" => layout.blocked + Self::blocked_count(self.sizes.blocked_organizations),
                "grantee_many" | "link_holder" | "anonymous" => layout.plain,
                _ => layout.broad,
            };
            let organization = self.organization(home);
            let mut reachable = entities(&organization);
            match name {
                "member" => {
                    let project = member_project(&organization);
                    set(&mut reachable, "project", project.to_string());
                    set(
                        &mut reachable,
                        "ownable_namespace",
                        organization
                            .resource_namespace(ownable_under(&organization, project))
                            .to_string(),
                    );
                    set(
                        &mut reachable,
                        "ownable",
                        ownable_under(&organization, project).to_string(),
                    );
                }
                "grantee_many" => set(
                    &mut reachable,
                    "ownable",
                    organization.ownables[0].to_string(),
                ),
                "link_holder" | "anonymous" => set(
                    &mut reachable,
                    "folder",
                    organization.folders[0].to_string(),
                ),
                "broad_admin" => {
                    let wide = self.organization(layout.broad + 1);
                    let archived = self.organization(layout.broad + 2);
                    reachable.push(("wide_folder", wide_folder(&wide).to_string()));
                    reachable.push(("wide_folder_namespace", wide.namespace.to_string()));
                    reachable.push(("archived_folder", archived_folder(&archived).to_string()));
                    reachable.push(("archived_folder_namespace", archived.namespace.to_string()));
                    reachable.push(("deep_ownable_namespace", organization.namespace.to_string()));
                    reachable.push((
                        "deep_project",
                        Id::new(
                            Kind::Resource,
                            organization.group,
                            local(PERSONA_LOCAL + 19),
                        )
                        .to_string(),
                    ));
                    reachable.push((
                        "deep_ownable",
                        Id::new(
                            Kind::Resource,
                            organization.group,
                            local(PERSONA_LOCAL + 20),
                        )
                        .to_string(),
                    ));
                }
                _ => {}
            }
            for (anchor, value) in reachable {
                let other = unreachable
                    .iter()
                    .find(|(candidate, _)| *candidate == anchor)
                    .map_or_else(|| value.clone(), |(_, other)| other.clone());
                anchors.push(Anchor {
                    persona: name.to_owned(),
                    name: anchor.to_owned(),
                    reachable: value,
                    unreachable: other,
                });
            }
            let fixed = [
                ("namespace", persona_namespace(name).to_string()),
                ("new_id", Id::new(Kind::New, 0, 1).to_string()),
                ("new_id_2", Id::new(Kind::New, 0, 2).to_string()),
            ];
            for (anchor, value) in fixed {
                anchors.push(Anchor {
                    persona: name.to_owned(),
                    name: anchor.to_owned(),
                    reachable: value.clone(),
                    unreachable: value,
                });
            }
        }
        anchors
    }
}

/// A share link the link holder presents.
#[derive(Clone, Copy, Debug)]
struct PersonaLink {
    position: usize,
    in_reach: bool,
    namespace: Id,
    id: Id,
    revoked: bool,
}

fn set(entities: &mut [(&'static str, String)], name: &str, value: String) {
    if let Some(entry) = entities
        .iter_mut()
        .find(|(candidate, _)| *candidate == name)
    {
        entry.1 = value;
    }
}

/// The named rows of `organization` a known query can address.
fn entities(organization: &Organization) -> Vec<(&'static str, String)> {
    let team_grant = organization
        .grants
        .iter()
        .find(|grant| grant.grantee_kind == "team")
        .expect("every team holds a grant");
    let member_grant = organization.user_grants.first();
    let link = organization.links[0].id;
    vec![
        ("organization_namespace", organization.namespace.to_string()),
        ("organization", organization.id.to_string()),
        ("folder_namespace", organization.namespace.to_string()),
        ("project_namespace", organization.namespace.to_string()),
        (
            "ownable_namespace",
            organization
                .resource_namespace(organization.ownables[0])
                .to_string(),
        ),
        (
            "other_project_namespace",
            organization.namespace.to_string(),
        ),
        ("folder", organization.folders[0].to_string()),
        ("project", organization.projects[0].to_string()),
        ("ownable", organization.ownables[0].to_string()),
        (
            "other_project",
            organization.projects[organization.projects.len() - 1].to_string(),
        ),
        ("team_namespace", organization.namespace.to_string()),
        ("team", organization.teams[0].id.to_string()),
        (
            "team_member",
            organization.users[organization.teams[0]
                .members
                .first()
                .expect("the first team has a member")
                .0]
                .to_string(),
        ),
        (
            "leaf_team",
            organization
                .teams
                .last()
                .expect("every organization has a team")
                .id
                .to_string(),
        ),
        ("user", organization.users[1].to_string()),
        ("founder", organization.founder().to_string()),
        (
            "grant_resource_namespace",
            team_grant.resource_namespace.to_string(),
        ),
        ("grant_resource", team_grant.resource.to_string()),
        (
            "grant_grantee_namespace",
            team_grant.grantee_namespace.to_string(),
        ),
        ("grant_grantee", team_grant.grantee.to_string()),
        (
            "user_grant_resource_namespace",
            member_grant
                .map_or(organization.namespace, |grant| grant.resource_namespace)
                .to_string(),
        ),
        (
            "user_grant_resource",
            member_grant
                .map_or(organization.id, |grant| grant.resource)
                .to_string(),
        ),
        (
            "user_grant_user",
            member_grant
                .map_or(organization.founder(), |grant| grant.user)
                .to_string(),
        ),
        ("link_namespace", organization.namespace.to_string()),
        ("link", link.to_string()),
        ("invitation_namespace", organization.namespace.to_string()),
        ("invitation", organization.invitations[0].to_string()),
        ("installation_namespace", organization.namespace.to_string()),
        ("installation", organization.installation.to_string()),
        ("app_namespace", organization.namespace.to_string()),
        ("app", organization.app.to_string()),
    ]
}

fn member_project(organization: &Organization) -> Id {
    organization
        .ownables
        .first()
        .and_then(|ownable| {
            organization
                .resources
                .iter()
                .find(|resource| resource.id == *ownable)
                .and_then(|resource| resource.parent)
        })
        .unwrap_or(organization.projects[0])
}

fn ownable_under(organization: &Organization, project: Id) -> Id {
    organization
        .resources
        .iter()
        .find(|resource| resource.kind == "ownable" && resource.parent == Some(project))
        .map_or(organization.ownables[0], |resource| resource.id)
}

fn wide_folder(organization: &Organization) -> Id {
    Id::new(Kind::Resource, organization.group, local(PERSONA_LOCAL))
}

fn archived_folder(organization: &Organization) -> Id {
    Id::new(Kind::Resource, organization.group, local(PERSONA_LOCAL))
}

/// The folders and projects of `organization`, its first folder and first
/// project leading.
fn containers(organization: &Organization) -> Vec<Id> {
    let mut containers = vec![organization.folders[0], organization.projects[0]];
    containers.extend(organization.folders.iter().skip(1));
    containers.extend(organization.projects.iter().skip(1));
    containers
}

fn as_usize(count: u32) -> usize {
    usize::try_from(count).expect("u32 fits usize")
}

fn membership(batch: &mut Batch, organization: &Organization, user: Id, state: &str) {
    batch.push(
        Table::Memberships,
        &[
            organization.namespace.into(),
            organization.id.into(),
            user.into(),
            state.into(),
        ],
    );
}

fn team_member(batch: &mut Batch, organization: &Organization, team: Id, user: Id) {
    batch.push(
        Table::TeamMembers,
        &[
            organization.namespace.into(),
            team.into(),
            organization.namespace.into(),
            organization.id.into(),
            user.into(),
            "member".into(),
        ],
    );
}

fn user_grant(
    batch: &mut Batch,
    organization: &Organization,
    resource: Id,
    user: Id,
    role: &'static str,
    expired: bool,
) {
    emit_user_grant(
        batch,
        organization.namespace,
        organization.id,
        &UserGrant {
            resource_namespace: organization.resource_namespace(resource),
            resource,
            resource_kind: base_kind(organization, resource),
            user,
            role,
            expired,
        },
    );
}

fn grant(
    batch: &mut Batch,
    organization: &Organization,
    resource: Id,
    (namespace, grantee, kind): (Id, Id, &'static str),
    role: &'static str,
) {
    emit_grant(
        batch,
        organization.namespace,
        organization.id,
        &Grant {
            resource_namespace: organization.resource_namespace(resource),
            resource,
            resource_kind: base_kind(organization, resource),
            grantee_namespace: namespace,
            grantee,
            grantee_kind: kind,
            role,
            expired: false,
        },
    );
}

/// The kind of `resource`, which persona grants take from the organization's base tree.
fn base_kind(organization: &Organization, resource: Id) -> &'static str {
    organization
        .resource_kind(resource)
        .expect("persona grants name base resources")
}

fn block(batch: &mut Batch, organization: &Organization, user: Id) {
    batch.push(
        Table::UserBlocks,
        &[
            organization.namespace.into(),
            organization.id.into(),
            user.into(),
            FUTURE.into(),
        ],
    );
}

#[cfg(test)]
mod tests {
    use super::{Audiences, Core, Generator, Pass, Revision, Sizes, copy::Table};

    fn generator() -> Generator {
        let audiences = Audiences {
            namespace: "n".into(),
            everyone: "e".into(),
            signed_in: "s".into(),
        };
        Generator::new(5, Sizes::smoke(), audiences).expect("smoke sizes fit the layout")
    }

    #[test]
    fn scoped_personas_bind_their_kind_and_registry_scope() {
        let personas = generator().personas(Pass::Base);
        for (name, role) in [
            ("installation", "bot_installation"),
            ("installation_user", "delegated"),
            ("anonymous", "anon"),
            ("broad_admin", "authenticated"),
        ] {
            let persona = personas
                .iter()
                .find(|persona| persona.name == name)
                .expect("core persona");
            assert_eq!(persona.role(), role);
            if matches!(role, "bot_installation" | "delegated") {
                for setting in ["app.app_namespace_id", "app.app_id", "app.bot_list"] {
                    assert!(
                        persona
                            .settings
                            .iter()
                            .any(|(key, value)| key == setting && !value.is_empty())
                    );
                }
            }
        }
    }

    #[test]
    fn installations_have_list_headers_and_the_agent_has_consent() {
        let mut installations = 0;
        let mut versions = 0;
        let mut consents = 0;
        generator()
            .write(Revision::Current, Pass::Base, &Core, &mut |batch| {
                installations += batch.count(Table::AppInstallations);
                versions += batch.count(Table::AppListVersions);
                consents += batch.count(Table::AgentConsents);
                Ok(())
            })
            .expect("infallible sink");
        assert!(installations > 0);
        assert_eq!(versions, installations);
        assert_eq!(consents, 1);
    }

    #[test]
    fn smoke_sizes_write_every_pass_with_the_planned_volumes() {
        let generator = generator();
        let mut resources = [0_u64; 3];
        for (slot, pass) in Pass::ALL.into_iter().enumerate() {
            generator
                .write(Revision::Current, pass, &Core, &mut |batch| {
                    resources[slot] += batch.count(Table::Resources);
                    Ok(())
                })
                .expect("a sink that never fails");
        }
        let sizes = Sizes::smoke();
        let adversarial = 25 + 1 + u64::from(sizes.wide_children) + 1 + 5 + 20;
        assert_eq!(
            resources[0],
            sizes.resources + 50 - sizes.resources / u64::from(sizes.organizations) + adversarial
        );
        assert_eq!(resources[1], sizes.resources * u64::from(sizes.factor - 1));
        assert!(resources[2] >= sizes.resources / u64::from(sizes.organizations) * 27);
    }

    #[test]
    fn unreachable_anchors_differ_from_reachable_ones() {
        let anchors = generator().anchors();
        let resource = anchors
            .iter()
            .find(|anchor| anchor.persona == "broad_admin" && anchor.name == "ownable")
            .expect("broad_admin addresses an ownable");
        assert_ne!(resource.reachable, resource.unreachable);
        assert!(resource.unreachable.starts_with("06000000"));
    }

    #[test]
    fn too_few_organizations_are_refused() {
        let sizes = Sizes {
            organizations: 5,
            ..Sizes::smoke()
        };
        assert!(sizes.validate().is_err());
    }
}
