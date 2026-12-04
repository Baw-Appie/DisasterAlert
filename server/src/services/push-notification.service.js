import {
  normalizeComparisonText,
  validateBroadcastRegionCodes,
} from './device-validation.service.js';
import { RegionCatalogService } from './region-catalog.service.js';

const URGENT_TITLE_MARKER = '긴급재난'.normalize('NFKC');
const EMERGENCY_TITLE_MARKER = '위급재난'.normalize('NFKC');
const ALL_REGIONS_CODE = '00000';
const DEFAULT_BROADCAST_CONCURRENCY = 32;

let sharedMultiGuCityPrefixes = null;

function getMultiGuCityPrefixes(regionCatalogService = null) {
  if (regionCatalogService) {
    return extractMultiGuCityPrefixes(regionCatalogService);
  }
  if (!sharedMultiGuCityPrefixes) {
    sharedMultiGuCityPrefixes = extractMultiGuCityPrefixes(new RegionCatalogService());
  }
  return sharedMultiGuCityPrefixes;
}

function extractMultiGuCityPrefixes(regionCatalogService) {
  const prefixes = new Set();
  for (const province of regionCatalogService.provincesByName.values()) {
    for (const cityGroup of province.cityGroupsByName.values()) {
      const fiveDigitCode = cityGroup.code.slice(0, 5);
      if (fiveDigitCode.endsWith('0')) {
        prefixes.add(fiveDigitCode.slice(0, 4));
      }
    }
  }
  return prefixes;
}

export function isEmergencyAlertTitle(title) {
  if (typeof title !== 'string') {
    return false;
  }
  return title.normalize('NFKC').includes(EMERGENCY_TITLE_MARKER);
}

export function resolveEffectiveAlertMode(deviceAlertMode, title) {
  if (deviceAlertMode !== 'critical' || typeof title !== 'string') {
    return 'normal';
  }
  const normalizedTitle = title.normalize('NFKC');
  return normalizedTitle.includes(URGENT_TITLE_MARKER) ||
    normalizedTitle.includes(EMERGENCY_TITLE_MARKER)
    ? 'critical'
    : 'normal';
}

