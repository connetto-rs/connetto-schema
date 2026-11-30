-- persona: broad_admin
-- class: point read
SELECT role, expires_at FROM user_grants WHERE resource_namespace_id = {user_grant_resource_namespace} AND resource_id = {user_grant_resource} AND user_id = {user_grant_user}
