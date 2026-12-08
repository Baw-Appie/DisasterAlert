import fs from 'node:fs/promises';
import path from 'node:path';
import { formatKstYearMonth } from '../clients/safety-data.client.js';
import { normalizeComparisonText } from './device-validation.service.js';

const DEFAULT_CACHE_TTL_MS = 120_000;
const MIN_FORCE_REFRESH_COOLDOWN_MS = 10_000;
const MAX_HISTORICAL_MONTHS_PER_SEARCH = 6;
const MAX_CACHED_HISTORICAL_MONTHS = 24;
const PROVISIONAL_ALERT_MAX_AGE_MS = 24 * 60 * 60 * 1000;
const PROVISIONAL_MESSAGE_MATCH_WINDOW_MS = 60 * 60 * 1000;

function normalizeMessageForMatching(message) {
  return normalizeComparisonText(message).replace(/\s+/g, '');
}

function sortAlertsNewestFirst(alertsList) {
  return [...alertsList].sort((left, right) => {
    if (right.issuedAtMs !== left.issuedAtMs) {
      return right.issuedAtMs - left.issuedAtMs;
    }
    const leftSn = Number.parseInt(left.id, 10);
    const rightSn = Number.parseInt(right.id, 10);
    if (Number.isFinite(leftSn) && Number.isFinite(rightSn) && rightSn !== leftSn) {
      return rightSn - leftSn;
    }
    return right.id.localeCompare(left.id);
  });
}

export function enumerateYearMonthsBetween(startDateText, endDateText) {
  const [startYear, startMonth] = startDateText.split('-').map((part) => Number.parseInt(part, 10));
  const [endYear, endMonth] = endDateText.split('-').map((part) => Number.parseInt(part, 10));

  const months = [];
  let cursorYear = startYear;
  let cursorMonth = startMonth;

  while (cursorYear < endYear || (cursorYear === endYear && cursorMonth <= endMonth)) {
    months.push(`${cursorYear}${String(cursorMonth).padStart(2, '0')}`);
    cursorMonth += 1;
    if (cursorMonth > 12) {
      cursorMonth = 1;
      cursorYear += 1;
    }
    if (months.length >= 120) {
      break;
    }
  }

  return months;
}

export class AlertsService {
  constructor({
    safetyDataClient,
    parserService,
    regionCatalogService,
    cacheTtlMs = DEFAULT_CACHE_TTL_MS,
    cacheFilePath = null,
    nowProvider = () => new Date(),
    logger = null,
  }) {
    this.safetyDataClient = safetyDataClient;
    this.parserService = parserService;
    this.regionCatalogService = regionCatalogService;
    this.cacheTtlMs = cacheTtlMs;
    this.cacheFilePath = cacheFilePath;
    this.nowProvider = nowProvider;
    this.logger = logger;

    this.cachedAlertsById = new Map();
    this.sortedRecentAlerts = [];
    this.syncedMonths = new Set();
    this.historicalMonthCache = new Map();
    this.lastSyncedAtMs = 0;
    this.lastSyncedAtIso = null;
    this.diskSnapshotLoaded = false;

    this.#inFlightSyncPromise = null;
    this.#syncTimer = null;
  }

  #inFlightSyncPromise;
  #syncTimer;

