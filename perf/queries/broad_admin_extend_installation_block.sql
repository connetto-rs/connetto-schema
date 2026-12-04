-- persona: broad_admin
-- class: single-row write
UPDATE installation_blocks SET expires_at = now() + interval '1 day' WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND installation_namespace_id = {installation_namespace} AND installation_id = {installation}
