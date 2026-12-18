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

-- User login sessions with refresh credentials and expiration deadlines.
CREATE TABLE login_sessions (
  -- Session identifier supplied by the account service.
  id UUID PRIMARY KEY,
  -- User who owns the login session.
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  -- Current 32-byte refresh credential hash checked during rotation.
  current_refresh_hash BYTEA NOT NULL CHECK (octet_length(current_refresh_hash) = 32),
  -- Idle expiration time extended by successful refreshes within the absolute deadline.
  idle_deadline TIMESTAMPTZ NOT NULL,
  -- Final expiration time that session refreshes cannot extend.
  absolute_deadline TIMESTAMPTZ NOT NULL,
  -- Time the session was revoked, or `NULL` while unrevoked.
  revoked_at TIMESTAMPTZ,
  -- Session creation time, defaulting to the current transaction time.
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Time of the last successful refresh, or `NULL` before the first refresh.
  refreshed_at TIMESTAMPTZ,
  -- Login provider name using lowercase letters, digits and underscores.
  provider TEXT NOT NULL CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  -- HTTPS issuer address recorded when the session is created.
  issuer TEXT NOT NULL CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  CHECK (created_at <= idle_deadline AND idle_deadline <= absolute_deadline),
  CHECK (refreshed_at >= created_at),
  CHECK (revoked_at >= created_at)
);
-- Supports session visibility and bulk revocation by user, plus cascading user deletion.
CREATE INDEX ON login_sessions(user_id);
ALTER TABLE login_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_sessions FORCE ROW LEVEL SECURITY;

-- Provider tokens stored for individual login sessions.
CREATE TABLE login_provider_tokens (
  -- Login session whose provider tokens are stored.
  id UUID PRIMARY KEY REFERENCES login_sessions(id) ON DELETE CASCADE,
  -- HTTPS address of the token issuer.
  token_issuer TEXT NOT NULL CHECK (token_issuer LIKE 'https://%' AND length(token_issuer) <= 2048),
  -- Nonempty provider access token of at most 16384 bytes.
  access_token TEXT NOT NULL CHECK (access_token <> '' AND octet_length(access_token) <= 16384),
  -- Optional provider refresh token of at most 16384 bytes.
  refresh_token TEXT CHECK (refresh_token <> '' AND octet_length(refresh_token) <= 16384),
  -- Provider token expiration time supplied by the account service, if known.
  expires_at TIMESTAMPTZ
);
ALTER TABLE login_provider_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE login_provider_tokens FORCE ROW LEVEL SECURITY;

-- Device public keys enrolled by users through active login sessions.
CREATE TABLE device_enrolments (
  -- SHA-256 digest of the enrolled public key.
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  -- User who owns the enrolled device.
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  -- Login session used for enrolment or the latest renewal.
  session_id UUID NOT NULL,
  -- Time the device was enrolled, defaulting to the current transaction time.
  enrolled_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Time of enrolment or the most recent device renewal.
  last_seen TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Time the enrolment was revoked, or `NULL` while unrevoked.
  revoked_at TIMESTAMPTZ,
  -- Enrolled public key bytes, between 1 and 4096 bytes long.
  public_key BYTEA NOT NULL CHECK (octet_length(public_key) BETWEEN 1 AND 4096),
  -- Attestation level of `chip-proven`, `app-attested` or `unproven`.
  attestation authz.device_attestation NOT NULL,
  -- Whether the device scope permits every table and verb.
  unrestricted BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (id, unrestricted),
  CHECK (last_seen >= enrolled_at),
  CHECK (revoked_at >= enrolled_at)
);
-- Supports device listings and visibility by owner, plus cascading user deletion.
CREATE INDEX ON device_enrolments(user_id);
ALTER TABLE device_enrolments ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolments FORCE ROW LEVEL SECURITY;

-- Explicit table and verb permissions for restricted device enrolments.
CREATE TABLE device_enrolment_scopes (
  -- Restricted device enrolment receiving this permission.
  enrolment_id BYTEA NOT NULL,
  -- Table name covered by the device permission.
  table_name TEXT NOT NULL CHECK ((table_name ~ '^[a-z_][a-z0-9_]*$') AND length(table_name) <= 63),
  -- Operation permitted on the named table.
  verb authz.list_verb NOT NULL,
  -- Constant `false` linking the permission only to a restricted enrolment.
  enrolment_unrestricted BOOLEAN NOT NULL GENERATED ALWAYS AS (false) STORED,
  PRIMARY KEY (enrolment_id, table_name, verb),
  FOREIGN KEY (enrolment_id, enrolment_unrestricted)
    REFERENCES device_enrolments(id, unrestricted) ON DELETE CASCADE ON UPDATE RESTRICT
);
ALTER TABLE device_enrolment_scopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_enrolment_scopes FORCE ROW LEVEL SECURITY;

