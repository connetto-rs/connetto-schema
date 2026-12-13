-- persona: installation_user
-- class: reach read
SELECT namespace_id, id, kind FROM resources WHERE (organization_namespace_id, organization_id) IN (SELECT * FROM authz.resource_organizations('reader'))
