export class InMemoryDeviceRepository {
  constructor() {
    this.devices = new Map();
    this.healthy = true;
  }

  async ping() {
    return this.healthy;
  }

  async upsertDevice(registration) {
    const existing = this.devices.get(registration.token);
    const nowIso = new Date().toISOString();

    const includeSource =
      registration.includeKeywords ??
      (registration.keywordFilterMode === 'allow' ? (registration.keywords ?? []) : []);
    const excludeSource =
      registration.excludeKeywords ??
      (registration.keywordFilterMode === 'block' ? (registration.keywords ?? []) : []);

    const includeKeywords = includeSource.map((entry) => ({
      keyword: entry.keyword,
      normalizedKeyword: entry.normalizedKeyword,
    }));
    const excludeKeywords = excludeSource.map((entry) => ({
      keyword: entry.keyword,
      normalizedKeyword: entry.normalizedKeyword,
    }));

    let keywords = [];
    if (registration.keywordFilterMode === 'allow') {
      keywords = includeKeywords;
    } else if (registration.keywordFilterMode === 'block') {
      keywords = excludeKeywords;
    } else if (registration.keywordFilterMode === 'include_and_exclude') {
      keywords = [...includeKeywords, ...excludeKeywords];
    }

    this.devices.set(registration.token, {
      token: registration.token,
      environment: registration.environment,
      regionCodes: [...registration.regionCodes].sort(),
      alertMode: registration.alertMode,
      soundName: registration.soundName,
      criticalVolume: registration.criticalVolume ?? null,
      isEmergencyOverrideEnabled: Boolean(registration.isEmergencyOverrideEnabled),
      keywordFilterMode: registration.keywordFilterMode,
      keywords,
      includeKeywords,
      excludeKeywords,
      createdAt: existing?.createdAt ?? nowIso,
      updatedAt: nowIso,
    });
  }

  async deleteDeviceByToken(token) {
    return this.devices.delete(token);
  }

  async findDeviceByToken(token) {
    const stored = this.devices.get(token);
    return stored ? this.#cloneDevice(stored) : null;
  }

  async findAllDevices() {
    return Array.from(this.devices.values())
      .sort((first, second) => first.token.localeCompare(second.token))
      .map((stored) => this.#cloneDevice(stored));
  }

  async findEmergencyOverrideDevices() {
    return Array.from(this.devices.values())
      .filter((device) => device.isEmergencyOverrideEnabled)
      .sort((first, second) => first.token.localeCompare(second.token))
      .map((stored) => this.#cloneDevice(stored));
  }

  async findDevicesByRegionCodes(regionCodes) {
    if (!Array.isArray(regionCodes) || regionCodes.length === 0) {
      return [];
    }
    const targetSet = new Set(regionCodes);
    return Array.from(this.devices.values())
      .filter((device) => device.regionCodes.some((code) => targetSet.has(code)))
      .sort((first, second) => first.token.localeCompare(second.token))
      .map((stored) => this.#cloneDevice(stored));
  }

  async findDevicesByRegionPrefixes(prefixes) {
    if (!Array.isArray(prefixes) || prefixes.length === 0) {
      return [];
    }
    const uniquePrefixes = Array.from(new Set(prefixes));
    return Array.from(this.devices.values())
      .filter((device) =>
        device.regionCodes.some((code) => uniquePrefixes.some((prefix) => code.startsWith(prefix))),
      )
      .sort((first, second) => first.token.localeCompare(second.token))
      .map((stored) => this.#cloneDevice(stored));
  }

  #cloneDevice(device) {
    return {
      ...device,
      regionCodes: [...device.regionCodes],
      keywords: device.keywords.map((entry) => ({ ...entry })),
      includeKeywords: device.includeKeywords.map((entry) => ({ ...entry })),
      excludeKeywords: device.excludeKeywords.map((entry) => ({ ...entry })),
    };
  }
}
