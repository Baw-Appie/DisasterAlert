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

    this.devices.set(registration.token, {
      token: registration.token,
      environment: registration.environment,
      regionCodes: [...registration.regionCodes].sort(),
      alertMode: registration.alertMode,
      soundName: registration.soundName,
      criticalVolume: registration.criticalVolume ?? null,
      keywordFilterMode: registration.keywordFilterMode,
      keywords: registration.keywords.map((entry) => ({
        keyword: entry.keyword,
        normalizedKeyword: entry.normalizedKeyword,
      })),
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
    };
  }
}
