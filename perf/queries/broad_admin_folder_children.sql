-- persona: broad_admin
-- class: list read
SELECT id, kind FROM resources WHERE parent_id = {folder}
