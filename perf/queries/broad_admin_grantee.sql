-- persona: broad_admin
-- class: point read
SELECT kind FROM grantees WHERE namespace_id = {grant_grantee_namespace} AND id = {grant_grantee}
