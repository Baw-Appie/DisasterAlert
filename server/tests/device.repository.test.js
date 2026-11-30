import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { DeviceRepository } from '../src/db/device.repository.js';
import { createPrismaConnection } from '../src/db/prisma.connection.js';

const TOKEN_A = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const TOKEN_B = 'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

describe('DeviceRepository (Prisma 7 adapter contract)', () => {
  it('delegates CRUD, region queries, prefix queries, and ping to PrismaClient', async () => {
    const calls = [];
    const createdAt = new Date('2026-11-30T00:00:00.000Z');
    const updatedAt = new Date('2026-11-30T01:00:00.000Z');
    const sampleRecord = {
      token: TOKEN_A,
      environment: 'sandbox',
      alertMode: 'critical',
      soundName: 'warning.caf',
      criticalVolume: 0.75,
      keywordFilterMode: 'block',
      createdAt,
      updatedAt,
      regions: [{ regionCode: '11500' }, { regionCode: '11680' }],
      keywords: [
        { keyword: '훈련', normalizedKeyword: '훈련', position: 0 },
        { keyword: '테스트', normalizedKeyword: '테스트', position: 1 },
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
      keywordFilterMode: 'block',
      keywords: [
        { keyword: '훈련', normalizedKeyword: '훈련' },
        { keyword: '테스트', normalizedKeyword: '테스트' },
      ],
    });

    const upsertCall = calls.find(([name]) => name === 'upsert');
    assert.equal(upsertCall[1].where.token, TOKEN_A);
    assert.deepEqual(upsertCall[1].create.regions.create, [
      { regionCode: '11500' },
      { regionCode: '11680' },
    ]);
    assert.deepEqual(upsertCall[1].update.keywords.create, [
      { keyword: '훈련', normalizedKeyword: '훈련', position: 0 },
      { keyword: '테스트', normalizedKeyword: '테스트', position: 1 },
    ]);

    const found = await repository.findDeviceByToken(TOKEN_A);
    assert.deepEqual(found, {
      token: TOKEN_A,
      environment: 'sandbox',
      regionCodes: ['11500', '11680'],
      alertMode: 'critical',
      soundName: 'warning.caf',
      criticalVolume: 0.75,
      keywordFilterMode: 'block',
      keywords: [
        { keyword: '훈련', normalizedKeyword: '훈련' },
        { keyword: '테스트', normalizedKeyword: '테스트' },
      ],
      createdAt: '2026-11-30T00:00:00.000Z',
      updatedAt: '2026-11-30T01:00:00.000Z',
    });

    assert.equal(await repository.findDeviceByToken(TOKEN_B), null);
    assert.equal(await repository.deleteDeviceByToken(TOKEN_A), true);
    assert.equal((await repository.findAllDevices()).length, 1);
    assert.equal((await repository.findDevicesByRegionCodes(['11500', '11500'])).length, 1);
    assert.deepEqual(await repository.findDevicesByRegionCodes([]), []);
    assert.equal((await repository.findDevicesByRegionPrefixes(['11', '11'])).length, 1);
    assert.deepEqual(await repository.findDevicesByRegionPrefixes([]), []);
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
          keywordFilterMode: 'block',
          keywords: [
            { keyword: '훈련', normalizedKeyword: '훈련' },
            { keyword: '테스트', normalizedKeyword: '테스트' },
          ],
        });

        const stored = await repository.findDeviceByToken(TOKEN_A);
        assert.equal(stored.token, TOKEN_A);
        assert.deepEqual(stored.regionCodes, ['11500', '11680']);
        assert.deepEqual(stored.keywords, [
          { keyword: '훈련', normalizedKeyword: '훈련' },
          { keyword: '테스트', normalizedKeyword: '테스트' },
        ]);

        const byCode = await repository.findDevicesByRegionCodes(['11500']);
        assert.ok(byCode.some((device) => device.token === TOKEN_A));

        const byPrefix = await repository.findDevicesByRegionPrefixes(['11']);
        assert.ok(byPrefix.some((device) => device.token === TOKEN_A));

        assert.equal(await repository.deleteDeviceByToken(TOKEN_A), true);
        assert.equal(await repository.deleteDeviceByToken(TOKEN_A), false);
      } finally {
        await repository.deleteDeviceByToken(TOKEN_A);
        await connection.close();
      }
    },
  );
});
