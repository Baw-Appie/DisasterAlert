import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { ConfigValidationError, loadServerConfig } from '../src/config/env.config.js';

describe('loadServerConfig', () => {
  it('parses the full production environment variable set', () => {
    const config = loadServerConfig({
      APNS_TEAM_ID: 'YOUR_TEAM_ID',
      APNS_KEY_ID: 'YOUR_KEY_ID',
      APNS_TOPIC: 'com.example.app',
      APNS_PRIVATE_KEY_PATH: '/run/secrets/AuthKey_YOUR_KEY_ID.p8',
      APNS_ENVIRONMENT: 'production',
      HOST: '0.0.0.0',
      PORT: '3000',
      DATABASE_URL: 'postgresql://postgres:secret@db.internal:5432/disaster_alert?schema=public',
      TRUST_PROXY: 'true',
      TEST_PUSH_API_KEY: 'REPLACE_WITH_AT_LEAST_32_RANDOM_CHARACTERS',
      SAFETYDATA_API_KEY: 'SAMPLE_SAFETY_KEY',
      SAFETYDATA_BASE_URL: 'https://www.safetydata.go.kr/V2/api/DSSP-IF-00247',
      SAFETYDATA_SYNC_INTERVAL_MS: '120000',
      SAFETYDATA_TIMEOUT_MS: '8000',
      DIDIMDOL_RECEIVER_ENABLED: 'false',
      DIDIMDOL_CREDENTIALS_FILE: '/run/secrets/credentials.json',
      DIDIMDOL_PERSISTENT_IDS_FILE: '/run/secrets/persistentIds.json',
    });

    assert.deepEqual(config, {
      host: '0.0.0.0',
      port: 3000,
      databaseUrl: 'postgresql://postgres:secret@db.internal:5432/disaster_alert?schema=public',
      trustProxy: true,
      apnsEnvironment: 'production',
      testPushApiKey: 'REPLACE_WITH_AT_LEAST_32_RANDOM_CHARACTERS',
      apns: {
        teamId: 'YOUR_TEAM_ID',
        keyId: 'YOUR_KEY_ID',
        topic: 'com.example.app',
        privateKeyPath: '/run/secrets/AuthKey_YOUR_KEY_ID.p8',
      },
      safetyDataApiKey: 'SAMPLE_SAFETY_KEY',
      safetyDataBaseUrl: 'https://www.safetydata.go.kr/V2/api/DSSP-IF-00247',
      safetyDataSyncIntervalMs: 120000,
      safetyDataTimeoutMs: 8000,
      didimdolReceiverEnabled: false,
      didimdolCredentialsFile: '/run/secrets/credentials.json',
      didimdolPersistentIdsFile: '/run/secrets/persistentIds.json',
      bodyLimitBytes: 8192,
    });
  });

  it('applies sensible defaults when optional variables are omitted', () => {
    const config = loadServerConfig({});
    assert.equal(config.host, '0.0.0.0');
    assert.equal(config.port, 3000);
    assert.equal(
      config.databaseUrl,
      'postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public',
    );
    assert.equal(config.trustProxy, false);
    assert.equal(config.apnsEnvironment, 'production');
    assert.equal(config.testPushApiKey, null);
    assert.equal(config.apns, null);
    assert.equal(config.safetyDataApiKey, null);
    assert.equal(config.safetyDataBaseUrl, 'https://www.safetydata.go.kr/V2/api/DSSP-IF-00247');
    assert.equal(config.safetyDataSyncIntervalMs, 180000);
    assert.equal(config.safetyDataTimeoutMs, 20000);
    assert.equal(config.didimdolReceiverEnabled, true);
    assert.equal(config.didimdolCredentialsFile, null);
    assert.equal(config.didimdolPersistentIdsFile, null);
    assert.equal(config.bodyLimitBytes, 8192);
  });

  it('rejects partial APNs configuration, short TEST_PUSH_API_KEY, invalid DATABASE_URL, and invalid values', () => {
    assert.throws(() => loadServerConfig({ APNS_TEAM_ID: 'TEAM123456' }), ConfigValidationError);
    assert.throws(() => loadServerConfig({}, { requireApns: true }), ConfigValidationError);
    assert.throws(
      () => loadServerConfig({ TEST_PUSH_API_KEY: 'too-short-key' }),
      ConfigValidationError,
    );
    assert.throws(() => loadServerConfig({ APNS_ENVIRONMENT: 'staging' }), ConfigValidationError);
    assert.throws(() => loadServerConfig({ PORT: '70000' }), ConfigValidationError);
    assert.throws(() => loadServerConfig({ TRUST_PROXY: 'maybe' }), ConfigValidationError);
    assert.throws(
      () => loadServerConfig({ DIDIMDOL_RECEIVER_ENABLED: 'invalid' }),
      ConfigValidationError,
    );
    assert.throws(() => loadServerConfig({ DATABASE_URL: 'not-a-url' }), ConfigValidationError);
    assert.throws(
      () => loadServerConfig({ DATABASE_URL: 'file:./dev.sqlite' }),
      ConfigValidationError,
    );
    assert.throws(
      () => loadServerConfig({ DATABASE_URL: 'postgresql://localhost:5432/' }),
      ConfigValidationError,
    );
  });
});
