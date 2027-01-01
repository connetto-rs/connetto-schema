//! One tenant organization with its members, teams, resource tree, grants,
//! links, app, installation, blocks, invitations and audit trail.

use std::collections::BTreeSet;

use super::{
    copy::{Batch, Table, Value},
    id::{Id, Kind, Random},
};

pub const PAST: &str = "2000-01-01 00:00:00+00";
pub const FUTURE: &str = "2100-01-01 00:00:00+00";

/// How large one organization is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Shape {
    pub users: usize,
    pub resources: usize,
}

#[derive(Clone, Debug)]
pub struct Team {
    pub id: Id,
    pub parent: Option<Id>,
    /// Indexes into [`Organization::users`] with their team role.
    pub members: Vec<(usize, &'static str)>,
}

#[derive(Clone, Debug)]
pub struct Resource {
    pub namespace: Id,
    pub id: Id,
    pub kind: &'static str,
    pub parent: Option<Id>,
    pub created_by: Option<Id>,
    pub archived: bool,
    pub writers_can_share: bool,
}

#[derive(Clone, Debug)]
pub struct Grant {
    pub resource_namespace: Id,
    pub resource: Id,
    pub resource_kind: &'static str,
    pub grantee_namespace: Id,
    pub grantee: Id,
    pub grantee_kind: &'static str,
    pub role: &'static str,
    pub expired: bool,
}

#[derive(Clone, Debug)]
pub struct UserGrant {
    pub resource_namespace: Id,
    pub resource: Id,
    pub resource_kind: &'static str,
    pub user: Id,
    pub role: &'static str,
    pub expired: bool,
}

#[derive(Clone, Debug)]
pub struct Link {
    pub id: Id,
    pub revoked: bool,
    pub expired: bool,
}

/// A generated organization, the same for the same seed and group.
#[derive(Clone, Debug)]
pub struct Organization {
    pub group: u32,
    pub namespace: Id,
    pub id: Id,
    pub users: Vec<Id>,
    pub user_namespaces: Vec<Id>,
    pub deactivated: BTreeSet<usize>,
    pub teams: Vec<Team>,
    pub resources: Vec<Resource>,
    pub folders: Vec<Id>,
    pub projects: Vec<Id>,
    pub ownables: Vec<Id>,
    pub grants: Vec<Grant>,
    pub user_grants: Vec<UserGrant>,
    pub links: Vec<Link>,
    pub app: Id,
    pub installation: Id,
    pub installation_namespace: Id,
    pub invitations: Vec<Id>,
}

impl Organization {
    /// The organization of `group` shaped as `shape`.
    ///
    /// # Panics
    ///
    /// Panics when `shape` has fewer than two users or three resources.
    #[must_use]
    pub fn generate(seed: u64, group: u32, shape: Shape) -> Self {
        assert!(
            shape.users >= 2,
            "an organization needs a founder and a member"
        );
        assert!(
            shape.resources >= 3,
            "an organization needs a root, a folder and a project"
        );
        let mut random = Random::new(seed, &[u64::from(group), 1]);
        let users: Vec<Id> = (0..shape.users)
            .map(|user| Id::new(Kind::User, group, local(user)))
            .collect();
        let user_namespaces = (0..shape.users)
            .map(|user| Id::new(Kind::UserNamespace, group, local(user)))
            .collect();
        let namespace = Id::new(Kind::UserNamespace, group, 0);
        let id = Id::new(Kind::Organization, group, 0);
        let deactivated: BTreeSet<usize> =
            (1..shape.users).filter(|_| random.chance(1, 20)).collect();
        let active: Vec<usize> = (0..shape.users)
            .filter(|user| !deactivated.contains(user))
            .collect();

        let mut organization = Self {
            group,
            namespace,
            id,
            users,
            user_namespaces,
            deactivated,
            teams: Vec::new(),
            resources: vec![Resource {
                namespace,
                id,
                kind: "organization",
                parent: None,
                created_by: None,
                archived: false,
                writers_can_share: false,
            }],
            folders: Vec::new(),
            projects: Vec::new(),
            ownables: Vec::new(),
            grants: Vec::new(),
            user_grants: Vec::new(),
            links: Vec::new(),
            app: Id::new(Kind::App, group, 0),
            installation: Id::new(Kind::Installation, group, 0),
            installation_namespace: Id::new(Kind::InstallationNamespace, group, 0),
            invitations: Vec::new(),
        };
        let mut sharing = Random::new(seed, &[u64::from(group), 2]);
        organization.tree(&mut random, &mut sharing, shape.resources, &active);
        organization.teams(&mut random, &active);
        organization.grants(&mut random, &active);
        organization.invitations = (0..shape.users.div_ceil(20))
            .map(|invitation| Id::new(Kind::Invitation, group, local(invitation)))
            .collect();
        organization
    }

