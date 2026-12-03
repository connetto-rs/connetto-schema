-- persona: broad_admin
-- class: point read
SELECT team_role FROM team_members WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND team_namespace_id = {team_namespace} AND team_id = {team} AND user_id = {team_member}
