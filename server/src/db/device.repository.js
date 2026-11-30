const DEVICE_INCLUDE = {
  regions: {
    orderBy: { regionCode: 'asc' },
  },
  keywords: {
    orderBy: { position: 'asc' },
  },
};

export class DeviceRepository {
  constructor(prismaClient) {
    this.prisma = prismaClient;
  }

  async ping() {
    try {
      const rows = await this.prisma.$queryRaw`SELECT 1 AS ok`;
      return Array.isArray(rows) && Number(rows[0]?.ok) === 1;
    } catch {
      return false;
    }
  }

  async upsertDevice(registration) {
    const regionCreates = registration.regionCodes.map((regionCode) => ({
      regionCode,
    }));
    const keywordCreates = registration.keywords.map((keywordEntry, position) => ({
      keyword: keywordEntry.keyword,
      normalizedKeyword: keywordEntry.normalizedKeyword,
      position,
    }));

    await this.prisma.device.upsert({
      where: { token: registration.token },
      create: {
        token: registration.token,
        environment: registration.environment,
        alertMode: registration.alertMode,
        soundName: registration.soundName,
        criticalVolume: registration.criticalVolume,
        keywordFilterMode: registration.keywordFilterMode,
        regions: {
          create: regionCreates,
        },
        keywords: {
          create: keywordCreates,
        },
      },
      update: {
        environment: registration.environment,
        alertMode: registration.alertMode,
        soundName: registration.soundName,
        criticalVolume: registration.criticalVolume,
        keywordFilterMode: registration.keywordFilterMode,
        regions: {
          deleteMany: {},
          create: regionCreates,
        },
        keywords: {
          deleteMany: {},
          create: keywordCreates,
        },
      },
    });
  }

  async deleteDeviceByToken(token) {
    const deletionResult = await this.prisma.device.deleteMany({
      where: { token },
    });
    return deletionResult.count > 0;
  }

  async findDeviceByToken(token) {
    const deviceRecord = await this.prisma.device.findUnique({
      where: { token },
      include: DEVICE_INCLUDE,
    });
    if (!deviceRecord) {
      return null;
    }
    return this.#hydrateDevice(deviceRecord);
  }

  async findAllDevices() {
    const deviceRecords = await this.prisma.device.findMany({
      include: DEVICE_INCLUDE,
      orderBy: { token: 'asc' },
    });
    return deviceRecords.map((record) => this.#hydrateDevice(record));
  }

  async findDevicesByRegionCodes(regionCodes) {
    if (!Array.isArray(regionCodes) || regionCodes.length === 0) {
      return [];
    }

    const uniqueCodes = Array.from(new Set(regionCodes));
    const deviceRecords = await this.prisma.device.findMany({
      where: {
        regions: {
          some: {
            regionCode: {
              in: uniqueCodes,
            },
          },
        },
      },
      include: DEVICE_INCLUDE,
      orderBy: { token: 'asc' },
    });

    return deviceRecords.map((record) => this.#hydrateDevice(record));
  }

  async findDevicesByRegionPrefixes(prefixes) {
    if (!Array.isArray(prefixes) || prefixes.length === 0) {
      return [];
    }

    const uniquePrefixes = Array.from(new Set(prefixes));
    const deviceRecords = await this.prisma.device.findMany({
      where: {
        regions: {
          some: {
            OR: uniquePrefixes.map((prefix) => ({
              regionCode: {
                startsWith: prefix,
              },
            })),
          },
        },
      },
      include: DEVICE_INCLUDE,
      orderBy: { token: 'asc' },
    });

    return deviceRecords.map((record) => this.#hydrateDevice(record));
  }

  #hydrateDevice(deviceRecord) {
    return {
      token: deviceRecord.token,
      environment: deviceRecord.environment,
      regionCodes: deviceRecord.regions.map((region) => region.regionCode),
      alertMode: deviceRecord.alertMode,
      soundName: deviceRecord.soundName,
      criticalVolume: deviceRecord.criticalVolume ?? null,
      keywordFilterMode: deviceRecord.keywordFilterMode,
      keywords: deviceRecord.keywords.map((keywordEntry) => ({
        keyword: keywordEntry.keyword,
        normalizedKeyword: keywordEntry.normalizedKeyword,
      })),
      createdAt:
        deviceRecord.createdAt instanceof Date
          ? deviceRecord.createdAt.toISOString()
          : deviceRecord.createdAt,
      updatedAt:
        deviceRecord.updatedAt instanceof Date
          ? deviceRecord.updatedAt.toISOString()
          : deviceRecord.updatedAt,
    };
  }
}
