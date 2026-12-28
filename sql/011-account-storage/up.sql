GRANT USAGE ON SCHEMA authz TO account_service, enrolment_service, account_auditor, abuse_service;
-- Attestation assurance levels recorded for enrolled device public keys.
CREATE TYPE authz.device_attestation AS ENUM ('chip-proven', 'app-attested', 'unproven');
-- Account lifecycle, permission and application operations recorded in account events.
CREATE TYPE authz.account_operation AS ENUM (
  'logged_in', 'logged_out', 'session_revoked', 'token_replayed',
  'ended_by_owner', 'ended_all', 'ended_others', 'ended_by_ban',
  'capability_minted', 'permission_change', 'banned', 'ban_lifted',
  'bot_registered', 'bot_list_registered', 'bot_key_rotated', 'bot_removed', 'bot_login_refused'
);

CREATE TABLE login_sessions (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  current_refresh_hash BYTEA NOT NULL CHECK (octet_length(current_refresh_hash) = 32),
  idle_deadline TIMESTAMPTZ NOT NULL,
  absolute_deadline TIMESTAMPTZ NOT NULL,
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  refreshed_at TIMESTAMPTZ,
  provider TEXT NOT NULL CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  issuer TEXT NOT NULL CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  verified_email TEXT CHECK (verified_email <> '' AND length(verified_email) <= 320),
  CHECK (created_at <= idle_deadline AND idle_deadline <= absolute_deadline),
  CHECK (refreshed_at >= created_at),
  CHECK (revoked_at >= created_at)
);
COMMENT ON TABLE login_sessions IS 'User login sessions with refresh credentials and expiration deadlines.';
COMMENT ON COLUMN login_sessions.id IS 'Session identifier supplied by the account service.';
COMMENT ON COLUMN login_sessions.user_id IS 'User who owns the login session.';
COMMENT ON COLUMN login_sessions.current_refresh_hash IS 'Current 32-byte refresh credential hash checked during rotation.';
COMMENT ON COLUMN login_sessions.idle_deadline IS 'Idle expiration time extended by successful refreshes within the absolute deadline.';
COMMENT ON COLUMN login_sessions.absolute_deadline IS 'Final expiration time that session refreshes cannot extend.';
COMMENT ON COLUMN login_sessions.revoked_at IS 'Time the session was revoked, or `NULL` while unrevoked.';
COMMENT ON COLUMN login_sessions.created_at IS 'Session creation time, defaulting to the current transaction time.';
COMMENT ON COLUMN login_sessions.refreshed_at IS 'Time of the last successful refresh, or `NULL` before the first refresh.';
COMMENT ON COLUMN login_sessions.provider IS 'Login provider name using lowercase letters, digits and underscores.';
COMMENT ON COLUMN login_sessions.issuer IS 'HTTPS issuer address recorded when the session is created.';
COMMENT ON COLUMN login_sessions.verified_email IS 'Email address the login provider verified, in the provider''s case and at most 320 characters, or `NULL` when it gave none.';
-- Supports session visibility and bulk revocation by user, plus cascading user deletion.
CREATE INDEX ON login_sessions(user_id);
ALTER TABLE login_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_sessions FORCE ROW LEVEL SECURITY;

CREATE TABLE login_provider_tokens (
  id UUID PRIMARY KEY REFERENCES login_sessions(id) ON DELETE CASCADE,
  token_issuer TEXT NOT NULL CHECK (token_issuer LIKE 'https://%' AND length(token_issuer) <= 2048),
  access_token TEXT NOT NULL CHECK (access_token <> '' AND octet_length(access_token) <= 16384),
  refresh_token TEXT CHECK (refresh_token <> '' AND octet_length(refresh_token) <= 16384),
  expires_at TIMESTAMPTZ
);
COMMENT ON TABLE login_provider_tokens IS 'Provider tokens stored for individual login sessions.';
COMMENT ON COLUMN login_provider_tokens.id IS 'Login session whose provider tokens are stored.';
COMMENT ON COLUMN login_provider_tokens.token_issuer IS 'HTTPS address of the token issuer.';
COMMENT ON COLUMN login_provider_tokens.access_token IS 'Nonempty provider access token of at most 16384 bytes.';
COMMENT ON COLUMN login_provider_tokens.refresh_token IS 'Optional provider refresh token of at most 16384 bytes.';
COMMENT ON COLUMN login_provider_tokens.expires_at IS 'Provider token expiration time supplied by the account service, if known.';
ALTER TABLE login_provider_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_provider_tokens FORCE ROW LEVEL SECURITY;

