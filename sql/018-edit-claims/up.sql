CREATE TABLE edit_claims (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  resource_namespace_id UUID NOT NULL,
  resource_id UUID NOT NULL,
  resource_kind authz.resource_kind NOT NULL CHECK (resource_kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind)),
  user_id UUID REFERENCES users (id) ON DELETE CASCADE,
  installation_namespace_id UUID,
  installation_id UUID,
  holding BOOLEAN NOT NULL,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (namespace_id, id),
  UNIQUE NULLS NOT DISTINCT (resource_namespace_id, resource_id, user_id, installation_namespace_id, installation_id),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NOT NULL OR installation_id IS NOT NULL),
  CONSTRAINT edit_claims_installation_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, installation_namespace_id, installation_id)
    REFERENCES app_installations (organization_namespace_id, organization_id, namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT edit_claims_resource_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
COMMENT ON TABLE edit_claims IS 'Who is editing an ownable or a fork, each claim lasting until its lease expires unless the editor refreshes it.';
COMMENT ON COLUMN edit_claims.namespace_id IS 'Namespace of the editor who created the claim.';
COMMENT ON COLUMN edit_claims.id IS 'Claim identifier within its namespace.';
COMMENT ON COLUMN edit_claims.organization_namespace_id IS 'Namespace of the organization containing the claimed resource.';
COMMENT ON COLUMN edit_claims.organization_id IS 'Identifier of the organization containing the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_namespace_id IS 'Namespace of the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_id IS 'Identifier of the claimed resource.';
COMMENT ON COLUMN edit_claims.resource_kind IS 'Kind of the claimed resource, `ownable` or `fork`.';
COMMENT ON COLUMN edit_claims.user_id IS 'User editing, absent for an installation acting on its own.';
COMMENT ON COLUMN edit_claims.installation_namespace_id IS 'Namespace of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN edit_claims.installation_id IS 'Identifier of the installation editing, absent for a user without an app.';
COMMENT ON COLUMN edit_claims.holding IS 'Whether the claim keeps other editors out. A claim that does not hold only shows its editor.';
COMMENT ON COLUMN edit_claims.started_at IS 'Time the claim was created, set by the database.';
COMMENT ON COLUMN edit_claims.expires_at IS 'Time the lease ends, set by the database on creation and on every refresh.';
-- Admits one holding claim per resource.
CREATE UNIQUE INDEX edit_claims_holder_key ON edit_claims (resource_namespace_id, resource_id) WHERE holding;
-- Supports cascading installation deletion and the claims in an organization.
CREATE INDEX ON edit_claims (organization_namespace_id, organization_id, installation_namespace_id, installation_id);
-- Supports cascading user deletion.
CREATE INDEX ON edit_claims (user_id);
ALTER TABLE edit_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE edit_claims FORCE ROW LEVEL SECURITY;

-- When a claim created or refreshed now expires. A deployment replaces this function to change the lease.
CREATE FUNCTION authz.edit_claim_expiry() RETURNS TIMESTAMPTZ
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp AS $$
  SELECT now() + interval '60 seconds'
$$;
REVOKE EXECUTE ON FUNCTION authz.edit_claim_expiry() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION authz.edit_claim_expiry() TO authenticated, bot_installation, delegated;

-- Refuses a claim created or refreshed on an archived resource. It reads with the editor's rights, and the check of the
-- resource refuses a hidden one.
CREATE FUNCTION authz_write.check_edit_claim_archive() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.resources resource
    WHERE resource.namespace_id = NEW.resource_namespace_id AND resource.id = NEW.resource_id AND resource.archived) THEN
    RAISE EXCEPTION 'an archived resource cannot be claimed' USING ERRCODE = 'object_not_in_prerequisite_state';
  END IF;
  RETURN NEW;
END
$$;

-- Stamps the start and the lease of a new claim.
CREATE FUNCTION authz_write.stamp_edit_claim() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.started_at := now();
  NEW.expires_at := authz.edit_claim_expiry();
  RETURN NEW;
END
$$;

