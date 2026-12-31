//! Writes the requests of each root, which `connetto-server` calls for a user.

use std::fmt::Write as _;

use super::{
    has_conflicts, ident, literal, object, owned_function, reached_by, reaching, relation, scope,
};
use crate::model::RootModel;

/// The parts every request of one root shares.
pub(super) struct Request<'root> {
    pub(super) root: &'root RootModel,
    pub(super) table: String,
    pub(super) key: [String; 2],
    pub(super) kind: String,
    pub(super) callers: String,
}

impl<'root> Request<'root> {
    pub(super) fn new(root: &'root RootModel) -> Self {
        Self {
            root,
            table: relation(&root.name),
            key: root.root().root_key.each_ref().map(|column| ident(column)),
            kind: ident(&root.kind),
            callers: reached_by(root),
        }
    }

    pub(super) fn function(&self, request: &str) -> String {
        object(&self.root.name, request, "")
    }

    /// Refuses a caller whose installation lacks a verb on one table of the root.
    pub(super) fn require_scopes(&self, verbs: &[&str]) -> String {
        let scopes: Vec<String> = self
            .root
            .members
            .iter()
            .flat_map(|member| verbs.iter().map(|verb| scope(&member.name.1, verb)))
            .collect();
        format!(
            "  IF NOT ({}) THEN
    RAISE EXCEPTION 'the caller asks for % on every table of %', {}, {} USING ERRCODE = 'insufficient_privilege';
  END IF;",
            scopes.join("\n    AND "),
            literal(&verbs.join(" and ")),
            literal(&self.root.name.1),
        )
    }

    /// Refuses a resource whose row sits in another table.
    pub(super) fn require_row(&self, namespace: &str, id: &str, kind: &str) -> String {
        format!(
            "  IF NOT EXISTS (SELECT 1 FROM {} root
    WHERE root.{} = {namespace} AND root.{} = {id} AND root.{} = '{kind}'::authz.resource_kind) THEN
    RAISE EXCEPTION 'no {kind} % of % is readable', {id}, {} USING ERRCODE = 'no_data_found';
  END IF;",
            self.table,
            self.key[0],
            self.key[1],
            self.kind,
            literal(&self.root.name.1),
        )
    }

    /// Refuses a fork with an open conflict.
    pub(super) fn refuse_conflicts(&self) -> String {
        let conflicts: Vec<String> = self
        .root
        .members
        .iter()
        .filter(|member| has_conflicts(member))
        .map(|member| {
            format!(
                "EXISTS (SELECT 1 FROM {} conflict WHERE conflict.{} = fork.namespace_id AND conflict.{} = fork.id)",
                object(&member.name, "", "_conflicts"),
                ident(&member.root_key[0]),
                ident(&member.root_key[1]),
            )
        })
        .collect();
        if conflicts.is_empty() {
            return String::new();
        }
        format!(
            "\n  IF {} THEN
    RAISE EXCEPTION 'fork % holds conflicts', fork.id USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;",
            conflicts.join("\n    OR ")
        )
    }

    pub(super) fn own(&self, out: &mut String, function: &str, arguments: &str) {
        owned_function(
            out,
            &format!("{function}({arguments})"),
            "authz_freezer",
            &self.callers,
        );
    }
}

fn fork(out: &mut String, request: &Request<'_>) {
    let function = request.function("fork_");
    push!(
        out,
        "\n-- Copies a live row of {name} the caller reads into a new fork and its first savepoint, unless the creator holds the given number of open forks.
CREATE FUNCTION {function}(live_namespace_id UUID, live_id UUID, open_fork_cap BIGINT) RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  live public.resources := authz_private.lock_resource(live_namespace_id, live_id, 'ownable'::authz.resource_kind, 'reader'::authz.role, FALSE);
  fork public.resources;
  base public.resources;
BEGIN
{scopes}
{row}
  fork := authz_private.create_fork(live, open_fork_cap);
  PERFORM {copy}(live.namespace_id, live.id, fork.namespace_id, fork.id, fork.kind, FALSE);
  base := authz_private.create_savepoint(fork);
  PERFORM {copy}(fork.namespace_id, fork.id, base.namespace_id, base.id, base.kind, FALSE);
  RETURN QUERY SELECT fork.namespace_id, fork.id;
END
$$;",
        name = request.root.name.1,
        scopes = request.require_scopes(&["read", "propose"]),
        row = request.require_row("live.namespace_id", "live.id", "ownable"),
        copy = request.function("copy_"),
    );
    request.own(out, &function, "UUID, UUID, BIGINT");
}

