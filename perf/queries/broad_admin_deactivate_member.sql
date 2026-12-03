-- persona: broad_admin
-- class: single-row write
UPDATE memberships SET state = 'deactivated' WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND user_id = {user}
