CREATE SCHEMA authz_write;
REVOKE ALL ON SCHEMA authz_write FROM PUBLIC;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE authz_writer REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
GRANT USAGE ON SCHEMA authz_write TO authz_writer;
GRANT USAGE ON SCHEMA authz TO authz_writer;
GRANT EXECUTE ON FUNCTION authz.resources_with(authz.role), authz.sharable_grants(), authz.administered_teams(),
  authz.caller_id(), authz.acting_installation_id(), authz.acting_installation_namespace_id(),
  authz.max_tree_depth() TO authz_writer;

GRANT INSERT, DELETE ON grantees TO authz_writer;
GRANT INSERT ON namespaces TO authz_writer;
GRANT SELECT ON grantees, users, platform_operators TO authz_writer;
GRANT UPDATE (id) ON users TO authz_writer;
GRANT SELECT ON organizations, teams, resources, grants, user_grants TO authz_writer;
GRANT SELECT (namespace_id, id) ON share_links, app_installations TO authz_writer;
GRANT UPDATE (founded_at) ON organizations TO authz_writer;
GRANT SELECT ON memberships, invitations TO authz_writer;
GRANT UPDATE (accepted_by_id) ON invitations TO authz_writer;
GRANT INSERT ON audit_events, platform_audit_events TO authz_writer;
GRANT SELECT ON audit_events TO authz_writer;
GRANT DELETE ON user_grants TO authz_writer;
GRANT INSERT (organization_namespace_id, organization_id, resource_namespace_id, resource_id, user_id, role)
  ON user_grants TO authz_writer;
GRANT DELETE ON resources TO authz_writer;

CREATE FUNCTION authz_write.require_support_expiry(target_user UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  -- A row version change makes stale snapshots fail serialization.
  UPDATE public.users SET id = id WHERE id = target_user;
  IF EXISTS (
    SELECT 1 FROM public.platform_operators operator
    JOIN public.user_grants permission
      ON permission.user_id = operator.id
    WHERE operator.id = target_user
      AND (permission.expires_at IS NULL OR NOT pg_catalog.isfinite(permission.expires_at))
  ) THEN
    RAISE EXCEPTION 'support grants require a finite expiry' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

CREATE FUNCTION authz_write.check_grant_support_expiry() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_support_expiry(NEW.user_id);
  RETURN NEW;
END
$$;

CREATE FUNCTION authz_write.check_operator_support_expiry() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_support_expiry(NEW.id);
  RETURN NEW;
END
$$;

CREATE TRIGGER user_grants_support_expiry AFTER INSERT ON user_grants
  FOR EACH ROW WHEN ((NEW.expires_at IS NULL OR NOT isfinite(NEW.expires_at)))
  EXECUTE FUNCTION authz_write.check_grant_support_expiry();
CREATE TRIGGER user_grants_update_support_expiry AFTER UPDATE ON user_grants
  FOR EACH ROW WHEN ((NEW.expires_at IS NULL OR NOT isfinite(NEW.expires_at))
    AND (OLD.user_id, OLD.expires_at)
      IS DISTINCT FROM (NEW.user_id, NEW.expires_at))
  EXECUTE FUNCTION authz_write.check_grant_support_expiry();
CREATE TRIGGER platform_operators_support_expiry AFTER INSERT ON platform_operators
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_operator_support_expiry();
CREATE TRIGGER platform_operators_update_support_expiry AFTER UPDATE ON platform_operators
  FOR EACH ROW WHEN (OLD.id IS DISTINCT FROM NEW.id)
  EXECUTE FUNCTION authz_write.check_operator_support_expiry();

-- Runs after the row passed its insert policy, so a refused row writes no grantee.
CREATE FUNCTION authz_write.insert_grantee() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.grantees (namespace_id, id, kind) VALUES (NEW.namespace_id, NEW.id, NEW.kind)
    ON CONFLICT (namespace_id, id, kind) DO NOTHING;
  RETURN NULL;
END
$$;

CREATE FUNCTION authz_write.delete_grantee() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.grantees WHERE namespace_id = OLD.namespace_id AND id = OLD.id;
  RETURN NULL;
END
$$;

-- Runs after the row passed its insert policy, so a refused or skipped row writes no namespace.
CREATE FUNCTION authz_write.insert_namespace() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.namespaces (id) VALUES (NEW.owned_namespace_id);
  RETURN NULL;
END
$$;

CREATE TRIGGER users_namespace AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_namespace();
CREATE TRIGGER app_installations_namespace AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_namespace();

CREATE TRIGGER organizations_grantee AFTER INSERT ON organizations FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER organizations_grantee_key_changed AFTER UPDATE ON organizations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER organizations_grantee_removed AFTER DELETE ON organizations FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER organizations_grantee_rekeyed AFTER UPDATE ON organizations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER teams_grantee AFTER INSERT ON teams FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER teams_grantee_key_changed AFTER UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER teams_grantee_removed AFTER DELETE ON teams FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER teams_grantee_rekeyed AFTER UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER share_links_grantee AFTER INSERT ON share_links FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER share_links_grantee_key_changed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER share_links_grantee_removed AFTER DELETE ON share_links FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER share_links_grantee_rekeyed AFTER UPDATE ON share_links
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER app_installations_grantee AFTER INSERT ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER app_installations_grantee_key_changed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.insert_grantee();
CREATE TRIGGER app_installations_grantee_removed AFTER DELETE ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_grantee();
CREATE TRIGGER app_installations_grantee_rekeyed AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id) IS DISTINCT FROM (NEW.namespace_id, NEW.id))
  EXECUTE FUNCTION authz_write.delete_grantee();

