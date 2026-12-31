# A live edit waits for an acceptance and is written over it.
session author
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step propose {
  UPDATE recipes SET name = 'broth' WHERE id = '60000000-0000-7000-8000-000000000001';
  SELECT count(*) FROM submit_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001', ARRAY[]::uuid[], ARRAY[]::uuid[], ARRAY[]::uuid[]);
}

session editor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step edit { UPDATE recipes SET name = 'stew' WHERE id = '50000000-0000-7000-8000-000000000001'; }

session acceptor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000003'; SET ROLE authenticated; }
step accept_begin { BEGIN; }
step accept { SELECT accepted.* FROM specs.newest_proposal() proposal, accept_recipes(proposal.namespace_id, proposal.id) accepted; }
step accept_commit { COMMIT; }

session observer
step held {
  SELECT name, (SELECT count(*) FROM submission_decisions) AS decisions FROM recipes WHERE id = '50000000-0000-7000-8000-000000000001';
}

permutation propose accept_begin accept edit accept_commit held
