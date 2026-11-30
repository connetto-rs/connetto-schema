-- persona: broad_admin
-- class: list read
SELECT namespace_id, id FROM resources WHERE parent_namespace_id = {wide_folder_namespace} AND parent_id = {wide_folder}