CREATE TABLE device_enrolments (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  session_id UUID NOT NULL,
  enrolled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ,
  public_key BYTEA NOT NULL CHECK (octet_length(public_key) BETWEEN 1 AND 4096),
  attestation authz.device_attestation NOT NULL,
  unrestricted BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (id, unrestricted),
  CHECK (last_seen >= enrolled_at),
  CHECK (revoked_at >= enrolled_at)
);
COMMENT ON TABLE device_enrolments IS 'Device public keys enrolled by users through active login sessions.';
COMMENT ON COLUMN device_enrolments.id IS 'SHA-256 digest of the enrolled public key.';
COMMENT ON COLUMN device_enrolments.user_id IS 'User who owns the enrolled device.';
COMMENT ON COLUMN device_enrolments.session_id IS 'Login session used for enrolment or the latest renewal.';
COMMENT ON COLUMN device_enrolments.enrolled_at IS 'Time the device was enrolled, defaulting to the current transaction time.';
COMMENT ON COLUMN device_enrolments.last_seen IS 'Time of enrolment or the most recent device renewal.';
COMMENT ON COLUMN device_enrolments.revoked_at IS 'Time the enrolment was revoked, or `NULL` while unrevoked.';
COMMENT ON COLUMN device_enrolments.public_key IS 'Enrolled public key bytes, between 1 and 4096 bytes long.';
COMMENT ON COLUMN device_enrolments.attestation IS 'Attestation level of `chip-proven`, `app-attested` or `unproven`.';
COMMENT ON COLUMN device_enrolments.unrestricted IS 'Whether the device scope permits every table and verb.';
-- Supports device listings and visibility by owner, plus cascading user deletion.
CREATE INDEX ON device_enrolments(user_id);
ALTER TABLE device_enrolments ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolments FORCE ROW LEVEL SECURITY;

CREATE TABLE device_enrolment_scopes (
  enrolment_id BYTEA NOT NULL,
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  verb authz.list_verb NOT NULL,
  enrolment_unrestricted BOOLEAN NOT NULL GENERATED ALWAYS AS (false) STORED,
  PRIMARY KEY (enrolment_id, table_name, verb),
  FOREIGN KEY (enrolment_id, enrolment_unrestricted)
    REFERENCES device_enrolments(id, unrestricted) ON DELETE CASCADE ON UPDATE RESTRICT
);
COMMENT ON TABLE device_enrolment_scopes IS 'Explicit table and verb permissions for restricted device enrolments.';
COMMENT ON COLUMN device_enrolment_scopes.enrolment_id IS 'Restricted device enrolment receiving this permission.';
COMMENT ON COLUMN device_enrolment_scopes.table_name IS 'Table name covered by the device permission.';
COMMENT ON COLUMN device_enrolment_scopes.verb IS 'Operation permitted on the named table.';
COMMENT ON COLUMN device_enrolment_scopes.enrolment_unrestricted IS 'Constant `false` linking the permission only to a restricted enrolment.';
ALTER TABLE device_enrolment_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolment_scopes FORCE ROW LEVEL SECURITY;