    fn tree(
        &mut self,
        random: &mut Random,
        sharing: &mut Random,
        resources: usize,
        active: &[usize],
    ) {
        let containers = ((resources - 1) / 10).max(2);
        let folders = (containers * 3 / 10).max(1);
        let mut next = 1;
        let mut depth = vec![0_usize];
        for folder in 0..folders {
            let parent = if folder == 0 || random.chance(1, 3) {
                None
            } else {
                let candidate = random.below(self.folders.len());
                (depth[candidate + 1] < 5).then_some(candidate)
            };
            let id = Id::new(Kind::Resource, self.group, local(next));
            next += 1;
            depth.push(parent.map_or(1, |parent| depth[parent + 1] + 1));
            self.resources.push(Resource {
                namespace: self.namespace,
                id,
                kind: "folder",
                parent: Some(parent.map_or(self.id, |parent| self.folders[parent])),
                created_by: None,
                archived: false,
                writers_can_share: false,
            });
            self.folders.push(id);
        }
        for _ in folders..containers {
            let parent = if random.chance(1, 4) {
                self.id
            } else {
                self.folders[random.below(self.folders.len())]
            };
            let id = Id::new(Kind::Resource, self.group, local(next));
            next += 1;
            self.resources.push(Resource {
                namespace: self.namespace,
                id,
                kind: "project",
                parent: Some(parent),
                created_by: None,
                archived: false,
                writers_can_share: false,
            });
            self.projects.push(id);
        }
        let mut populated = vec![false; self.projects.len()];
        for _ in containers + 1..resources {
            let project = random.below(self.projects.len());
            let parent = self.projects[project];
            // The personas' `ownable` anchors address the first ownable under a project.
            let anchor = !std::mem::replace(&mut populated[project], true);
            let id = Id::new(Kind::Resource, self.group, local(next));
            next += 1;
            let creator = active[random.below(active.len())];
            self.resources.push(Resource {
                namespace: self.user_namespaces[creator],
                id,
                kind: "ownable",
                parent: Some(parent),
                created_by: Some(self.users[creator]),
                archived: false,
                writers_can_share: !anchor && sharing.chance(1, 100),
            });
            self.ownables.push(id);
        }
    }

    fn teams(&mut self, random: &mut Random, active: &[usize]) {
        let count = (self.users.len() / 10).max(1);
        let mut depth = Vec::with_capacity(count);
        for team in 0..count {
            let parent = if team == 0 || random.chance(1, 2) {
                None
            } else {
                let candidate = random.below(team);
                (depth[candidate] < 3).then_some(candidate)
            };
            depth.push(parent.map_or(1, |parent| depth[parent] + 1));
            self.teams.push(Team {
                id: Id::new(Kind::Team, self.group, local(team)),
                parent: parent.map(|parent| self.teams[parent].id),
                members: Vec::new(),
            });
        }
        for (position, &user) in active.iter().filter(|&&user| user != 0).enumerate() {
            let team = &mut self.teams[position % count];
            let role = if team.members.is_empty() {
                "admin"
            } else {
                "member"
            };
            team.members.push((user, role));
        }
    }

