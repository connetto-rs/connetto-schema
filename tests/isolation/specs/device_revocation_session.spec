setup
{
  DELETE FROM users WHERE id='10000000-0000-7000-8000-000000000001';
  INSERT INTO users(id) VALUES ('10000000-0000-7000-8000-000000000001');
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000001','10000000-0000-7000-8000-000000000001',sha256('refresh'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
  SELECT authz.create_login_session('30000000-0000-7000-8000-000000000002','10000000-0000-7000-8000-000000000001',sha256('renewal'::bytea),now()+interval '1 hour',now()+interval '1 day','oidc','https://issuer.example',NULL);
  SELECT authz.enrol_device('10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000001','public key'::bytea,'unproven','');
}

session "device"
step "device_begin" { BEGIN; SET ROLE enrolment_service; }
step "device_revoke" { SELECT device_revoked,ended_session FROM authz.revoke_device(sha256('public key'::bytea)); }
step "device_commit" { COMMIT; }

session "account"
step "account_begin" { BEGIN; SET ROLE account_service; }
step "session_revoke" { SELECT authz.revoke_login_session('30000000-0000-7000-8000-000000000001','logged_out'); }
step "account_commit" { COMMIT; }

session "renewer"
step "renew_begin" { BEGIN; SET ROLE enrolment_service; }
step "renew" { SELECT authz.renew_device(sha256('public key'::bytea),'10000000-0000-7000-8000-000000000001','30000000-0000-7000-8000-000000000002',''); }
step "renew_commit" { COMMIT; }

permutation "account_begin" "device_begin" "session_revoke" "device_revoke" "account_commit" "device_commit"
permutation "account_begin" "device_begin" "device_revoke" "session_revoke" "device_commit" "account_commit"
permutation "renew_begin" "device_begin" "renew" "device_revoke" "renew_commit" "device_commit"
