-- persona: broad_admin
-- class: list read
SELECT user_id, state FROM memberships WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization}