    fn grants(&mut self, random: &mut Random, active: &[usize]) {
        self.grants.push(Grant {
            resource_namespace: self.namespace,
            resource: self.folders[0],
            resource_kind: "folder",
            grantee_namespace: self.namespace,
            grantee: self.id,
            grantee_kind: "organization",
            role: "reader",
            expired: false,
        });
        for (position, team) in self.teams.iter().enumerate() {
            self.grants.push(Grant {
                resource_namespace: self.namespace,
                resource: self.projects[position % self.projects.len()],
                resource_kind: "project",
                grantee_namespace: self.namespace,
                grantee: team.id,
                grantee_kind: "team",
                role: "writer",
                expired: false,
            });
        }
        let containers: Vec<(Id, &'static str)> = self
            .folders
            .iter()
            .map(|&folder| (folder, "folder"))
            .chain(self.projects.iter().map(|&project| (project, "project")))
            .collect();
        let mut granted = BTreeSet::new();
        let holders = active
            .iter()
            .copied()
            .filter(|&user| user != 0)
            .chain(self.deactivated.iter().copied());
        for user in holders.collect::<Vec<_>>() {
            if !self.deactivated.contains(&user) && !random.chance(1, 5) {
                continue;
            }
            let (resource, resource_kind) = containers[random.below(containers.len())];
            if granted.insert((resource, user)) {
                self.user_grants.push(UserGrant {
                    resource_namespace: self.namespace,
                    resource,
                    resource_kind,
                    user: self.users[user],
                    role: if random.chance(1, 2) {
                        "reader"
                    } else {
                        "writer"
                    },
                    expired: random.chance(1, 20),
                });
            }
        }
        for link in 0..(self.users.len() / 20).max(1) {
            let id = Id::new(Kind::Link, self.group, local(link));
            self.links.push(Link {
                id,
                revoked: link % 3 == 1,
                expired: link % 3 == 2,
            });
            let (resource, resource_kind) = containers[random.below(containers.len())];
            self.grants.push(Grant {
                resource_namespace: self.namespace,
                resource,
                resource_kind,
                grantee_namespace: self.namespace,
                grantee: id,
                grantee_kind: "link",
                role: "reader",
                expired: false,
            });
        }
    }

    /// The founder, who holds the admin grant on the root that founding writes.
    #[must_use]
    pub fn founder(&self) -> Id {
        self.users[0]
    }

    /// The creator namespace of a base resource, or the founder namespace for added resources.
    #[must_use]
    pub fn resource_namespace(&self, resource: Id) -> Id {
        self.resources
            .binary_search_by_key(&resource, |resource| resource.id)
            .map_or(self.namespace, |position| {
                self.resources[position].namespace
            })
    }

    /// The kind of a base resource, or `None` for added resources.
    #[must_use]
    pub fn resource_kind(&self, resource: Id) -> Option<&'static str> {
        self.resources
            .binary_search_by_key(&resource, |resource| resource.id)
            .ok()
            .map(|position| self.resources[position].kind)
    }

    /// Writes the founder's claim on every fourth ownable, one in four of them live.
    fn claims(&self, batch: &mut Batch) {
        for (position, ownable) in self.ownables.iter().enumerate().step_by(4) {
            let number = u64::try_from(position).expect("a position fits");
            batch.push(
                Table::EditClaims,
                &[
                    self.user_namespaces[0].into(),
                    Id::new(Kind::Claim, self.group, number).into(),
                    self.namespace.into(),
                    self.id.into(),
                    self.resource_namespace(*ownable).into(),
                    (*ownable).into(),
                    "ownable".into(),
                    self.founder().into(),
                    true.into(),
                    PAST.into(),
                    if position % 16 == 8 {
                        FUTURE.into()
                    } else {
                        PAST.into()
                    },
                ],
            );
        }
    }

