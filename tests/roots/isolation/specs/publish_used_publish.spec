# A publication waits for that of a used recipe and names its new revision.
setup { UPDATE recipes SET name = 'rye' WHERE id = '50000000-0000-7000-8000-000000000002'; }

session first
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step first_begin { BEGIN; }
step first_publish { SELECT count(*) FROM connetto_publish('recipes', specs.namespace(), '50000000-0000-7000-8000-000000000002'); }
step first_commit { COMMIT; }

session second
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000001'; SET ROLE authenticated; }
step second_publish { SELECT count(*) FROM connetto_publish('recipes', specs.namespace(), '50000000-0000-7000-8000-000000000001'); }

session observer
step revisions { SELECT live.name, count(*) AS revisions FROM revisions JOIN recipes live ON live.id = revisions.root_id GROUP BY live.name ORDER BY live.name; }
step used { SELECT count(*) AS newest FROM recipe_step_recipes used JOIN revisions ON revisions.id = used.used_recipe_id WHERE used.recipe_id = '50000000-0000-7000-8000-000000000001' AND revisions.number = 2; }

permutation first_begin first_publish second_publish first_commit revisions used
