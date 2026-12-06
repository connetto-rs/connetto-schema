setup
{
  DELETE FROM device_certificate_numbers;
}

session "first"
step "first_begin" { BEGIN; SET ROLE enrolment_service; }
step "first_number" { SELECT authz.next_device_certificate_number(sha256('issuer'::bytea)); }
step "first_commit" { COMMIT; }

session "second"
step "second_begin" { BEGIN; SET ROLE enrolment_service; }
step "second_number" { SELECT authz.next_device_certificate_number(sha256('issuer'::bytea)); }
step "second_commit" { COMMIT; }

permutation "first_begin" "second_begin" "first_number" "second_number" "first_commit" "second_commit"
permutation "first_begin" "second_begin" "second_number" "first_number" "second_commit" "first_commit"