    /// Writes every row of the organization into `batch`.
    #[expect(
        clippy::too_many_lines,
        reason = "one statement per table, in foreign key order"
    )]
    pub fn emit(&self, batch: &mut Batch, clock: &mut Clock) {
        for (user, namespace) in self.users.iter().zip(&self.user_namespaces) {
            batch.push(Table::Users, &[(*user).into(), (*namespace).into()]);
            batch.push(
                Table::PlatformAuditEvents,
                &[
                    Value::Text(&clock.tick()),
                    (*user).into(),
                    "users".into(),
                    "INSERT".into(),
                    Value::Text(&row_of(*user)),
                ],
            );
        }
        batch.push(
            Table::Organizations,
            &[self.namespace.into(), self.id.into(), self.founder().into()],
        );
        batch.push(
            Table::PlatformAuditEvents,
            &[
                Value::Text(&clock.tick()),
                self.founder().into(),
                "organizations".into(),
                "INSERT".into(),
                Value::Text(&row_of(self.id)),
            ],
        );
        for resource in &self.resources {
            emit_resource(batch, self.namespace, self.id, resource);
            self.audit(batch, clock, "resources", resource.id);
        }
        for (user, &member) in self.users.iter().enumerate() {
            let state = if self.deactivated.contains(&user) {
                "deactivated"
            } else {
                "active"
            };
            batch.push(
                Table::Memberships,
                &[
                    self.namespace.into(),
                    self.id.into(),
                    member.into(),
                    state.into(),
                ],
            );
            self.audit(batch, clock, "memberships", member);
        }
        for team in &self.teams {
            batch.push(
                Table::Teams,
                &[
                    self.namespace.into(),
                    team.id.into(),
                    self.namespace.into(),
                    self.id.into(),
                    team.parent.map(|_| self.namespace).into(),
                    team.parent.into(),
                ],
            );
            for &(user, role) in &team.members {
                batch.push(
                    Table::TeamMembers,
                    &[
                        self.namespace.into(),
                        team.id.into(),
                        self.namespace.into(),
                        self.id.into(),
                        self.users[user].into(),
                        role.into(),
                    ],
                );
            }
        }
        let name = format!("app {}", self.group);
        batch.push(
            Table::Apps,
            &[
                self.namespace.into(),
                self.app.into(),
                self.namespace.into(),
                self.id.into(),
                Value::Text(&name),
            ],
        );
        batch.push(
            Table::AppListVersions,
            &[
                self.namespace.into(),
                self.app.into(),
                self.namespace.into(),
                self.id.into(),
                "1".into(),
            ],
        );
        batch.push(
            Table::AppInstallations,
            &[
                self.namespace.into(),
                self.installation.into(),
                self.namespace.into(),
                self.app.into(),
                self.namespace.into(),
                self.id.into(),
                self.installation_namespace.into(),
                "1".into(),
            ],
        );
        for (kind, role) in [
            ("organization", "reader"),
            ("folder", "writer"),
            ("project", "writer"),
            ("ownable", "writer"),
        ] {
            batch.push(
                Table::InstallationPermissions,
                &[
                    self.namespace.into(),
                    self.installation.into(),
                    self.namespace.into(),
                    self.id.into(),
                    kind.into(),
                    role.into(),
                ],
            );
        }
        for link in &self.links {
            batch.push(
                Table::ShareLinks,
                &[
                    self.namespace.into(),
                    link.id.into(),
                    self.namespace.into(),
                    self.id.into(),
                    if link.expired {
                        PAST.into()
                    } else {
                        Value::Null
                    },
                    if link.revoked {
                        PAST.into()
                    } else {
                        Value::Null
                    },
                    self.founder().into(),
                ],
            );
        }
        for grant in &self.grants {
            emit_grant(batch, self.namespace, self.id, grant);
            self.audit(batch, clock, "grants", grant.resource);
        }
        for grant in &self.user_grants {
            emit_user_grant(batch, self.namespace, self.id, grant);
            self.audit(batch, clock, "user_grants", grant.resource);
        }
        self.claims(batch);
        let blocked = self.deactivated.first().copied();
        if let Some(blocked) = blocked {
            batch.push(
                Table::UserBlocks,
                &[
                    self.namespace.into(),
                    self.id.into(),
                    self.users[blocked].into(),
                    Value::Null,
                ],
            );
        }
        // Lapsed blocks give the block writes of the known queries a row to
        // address without blocking anyone.
        if blocked != Some(1) {
            batch.push(
                Table::UserBlocks,
                &[
                    self.namespace.into(),
                    self.id.into(),
                    self.users[1].into(),
                    PAST.into(),
                ],
            );
        }
        batch.push(
            Table::InstallationBlocks,
            &[
                self.namespace.into(),
                self.id.into(),
                self.namespace.into(),
                self.installation.into(),
                PAST.into(),
            ],
        );
        for (position, invitation) in self.invitations.iter().enumerate() {
            let email = format!("invite-{}-{position}@example.com", self.group);
            batch.push(
                Table::Invitations,
                &[
                    self.namespace.into(),
                    (*invitation).into(),
                    self.namespace.into(),
                    self.id.into(),
                    Value::Text(&email),
                    if position % 4 == 3 { PAST } else { FUTURE }.into(),
                    self.founder().into(),
                ],
            );
        }
    }

    fn audit(&self, batch: &mut Batch, clock: &mut Clock, table: &str, row: Id) {
        batch.push(
            Table::AuditEvents,
            &[
                Value::Text(&clock.tick()),
                self.namespace.into(),
                self.id.into(),
                self.founder().into(),
                table.into(),
                "INSERT".into(),
                Value::Text(&row_of(row)),
            ],
        );
    }
}

/// Writes one resource of the organization `namespace`, `organization`.
pub fn emit_resource(batch: &mut Batch, namespace: Id, organization: Id, resource: &Resource) {
    batch.push(
        Table::Resources,
        &[
            resource.namespace.into(),
            resource.id.into(),
            resource.kind.into(),
            namespace.into(),
            organization.into(),
            resource.parent.map(|_| namespace).into(),
            resource.parent.into(),
            resource.created_by.into(),
            if resource.archived {
                PAST.into()
            } else {
                Value::Null
            },
            resource.writers_can_share.into(),
        ],
    );
}

/// Writes one grant on a resource of the organization `namespace`, `organization`.
pub fn emit_grant(batch: &mut Batch, namespace: Id, organization: Id, grant: &Grant) {
    batch.push(
        Table::Grants,
        &[
            grant.resource_namespace.into(),
            grant.resource.into(),
            grant.resource_kind.into(),
            namespace.into(),
            organization.into(),
            grant.grantee_namespace.into(),
            grant.grantee.into(),
            grant.grantee_kind.into(),
            grant.role.into(),
            if grant.expired {
                PAST.into()
            } else {
                Value::Null
            },
        ],
    );
}

