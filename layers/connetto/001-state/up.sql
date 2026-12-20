-- The layer's roles reach no core object.
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA authz, authz_private, authz_write
  FROM connetto_layer_owner, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT CREATE ON SCHEMA public TO connetto_layer_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE connetto_layer_owner REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

CREATE TABLE connetto_epoch (
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  system_identifier TEXT NOT NULL CHECK (system_identifier ~ '^[0-9]{1,20}$')
);
COMMENT ON TABLE connetto_epoch IS 'The PostgreSQL cluster a connetto server last confirmed after the restore actions it requires.';
COMMENT ON COLUMN connetto_epoch.singleton IS 'Constant `true` holding the table to one row.';
COMMENT ON COLUMN connetto_epoch.system_identifier IS 'Decimal `system_identifier` of the confirmed cluster.';
ALTER TABLE connetto_epoch OWNER TO connetto_layer_owner;
ALTER TABLE connetto_epoch ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_epoch FORCE ROW LEVEL SECURITY;

CREATE TABLE connetto_policy_changes (
  singleton BOOLEAN PRIMARY KEY DEFAULT true CHECK (singleton),
  changed BOOLEAN NOT NULL DEFAULT false
);
COMMENT ON TABLE connetto_policy_changes IS 'The marker a migration flips after changing policies, which every major''s publication carries to its server.';
COMMENT ON COLUMN connetto_policy_changes.singleton IS 'Constant `true` holding the table to one row.';
COMMENT ON COLUMN connetto_policy_changes.changed IS 'Flipped by every policy change, so each one publishes an update.';
INSERT INTO connetto_policy_changes (singleton) VALUES (true);
ALTER TABLE connetto_policy_changes REPLICA IDENTITY FULL;
ALTER TABLE connetto_policy_changes OWNER TO connetto_layer_owner;
ALTER TABLE connetto_policy_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE connetto_policy_changes FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE connetto_epoch, connetto_policy_changes
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
GRANT SELECT, INSERT (system_identifier), UPDATE (system_identifier) ON connetto_epoch TO connetto_sync_service;
GRANT SELECT ON connetto_policy_changes TO connetto_sync_service;
CREATE POLICY connetto_epoch_sync_service ON connetto_epoch TO connetto_sync_service USING (true) WITH CHECK (true);
CREATE POLICY connetto_policy_changes_sync_service ON connetto_policy_changes FOR SELECT TO connetto_sync_service USING (true);
CREATE POLICY connetto_policy_changes_owner_select ON connetto_policy_changes FOR SELECT TO connetto_layer_owner USING (true);
CREATE POLICY connetto_policy_changes_owner_update ON connetto_policy_changes FOR UPDATE TO connetto_layer_owner
  USING (true) WITH CHECK (true);

-- Flips the policy marker for a deployment migration granted `EXECUTE`.
CREATE FUNCTION public.connetto_mark_policy_changes() RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  UPDATE public.connetto_policy_changes SET changed = NOT changed WHERE singleton
$$;
ALTER FUNCTION public.connetto_mark_policy_changes() OWNER TO connetto_layer_owner;
REVOKE ALL ON FUNCTION public.connetto_mark_policy_changes()
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_owner, authz_writer, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service, connetto_sync_service, connetto_log_service, connetto_file_service;
