-- persona: broad_admin
-- class: point read
SELECT expires_at FROM installation_blocks WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND installation_namespace_id = {installation_namespace} AND installation_id = {installation}
