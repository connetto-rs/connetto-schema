# An editor who writes a text before its state deadlocks with an acceptance, which is refused and passes when repeated.
session author
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step propose {
  UPDATE recipes SET name = 'broth' WHERE id = '60000000-0000-7000-8000-000000000001';
  SELECT count(*) FROM submit_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001', ARRAY[]::uuid[], ARRAY[]::uuid[], ARRAY[]::uuid[]);
}

session editor
setup { SET deadlock_timeout = '10s'; SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step store {
  INSERT INTO co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    table_schema, table_name, column_name, row_namespace_id, row_id, state)
  SELECT recipe_namespace_id, recipe_id, 'ownable', organization_namespace_id, organization_id, 'public', 'recipe_steps', 'instruction', namespace_id, id, 'boil'
  FROM recipe_steps WHERE recipe_id = '50000000-0000-7000-8000-000000000001' AND instruction = 'boil';
}
step edit_begin { BEGIN; }
step edit_state { UPDATE co_edited_states SET state = 'stir'; }
step edit_text { UPDATE recipe_steps SET instruction = 'stir' WHERE recipe_id = '50000000-0000-7000-8000-000000000001' AND instruction = 'boil'; }
step edit_commit { COMMIT; }

session acceptor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000003'; SET ROLE authenticated; }
step again { SELECT accepted.* FROM specs.newest_proposal() proposal, accept_recipes(proposal.namespace_id, proposal.id) accepted; }
step accept { SELECT accepted.* FROM specs.newest_proposal() proposal, accept_recipes(proposal.namespace_id, proposal.id) accepted; }

session observer
step held {
  SELECT recipe.name, step.instruction, convert_from(stored.state, 'UTF8') AS state
  FROM recipes recipe JOIN co_edited_states stored ON stored.resource_id = recipe.id JOIN recipe_steps step ON step.recipe_id = recipe.id AND step.id = stored.row_id
  WHERE recipe.id = '50000000-0000-7000-8000-000000000001';
}

permutation propose store edit_begin edit_text accept edit_state edit_commit again held
