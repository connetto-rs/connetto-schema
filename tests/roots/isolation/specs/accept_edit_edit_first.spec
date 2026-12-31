# An acceptance waits for a live edit and answers its conflict.
session author
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step propose {
  UPDATE recipes SET name = 'broth' WHERE id = '60000000-0000-7000-8000-000000000001';
  SELECT count(*) FROM submit_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001', ARRAY[]::uuid[], ARRAY[]::uuid[], ARRAY[]::uuid[]);
}

session editor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step edit_begin { BEGIN; }
step edit { UPDATE recipes SET name = 'stew' WHERE id = '50000000-0000-7000-8000-000000000001'; }
step edit_commit { COMMIT; }

session acceptor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000003'; SET ROLE authenticated; }
step accept { SELECT accepted.* FROM specs.newest_proposal() proposal, accept_recipes(proposal.namespace_id, proposal.id) accepted; }

session observer
step held {
  SELECT name, (SELECT count(*) FROM submission_decisions) AS decisions FROM recipes WHERE id = '50000000-0000-7000-8000-000000000001';
}

permutation propose edit_begin edit accept edit_commit held
