-- persona: broad_admin
-- class: single-row write
UPDATE teams SET parent_namespace_id = NULL, parent_id = NULL WHERE namespace_id = {team_namespace} AND id = {team}