fn submit(out: &mut String, request: &Request<'_>) {
    let function = request.function("propose_");
    push!(
        out,
        "\n-- Copies a fork of {name} the caller administers into the next proposal of its submission.
CREATE FUNCTION {function}(fork_namespace_id UUID, fork_id UUID, user_ids UUID[], grantee_namespace_ids UUID[], grantee_ids UUID[])
RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  fork public.resources := authz_private.lock_resource(fork_namespace_id, fork_id, 'fork'::authz.resource_kind, 'admin'::authz.role, FALSE);
  proposal public.resources;
BEGIN
{scopes}
{row}{conflicts}
  proposal := authz_private.create_proposal(fork, user_ids, grantee_namespace_ids, grantee_ids);
  PERFORM {copy}(fork.namespace_id, fork.id, proposal.namespace_id, proposal.id, proposal.kind, FALSE);
  RETURN QUERY SELECT proposal.namespace_id, proposal.id;
END
$$;",
        name = request.root.name.1,
        scopes = request.require_scopes(&["read", "propose"]),
        row = request.require_row("fork.namespace_id", "fork.id", "fork"),
        conflicts = request.refuse_conflicts(),
        copy = request.function("copy_"),
    );
    request.own(out, &function, "UUID, UUID, UUID[], UUID[], UUID[]");

    let submit = request.function("submit_");
    push!(
        out,
        "\n-- Submits a fork of {name} for review. The first submission names the users and grantees who receive it, each visible to the caller, and a later one none.
CREATE FUNCTION {submit}(fork_namespace_id UUID, fork_id UUID, user_ids UUID[], grantee_namespace_ids UUID[], grantee_ids UUID[])
RETURNS TABLE (namespace_id UUID, id UUID)
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.require_visible_recipients(user_ids, grantee_namespace_ids, grantee_ids);
  RETURN QUERY SELECT * FROM {function}(fork_namespace_id, fork_id, user_ids, grantee_namespace_ids, grantee_ids);
END
$$;",
        name = request.root.name.1,
    );
    let signature = format!("{submit}(UUID, UUID, UUID[], UUID[], UUID[])");
    push!(out, "REVOKE EXECUTE ON FUNCTION {signature} FROM PUBLIC;");
    push!(
        out,
        "GRANT EXECUTE ON FUNCTION {signature} TO {};",
        request.callers
    );
}

