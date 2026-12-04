import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { DeviceRepository } from '../src/db/device.repository.js';
import { FcmReceiverRepository } from '../src/db/fcm-receiver.repository.js';
import { createPrismaConnection } from '../src/db/prisma.connection.js';

const TOKEN_A = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const TOKEN_B = 'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

describe('DeviceRepository and FcmReceiverRepository (Prisma 7 adapter contract)', () => {
  it('delegates CRUD, emergency override queries, region queries, and prefix queries to PrismaClient', async () => {
    const calls = [];
    const createdAt = new Date('2026-11-30T00:00:00.000Z');
    const updatedAt = new Date('2026-11-30T01:00:00.000Z');
    const sampleRecord = {
      token: TOKEN_A,
      environment: 'sandbox',
      alertMode: 'critical',
      soundName: 'warning.caf',
      criticalVolume: 0.75,
      isEmergencyOverrideEnabled: true,
      keywordFilterMode: 'include_and_exclude',
      createdAt,
      updatedAt,
      regions: [{ regionCode: '11500' }, { regionCode: '11680' }],
      keywords: [
        { kind: 'include', keyword: '호우', normalizedKeyword: '호우', position: 0 },
        { kind: 'exclude', keyword: '훈련', normalizedKeyword: '훈련', position: 0 },
        { kind: 'exclude', keyword: '테스트', normalizedKeyword: '테스트', position: 1 },
      ],
    };

    const fakePrisma = {
      async $queryRaw() {
        calls.push(['$queryRaw']);
        return [{ ok: 1 }];
      },
      device: {
        async upsert(args) {
          calls.push(['upsert', args]);
          return sampleRecord;
        },
        async deleteMany(args) {
          calls.push(['deleteMany', args]);
          return { count: 1 };
        },
        async findUnique(args) {
          calls.push(['findUnique', args]);
          return args.where.token === TOKEN_A ? sampleRecord : null;
        },
        async findMany(args) {
          calls.push(['findMany', args]);
          return [sampleRecord];
        },
      },
    };

    const repository = new DeviceRepository(fakePrisma);

    assert.equal(await repository.ping(), true);

    await repository.upsertDevice({
      token: TOKEN_A,
      environment: 'sandbox',
      regionCodes: ['11500', '11680'],
      alertMode: 'critical',
      soundName: 'warning.caf',
      criticalVolume: 0.75,
      isEmergencyOverrideEnabled: true,
      keywordFilterMode: 'include_and_exclude',
      includeKeywords: [{ keyword: '호우', normalizedKeyword: '호우' }],
      excludeKeywords: [
        { keyword: '훈련', normalizedKeyword: '훈련' },
        { keyword: '테스트', normalizedKeyword: '테스트' },
      ],
    });

    const upsertCall = calls.find(([name]) => name === 'upsert');
    assert.equal(upsertCall[1].where.token, TOKEN_A);
    assert.equal(upsertCall[1].create.isEmergencyOverrideEnabled, true);
    assert.deepEqual(upsertCall[1].create.regions.create, [
      { regionCode: '11500' },
      { regionCode: '11680' },
    ]);
    assert.deepEqual(upsertCall[1].update.keywords.create, [
      { kind: 'include', keyword: '호우', normalizedKeyword: '호우', position: 0 },
      { kind: 'exclude', keyword: '훈련', normalizedKeyword: '훈련', position: 0 },
      { kind: 'exclude', keyword: '테스트', normalizedKeyword: '테스트', position: 1 },
    ]);

    const found = await repository.findDeviceByToken(TOKEN_A);
    assert.deepEqual(found, {
      token: TOKEN_A,
      environment: 'sandbox',
      regionCodes: ['11500', '11680'],
      alertMode: 'critical',
      soundName: 'warning.caf',
      criticalVolume: 0.75,
      isEmergencyOverrideEnabled: true,
      keywordFilterMode: 'include_and_exclude',
      keywords: [
        { keyword: '호우', normalizedKeyword: '호우' },
        { keyword: '훈련', normalizedKeyword: '훈련' },
        { keyword: '테스트', normalizedKeyword: '테스트' },
      ],
      includeKeywords: [{ keyword: '호우', normalizedKeyword: '호우' }],
      excludeKeywords: [
        { keyword: '훈련', normalizedKeyword: '훈련' },
        { keyword: '테스트', normalizedKeyword: '테스트' },
      ],
      createdAt: '2026-11-30T00:00:00.000Z',
      updatedAt: '2026-11-30T01:00:00.000Z',
    });

    assert.equal(await repository.findDeviceByToken(TOKEN_B), null);
    assert.equal(await repository.deleteDeviceByToken(TOKEN_A), true);
    assert.equal((await repository.findAllDevices()).length, 1);
    assert.equal((await repository.findEmergencyOverrideDevices()).length, 1);
    assert.equal((await repository.findDevicesByRegionCodes(['11500', '11500'])).length, 1);
    assert.deepEqual(await repository.findDevicesByRegionCodes([]), []);
    assert.equal((await repository.findDevicesByRegionPrefixes(['11', '11'])).length, 1);
    assert.deepEqual(await repository.findDevicesByRegionPrefixes([]), []);
  });

  it('persists singleton FCM credentials and deduplicates processed persistentIds via PrismaClient', async () => {
    let storedCredentialRow = null;
    const processedRows = new Map();

    const fakePrisma = {
      fcmReceiverCredential: {
        async findUnique() {
          return storedCredentialRow;
        },
        async upsert(args) {
          storedCredentialRow = {
            id: args.where.id,
            fcmToken: args.create.fcmToken,
            credentialsJson: args.create.credentialsJson,
          };
          return storedCredentialRow;
        },
      },
      fcmProcessedMessage: {
        async createMany(args) {
          let inserted = 0;
          for (const entry of args['data']) {
            if (!processedRows.has(entry.persistentId)) {
              processedRows.set(entry.persistentId, {
                persistentId: entry.persistentId,
                fcmMessageId: entry.fcmMessageId,
              });
              inserted += 1;
            }
          }
          return { count: inserted };
        },
        async findMany(args) {
          const allEntries = Array.from(processedRows.values()).reverse();
          const skipped = typeof args.skip === 'number' ? allEntries.slice(args.skip) : allEntries;
          return typeof args.take === 'number' ? skipped.slice(0, args.take) : skipped;
        },
        async deleteMany(args) {
          let deleted = 0;
          for (const idToDelete of args.where.persistentId.in) {
            if (processedRows.delete(idToDelete)) {
              deleted += 1;
            }
          }
          return { count: deleted };
        },
      },
    };

    const fcmRepository = new FcmReceiverRepository(fakePrisma);
    assert.equal(await fcmRepository.getCredentials(), null);

    const sampleCredentials = {
      keys: { privateKey: 'priv-key', authSecret: 'auth-secret' },
      gcm: { androidId: '12345', securityToken: '67890' },
      fcm: { token: 'fcm-singleton-token' },
    };

    await fcmRepository.saveCredentials(sampleCredentials);
    assert.deepEqual(await fcmRepository.getCredentials(), sampleCredentials);

    assert.equal(
      await fcmRepository.recordProcessedMessage({
        persistentId: 'pid-1',
        fcmMessageId: 'msg-1',
      }),
      true,
    );
    assert.equal(
      await fcmRepository.recordProcessedMessage({
        persistentId: 'pid-1',
        fcmMessageId: 'msg-1',
      }),
      false,
    );
    assert.equal(await fcmRepository.seedPersistentIds(['pid-1', 'pid-2', 'pid-3']), 2);
    assert.deepEqual(await fcmRepository.listRecentPersistentIds(10), ['pid-3', 'pid-2', 'pid-1']);
    assert.equal(await fcmRepository.pruneOldProcessedMessages(2), 1);
    assert.deepEqual(await fcmRepository.listRecentPersistentIds(10), ['pid-3', 'pid-2']);
  });

  it('returns false from ping when database query throws', async () => {
    const failingPrisma = {
      async $queryRaw() {
        throw new Error('Connection refused');
      },
    };
    const repository = new DeviceRepository(failingPrisma);
    assert.equal(await repository.ping(), false);
  });

  it(
    'executes real PostgreSQL queries via Prisma 7 when TEST_DATABASE_URL is configured',
    { skip: !process.env.TEST_DATABASE_URL },
    async () => {
      const connection = createPrismaConnection(process.env.TEST_DATABASE_URL);
      const repository = new DeviceRepository(connection.prisma);
      const fcmRepository = new FcmReceiverRepository(connection.prisma);

      try {
        assert.equal(await repository.ping(), true);

        await repository.deleteDeviceByToken(TOKEN_A);
        await repository.upsertDevice({
          token: TOKEN_A,
          environment: 'sandbox',
          regionCodes: ['11680', '11500'],
          alertMode: 'critical',
          soundName: 'warning.caf',
          criticalVolume: 0.9,
          isEmergencyOverrideEnabled: true,
          keywordFilterMode: 'include_and_exclude',
          includeKeywords: [{ keyword: '침수', normalizedKeyword: '침수' }],
          excludeKeywords: [
            { keyword: '훈련', normalizedKeyword: '훈련' },
            { keyword: '테스트', normalizedKeyword: '테스트' },
          ],
        });

        const stored = await repository.findDeviceByToken(TOKEN_A);
        assert.equal(stored.token, TOKEN_A);
        assert.equal(stored.isEmergencyOverrideEnabled, true);
        assert.deepEqual(stored.regionCodes, ['11500', '11680']);
        assert.deepEqual(stored.includeKeywords, [{ keyword: '침수', normalizedKeyword: '침수' }]);
        assert.deepEqual(stored.excludeKeywords, [
          { keyword: '훈련', normalizedKeyword: '훈련' },
          { keyword: '테스트', normalizedKeyword: '테스트' },
        ]);

        const emergencyDevices = await repository.findEmergencyOverrideDevices();
        assert.ok(emergencyDevices.some((device) => device.token === TOKEN_A));

        const byCode = await repository.findDevicesByRegionCodes(['11500']);
        assert.ok(byCode.some((device) => device.token === TOKEN_A));

        const byPrefix = await repository.findDevicesByRegionPrefixes(['11']);
        assert.ok(byPrefix.some((device) => device.token === TOKEN_A));

        const testPid = `test-pid-${Date.now()}`;
        assert.equal(
          await fcmRepository.recordProcessedMessage({
            persistentId: testPid,
            fcmMessageId: 'fcm-pg-test',
          }),
          true,
        );
        assert.equal(
          await fcmRepository.recordProcessedMessage({
            persistentId: testPid,
            fcmMessageId: 'fcm-pg-test',
          }),
          false,
        );

        assert.equal(await repository.deleteDeviceByToken(TOKEN_A), true);
        assert.equal(await repository.deleteDeviceByToken(TOKEN_A), false);
      } finally {
        await repository.deleteDeviceByToken(TOKEN_A);
        await connection.prisma.fcmProcessedMessage.deleteMany({
          where: { fcmMessageId: 'fcm-pg-test' },
        });
        await connection.close();
      }
    },
  );
});