-- Issued device certificates linked to their enrolled public keys.
CREATE TABLE device_certificates (
  -- Certificate serial encoded in 16 bytes.
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 16),
  -- Device enrolment certified by this certificate.
  enrolment_id BYTEA NOT NULL REFERENCES device_enrolments(id) ON DELETE CASCADE,
  -- 32-byte identifier of the certificate issuer.
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  -- Time the issued certificate expires.
  expires_at TIMESTAMPTZ NOT NULL
);
-- Supports device certificate listings, revocation retention and cascading enrolment deletion.
CREATE INDEX ON device_certificates(enrolment_id);
-- Supports certificate expiration queries within an issuer.
CREATE INDEX ON device_certificates(issuer, expires_at);
ALTER TABLE device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificates FORCE ROW LEVEL SECURITY;

-- Per-issuer counters used to allocate device certificate numbers.
CREATE TABLE device_certificate_numbers (
  -- 32-byte identifier of the issuer whose counter is stored.
  id BYTEA PRIMARY KEY CHECK (octet_length(id) = 32),
  -- Most recently allocated positive certificate number for the issuer.
  last_number BIGINT NOT NULL CHECK (last_number > 0)
);
ALTER TABLE device_certificate_numbers ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_certificate_numbers FORCE ROW LEVEL SECURITY;

-- Revoked device certificates retained through expiration and acceptance skew.
CREATE TABLE revoked_device_certificates (
  -- 32-byte identifier of the revoked certificate's issuer.
  issuer BYTEA NOT NULL CHECK (octet_length(issuer) = 32),
  -- Revoked certificate serial encoded in 16 bytes.
  serial BYTEA NOT NULL CHECK (octet_length(serial) = 16),
  -- Time certificate revocation was recorded.
  revoked_at TIMESTAMPTZ NOT NULL,
  -- Certificate expiration time used with acceptance skew to determine retention.
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (issuer, serial)
);
-- Supports purging certificate revocations past expiration and acceptance skew.
CREATE INDEX ON revoked_device_certificates(expires_at);
ALTER TABLE revoked_device_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE revoked_device_certificates FORCE ROW LEVEL SECURITY;

-- Account lifecycle and permission events recorded for auditing.
CREATE TABLE account_events (
  -- Database-generated account event identifier.
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  -- Event time, defaulting to the current transaction time.
  at TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- Account operation classified by the `authz.account_operation` enumeration.
  operation authz.account_operation NOT NULL,
  -- Login session associated with the event, if present.
  session_id UUID,
  -- User associated with the event, mutually exclusive with an app or installation.
  user_id UUID,
  -- Namespace of the app associated with the event.
  app_namespace_id UUID,
  -- Identifier of the app within its recorded namespace.
  app_id UUID,
  -- Namespace of the installation associated with the event.
  installation_namespace_id UUID,
  -- Identifier of the installation within its recorded namespace.
  installation_id UUID,
  -- Operator identifier supplied for the audited action, if present.
  operator_id UUID,
  -- Name of the affected table, required when a row identifier is recorded.
  table_name TEXT CHECK (table_name <> '' AND length(table_name) <= 63),
  -- Namespace of the affected row, when the row has a namespace.
  row_namespace_id UUID,
  -- Identifier of the affected row in the named table.
  row_id UUID,
  -- Namespace of the subject associated with the event.
  subject_namespace_id UUID,
  -- Identifier of the subject within its recorded namespace.
  subject_id UUID,
  -- Login provider name attached to the event, if present.
  provider TEXT CHECK (provider ~ '^[a-z][a-z0-9_]{0,62}$'),
  -- HTTPS login issuer address attached to the event, if present.
  issuer TEXT CHECK (issuer LIKE 'https://%' AND length(issuer) <= 2048),
  -- Why the event happened, a nonempty label of at most 255 characters, if present.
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