function resolveDeviceKeywordBuckets(device) {
  const hasExplicitLists =
    Array.isArray(device.includeKeywords) || Array.isArray(device.excludeKeywords);

  if (hasExplicitLists) {
    return {
      includeKeywords: device.includeKeywords ?? [],
      excludeKeywords: device.excludeKeywords ?? [],
    };
  }

  const legacyKeywords = Array.isArray(device.keywords) ? device.keywords : [];
  if (device.keywordFilterMode === 'allow') {
    return {
      includeKeywords: legacyKeywords,
      excludeKeywords: [],
    };
  }
  if (device.keywordFilterMode === 'block') {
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

function matchesAnyKeyword(keywordEntries, normalizedTitle, normalizedBody) {
  return keywordEntries.some(({ normalizedKeyword }) => {
    return (
      normalizedTitle.includes(normalizedKeyword) || normalizedBody.includes(normalizedKeyword)
    );
  });
}

export function shouldDeliverByKeywordFilter(device, title, body) {
  if (device.keywordFilterMode === 'none') {
    return true;
  }

  const normalizedTitle = normalizeComparisonText(title ?? '');
  const normalizedBody = normalizeComparisonText(body ?? '');
  const { includeKeywords, excludeKeywords } = resolveDeviceKeywordBuckets(device);

  if (device.keywordFilterMode === 'block') {
    return !matchesAnyKeyword(excludeKeywords, normalizedTitle, normalizedBody);
  }

  if (device.keywordFilterMode === 'allow') {
    if (includeKeywords.length === 0) {
      return true;
    }
    return matchesAnyKeyword(includeKeywords, normalizedTitle, normalizedBody);
  }

  if (device.keywordFilterMode === 'include_and_exclude') {
    // 핵심 도메인 정책 (AGENTS.md §2.1): 포함 키워드와 제외 키워드 동시 매칭 시 반드시 포함 키워드 우선
    if (matchesAnyKeyword(includeKeywords, normalizedTitle, normalizedBody)) {
      return true;
    }
    if (matchesAnyKeyword(excludeKeywords, normalizedTitle, normalizedBody)) {
      return false;
    }
    return true;
  }

  return true;
}

export function regionsOverlap(
  targetCode,
  subscribedCode,
  multiGuCityPrefixes = getMultiGuCityPrefixes(),
) {
  if (targetCode === ALL_REGIONS_CODE || subscribedCode === ALL_REGIONS_CODE) {
    return true;
  }
  if (targetCode === subscribedCode) {
    return true;
  }

  const targetProvincePrefix = targetCode.slice(0, 2);
  const subscribedProvincePrefix = subscribedCode.slice(0, 2);
  if (targetProvincePrefix !== subscribedProvincePrefix) {
    return false;
  }

  if (targetCode.endsWith('000') || subscribedCode.endsWith('000')) {
    return true;
  }

  // 일반구 상위 시 매칭 (예: 경기도 수원시 41110 ↔ 수원시 영통구 41117)
  const targetCityPrefix = targetCode.slice(0, 4);
  const subscribedCityPrefix = subscribedCode.slice(0, 4);
  if (targetCityPrefix === subscribedCityPrefix && multiGuCityPrefixes.has(targetCityPrefix)) {
    return targetCode.endsWith('0') || subscribedCode.endsWith('0');
  }

  return false;
}

export function buildApnsNotificationPayload({ device, title, body, customPayload = null }) {
  const effectiveAlertMode = resolveEffectiveAlertMode(device.alertMode, title);
  const alertObject = {};
  if (typeof title === 'string' && title.length > 0) {
    alertObject.title = title;
  }
  if (typeof body === 'string' && body.length > 0) {
    alertObject.body = body;
  }

  const apsPayload =
    effectiveAlertMode === 'critical'
      ? {
          alert: alertObject,
          sound: {
            critical: 1,
            name: device.soundName,
            volume: device.criticalVolume ?? 1,
          },
          'interruption-level': 'critical',
        }
      : {
          alert: alertObject,
          sound: device.soundName,
        };

  const payload =
    customPayload && typeof customPayload === 'object'
      ? {
          ...customPayload,
          aps: apsPayload,
        }
      : {
          aps: apsPayload,
        };

  return {
    effectiveAlertMode,
    payload,
  };
}

export class PushNotificationService {
  constructor({ deviceRepository, apnsClient, regionCatalogService = null }) {
    this.deviceRepository = deviceRepository;
    this.apnsClient = apnsClient;
    this.multiGuCityPrefixes = getMultiGuCityPrefixes(regionCatalogService);
  }

  async sendTestNotification({ token, title, body }) {
    const device = await this.deviceRepository.findDeviceByToken(token);
    if (!device) {
      return {
        outcome: 'not_found',
      };
    }

    const { effectiveAlertMode, payload } = buildApnsNotificationPayload({
      device,
      title,
      body,
    });

    const deliveryResult = await this.apnsClient.sendNotification({
      token: device.token,
      environment: device.environment,
      payload,
    });

    if (deliveryResult.ok) {
      return {
        outcome: 'sent',
        environment: device.environment,
        alertMode: effectiveAlertMode,
      };
    }

    if (deliveryResult.isInvalidToken) {
      await this.deviceRepository.deleteDeviceByToken(device.token);
      return {
        outcome: 'invalid_token',
        reason: deliveryResult.reason,
      };
    }

    return {
      outcome: 'apns_failed',
      statusCode: deliveryResult.statusCode,
      reason: deliveryResult.reason,
    };
  }

  async broadcastAlert({
    title,
    body,
    regionCodes,
    customPayload = null,
    expirationEpochSeconds = null,
    concurrency = DEFAULT_BROADCAST_CONCURRENCY,
  }) {
    const validatedTargetRegions = validateBroadcastRegionCodes(regionCodes);
    const isEmergencyAlert = isEmergencyAlertTitle(title);

    const candidateDevices = await this.#findCandidateDevices(
      validatedTargetRegions,
      isEmergencyAlert,
    );

    const eligibleDevices = [];
    let filteredOutCount = 0;
    let emergencyOverrideCount = 0;

    for (const device of candidateDevices) {
      // 핵심 도메인 정책 (AGENTS.md §2.2): 위급재난 예외 옵션 On 기기는 지역·키워드 필터와 무관하게 전달
      if (isEmergencyAlert && device.isEmergencyOverrideEnabled) {
        eligibleDevices.push(device);
        emergencyOverrideCount += 1;
        continue;
      }

      if (shouldDeliverByKeywordFilter(device, title, body)) {
        eligibleDevices.push(device);
      } else {
        filteredOutCount += 1;
      }
    }

    let sentCount = 0;
    let normalCount = 0;
    let criticalCount = 0;
    let invalidTokenRemovedCount = 0;
    let failedCount = 0;
    const failureReasons = {};

    const workerCount = Math.max(1, Math.min(concurrency, eligibleDevices.length || 1));
    let nextIndex = 0;

    const runWorker = async () => {
      while (nextIndex < eligibleDevices.length) {
        const currentIndex = nextIndex;
        nextIndex += 1;
        const device = eligibleDevices[currentIndex];

        const { effectiveAlertMode, payload } = buildApnsNotificationPayload({
          device,
          title,
          body,
          customPayload,
        });

        if (effectiveAlertMode === 'critical') {
          criticalCount += 1;
        } else {
          normalCount += 1;
        }

        const deliveryResult = await this.apnsClient.sendNotification({
          token: device.token,
          environment: device.environment,
          payload,
          expirationEpochSeconds,
        });

        if (deliveryResult.ok) {
          sentCount += 1;
        } else {
          const reasonKey = deliveryResult.reason || 'ApnsError';
          failureReasons[reasonKey] = (failureReasons[reasonKey] || 0) + 1;

          if (deliveryResult.isInvalidToken) {
            await this.deviceRepository.deleteDeviceByToken(device.token);
            invalidTokenRemovedCount += 1;
          } else {
            failedCount += 1;
          }
        }
      }
    };

    if (eligibleDevices.length > 0) {
      await Promise.all(Array.from({ length: workerCount }, () => runWorker()));
    }

    return {
      matchedCount: candidateDevices.length,
      filteredOutCount,
      emergencyOverrideCount,
      sentCount,
      normalCount,
      criticalCount,
      invalidTokenRemovedCount,
      failedCount,
      failureReasons,
    };
  }

  async #findCandidateDevices(targetRegionCodes, isEmergencyAlert) {
    const regionMatchedDevices = await this.#findRegionMatchedDevices(targetRegionCodes);
    if (
      !isEmergencyAlert ||
      typeof this.deviceRepository.findEmergencyOverrideDevices !== 'function'
    ) {
      return regionMatchedDevices;
    }

    const overrideDevices = await this.deviceRepository.findEmergencyOverrideDevices();
    if (overrideDevices.length === 0) {
      return regionMatchedDevices;
    }

    const mergedByToken = new Map();
    for (const device of regionMatchedDevices) {
      mergedByToken.set(device.token, device);
    }
    for (const overrideDevice of overrideDevices) {
      if (!mergedByToken.has(overrideDevice.token)) {
        mergedByToken.set(overrideDevice.token, overrideDevice);
      }
    }

    return Array.from(mergedByToken.values()).sort((first, second) =>
      first.token.localeCompare(second.token),
    );
  }

  async #findRegionMatchedDevices(targetRegionCodes) {
    if (targetRegionCodes.includes(ALL_REGIONS_CODE)) {
      return this.deviceRepository.findAllDevices();
    }

    const directLookupCodes = new Set([ALL_REGIONS_CODE]);
    const prefixLookupSet = new Set();

    for (const targetCode of targetRegionCodes) {
      directLookupCodes.add(targetCode);
      directLookupCodes.add(`${targetCode.slice(0, 2)}000`);

      if (targetCode.endsWith('000')) {
        prefixLookupSet.add(targetCode.slice(0, 2));
      }

      const cityPrefix = targetCode.slice(0, 4);
      if (this.multiGuCityPrefixes.has(cityPrefix)) {
        if (targetCode.endsWith('0')) {
          prefixLookupSet.add(cityPrefix);
        } else {
          directLookupCodes.add(`${cityPrefix}0`);
        }
      }
    }

    const matchedDevicesByToken = new Map();
    const directDevices = await this.deviceRepository.findDevicesByRegionCodes(
      Array.from(directLookupCodes),
    );
    for (const device of directDevices) {
      matchedDevicesByToken.set(device.token, device);
    }

    if (prefixLookupSet.size > 0) {
      const prefixDevices = await this.deviceRepository.findDevicesByRegionPrefixes(
        Array.from(prefixLookupSet),
      );
      for (const device of prefixDevices) {
        if (!matchedDevicesByToken.has(device.token)) {
          matchedDevicesByToken.set(device.token, device);
        }
      }
    }

    return Array.from(matchedDevicesByToken.values()).filter((device) =>
      device.regionCodes.some((subscribedCode) =>
        targetRegionCodes.some((targetCode) =>
          regionsOverlap(targetCode, subscribedCode, this.multiGuCityPrefixes),
        ),
      ),
    );
  }
}
