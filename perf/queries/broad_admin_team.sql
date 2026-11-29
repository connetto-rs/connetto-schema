-- persona: broad_admin
-- class: point read
SELECT parent_id FROM teams WHERE namespace_id = {team_namespace} AND id = {team}
