-- persona: broad_admin
-- class: point read
SELECT namespace_id, id, parent_namespace_id, parent_id FROM resources WHERE namespace_id = {deep_ownable_namespace} AND id = {deep_ownable}