CREATE FUNCTION authz_write.check_grantee_subtype() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.grantees grantee
    WHERE grantee.namespace_id = NEW.namespace_id AND grantee.id = NEW.id AND grantee.kind = NEW.kind
  ) AND NOT (CASE NEW.kind
    WHEN 'organization' THEN EXISTS (SELECT 1 FROM public.organizations organization
      WHERE organization.namespace_id = NEW.namespace_id AND organization.id = NEW.id)
    WHEN 'team' THEN EXISTS (SELECT 1 FROM public.teams team
      WHERE team.namespace_id = NEW.namespace_id AND team.id = NEW.id)
    WHEN 'link' THEN EXISTS (SELECT 1 FROM public.share_links link
      WHERE link.namespace_id = NEW.namespace_id AND link.id = NEW.id)
    WHEN 'installation' THEN EXISTS (SELECT 1 FROM public.app_installations installation
      WHERE installation.namespace_id = NEW.namespace_id AND installation.id = NEW.id)
  END) THEN
    RAISE EXCEPTION 'grantee % requires its % row', NEW.id, NEW.kind USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER grantees_subtype_required AFTER INSERT OR UPDATE ON grantees
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (NEW.kind IN ('organization', 'team', 'link', 'installation'))
  EXECUTE FUNCTION authz_write.check_grantee_subtype();

CREATE FUNCTION authz.stamp_archived_at() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.archived_at IS NOT NULL THEN
    IF TG_OP = 'UPDATE' AND OLD.archived_at IS NOT NULL THEN
      NEW.archived_at := OLD.archived_at;
    ELSE
      NEW.archived_at := now();
    END IF;
  END IF;
  RETURN NEW;
END
$$;

CREATE FUNCTION authz.stamp_revoked_at() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NEW.revoked_at IS NOT NULL THEN
    IF TG_OP = 'UPDATE' AND OLD.revoked_at IS NOT NULL THEN
      NEW.revoked_at := OLD.revoked_at;
    ELSE
      NEW.revoked_at := now();
    END IF;
  END IF;
  RETURN NEW;
END
$$;

CREATE TRIGGER resources_stamp_archived_at BEFORE INSERT OR UPDATE OF archived_at ON resources
  FOR EACH ROW EXECUTE FUNCTION authz.stamp_archived_at();
CREATE TRIGGER share_links_stamp_revoked_at BEFORE INSERT OR UPDATE OF revoked_at ON share_links
  FOR EACH ROW EXECUTE FUNCTION authz.stamp_revoked_at();
REVOKE EXECUTE ON FUNCTION authz.stamp_archived_at(), authz.stamp_revoked_at() FROM PUBLIC, authenticated;

