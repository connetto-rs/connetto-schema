-- persona: broad_admin
-- class: single-row write
DELETE FROM user_blocks WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND user_id = {user}
