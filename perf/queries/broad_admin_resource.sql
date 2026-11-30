-- persona: broad_admin
-- class: point read
SELECT id, kind, parent_id, archived FROM resources WHERE id = {ownable}
