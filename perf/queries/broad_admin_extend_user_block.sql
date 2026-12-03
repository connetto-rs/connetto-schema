-- persona: broad_admin
-- class: single-row write
UPDATE user_blocks SET expires_at = now() + interval '1 day' WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND user_id = {user}
