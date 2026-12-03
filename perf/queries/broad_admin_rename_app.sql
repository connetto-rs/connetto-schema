-- persona: broad_admin
-- class: single-row write
UPDATE apps SET name = 'renamed app' WHERE namespace_id = {app_namespace} AND id = {app}