CREATE TABLE device_certificates (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 16),
  enrolment_id BYTEA NOT NULL REFERENCES device_enrolments(id) ON DELETE CASCADE,
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  expires_at TIMESTAMPTZ NOT NULL
);
COMMENT ON TABLE device_certificates IS 'Issued device certificates linked to their enrolled public keys.';
COMMENT ON COLUMN device_certificates.id IS 'Certificate serial encoded in 16 bytes.';
COMMENT ON COLUMN device_certificates.enrolment_id IS 'Device enrolment certified by this certificate.';
COMMENT ON COLUMN device_certificates.issuer IS '32-byte identifier of the certificate issuer.';
COMMENT ON COLUMN device_certificates.expires_at IS 'Time the issued certificate expires.';
-- Supports device certificate listings, revocation retention and cascading enrolment deletion.
CREATE INDEX ON device_certificates(enrolment_id);
-- Supports certificate expiration queries within an issuer.
CREATE INDEX ON device_certificates(issuer, expires_at);
ALTER TABLE device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificates FORCE ROW LEVEL SECURITY;

CREATE TABLE device_certificate_numbers (
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  last_number BIGINT NOT NULL CHECK (last_number > 0)
);
COMMENT ON TABLE device_certificate_numbers IS 'Per-issuer counters used to allocate device certificate numbers.';
COMMENT ON COLUMN device_certificate_numbers.id IS '32-byte identifier of the issuer whose counter is stored.';
COMMENT ON COLUMN device_certificate_numbers.last_number IS 'Most recently allocated positive certificate number for the issuer.';
ALTER TABLE device_certificate_numbers ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificate_numbers FORCE ROW LEVEL SECURITY;

CREATE TABLE revoked_device_certificates (
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  serial BYTEA NOT NULL CHECK (octet_length(serial) = 16),
  revoked_at TIMESTAMPTZ NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (issuer, serial)
);
COMMENT ON TABLE revoked_device_certificates IS 'Revoked device certificates retained through expiration and acceptance skew.';
COMMENT ON COLUMN revoked_device_certificates.issuer IS '32-byte identifier of the revoked certificate''s issuer.';
COMMENT ON COLUMN revoked_device_certificates.serial IS 'Revoked certificate serial encoded in 16 bytes.';
COMMENT ON COLUMN revoked_device_certificates.revoked_at IS 'Time certificate revocation was recorded.';
COMMENT ON COLUMN revoked_device_certificates.expires_at IS 'Certificate expiration time used with acceptance skew to determine retention.';
-- Supports purging certificate revocations past expiration and acceptance skew.
CREATE INDEX ON revoked_device_certificates(expires_at);
ALTER TABLE revoked_device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE revoked_device_certificates FORCE ROW LEVEL SECURITY;

