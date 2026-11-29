-- persona: grantee_many
-- class: list read
SELECT id, kind FROM resources WHERE parent_id = {folder}
