-- The recipes every spec starts from, committed, with a reader who may accept the open proposal.
\set ON_ERROR_STOP 1
SET search_path = public, test_tools;
BEGIN;
\ir ../setup/recipes.sql
UPDATE user_grants SET role = 'writer' WHERE resource_id = :'soup' AND user_id = :'reader';
INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
VALUES (:'namespace', :'submission', 'submission', :'namespace', :'organization', :'reader', 'reader');
-- Provisioning mints the namespace, and a request mints the keys of its copies.
CREATE SCHEMA specs;
GRANT USAGE ON SCHEMA specs TO authenticated;
CREATE FUNCTION specs.namespace() RETURNS UUID LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT namespace_id FROM public.recipes WHERE id = '50000000-0000-7000-8000-000000000001'
$$;
CREATE FUNCTION specs.newest_proposal(OUT namespace_id UUID, OUT id UUID) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
  SELECT namespace_id, id FROM public.proposals WHERE fork_id = '60000000-0000-7000-8000-000000000001' ORDER BY number DESC LIMIT 1
$$;
GRANT EXECUTE ON FUNCTION specs.namespace(), specs.newest_proposal() TO authenticated;
COMMIT;