CREATE TABLE account_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  operation authz.account_operation NOT NULL,
  session_id UUID,
  user_id UUID,
  app_namespace_id UUID,
  app_id UUID,
  installation_namespace_id UUID,
  installation_id UUID,
  operator_id UUID,
  table_name TEXT CHECK (table_name <> '' AND length(table_name) <= 63),
  row_namespace_id UUID,
  row_id UUID,
  subject_namespace_id UUID,
  subject_id UUID,
  provider TEXT CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  issuer TEXT CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  reason TEXT CHECK (reason <> '' AND length(reason) <= 255),
  CHECK ((app_namespace_id IS NULL) = (app_id IS NULL)),
  CHECK ((installation_namespace_id IS NULL) = (installation_id IS NULL)),
  CHECK (user_id IS NULL OR app_id IS NULL),
  CHECK (user_id IS NULL OR installation_id IS NULL),
  CHECK (app_id IS NULL OR installation_id IS NULL),
  CHECK (row_namespace_id IS NULL OR row_id IS NOT NULL),
  CHECK ((subject_namespace_id IS NULL) = (subject_id IS NULL)),
  CHECK (row_id IS NULL OR table_name IS NOT NULL)
);
COMMENT ON TABLE account_events IS 'Account lifecycle and permission events recorded for auditing.';
COMMENT ON COLUMN account_events.id IS 'Database-generated account event identifier.';
COMMENT ON COLUMN account_events.at IS 'Event time, defaulting to the current transaction time.';
COMMENT ON COLUMN account_events.operation IS 'Account operation classified by the `authz.account_operation` enumeration.';
COMMENT ON COLUMN account_events.session_id IS 'Login session associated with the event, if present.';
COMMENT ON COLUMN account_events.user_id IS 'User associated with the event, mutually exclusive with an app or installation.';
COMMENT ON COLUMN account_events.app_namespace_id IS 'Namespace of the app associated with the event.';
COMMENT ON COLUMN account_events.app_id IS 'Identifier of the app within its recorded namespace.';
COMMENT ON COLUMN account_events.installation_namespace_id IS 'Namespace of the installation associated with the event.';
COMMENT ON COLUMN account_events.installation_id IS 'Identifier of the installation within its recorded namespace.';
COMMENT ON COLUMN account_events.operator_id IS 'Operator identifier supplied for the audited action, if present.';
COMMENT ON COLUMN account_events.table_name IS 'Name of the affected table, required when a row identifier is recorded.';
COMMENT ON COLUMN account_events.row_namespace_id IS 'Namespace of the affected row, when the row has a namespace.';
COMMENT ON COLUMN account_events.row_id IS 'Identifier of the affected row in the named table.';
COMMENT ON COLUMN account_events.subject_namespace_id IS 'Namespace of the subject associated with the event.';
COMMENT ON COLUMN account_events.subject_id IS 'Identifier of the subject within its recorded namespace.';
COMMENT ON COLUMN account_events.provider IS 'Login provider name attached to the event, if present.';
COMMENT ON COLUMN account_events.issuer IS 'HTTPS login issuer address attached to the event, if present.';
COMMENT ON COLUMN account_events.reason IS 'Why the event happened, a nonempty label of at most 255 characters, if present.';
-- Supports chronological account event queries and visibility by user.
CREATE INDEX ON account_events(user_id, at);
-- Supports account event lookups by login session and operation.
CREATE INDEX ON account_events(session_id, operation);
ALTER TABLE account_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE account_events FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE login_sessions, login_provider_tokens, device_enrolments, device_enrolment_scopes, device_certificates,
  device_certificate_numbers, revoked_device_certificates, account_events
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
REVOKE UPDATE, DELETE, TRUNCATE ON account_events FROM authz_owner, authz_writer;
REVOKE ALL ON SEQUENCE account_events_id_seq
  FROM PUBLIC, anon, authenticated, bot, bot_installation, delegated, authz_mover, identity_writer, app_registrar,
  account_service, enrolment_service, account_auditor, abuse_service;
GRANT SELECT, INSERT, UPDATE, DELETE ON login_sessions, login_provider_tokens, device_enrolments, device_enrolment_scopes, device_certificates,
  revoked_device_certificates TO authz_owner;
GRANT SELECT, INSERT, UPDATE ON device_certificate_numbers TO authz_owner;
GRANT SELECT, INSERT ON account_events TO authz_owner;
GRANT USAGE ON SEQUENCE account_events_id_seq TO authz_owner;
GRANT SELECT (id, user_id, idle_deadline, absolute_deadline, revoked_at, created_at, refreshed_at, provider, issuer)
  ON login_sessions TO authenticated;
GRANT SELECT (id, user_id, session_id, enrolled_at, last_seen, revoked_at, public_key, attestation, unrestricted)
  ON device_enrolments TO authenticated;
GRANT SELECT ON device_certificates, device_enrolment_scopes, account_events TO authenticated;
CREATE POLICY login_sessions_own_select ON login_sessions FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY device_enrolments_own_select ON device_enrolments FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()));
CREATE POLICY device_certificates_own_select ON device_certificates FOR SELECT TO authenticated
  USING (enrolment_id IN (SELECT enrolment.id FROM device_enrolments enrolment WHERE enrolment.user_id = (SELECT authz.caller_id())));
CREATE POLICY device_enrolment_scopes_own_select ON device_enrolment_scopes FOR SELECT TO authenticated
  USING (enrolment_id IN (SELECT enrolment.id FROM device_enrolments enrolment WHERE enrolment.user_id = (SELECT authz.caller_id())));
CREATE POLICY account_events_own_select ON account_events FOR SELECT TO authenticated
  USING (user_id = (SELECT authz.caller_id()) OR (SELECT authz.is_platform_operator()));
