-- persona: broad_admin
-- class: bulk write
-- warm: UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = {ownable_namespace} AND id = {ownable}
UPDATE resources SET writers_can_share = TRUE WHERE parent_namespace_id = {wide_folder_namespace} AND parent_id = {wide_folder}
