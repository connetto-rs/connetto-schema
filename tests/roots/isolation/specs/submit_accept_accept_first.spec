# A submit waits for an acceptance and refuses a decided submission.
session author
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000002'; SET ROLE authenticated; }
step submit { SELECT count(*) FROM submit_recipes(specs.namespace(), '60000000-0000-7000-8000-000000000001', ARRAY[]::uuid[], ARRAY[]::uuid[], ARRAY[]::uuid[]); }

session acceptor
setup { SET statement_timeout = '20s'; SET app.user_id = '10000000-0000-7000-8000-000000000003'; SET ROLE authenticated; }
step accept_begin { BEGIN; }
step accept { SELECT * FROM accept_recipes(specs.namespace(), '63000000-0000-7000-8000-000000000001'); }
step accept_commit { COMMIT; }

session observer
step held { SELECT (SELECT count(*) FROM proposals) AS proposals, (SELECT count(*) FROM submission_decisions) AS decisions; }

permutation accept_begin accept submit accept_commit held