-- Extends the lease of a refreshed claim.
CREATE FUNCTION authz_write.refresh_edit_claim() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  NEW.expires_at := authz.edit_claim_expiry();
  RETURN NEW;
END
$$;

-- Deletes the expired claims on a resource, whoever holds them, so a new claim takes their place.
CREATE FUNCTION authz_write.delete_expired_edit_claims() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  DELETE FROM public.edit_claims
  WHERE resource_namespace_id = NEW.resource_namespace_id AND resource_id = NEW.resource_id AND expires_at <= now();
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.delete_expired_edit_claims() OWNER TO authz_writer;
GRANT SELECT, DELETE ON edit_claims TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.check_edit_claim_archive(), authz_write.stamp_edit_claim(), authz_write.refresh_edit_claim(),
  authz_write.delete_expired_edit_claims() FROM PUBLIC, authenticated;

-- Before a claim is created or refreshed, checks its resource is not archived.
CREATE TRIGGER edit_claims_check_archive BEFORE INSERT OR UPDATE OF expires_at ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_edit_claim_archive();
-- Before claim insertion, checks the resource belongs to the claim's organization and kind.
CREATE TRIGGER edit_claims_check_resource BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.check_grant_resource();
-- Before claim insertion, deletes the expired claims on its resource.
CREATE TRIGGER edit_claims_delete_expired BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.delete_expired_edit_claims();
-- Before claim insertion, stamps its start and its lease.
CREATE TRIGGER edit_claims_stamp BEFORE INSERT ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.stamp_edit_claim();
-- Before a claim is refreshed, extends its lease.
CREATE TRIGGER edit_claims_refresh BEFORE UPDATE OF expires_at ON edit_claims
  FOR EACH ROW EXECUTE FUNCTION authz_write.refresh_edit_claim();

-- Refuses to archive, restore or move an ownable or a fork another editor holds.
-- It reads every claim, as an app whose list leaves out the claims is refused too.
CREATE FUNCTION authz_write.check_resource_claim() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.edit_claims claim
    WHERE claim.resource_namespace_id = OLD.namespace_id AND claim.resource_id = OLD.id AND claim.holding AND claim.expires_at > now()
      AND (claim.user_id IS DISTINCT FROM authz.user_id()
        OR claim.installation_namespace_id IS DISTINCT FROM authz.acting_installation_namespace_id()
        OR claim.installation_id IS DISTINCT FROM authz.acting_installation_id())) THEN
    RAISE EXCEPTION 'another editor holds this resource' USING ERRCODE = 'object_in_use';
  END IF;
  RETURN NEW;
END
$$;
ALTER FUNCTION authz_write.check_resource_claim() OWNER TO authz_writer;

-- Refuses to delete an ownable or a fork another editor holds, reading every claim alike.
CREATE FUNCTION authz_write.check_resource_delete_claim() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.edit_claims claim
    WHERE claim.resource_namespace_id = OLD.namespace_id AND claim.resource_id = OLD.id AND claim.holding AND claim.expires_at > now()
      AND (claim.user_id IS DISTINCT FROM authz.user_id()
        OR claim.installation_namespace_id IS DISTINCT FROM authz.acting_installation_namespace_id()
        OR claim.installation_id IS DISTINCT FROM authz.acting_installation_id())) THEN
    RAISE EXCEPTION 'another editor holds this resource' USING ERRCODE = 'object_in_use';
  END IF;
  RETURN OLD;
END
$$;
ALTER FUNCTION authz_write.check_resource_delete_claim() OWNER TO authz_writer;
GRANT EXECUTE ON FUNCTION authz.user_id() TO authz_writer;
REVOKE EXECUTE ON FUNCTION authz_write.check_resource_claim(), authz_write.check_resource_delete_claim() FROM PUBLIC, authenticated;

