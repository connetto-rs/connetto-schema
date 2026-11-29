-- persona: installation_user
-- class: point read
SELECT namespace_id, id, founded_at FROM organizations WHERE namespace_id = {organization_namespace} AND id = {organization}
