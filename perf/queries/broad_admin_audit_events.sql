-- persona: broad_admin
-- class: list read
SELECT id, at, table_name, operation FROM audit_events WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} ORDER BY at DESC LIMIT 50