-- Before a caller archives, restores or moves an ownable or a fork, checks no other editor holds it. A change a foreign
-- key carries over runs as the owner of the table and passes. The replica needs this name to sort before
-- resources_stamp_archived_at, which assigns a column read here.
CREATE TRIGGER resources_check_claim BEFORE UPDATE ON resources
  FOR EACH ROW WHEN (current_user IN ('authenticated', 'bot_installation', 'delegated') AND OLD.kind IN ('ownable', 'fork')
    AND (OLD.archived_at, OLD.parent_namespace_id, OLD.parent_id) IS DISTINCT FROM (NEW.archived_at, NEW.parent_namespace_id, NEW.parent_id))
  EXECUTE FUNCTION authz_write.check_resource_claim();
-- Before a caller deletes an ownable or a fork, checks no other editor holds it. A deletion a foreign key carries over
-- runs as the owner of the table and passes.
CREATE TRIGGER resources_check_delete_claim BEFORE DELETE ON resources
  FOR EACH ROW WHEN (current_user IN ('authenticated', 'bot_installation', 'delegated') AND OLD.kind IN ('ownable', 'fork'))
  EXECUTE FUNCTION authz_write.check_resource_delete_claim();

REVOKE ALL ON TABLE edit_claims
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, identity_writer, app_registrar, account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT,
  INSERT (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind,
    user_id, installation_namespace_id, installation_id, holding, started_at, expires_at),
  UPDATE (expires_at), DELETE
  ON edit_claims TO authenticated, bot_installation, delegated;
CREATE POLICY edit_claims_select ON edit_claims FOR SELECT TO authenticated, bot_installation, delegated
  USING (expires_at > (SELECT now())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
      OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_insert ON edit_claims FOR INSERT TO authenticated, bot_installation, delegated
  WITH CHECK (namespace_id = (SELECT authz.caller_namespace())
    AND user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_update ON edit_claims FOR UPDATE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)))
  WITH CHECK (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id())
    AND ((organization_namespace_id, organization_id, resource_kind) IN (SELECT * FROM authz.organization_kinds_with('writer'))
      OR EXISTS (SELECT 1 FROM authz.residual_writer_resources reached
        WHERE reached.namespace_id = edit_claims.resource_namespace_id AND reached.id = edit_claims.resource_id)));
CREATE POLICY edit_claims_delete ON edit_claims FOR DELETE TO authenticated, bot_installation, delegated
  USING (user_id IS NOT DISTINCT FROM (SELECT authz.user_id())
    AND installation_namespace_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_namespace_id())
    AND installation_id IS NOT DISTINCT FROM (SELECT authz.acting_installation_id()));

CREATE POLICY edit_claims_blocked ON edit_claims AS RESTRICTIVE FOR ALL TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())))
  WITH CHECK (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

CREATE POLICY edit_claims_bot_block ON edit_claims AS RESTRICTIVE FOR ALL TO bot, bot_installation, delegated
  USING ((SELECT authz.app_unblocked()))
  WITH CHECK ((SELECT authz.app_unblocked()));

CREATE POLICY edit_claims_delegated_consent ON edit_claims AS RESTRICTIVE FOR ALL TO delegated
  USING ((SELECT authz.has_live_consent()))
  WITH CHECK ((SELECT authz.has_live_consent()));

CREATE POLICY edit_claims_bot_read ON edit_claims AS RESTRICTIVE FOR SELECT TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_bot_insert ON edit_claims AS RESTRICTIVE FOR INSERT TO bot, bot_installation, delegated
  WITH CHECK ((SELECT authz.list_allows('edit_claims', 'insert'::authz.list_verb)));

CREATE POLICY edit_claims_bot_update ON edit_claims AS RESTRICTIVE FOR UPDATE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)))
  WITH CHECK ((SELECT authz.list_allows('edit_claims', 'update'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_bot_delete ON edit_claims AS RESTRICTIVE FOR DELETE TO bot, bot_installation, delegated
  USING ((SELECT authz.list_allows('edit_claims', 'delete'::authz.list_verb))
    AND (SELECT authz.list_allows('edit_claims', 'read'::authz.list_verb)));

CREATE POLICY edit_claims_platform_user_block ON edit_claims AS RESTRICTIVE FOR ALL TO authenticated, delegated
  USING ((SELECT authz.user_unblocked()))
  WITH CHECK ((SELECT authz.user_unblocked()));