fn close(out: &mut String, request: &Request<'_>) {
    let dismiss = request.function("dismiss_");
    push!(
        out,
        "\n-- Dismisses the submission whose newest proposal of {name} the caller received.
CREATE FUNCTION {dismiss}(proposal_namespace_id UUID, proposal_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  proposal public.proposals := authz_private.lock_proposal(proposal_namespace_id, proposal_id, TRUE);
BEGIN
{scopes}
{row}
  PERFORM authz_private.close_submission(proposal, 'dismissed'::authz.submission_outcome);
END
$$;",
        name = request.root.name.1,
        scopes = request.require_scopes(&["read"]),
        row = request.require_row("proposal.namespace_id", "proposal.id", "proposal"),
    );
    request.own(out, &dismiss, "UUID, UUID");

    let withdraw = request.function("withdraw_");
    push!(
        out,
        "\n-- Withdraws the open submission of a fork of {name} the caller administers.
CREATE FUNCTION {withdraw}(fork_namespace_id UUID, fork_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  fork public.resources := authz_private.lock_resource(fork_namespace_id, fork_id, 'fork'::authz.resource_kind, 'admin'::authz.role, TRUE);
BEGIN
{scopes}
{row}
  PERFORM authz_private.close_submission(authz_private.open_proposal(fork), 'withdrawn'::authz.submission_outcome);
END
$$;",
        name = request.root.name.1,
        scopes = request.require_scopes(&["read", "propose"]),
        row = request.require_row("fork.namespace_id", "fork.id", "fork"),
    );
    request.own(out, &withdraw, "UUID, UUID");
}

pub(super) fn write(out: &mut String, root: &RootModel) {
    let request = Request::new(root);
    fork(out, &request);
    submit(out, &request);
    close(out, &request);
    super::merge::write(out, &request);
    super::publish::write(out, &request);
}

/// One request `connetto-server` calls under a fixed name.
struct Forwarded {
    name: &'static str,
    comment: &'static str,
    /// The parameters after the root's table, with their types.
    parameters: &'static [(&'static str, &'static str)],
    /// The columns of the answer, none for a request that answers nothing.
    answer: &'static str,
}

const KEY: &str = "namespace_id UUID, id UUID";

const FORWARDED: [Forwarded; 6] = [
    Forwarded {
        name: "fork",
        comment: "Forks a live root of the named table.",
        parameters: &[
            ("live_namespace_id", "UUID"),
            ("live_id", "UUID"),
            ("open_fork_cap", "BIGINT"),
        ],
        answer: KEY,
    },
    Forwarded {
        name: "refresh",
        comment: "Merges the live row into a fork of the named table and answers its new savepoint.",
        parameters: &[("fork_namespace_id", "UUID"), ("fork_id", "UUID")],
        answer: KEY,
    },
    Forwarded {
        name: "submit",
        comment: "Submits a fork of the named table and answers its proposal.",
        parameters: &[
            ("fork_namespace_id", "UUID"),
            ("fork_id", "UUID"),
            ("user_ids", "UUID[]"),
            ("grantee_namespace_ids", "UUID[]"),
            ("grantee_ids", "UUID[]"),
        ],
        answer: KEY,
    },
    Forwarded {
        name: "accept",
        comment: "Accepts a proposal of the named table, or answers its conflicts and writes nothing.",
        parameters: &[("proposal_namespace_id", "UUID"), ("proposal_id", "UUID")],
        answer: "table_name TEXT, row_key TEXT[], column_name TEXT",
    },
    Forwarded {
        name: "dismiss",
        comment: "Dismisses the submission of a proposal of the named table.",
        parameters: &[("proposal_namespace_id", "UUID"), ("proposal_id", "UUID")],
        answer: "",
    },
    Forwarded {
        name: "withdraw",
        comment: "Withdraws the open submission of a fork of the named table.",
        parameters: &[("fork_namespace_id", "UUID"), ("fork_id", "UUID")],
        answer: "",
    },
];

/// Writes the functions `connetto-server` calls, each forwarding to the
/// request of the root it names by its unqualified table.
pub(super) fn forward(out: &mut String, roots: &[RootModel]) {
    if roots.is_empty() {
        return;
    }
    let callers = reaching(roots);
    for request in &FORWARDED {
        let declared: Vec<String> = request
            .parameters
            .iter()
            .map(|(name, kind)| format!("{name} {kind}"))
            .collect();
        let passed: Vec<&str> = request.parameters.iter().map(|(name, _)| *name).collect();
        let kinds: Vec<&str> = request.parameters.iter().map(|(_, kind)| *kind).collect();
        let (returns, call) = if request.answer.is_empty() {
            ("VOID".to_owned(), "PERFORM")
        } else {
            (
                format!("TABLE ({})", request.answer),
                "RETURN QUERY SELECT * FROM",
            )
        };
        let mut branches = String::new();
        for root in roots {
            push!(
                branches,
                "    WHEN {} THEN\n      {call} {}({});",
                literal(&root.name.1),
                object(&root.name, &format!("{}_", request.name), ""),
                passed.join(", ")
            );
        }
        let function = format!("public.connetto_{}", request.name);
        push!(
            out,
            "\n-- {comment}
CREATE FUNCTION {function}(root_table TEXT, {declared}) RETURNS {returns}
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  CASE root_table
{branches}    ELSE
      RAISE EXCEPTION '% is no table with forks', root_table USING ERRCODE = 'invalid_parameter_value';
  END CASE;
END
$$;",
            comment = request.comment,
            declared = declared.join(", "),
        );
        let signature = format!("{function}(TEXT, {})", kinds.join(", "));
        granted_to(out, &signature, &callers);
    }
    super::publish::forward(out, roots);
}

/// Leaves a function running as its caller to `callers`.
pub(super) fn granted_to(out: &mut String, signature: &str, callers: &str) {
    push!(out, "REVOKE EXECUTE ON FUNCTION {signature} FROM PUBLIC;");
    if !callers.is_empty() {
        push!(out, "GRANT EXECUTE ON FUNCTION {signature} TO {callers};");
    }
}
