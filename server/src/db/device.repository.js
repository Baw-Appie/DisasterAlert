const DEVICE_INCLUDE = {
  regions: {
    orderBy: { regionCode: 'asc' },
  },
  keywords: {
    orderBy: [{ kind: 'asc' }, { position: 'asc' }],
  },
};

function resolveRegistrationKeywordLists(registration) {
  if (Array.isArray(registration.includeKeywords) || Array.isArray(registration.excludeKeywords)) {
    return {
      includeKeywords: registration.includeKeywords ?? [],
      excludeKeywords: registration.excludeKeywords ?? [],
    };
  }

  const legacyKeywords = Array.isArray(registration.keywords) ? registration.keywords : [];
  if (registration.keywordFilterMode === 'allow') {
    return {
      includeKeywords: legacyKeywords,
      excludeKeywords: [],
    };
  }
  if (registration.keywordFilterMode === 'block') {
    return {
      includeKeywords: [],
      excludeKeywords: legacyKeywords,
    };
  }
  return {
    includeKeywords: [],
    excludeKeywords: [],
  };
}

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

    const { includeKeywords, excludeKeywords } = resolveRegistrationKeywordLists(registration);
    const keywordCreates = [
      ...includeKeywords.map((keywordEntry, position) => ({
        kind: 'include',
        keyword: keywordEntry.keyword,
        normalizedKeyword: keywordEntry.normalizedKeyword,
        position,
      })),
      ...excludeKeywords.map((keywordEntry, position) => ({
        kind: 'exclude',
        keyword: keywordEntry.keyword,
        normalizedKeyword: keywordEntry.normalizedKeyword,
        position,
      })),
    ];

    const isEmergencyOverrideEnabled = Boolean(registration.isEmergencyOverrideEnabled);

    await this.prisma.device.upsert({
      where: { token: registration.token },
      create: {
        token: registration.token,
        environment: registration.environment,
        alertMode: registration.alertMode,
        soundName: registration.soundName,
        criticalVolume: registration.criticalVolume,
        keywordFilterMode: registration.keywordFilterMode,
        isEmergencyOverrideEnabled,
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
        isEmergencyOverrideEnabled,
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

  async findEmergencyOverrideDevices() {
    const deviceRecords = await this.prisma.device.findMany({
      where: {
        isEmergencyOverrideEnabled: true,
      },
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
    const includeKeywords = [];
    const excludeKeywords = [];

    for (const keywordEntry of deviceRecord.keywords ?? []) {
      const resolvedKind =
        keywordEntry.kind ?? (deviceRecord.keywordFilterMode === 'allow' ? 'include' : 'exclude');
      const simplified = {
        keyword: keywordEntry.keyword,
        normalizedKeyword: keywordEntry.normalizedKeyword,
      };
      if (resolvedKind === 'include') {
        includeKeywords.push(simplified);
      } else {
        excludeKeywords.push(simplified);
      }
    }

    let keywords = [];
    if (deviceRecord.keywordFilterMode === 'allow') {
      keywords = includeKeywords;
    } else if (deviceRecord.keywordFilterMode === 'block') {
      keywords = excludeKeywords;
    } else if (deviceRecord.keywordFilterMode === 'include_and_exclude') {
      keywords = [...includeKeywords, ...excludeKeywords];
    }

    return {
      token: deviceRecord.token,
      environment: deviceRecord.environment,
      regionCodes: deviceRecord.regions.map((region) => region.regionCode),
      alertMode: deviceRecord.alertMode,
      soundName: deviceRecord.soundName,
      criticalVolume: deviceRecord.criticalVolume ?? null,
      isEmergencyOverrideEnabled: Boolean(deviceRecord.isEmergencyOverrideEnabled),
      keywordFilterMode: deviceRecord.keywordFilterMode,
      keywords,
      includeKeywords,
      excludeKeywords,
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
