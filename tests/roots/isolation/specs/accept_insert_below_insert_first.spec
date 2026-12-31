# An acceptance deleting a step waits for a live row inserted below it and answers the step as a conflict.
session author
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step propose {
  DELETE FROM recipe_steps WHERE recipe_id = '60000000-0000-7000-8000-000000000001' AND id = 'b0000000-0000-7000-8000-000000000002';
  SELECT count(*) FROM submit_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001', ARRAY[]::uuid[], ARRAY[]::uuid[], ARRAY[]::uuid[]);
}

session editor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step insert_begin { BEGIN; }
step insert {
  INSERT INTO recipe_step_orders (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id, later_step_namespace_id, later_step_id,
    organization_namespace_id, organization_id)
  VALUES (specs.namespace(), '50000000-0000-7000-8000-000000000001', specs.namespace(), 'b0000000-0000-7000-8000-000000000002',
    specs.namespace(), 'b0000000-0000-7000-8000-000000000001', specs.namespace(), '20000000-0000-7000-8000-000000000001');
}
step insert_commit { COMMIT; }

session acceptor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000003'; SET ROLE authenticated; }
step accept { SELECT table_name, row_key[2] AS id, column_name FROM specs.newest_proposal() proposal, accept_recipes(proposal.namespace_id, proposal.id); }

session observer
step held {
  SELECT (SELECT count(*) FROM recipe_steps WHERE recipe_id = root.id) AS steps, (SELECT count(*) FROM recipe_step_orders WHERE recipe_id = root.id) AS orders,
    (SELECT count(*) FROM submission_decisions) AS decisions
  FROM recipes root WHERE id = '50000000-0000-7000-8000-000000000001';
}

permutation propose insert_begin insert accept insert_commit held
