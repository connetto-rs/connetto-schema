-- persona: broad_admin
-- class: bulk write
WITH members AS (DELETE FROM team_members WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND team_namespace_id = {team_namespace} AND team_id = {leaf_team}) DELETE FROM teams WHERE namespace_id = {team_namespace} AND id = {leaf_team}
