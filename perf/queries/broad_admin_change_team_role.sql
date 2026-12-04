-- persona: broad_admin
-- class: single-row write
UPDATE team_members SET team_role = 'admin' WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND team_namespace_id = {team_namespace} AND team_id = {team} AND user_id = {team_member}
