-- persona: broad_admin
-- class: bulk write
-- warm: UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = {ownable_namespace} AND id = {ownable}
UPDATE resources SET archived_at = now() WHERE namespace_id = {wide_folder_namespace} AND id = {wide_folder}
