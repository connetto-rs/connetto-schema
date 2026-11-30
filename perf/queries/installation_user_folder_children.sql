-- persona: installation_user
-- class: list read
SELECT namespace_id, id, kind FROM resources WHERE parent_namespace_id = {folder_namespace} AND parent_id = {folder}
