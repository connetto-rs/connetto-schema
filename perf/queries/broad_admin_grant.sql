-- persona: broad_admin
-- class: point read
SELECT role, expires_at FROM grants WHERE resource_namespace_id = {grant_resource_namespace} AND resource_id = {grant_resource} AND grantee_namespace_id = {grant_grantee_namespace} AND grantee_id = {grant_grantee}
