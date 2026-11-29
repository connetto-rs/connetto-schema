-- persona: broad_admin
-- class: point read
SELECT id, parent_id FROM resources WHERE id = {deep_ownable}