  startPeriodicSync(intervalMs) {
    this.stopPeriodicSync();
    if (!Number.isInteger(intervalMs) || intervalMs <= 0 || !this.safetyDataClient.isConfigured()) {
      return;
    }

    this.#syncTimer = setInterval(() => {
      this.syncRecentAlerts({ force: true }).catch((syncError) => {
        this.logger?.warn?.(
          { err: syncError },
          'Periodic SafetyData synchronization failed; retaining cached alerts',
        );
      });
    }, intervalMs);

    if (typeof this.#syncTimer.unref === 'function') {
      this.#syncTimer.unref();
    }
  }

  stopPeriodicSync() {
    if (this.#syncTimer) {
      clearInterval(this.#syncTimer);
      this.#syncTimer = null;
    }
  }

  async syncRecentAlerts({ force = false } = {}) {
    await this.#loadDiskSnapshotOnce();

    const nowDate = this.nowProvider();
    const nowMs = nowDate.getTime();
    const cacheAgeMs = nowMs - this.lastSyncedAtMs;

    if (!force && this.sortedRecentAlerts.length > 0 && cacheAgeMs < this.cacheTtlMs) {
      return {
        syncedAt: this.lastSyncedAtIso,
        totalCached: this.sortedRecentAlerts.length,
      };
    }

    if (force && this.sortedRecentAlerts.length > 0 && cacheAgeMs < MIN_FORCE_REFRESH_COOLDOWN_MS) {
      return {
        syncedAt: this.lastSyncedAtIso,
        totalCached: this.sortedRecentAlerts.length,
      };
    }

    if (this.#inFlightSyncPromise) {
      return this.#inFlightSyncPromise;
    }

    this.#inFlightSyncPromise = this.#performRecentSync(nowDate).finally(() => {
      this.#inFlightSyncPromise = null;
    });

    return this.#inFlightSyncPromise;
  }

  // 실시간 푸시 수신 직후처럼 결과를 기다리지 않는 호출부를 위한 강제 동기화입니다.
  requestBackgroundSync() {
    if (!this.safetyDataClient.isConfigured()) {
      return;
    }
    this.syncRecentAlerts({ force: true }).catch((syncError) => {
      this.logger?.warn?.(
        { err: syncError },
        'Background SafetyData synchronization failed; retaining cached alerts',
      );
    });
  }

  /**
   * 실시간 푸시로 받은 재난문자를 임시 알림으로 캐시에 올려, 공공 API 반영 전에도 목록·상세 조회가 되게 합니다.
   * 같은 일련번호의 정식 데이터가 동기화되면 그 데이터로 교체됩니다.
   */
  async registerRealtimeAlert(pushAlert) {
    await this.#loadDiskSnapshotOnce();

    const provisionalAlert = this.parserService.parseRealtimePushAlert({
      ...pushAlert,
      receivedAt: this.nowProvider(),
    });
    if (!provisionalAlert || this.cachedAlertsById.has(provisionalAlert.id)) {
      return false;
    }

    this.cachedAlertsById.set(provisionalAlert.id, provisionalAlert);
    this.sortedRecentAlerts = sortAlertsNewestFirst(this.cachedAlertsById.values());
    return true;
  }

  async listRecentAlerts({
    limit = 100,
    offset = 0,
    region = null,
    regionCode = null,
    categories = null,
    severity = null,
    refresh = false,
  } = {}) {
    await this.syncRecentAlerts({ force: refresh });

    const filteredAlerts = this.#applyFilters(this.sortedRecentAlerts, {
      region,
      regionCode,
      categories,
      severity,
    });

    const pagedAlerts = filteredAlerts
      .slice(offset, offset + limit)
      .map((alertItem) => this.parserService.serializeAlert(alertItem));

    return {
      alerts: pagedAlerts,
      totalCount: filteredAlerts.length,
      limit,
      offset,
      syncedAt: this.lastSyncedAtIso,
    };
  }

  async searchAlerts({
    startDate = null,
    endDate = null,
    region = null,
    regionCode = null,
    categories = null,
    severity = null,
    keyword = null,
    limit = 100,
    offset = 0,
  } = {}) {
    await this.syncRecentAlerts({ force: false });

    const candidateAlerts = await this.#collectAlertsForDateWindow({
      startDate,
      endDate,
    });

    const startBoundMs = startDate ? new Date(`${startDate}T00:00:00+09:00`).getTime() : null;
    const endBoundMs = endDate ? new Date(`${endDate}T23:59:59.999+09:00`).getTime() : null;

    const filteredAlerts = this.#applyFilters(candidateAlerts, {
      startBoundMs,
      endBoundMs,
      region,
      regionCode,
      categories,
      severity,
      keyword,
    });

    const pagedAlerts = filteredAlerts
      .slice(offset, offset + limit)
      .map((alertItem) => this.parserService.serializeAlert(alertItem));

    return {
      alerts: pagedAlerts,
      totalCount: filteredAlerts.length,
      limit,
      offset,
      syncedAt: this.lastSyncedAtIso,
    };
  }

  async getAlertById(alertId) {
    if (this.cachedAlertsById.has(alertId)) {
      return this.parserService.serializeAlert(this.cachedAlertsById.get(alertId));
    }

    await this.syncRecentAlerts({ force: false });
    const matchedAlert = this.cachedAlertsById.get(alertId);
    if (!matchedAlert) {
      return null;
    }

    return this.parserService.serializeAlert(matchedAlert);
  }

  async #performRecentSync(nowDate) {
    const currentYearMonth = formatKstYearMonth(nowDate, 0);
    const previousYearMonth = formatKstYearMonth(nowDate, -1);
    const targetYearMonths = Array.from(new Set([currentYearMonth, previousYearMonth]));

    try {
      const monthRowBatches = await Promise.all(
        targetYearMonths.map((yearMonth) =>
          this.safetyDataClient.fetchLatestRowsForCriteria({ crtDt: yearMonth }),
        ),
      );

      const mergedById = new Map(this.cachedAlertsById);
      const syncedOfficialAlerts = [];
      for (let idx = 0; idx < targetYearMonths.length; idx += 1) {
        const yearMonth = targetYearMonths[idx];
        const parsedForMonth = [];
        for (const rawRow of monthRowBatches[idx]) {
          const parsedAlert = this.parserService.parseSafetyDataRow(rawRow);
          if (parsedAlert) {
            mergedById.set(parsedAlert.id, parsedAlert);
            parsedForMonth.push(parsedAlert);
            syncedOfficialAlerts.push(parsedAlert);
          }
        }
        this.#storeHistoricalMonthSlice(yearMonth, parsedForMonth);
        this.syncedMonths.add(yearMonth);
      }

      const completedDate = this.nowProvider();
      this.#pruneProvisionalAlerts(mergedById, syncedOfficialAlerts, completedDate.getTime());

      this.cachedAlertsById = mergedById;
      this.sortedRecentAlerts = sortAlertsNewestFirst(mergedById.values());
      this.lastSyncedAtMs = completedDate.getTime();
      this.lastSyncedAtIso = completedDate.toISOString();

      await this.#persistDiskSnapshot();

      return {
        syncedAt: this.lastSyncedAtIso,
        totalCached: this.sortedRecentAlerts.length,
      };
    } catch (syncError) {
      if (this.sortedRecentAlerts.length > 0) {
        this.logger?.warn?.(
          { err: syncError },
          'Upstream SafetyData refresh failed; serving stale cached alerts',
        );
        return {
          syncedAt: this.lastSyncedAtIso,
          totalCached: this.sortedRecentAlerts.length,
        };
      }
      throw syncError;
    }
  }

  // 일련번호가 같은 임시 알림은 정식 데이터가 이미 덮어쓴 상태입니다. 여기서는 일련번호가 다르게 반영돼
  // 목록에 중복으로 남을 수 있는 임시 알림(같은 본문의 정식 알림이 있거나 보존 기간이 지난 것)을 정리합니다.
  #pruneProvisionalAlerts(alertsById, officialAlerts, nowMs) {
    for (const cachedAlert of [...alertsById.values()]) {
      if (!cachedAlert.isProvisional) {
        continue;
      }

      const isExpired = nowMs - cachedAlert.issuedAtMs > PROVISIONAL_ALERT_MAX_AGE_MS;
      const hasOfficialCounterpart =
        !isExpired &&
        officialAlerts.some(
          (officialAlert) =>
            Math.abs(officialAlert.issuedAtMs - cachedAlert.issuedAtMs) <=
              PROVISIONAL_MESSAGE_MATCH_WINDOW_MS &&
            normalizeMessageForMatching(officialAlert.message) ===
              normalizeMessageForMatching(cachedAlert.message),
        );

      if (isExpired || hasOfficialCounterpart) {
        alertsById.delete(cachedAlert.id);
      }
    }
  }

  async #collectAlertsForDateWindow({ startDate, endDate }) {
    if (!startDate && !endDate) {
      return this.sortedRecentAlerts;
    }

    const nowDate = this.nowProvider();
    const fallbackEndDate =
      endDate ?? new Date(nowDate.getTime() + 9 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const fallbackStartDate = startDate ?? fallbackEndDate;

    const requestedMonths = enumerateYearMonthsBetween(fallbackStartDate, fallbackEndDate);
    const missingMonths = requestedMonths
      .filter(
        (yearMonth) =>
          !this.syncedMonths.has(yearMonth) && !this.historicalMonthCache.has(yearMonth),
      )
      .slice(-MAX_HISTORICAL_MONTHS_PER_SEARCH);

    if (missingMonths.length > 0 && this.safetyDataClient.isConfigured()) {
      try {
        const historicalBatches = await Promise.all(
          missingMonths.map((yearMonth) =>
            this.safetyDataClient.fetchLatestRowsForCriteria({ crtDt: yearMonth }),
          ),
        );

        for (let idx = 0; idx < missingMonths.length; idx += 1) {
          const yearMonth = missingMonths[idx];
          const parsedSlice = [];
          for (const rawRow of historicalBatches[idx]) {
            const parsedAlert = this.parserService.parseSafetyDataRow(rawRow);
            if (parsedAlert) {
              this.cachedAlertsById.set(parsedAlert.id, parsedAlert);
              parsedSlice.push(parsedAlert);
            }
          }
          this.#storeHistoricalMonthSlice(yearMonth, parsedSlice);
        }
      } catch (historicalError) {
        if (this.cachedAlertsById.size === 0) {
          throw historicalError;
        }
        this.logger?.warn?.(
          { err: historicalError },
          'Historical SafetyData fetch failed; falling back to cached alerts',
        );
      }
    }

    return sortAlertsNewestFirst(this.cachedAlertsById.values());
  }

  #storeHistoricalMonthSlice(yearMonth, parsedAlerts) {
    if (this.historicalMonthCache.has(yearMonth)) {
      this.historicalMonthCache.delete(yearMonth);
    }
    this.historicalMonthCache.set(yearMonth, parsedAlerts);
    while (this.historicalMonthCache.size > MAX_CACHED_HISTORICAL_MONTHS) {
      const oldestKey = this.historicalMonthCache.keys().next().value;
      this.historicalMonthCache.delete(oldestKey);
    }
  }

  #applyFilters(
    sourceAlerts,
    {
      startBoundMs = null,
      endBoundMs = null,
      region = null,
      regionCode = null,
      categories = null,
      severity = null,
      keyword = null,
    } = {},
  ) {
    const normalizedKeyword =
      typeof keyword === 'string' && keyword.trim().length > 0
        ? normalizeComparisonText(keyword.trim())
        : null;
    const categorySet =
      Array.isArray(categories) && categories.length > 0 ? new Set(categories) : null;

    return sourceAlerts.filter((alertItem) => {
      if (startBoundMs !== null && alertItem.issuedAtMs < startBoundMs) {
        return false;
      }
      if (endBoundMs !== null && alertItem.issuedAtMs > endBoundMs) {
        return false;
      }
      if (severity && alertItem.severity !== severity) {
        return false;
      }
      if (categorySet && !categorySet.has(alertItem.category)) {
        return false;
      }
      if (
        (region || regionCode) &&
        !this.regionCatalogService.matchesRegionFilter(alertItem.targetRegions, {
          regionQuery: region,
          regionCode,
        })
      ) {
        return false;
      }
      if (normalizedKeyword && !this.#matchesSearchKeyword(alertItem, normalizedKeyword)) {
        return false;
      }
      return true;
    });
  }

  #matchesSearchKeyword(alertItem, normalizedKeyword) {
    const regionText = alertItem.targetRegions
      .map((target) =>
        [target.provinceName, target.districtName, target.neighborhoodName]
          .filter(Boolean)
          .join(' '),
      )
      .join(' ');

    const combinedSearchable = normalizeComparisonText(
      `${alertItem.message} ${alertItem.senderName} ${alertItem.rawCategoryName} ${regionText}`,
    );
    return combinedSearchable.includes(normalizedKeyword);
  }

  async #loadDiskSnapshotOnce() {
    if (this.diskSnapshotLoaded) {
      return;
    }
    this.diskSnapshotLoaded = true;

    if (!this.cacheFilePath) {
      return;
    }

    try {
      const rawSnapshotText = await fs.readFile(this.cacheFilePath, 'utf8');
      const snapshot = JSON.parse(rawSnapshotText);
      if (!Array.isArray(snapshot?.alerts) || snapshot.alerts.length === 0) {
        return;
      }

      for (const storedAlert of snapshot.alerts) {
        if (storedAlert?.id && typeof storedAlert.issuedAt === 'string') {
          const issuedAtMs = new Date(storedAlert.issuedAt).getTime();
          if (!Number.isNaN(issuedAtMs)) {
            this.cachedAlertsById.set(storedAlert.id, {
              ...storedAlert,
              issuedAtMs,
            });
          }
        }
      }
      this.sortedRecentAlerts = sortAlertsNewestFirst(this.cachedAlertsById.values());
      if (typeof snapshot.syncedAt === 'string') {
        this.lastSyncedAtIso = snapshot.syncedAt;
      }
    } catch {
      // 스냅샷 파일이 없거나 손상된 경우 무시하고 실시간 API 동기화를 진행합니다.
    }
  }

  async #persistDiskSnapshot() {
    if (!this.cacheFilePath || this.sortedRecentAlerts.length === 0) {
      return;
    }

    try {
      await fs.mkdir(path.dirname(this.cacheFilePath), { recursive: true });
      const snapshotPayload = JSON.stringify({
        syncedAt: this.lastSyncedAtIso,
        alerts: this.sortedRecentAlerts
          .slice(0, 1500)
          .map((alertItem) => this.parserService.serializeAlert(alertItem)),
      });
      await fs.writeFile(this.cacheFilePath, snapshotPayload, 'utf8');
    } catch (writeError) {
      this.logger?.warn?.({ err: writeError }, 'Failed to persist alerts disk cache snapshot');
    }
  }
}
