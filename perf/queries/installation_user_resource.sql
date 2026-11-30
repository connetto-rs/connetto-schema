-- persona: installation_user
-- class: point read
SELECT namespace_id, id, kind, parent_namespace_id, parent_id, archived FROM resources WHERE namespace_id = {ownable_namespace} AND id = {ownable}