/// Writes one user grant on a resource of the organization `namespace`, `organization`.
pub fn emit_user_grant(batch: &mut Batch, namespace: Id, organization: Id, grant: &UserGrant) {
    batch.push(
        Table::UserGrants,
        &[
            grant.resource_namespace.into(),
            grant.resource.into(),
            grant.resource_kind.into(),
            namespace.into(),
            organization.into(),
            grant.user.into(),
            grant.role.into(),
            if grant.expired {
                PAST.into()
            } else {
                Value::Null
            },
        ],
    );
}

fn row_of(id: Id) -> String {
    format!("{{\"id\": \"{id}\"}}")
}

/// A usize position as the local number of an identifier.
///
/// # Panics
///
/// Panics on a target whose `usize` is wider than 64 bits and a position past `u64`.
#[must_use]
pub fn local(position: usize) -> u64 {
    u64::try_from(position).expect("a position fits u64")
}

/// Hands out increasing audit timestamps inside 2026.
#[derive(Debug, Default)]
pub struct Clock(u64);

impl Clock {
    /// The next timestamp, one second after the previous.
    pub fn tick(&mut self) -> String {
        const DAYS: [u64; 12] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
        let seconds = self.0 % (365 * 86_400);
        self.0 += 1;
        let mut day = seconds / 86_400;
        let mut month = 0;
        while day >= DAYS[month] {
            day -= DAYS[month];
            month += 1;
        }
        let time = seconds % 86_400;
        format!(
            "2026-{:02}-{:02} {:02}:{:02}:{:02}+00",
            month + 1,
            day + 1,
            time / 3600,
            time / 60 % 60,
            time % 60
        )
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;

    use super::{Clock, Organization, Shape};

    #[test]
    fn organizations_repeat_per_seed_and_keep_tree_depth() {
        let shape = Shape {
            users: 40,
            resources: 400,
        };
        let first = Organization::generate(3, 9, shape);
        let again = Organization::generate(3, 9, shape);
        assert_eq!(format!("{first:?}"), format!("{again:?}"));
        assert_eq!(first.resources.len(), 400);
        assert!(
            first
                .resources
                .iter()
                .skip(1)
                .all(|resource| resource.parent.is_some())
        );
        let position = |id| {
            first
                .resources
                .iter()
                .position(|resource| resource.id == id)
        };
        for (index, resource) in first.resources.iter().enumerate().skip(1) {
            let parent =
                position(resource.parent.expect("non-root has a parent")).expect("parent exists");
            assert!(parent < index, "parents load before children");
            if let Some(creator) = resource.created_by {
                let creator_position = first
                    .users
                    .iter()
                    .position(|user| *user == creator)
                    .expect("creator exists");
                assert_eq!(resource.namespace, first.user_namespaces[creator_position]);
            } else {
                assert_eq!(resource.namespace, first.namespace);
            }
            assert_eq!(first.resource_namespace(resource.id), resource.namespace);
        }
        assert!(first.teams.iter().all(|team| {
            team.members
                .iter()
                .all(|(user, _)| !first.deactivated.contains(user))
        }));
    }

    #[test]
    fn a_seeded_share_of_ownables_lets_writers_share_and_no_anchor_does() {
        let organization = Organization::generate(
            3,
            9,
            Shape {
                users: 40,
                resources: 4_000,
            },
        );
        let sharable = organization
            .resources
            .iter()
            .filter(|resource| resource.writers_can_share)
            .count();
        assert!(sharable > 0, "no ownable is sharable");
        assert!(
            sharable < organization.ownables.len() / 20,
            "{sharable} of {} ownables are sharable",
            organization.ownables.len()
        );
        assert!(
            organization
                .resources
                .iter()
                .all(|resource| !resource.writers_can_share || resource.kind == "ownable")
        );
        let mut populated = BTreeSet::new();
        for resource in &organization.resources {
            if resource.kind == "ownable" && populated.insert(resource.parent) {
                assert!(
                    !resource.writers_can_share,
                    "the first ownable under a project is an anchor"
                );
            }
        }
    }

    #[test]
    fn clock_spells_increasing_timestamps() {
        let mut clock = Clock(86_400 * 59 + 3661);
        assert_eq!(clock.tick(), "2026-03-01 01:01:01+00");
        assert_eq!(clock.tick(), "2026-03-01 01:01:02+00");
    }
}
