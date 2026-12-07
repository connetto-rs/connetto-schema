DROP FUNCTION public.connetto_mark_policy_changes();
DROP TABLE connetto_policy_changes, connetto_epoch;
REVOKE CREATE ON SCHEMA public FROM connetto_layer_owner;
ALTER DEFAULT PRIVILEGES FOR ROLE connetto_layer_owner GRANT EXECUTE ON FUNCTIONS TO PUBLIC;
