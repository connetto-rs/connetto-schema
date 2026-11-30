-- persona: member
-- class: single-row write
UPDATE resource_moves SET parent_namespace_id = {other_project_namespace}, parent_id = {other_project} WHERE namespace_id = {ownable_namespace} AND id = {ownable}