CREATE FUNCTION authz_write.copy_resource_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  SELECT parent.kind, parent.archived INTO NEW.parent_kind, NEW.parent_archived
    FROM public.resources parent WHERE parent.namespace_id = NEW.parent_namespace_id AND parent.id = NEW.parent_id;
  NEW.parent_archived := coalesce(NEW.parent_archived, FALSE);
  NEW.inherits_archive := NEW.parent_archived;
  RETURN NEW;
END
$$;

CREATE FUNCTION authz_write.copy_grant_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.resource_archived := coalesce((SELECT resource.archived FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id), FALSE);
  RETURN NEW;
END
$$;

CREATE FUNCTION authz_write.inherit_resource_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.inherits_archive := NEW.parent_archived;
  RETURN NEW;
END
$$;

CREATE TRIGGER resources_copy_archive BEFORE INSERT ON resources
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_resource_archive();
CREATE TRIGGER resources_move_copy_archive BEFORE UPDATE ON resources
  FOR EACH ROW WHEN ((OLD.parent_namespace_id, OLD.parent_id) IS DISTINCT FROM (NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.copy_resource_archive();
CREATE TRIGGER resources_update_inherit_archive BEFORE UPDATE OF parent_archived ON resources
  FOR EACH ROW WHEN (OLD.parent_archived IS DISTINCT FROM NEW.parent_archived)
  EXECUTE FUNCTION authz_write.inherit_resource_archive();
CREATE TRIGGER grants_copy_archive BEFORE INSERT ON grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_grant_archive();
CREATE TRIGGER grants_move_copy_archive BEFORE UPDATE ON grants
  FOR EACH ROW WHEN ((OLD.resource_namespace_id, OLD.resource_id) IS DISTINCT FROM (NEW.resource_namespace_id, NEW.resource_id))
  EXECUTE FUNCTION authz_write.copy_grant_archive();

CREATE TRIGGER user_grants_copy_archive BEFORE INSERT ON user_grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.copy_grant_archive();
CREATE TRIGGER user_grants_move_copy_archive BEFORE UPDATE ON user_grants
  FOR EACH ROW WHEN ((OLD.resource_namespace_id, OLD.resource_id) IS DISTINCT FROM (NEW.resource_namespace_id, NEW.resource_id))
  EXECUTE FUNCTION authz_write.copy_grant_archive();

CREATE FUNCTION authz_write.lock_organization(target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz.refuse_repeatable_read();
  PERFORM organization.id FROM public.organizations organization
    WHERE organization.namespace_id = target_namespace AND organization.id = target_organization FOR NO KEY UPDATE;
  RETURN FOUND;
END
$$;

CREATE FUNCTION authz_write.check_team_parent() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  ancestor_depth INTEGER;
  descendant_depth INTEGER;
  contains_cycle BOOLEAN;
BEGIN
  PERFORM authz_write.lock_organization(NEW.organization_namespace_id, NEW.organization_id);
  WITH RECURSIVE ancestors (namespace_id, id, depth) AS (
    SELECT NEW.parent_namespace_id, NEW.parent_id, 1 WHERE NEW.parent_id IS NOT NULL
    UNION
    SELECT team.parent_namespace_id, team.parent_id, ancestors.depth + 1 FROM public.teams team
    JOIN ancestors ON team.namespace_id = ancestors.namespace_id AND team.id = ancestors.id
    WHERE team.parent_id IS NOT NULL
      AND ancestors.depth <= authz.max_tree_depth()
      AND (ancestors.namespace_id, ancestors.id) <> (NEW.namespace_id, NEW.id)
  )
  SELECT max(ancestors.depth), bool_or(ancestors.namespace_id = NEW.namespace_id AND ancestors.id = NEW.id)
    INTO ancestor_depth, contains_cycle FROM ancestors;
  IF contains_cycle THEN
    RAISE EXCEPTION 'team % would become its own ancestor', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  WITH RECURSIVE descendants (namespace_id, id, depth) AS (
    SELECT NEW.namespace_id, NEW.id, 1
    UNION
    SELECT team.namespace_id, team.id, descendants.depth + 1 FROM public.teams team
    JOIN descendants ON team.parent_namespace_id = descendants.namespace_id AND team.parent_id = descendants.id
    WHERE descendants.depth <= authz.max_tree_depth()
  )
  SELECT max(descendants.depth) INTO descendant_depth FROM descendants;
  IF coalesce(ancestor_depth, 0) + descendant_depth > authz.max_tree_depth() THEN
    RAISE EXCEPTION 'team % would exceed depth %', NEW.id, authz.max_tree_depth() USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

CREATE FUNCTION authz_write.check_resource_parent() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  ancestor_depth INTEGER;
  descendant_depth INTEGER;
  contains_cycle BOOLEAN;
BEGIN
  PERFORM authz_write.lock_organization(NEW.organization_namespace_id, NEW.organization_id);
  WITH RECURSIVE ancestors (namespace_id, id, depth) AS (
    SELECT NEW.parent_namespace_id, NEW.parent_id, 1
    UNION
    SELECT resource.parent_namespace_id, resource.parent_id, ancestors.depth + 1 FROM public.resources resource
    JOIN ancestors ON resource.namespace_id = ancestors.namespace_id AND resource.id = ancestors.id
    WHERE resource.parent_id IS NOT NULL
      AND ancestors.depth <= authz.max_tree_depth() AND (ancestors.namespace_id, ancestors.id) <> (NEW.namespace_id, NEW.id)
  )
  SELECT max(ancestors.depth) FILTER (WHERE (ancestors.namespace_id, ancestors.id) <> (NEW.organization_namespace_id, NEW.organization_id)),
    bool_or(ancestors.namespace_id = NEW.namespace_id AND ancestors.id = NEW.id)
    INTO ancestor_depth, contains_cycle FROM ancestors;
  IF contains_cycle THEN
    RAISE EXCEPTION 'resource % would become its own ancestor', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  WITH RECURSIVE descendants (namespace_id, id, depth) AS (
    SELECT NEW.namespace_id, NEW.id, 1
    UNION
    SELECT resource.namespace_id, resource.id, descendants.depth + 1 FROM public.resources resource
    JOIN descendants ON resource.parent_namespace_id = descendants.namespace_id AND resource.parent_id = descendants.id
    WHERE resource.kind IN ('folder'::authz.resource_kind, 'project'::authz.resource_kind) AND descendants.depth <= authz.max_tree_depth()
  )
  SELECT max(descendants.depth) INTO descendant_depth FROM descendants;
  IF coalesce(ancestor_depth, 0) + descendant_depth > authz.max_tree_depth() THEN
    RAISE EXCEPTION 'resource % would exceed depth %', NEW.id, authz.max_tree_depth() USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

CREATE TRIGGER teams_shape BEFORE INSERT ON teams
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_team_parent();
CREATE TRIGGER teams_update_shape BEFORE UPDATE ON teams
  FOR EACH ROW WHEN ((OLD.namespace_id, OLD.id, OLD.organization_namespace_id, OLD.organization_id,
      OLD.parent_namespace_id, OLD.parent_id)
    IS DISTINCT FROM (NEW.namespace_id, NEW.id, NEW.organization_namespace_id, NEW.organization_id,
      NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_team_parent();
CREATE TRIGGER resources_shape BEFORE INSERT ON resources
  FOR EACH ROW WHEN (NEW.kind IN ('folder', 'project'))
  EXECUTE FUNCTION authz_write.check_resource_parent();
CREATE TRIGGER resources_update_shape BEFORE UPDATE ON resources
  FOR EACH ROW WHEN (NEW.kind IN ('folder', 'project')
    AND (OLD.namespace_id, OLD.id, OLD.organization_namespace_id, OLD.organization_id, OLD.kind, OLD.parent_namespace_id, OLD.parent_id)
      IS DISTINCT FROM (NEW.namespace_id, NEW.id, NEW.organization_namespace_id, NEW.organization_id, NEW.kind, NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_resource_parent();

CREATE FUNCTION authz_write.has_active_admin(target_namespace UUID, target_organization UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_grants permission
    JOIN public.memberships membership
      ON membership.organization_namespace_id = permission.organization_namespace_id
        AND membership.organization_id = permission.organization_id
        AND membership.user_id = permission.user_id
    WHERE permission.resource_namespace_id = target_namespace AND permission.resource_id = target_organization
      AND permission.organization_namespace_id = target_namespace AND permission.organization_id = target_organization
      AND permission.role = 'admin'::authz.role AND permission.expires_at IS NULL
      AND membership.state = 'active'::authz.membership_state
  )
$$;

CREATE FUNCTION authz_write.require_organization_admin(target_namespace UUID, target_organization UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT authz_write.lock_organization(target_namespace, target_organization) THEN
    RETURN;
  END IF;
  IF NOT authz_write.has_active_admin(target_namespace, target_organization) THEN
    RAISE EXCEPTION 'organization % would lose its last admin', target_organization USING ERRCODE = 'check_violation';
  END IF;
END
$$;

CREATE FUNCTION authz_write.check_last_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_organization_admin(OLD.organization_namespace_id, OLD.organization_id);
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER user_grants_last_admin AFTER UPDATE OR DELETE ON user_grants
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD.role = 'admin' AND OLD.expires_at IS NULL
    AND (OLD.resource_namespace_id, OLD.resource_id) = (OLD.organization_namespace_id, OLD.organization_id))
  EXECUTE FUNCTION authz_write.check_last_admin();

CREATE FUNCTION authz_write.check_membership_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.require_organization_admin(OLD.organization_namespace_id, OLD.organization_id);
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER memberships_last_admin AFTER UPDATE OR DELETE ON memberships
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (OLD.state = 'active')
  EXECUTE FUNCTION authz_write.check_membership_admin();

CREATE FUNCTION authz_write.check_founded() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM ONLY public.organizations organization
    WHERE organization.namespace_id = NEW.namespace_id AND organization.id = NEW.id
  ) THEN
    RETURN NULL;
  END IF;
  IF NOT authz_write.has_active_admin(NEW.namespace_id, NEW.id) THEN
    RAISE EXCEPTION 'organization % requires an active admin', NEW.id USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER organizations_admin_required AFTER INSERT ON organizations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_founded();

CREATE FUNCTION authz_write.check_organization_identifier() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.audit_events event
    WHERE event.organization_namespace_id = NEW.namespace_id AND event.organization_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'organization % was deleted and its identifier is retired', NEW.id USING ERRCODE = 'unique_violation';
  END IF;
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER organizations_identifier_retired AFTER INSERT ON organizations
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_organization_identifier();

CREATE FUNCTION authz_write.stamp_founded_at() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.organizations SET founded_at = now()
    WHERE namespace_id = NEW.organization_namespace_id AND id = NEW.organization_id AND founded_at IS NULL;
  RETURN NULL;
END
$$;

CREATE TRIGGER user_grants_founded AFTER INSERT ON user_grants
  FOR EACH ROW WHEN ((NEW.resource_namespace_id, NEW.resource_id) = (NEW.organization_namespace_id, NEW.organization_id) AND NEW.role = 'admin')
  EXECUTE FUNCTION authz_write.stamp_founded_at();

CREATE FUNCTION authz_write.grant_founder_admin() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.user_grants
    (organization_namespace_id, organization_id, resource_namespace_id, resource_id, user_id, role)
    SELECT organization.namespace_id, organization.id, organization.namespace_id, organization.id, NEW.user_id, 'admin'::authz.role
    FROM public.organizations organization
    WHERE organization.namespace_id = NEW.organization_namespace_id AND organization.id = NEW.organization_id
      AND organization.created_by_id = NEW.user_id
      AND organization.founded_at IS NULL;
  RETURN NULL;
END
$$;

CREATE TRIGGER memberships_founder_admin AFTER INSERT ON memberships
  FOR EACH ROW WHEN (NEW.invitation_id IS NULL) EXECUTE FUNCTION authz_write.grant_founder_admin();

CREATE FUNCTION authz_write.delete_membership_grants() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.user_grants
    WHERE organization_namespace_id = OLD.organization_namespace_id AND organization_id = OLD.organization_id
      AND user_id = OLD.user_id;
  RETURN NULL;
END
$$;

CREATE TRIGGER memberships_grants_removed AFTER DELETE ON memberships
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_membership_grants();

CREATE FUNCTION authz_write.check_invitation_reissue() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.memberships membership
    WHERE membership.invitation_namespace_id = NEW.namespace_id
      AND membership.invitation_id = NEW.id
  ) THEN
    RAISE EXCEPTION 'invitation key still belongs to a membership' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END
$$;

CREATE TRIGGER invitations_reissue AFTER INSERT ON invitations
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_invitation_reissue();

CREATE FUNCTION authz_write.accept_invitation() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.invitations SET accepted_by_id = NEW.user_id
    WHERE namespace_id = NEW.invitation_namespace_id AND id = NEW.invitation_id
      AND accepted_by_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'invitation is no longer available' USING ERRCODE = '40001';
  END IF;
  RETURN NULL;
END
$$;

CREATE TRIGGER memberships_invitation_accepted AFTER INSERT ON memberships
  FOR EACH ROW WHEN (NEW.invitation_id IS NOT NULL) EXECUTE FUNCTION authz_write.accept_invitation();

CREATE FUNCTION authz_write.record_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  changed RECORD;
BEGIN
  IF TG_OP = 'DELETE' THEN
    changed := OLD;
  ELSE
    changed := NEW;
  END IF;
  INSERT INTO public.audit_events
    (at, organization_namespace_id, organization_id, actor_id,
      installation_namespace_id, installation_id,
      table_name, operation, old_row, new_row)
  VALUES (
    now(), changed.organization_namespace_id, changed.organization_id,
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

CREATE FUNCTION authz_write.record_platform_audit_event() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  INSERT INTO public.platform_audit_events
    (at, actor_id,
      installation_namespace_id, installation_id, table_name, operation, old_row, new_row)
  VALUES (
    now(),
    authz.caller_id(),
    authz.acting_installation_namespace_id(), authz.acting_installation_id(),
    TG_TABLE_NAME, TG_OP::authz.audit_operation,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
    CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END
  );
  RETURN NULL;
END
$$;

CREATE TRIGGER memberships_audit AFTER INSERT OR DELETE ON memberships
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER memberships_update_audit AFTER UPDATE ON memberships
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER invitations_audit AFTER INSERT OR DELETE ON invitations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER invitations_update_audit AFTER UPDATE ON invitations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER team_members_audit AFTER INSERT OR DELETE ON team_members
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER team_members_update_audit AFTER UPDATE ON team_members
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER grants_audit AFTER INSERT OR DELETE ON grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER grants_update_audit AFTER UPDATE ON grants
  FOR EACH ROW WHEN (to_jsonb(OLD) - 'resource_archived' IS DISTINCT FROM to_jsonb(NEW) - 'resource_archived')
  EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER user_grants_audit AFTER INSERT OR DELETE ON user_grants
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER user_grants_update_audit AFTER UPDATE ON user_grants
  FOR EACH ROW WHEN (to_jsonb(OLD) - 'resource_archived' IS DISTINCT FROM to_jsonb(NEW) - 'resource_archived')
  EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER share_links_audit AFTER INSERT OR DELETE ON share_links
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER share_links_update_audit AFTER UPDATE ON share_links
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER user_blocks_audit AFTER INSERT OR DELETE ON user_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER user_blocks_update_audit AFTER UPDATE ON user_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_blocks_audit AFTER INSERT OR DELETE ON installation_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_blocks_update_audit AFTER UPDATE ON installation_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_installations_audit AFTER INSERT OR DELETE ON app_installations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_installations_update_audit AFTER UPDATE ON app_installations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_permissions_audit AFTER INSERT OR DELETE ON installation_permissions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_permissions_update_audit AFTER UPDATE ON installation_permissions
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER teams_audit AFTER INSERT OR DELETE ON teams
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER teams_update_audit AFTER UPDATE ON teams
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER resources_audit AFTER INSERT OR DELETE ON resources
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER resources_update_audit AFTER UPDATE ON resources
  FOR EACH ROW WHEN (to_jsonb(OLD) - ARRAY['parent_archived', 'inherits_archive', 'archived'] IS DISTINCT FROM to_jsonb(NEW) - ARRAY['parent_archived', 'inherits_archive', 'archived'])
  EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER apps_audit AFTER INSERT OR DELETE ON apps
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER apps_update_audit AFTER UPDATE ON apps
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_wake_endpoints_audit AFTER INSERT OR DELETE ON app_wake_endpoints
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_wake_endpoints_update_audit AFTER UPDATE ON app_wake_endpoints
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER users_audit AFTER INSERT OR DELETE ON users
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER users_update_audit AFTER UPDATE ON users
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER namespaces_audit AFTER INSERT OR DELETE ON namespaces
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER namespaces_update_audit AFTER UPDATE ON namespaces
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER platform_operators_audit AFTER INSERT OR DELETE ON platform_operators
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER platform_operators_update_audit AFTER UPDATE ON platform_operators
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER organizations_audit AFTER INSERT OR DELETE ON organizations
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER organizations_update_audit AFTER UPDATE ON organizations
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz_write.require_support_expiry(UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_grant_support_expiry() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_operator_support_expiry() OWNER TO authz_writer;
ALTER FUNCTION authz_write.insert_grantee() OWNER TO authz_writer;
ALTER FUNCTION authz_write.delete_grantee() OWNER TO authz_writer;
ALTER FUNCTION authz_write.insert_namespace() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_grantee_subtype() OWNER TO authz_writer;
ALTER FUNCTION authz.stamp_archived_at() OWNER TO authz_writer;
ALTER FUNCTION authz.stamp_revoked_at() OWNER TO authz_writer;
ALTER FUNCTION authz_write.copy_resource_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.copy_grant_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.inherit_resource_archive() OWNER TO authz_writer;
ALTER FUNCTION authz_write.lock_organization(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_team_parent() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_resource_parent() OWNER TO authz_writer;
ALTER FUNCTION authz_write.has_active_admin(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.require_organization_admin(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_last_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_membership_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.delete_membership_grants() OWNER TO authz_writer;
ALTER FUNCTION authz_write.accept_invitation() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_invitation_reissue() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_founded() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_organization_identifier() OWNER TO authz_writer;
ALTER FUNCTION authz_write.stamp_founded_at() OWNER TO authz_writer;
ALTER FUNCTION authz_write.grant_founder_admin() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_audit_event() OWNER TO authz_writer;
ALTER FUNCTION authz_write.record_platform_audit_event() OWNER TO authz_writer;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz_write FROM PUBLIC, authenticated;

GRANT SELECT ON agent_consents, app_registration_codes, apps, app_list_entries, installation_optional_tables TO authz_writer;
GRANT SELECT ON app_installations TO authz_writer;
GRANT UPDATE (name) ON apps TO authz_writer;
GRANT UPDATE (id) ON app_installations TO authz_writer;

CREATE FUNCTION authz_write.check_consent_allocation() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.users SET id = id WHERE id = NEW.user_id;
  IF (
    SELECT coalesce(sum(consent.allowance_percent), 0)
    FROM public.agent_consents consent
    WHERE consent.user_id = NEW.user_id
      AND (consent.expires_at IS NULL OR consent.expires_at > now())
  ) > 100 THEN
    RAISE EXCEPTION 'live consent shares exceed the agent allowance' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
CREATE CONSTRAINT TRIGGER agent_consents_allocation AFTER INSERT ON agent_consents
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_consent_allocation();
CREATE CONSTRAINT TRIGGER agent_consents_allocation_update AFTER UPDATE ON agent_consents
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_consent_allocation();

CREATE FUNCTION authz_write.check_registration_code() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.apps SET name = name WHERE namespace_id = NEW.app_namespace_id AND id = NEW.app_id;
  IF NEW.expires_at <= now() OR NEW.expires_at > now() + interval '1 hour' THEN
    RAISE EXCEPTION 'registration codes expire within one hour' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.app_registration_codes code
    WHERE code.app_namespace_id = NEW.app_namespace_id AND code.app_id = NEW.app_id
      AND (code.namespace_id, code.id) <> (NEW.namespace_id, NEW.id)
      AND code.expires_at > now()
  ) THEN
    RAISE EXCEPTION 'an app has at most one live registration code' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
CREATE CONSTRAINT TRIGGER app_registration_codes_live AFTER INSERT ON app_registration_codes
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_registration_code();
CREATE CONSTRAINT TRIGGER app_registration_codes_live_update AFTER UPDATE ON app_registration_codes
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_registration_code();

CREATE FUNCTION authz_write.check_optional_acceptance(target_namespace UUID, target_installation UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE public.app_installations SET id = id
    WHERE namespace_id = target_namespace AND id = target_installation;
  IF EXISTS (
    SELECT 1 FROM public.installation_optional_tables acceptance
    JOIN public.app_installations installation
      ON installation.namespace_id = acceptance.installation_namespace_id
      AND installation.id = acceptance.installation_id
    WHERE acceptance.installation_namespace_id = target_namespace AND acceptance.installation_id = target_installation
      AND NOT EXISTS (
        SELECT 1 FROM public.app_list_entries entry
        WHERE entry.app_namespace_id = installation.app_namespace_id AND entry.app_id = installation.app_id
          AND entry.version = installation.accepted_version
          AND entry.table_name = acceptance.table_name AND entry.optional
      )
  ) THEN
    RAISE EXCEPTION 'optional acceptance requires an optional table in the accepted version' USING ERRCODE = 'check_violation';
  END IF;
END
$$;

CREATE FUNCTION authz_write.check_optional_table_acceptance() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.check_optional_acceptance(NEW.installation_namespace_id, NEW.installation_id);
  RETURN NULL;
END
$$;

CREATE FUNCTION authz_write.check_installation_optional_acceptance() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM authz_write.check_optional_acceptance(NEW.namespace_id, NEW.id);
  RETURN NULL;
END
$$;
CREATE CONSTRAINT TRIGGER installation_optional_tables_valid AFTER INSERT ON installation_optional_tables
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION authz_write.check_optional_table_acceptance();
CREATE CONSTRAINT TRIGGER installation_optional_tables_valid_update AFTER UPDATE ON installation_optional_tables
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.check_optional_table_acceptance();
CREATE CONSTRAINT TRIGGER app_installations_optional_acceptance AFTER UPDATE ON app_installations
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
  WHEN ((OLD.app_namespace_id, OLD.app_id, OLD.accepted_version) IS DISTINCT FROM (NEW.app_namespace_id, NEW.app_id, NEW.accepted_version))
  EXECUTE FUNCTION authz_write.check_installation_optional_acceptance();

CREATE TRIGGER app_registration_codes_audit AFTER INSERT OR DELETE ON app_registration_codes
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_registration_codes_update_audit AFTER UPDATE ON app_registration_codes
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_list_versions_audit AFTER INSERT ON app_list_versions
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_list_entries_audit AFTER INSERT ON app_list_entries
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_optional_tables_audit AFTER INSERT OR DELETE ON installation_optional_tables
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER installation_optional_tables_update_audit AFTER UPDATE ON installation_optional_tables
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER agent_consents_audit AFTER INSERT OR DELETE ON agent_consents
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER agent_consents_update_audit AFTER UPDATE ON agent_consents
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_audit_event();
CREATE TRIGGER app_blocks_audit AFTER INSERT OR DELETE ON app_blocks
  FOR EACH ROW EXECUTE FUNCTION authz_write.record_platform_audit_event();
CREATE TRIGGER app_blocks_update_audit AFTER UPDATE ON app_blocks
  FOR EACH ROW WHEN (OLD IS DISTINCT FROM NEW) EXECUTE FUNCTION authz_write.record_platform_audit_event();

ALTER FUNCTION authz_write.check_consent_allocation() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_registration_code() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_optional_acceptance(UUID, UUID) OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_optional_table_acceptance() OWNER TO authz_writer;
ALTER FUNCTION authz_write.check_installation_optional_acceptance() OWNER TO authz_writer;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA authz_write FROM PUBLIC, anon, authenticated, bot_installation, bot, delegated, identity_writer, app_registrar;
