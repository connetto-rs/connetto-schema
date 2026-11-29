-- persona: installation_user
-- class: point read
SELECT id, kind, parent_id, archived FROM resources WHERE id = {ownable}
