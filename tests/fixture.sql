CREATE FUNCTION pg_temp.act(principal TEXT) RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config('app.user_id', coalesce(principal, ''), false), set_config('app.installation_namespace_id', '', false),
         set_config('app.installation_id', '', false), set_config('app.link_ids', '', false),
         set_config('app.verified_email', '', false), set_config('app.app_namespace_id', '', false),
         set_config('app.app_id', '', false), set_config('app.bot_list', '', false)
$$;
-- Provisions each user as the identity service does at sign-in, as identity_writer with the user as the session subject.
CREATE FUNCTION pg_temp.provision(VARIADIC principals UUID[]) RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
  principal UUID;
BEGIN
  FOREACH principal IN ARRAY principals LOOP
    PERFORM pg_temp.act(principal::text);
    SET ROLE identity_writer;
    INSERT INTO public.users (id) VALUES (principal);
    RESET ROLE;
  END LOOP;
  PERFORM pg_temp.act(NULL);
END
$$;
-- The namespace a user creates in, which the server generates and the namespaces policy hides from other callers.
CREATE FUNCTION pg_temp.namespace_of(principal UUID) RETURNS UUID LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT person.owned_namespace_id FROM public.users person WHERE person.id = principal
$$;
CREATE FUNCTION pg_temp.found_organization(organization_namespace UUID, organization UUID) RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.organizations (namespace_id, id, created_by_id) VALUES (organization_namespace, organization, authz.caller_id());
  INSERT INTO public.resources (namespace_id, id, kind, organization_namespace_id, organization_id)
    VALUES (organization_namespace, organization, 'organization', organization_namespace, organization);
  INSERT INTO public.memberships (organization_namespace_id, organization_id, user_id, state)
    VALUES (organization_namespace, organization, authz.caller_id(), 'active');
$$;
CREATE FUNCTION pg_temp.create_child_team(team_namespace UUID, team UUID, parent_namespace UUID, parent UUID)
RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.teams (namespace_id, id, organization_namespace_id, organization_id, parent_namespace_id, parent_id)
    SELECT team_namespace, team, ancestor.organization_namespace_id, ancestor.organization_id, parent_namespace, parent
    FROM public.teams ancestor WHERE ancestor.namespace_id = parent_namespace AND ancestor.id = parent;
$$;
CREATE FUNCTION pg_temp.create_child_resource(child UUID, child_kind authz.resource_kind, parent_namespace UUID, parent UUID) RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind)
    SELECT authz.caller_namespace(), child, child_kind, ancestor.organization_namespace_id, ancestor.organization_id, parent_namespace, parent, ancestor.kind
    FROM public.resources ancestor WHERE ancestor.namespace_id = parent_namespace AND ancestor.id = parent;
$$;
CREATE FUNCTION pg_temp.create_ownable(ownable UUID, organization_namespace UUID, organization UUID, project_namespace UUID, project UUID, creator UUID)
RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.resources
    (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
    VALUES (authz.caller_namespace(), ownable, 'ownable', organization_namespace, organization, project_namespace, project, 'project', creator);
$$;
CREATE FUNCTION pg_temp.accept_invitation(invitation_namespace UUID, invitation UUID) RETURNS VOID LANGUAGE sql AS $$
  INSERT INTO public.memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id)
    SELECT pending.organization_namespace_id, pending.organization_id, authz.caller_id(), 'active', invitation_namespace, invitation
    FROM public.invitations pending WHERE pending.namespace_id = invitation_namespace AND pending.id = invitation;
$$;
-- The caller invites the member, who accepts, as an organization admin and the invitee do.
CREATE FUNCTION pg_temp.add_member(organization_namespace UUID, organization UUID, member UUID) RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
  inviter TEXT := current_setting('app.user_id');
  email TEXT := current_setting('app.verified_email');
  invitation UUID := gen_random_uuid();
BEGIN
  INSERT INTO public.invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id)
    VALUES (pg_temp.namespace_of(inviter::uuid), invitation, organization_namespace, organization, member || '@example.com', now() + interval '1 day', inviter::uuid);
  PERFORM set_config('app.user_id', member::text, false), set_config('app.verified_email', member || '@example.com', false);
  INSERT INTO public.memberships (organization_namespace_id, organization_id, user_id, state, invitation_namespace_id, invitation_id)
    VALUES (organization_namespace, organization, member, 'active', pg_temp.namespace_of(inviter::uuid), invitation);
  PERFORM set_config('app.user_id', inviter, false), set_config('app.verified_email', email, false);
END
$$;
GRANT EXECUTE ON FUNCTION pg_temp.found_organization(UUID, UUID), pg_temp.create_child_team(UUID, UUID, UUID, UUID),
  pg_temp.create_child_resource(UUID, authz.resource_kind, UUID, UUID), pg_temp.create_ownable(UUID, UUID, UUID, UUID, UUID, UUID),
  pg_temp.accept_invitation(UUID, UUID), pg_temp.add_member(UUID, UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION pg_temp.act(TEXT), pg_temp.namespace_of(UUID) TO anon, authenticated, bot_installation, bot, delegated, identity_writer;
-- Resources the active role reaches at the requested role, through organization grants by kind and through residual grants.
CREATE FUNCTION pg_temp.resources_with(min_role authz.role) RETURNS TABLE (namespace_id UUID, id UUID) LANGUAGE sql STABLE AS $$
  SELECT resource.namespace_id, resource.id FROM public.resources resource
  WHERE (resource.organization_namespace_id, resource.organization_id, resource.kind) IN (SELECT * FROM authz.organization_kinds_with(min_role))
  UNION
  SELECT * FROM authz.residual_reader_resources WHERE min_role = 'reader'
  UNION
  SELECT * FROM authz.residual_writer_resources WHERE min_role = 'writer'
  UNION
  SELECT * FROM authz.residual_admin_resources WHERE min_role = 'admin'
$$;
-- Resources the active role may grant on, as an admin or as a writer where writers share.
CREATE FUNCTION pg_temp.sharable_resources() RETURNS TABLE (namespace_id UUID, id UUID) LANGUAGE sql STABLE AS $$
  SELECT * FROM pg_temp.resources_with('admin')
  UNION
  SELECT * FROM authz.writer_sharable_resources()
$$;
GRANT EXECUTE ON FUNCTION pg_temp.resources_with(authz.role), pg_temp.sharable_resources() TO anon, authenticated, bot_installation, delegated;
