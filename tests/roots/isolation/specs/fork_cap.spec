# The author already holds one open fork, and a cap of two admits one more.
session first
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step first_begin { BEGIN; }
step first_fork { SELECT count(*) FROM fork_recipes(specs.namespace(), '50000000-0000-7000-8000-000000000001', 2); }
step first_commit { COMMIT; }

session second
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step second_fork { SELECT count(*) FROM fork_recipes(specs.namespace(), '50000000-0000-7000-8000-000000000001', 2); }

session observer
step forks { SELECT count(*) AS forks FROM resources WHERE kind = 'fork' AND created_by_id = '10000000-0000-7000-8000-000000000002'; }

permutation first_begin first_fork second_fork first_commit forks
