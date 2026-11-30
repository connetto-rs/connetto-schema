-- persona: broad_admin
-- class: list read
SELECT grantee_id, role FROM grants WHERE resource_id = {grant_resource}
