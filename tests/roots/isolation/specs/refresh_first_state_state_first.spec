# A refresh waits for an editor who stores the first state of a text of the fork, and keeps both.
setup {
  UPDATE user_grants SET role = 'writer' WHERE resource_id = '50000000-0000-7000-8000-000000000001' AND user_id = '10000000-0000-7000-8000-000000000002';
}

session cook
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step change {
  UPDATE recipe_steps SET instruction = 'simmer' WHERE recipe_id = '50000000-0000-7000-8000-000000000001' AND instruction = 'boil';
  INSERT INTO co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    table_schema, table_name, column_name, row_namespace_id, row_id, state)
  SELECT recipe_namespace_id, recipe_id, 'ownable', organization_namespace_id, organization_id, 'public', 'recipe_steps', 'instruction', namespace_id, id, 'simmer'
  FROM recipe_steps WHERE recipe_id = '50000000-0000-7000-8000-000000000001' AND instruction = 'simmer';
}

session editor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step edit_begin { BEGIN; }
step store {
  INSERT INTO co_edited_states (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id,
    table_schema, table_name, column_name, row_namespace_id, row_id, state)
  SELECT recipe_namespace_id, recipe_id, 'fork', organization_namespace_id, organization_id, 'public', 'recipe_steps', 'instruction', namespace_id, id, 'stir'
  FROM recipe_steps WHERE recipe_id = '60000000-0000-7000-8000-000000000001' AND instruction = 'boil';
}
step edit_text { UPDATE recipe_steps SET instruction = 'stir' WHERE recipe_id = '60000000-0000-7000-8000-000000000001' AND instruction = 'boil'; }
step edit_commit { COMMIT; }

session refresher
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step refresh { SELECT count(*) FROM refresh_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001'); }

session observer
step held {
  SELECT step.instruction, convert_from(stored.state, 'UTF8') AS state
  FROM co_edited_states stored JOIN recipe_steps step ON step.recipe_id = stored.resource_id AND step.id = stored.row_id
  WHERE stored.resource_id = '60000000-0000-7000-8000-000000000001';
}

permutation change edit_begin store refresh edit_text edit_commit held
