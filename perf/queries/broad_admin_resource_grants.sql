-- persona: broad_admin
-- class: list read
SELECT grantee_id, role FROM grants WHERE resource_namespace_id = {grant_resource_namespace} AND resource_id = {grant_resource}
