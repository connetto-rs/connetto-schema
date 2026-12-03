-- persona: broad_admin
-- class: point read
SELECT expires_at FROM user_blocks WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND user_id = {user}
