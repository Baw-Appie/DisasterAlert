import fs from 'node:fs/promises';
import { isPushCredentials } from '../clients/safekorea-fcm.client.js';
import { DEFAULT_MAX_PERSISTENT_IDS } from '../db/fcm-receiver.repository.js';
import { parseIncomingRegionCodes } from './device-validation.service.js';

const APNS_METADATA_KEYS = Object.freeze([
  'dsstrSeId',
  'type',
  'dsstrSeNm',
  'smsTrsmSn',
  'bAddrCd',
]);
const DEFAULT_APNS_EXPIRATION_SECONDS = 3_600;
const PRUNE_INTERVAL_MESSAGES = 100;
const DEFAULT_RECONNECT_DELAYS_MS = Object.freeze([2_000, 5_000, 15_000, 30_000]);

export function extractDidimdolNotificationDetails(fcmNotification) {
  const rawPayloadFields = fcmNotification?.['data'];
  const fcmMessageId =
    typeof fcmNotification?.fcmMessageId === 'string' &&
    fcmNotification.fcmMessageId.trim().length > 0
      ? fcmNotification.fcmMessageId.trim()
      : null;

  if (
    !rawPayloadFields ||
    typeof rawPayloadFields !== 'object' ||
    Array.isArray(rawPayloadFields)
  ) {
    return {
      hasPayloadObject: false,
      fcmMessageId,
      title: '',
      body: '',
      regionCodes: [],
      customPayload: null,
    };
  }

  const title = typeof rawPayloadFields.title === 'string' ? rawPayloadFields.title : '';
  const body = typeof rawPayloadFields.body === 'string' ? rawPayloadFields.body : '';
  const regionCodes = parseIncomingRegionCodes(rawPayloadFields.bAddrCd);

  const metadata = {};
  for (const metadataKey of APNS_METADATA_KEYS) {
    const fieldValue = rawPayloadFields[metadataKey];
    if (
      typeof fieldValue === 'string' ||
      typeof fieldValue === 'number' ||
      typeof fieldValue === 'boolean'
    ) {
      metadata[metadataKey] = fieldValue;
    }
  }
  if (fcmMessageId) {
    metadata.fcmMessageId = fcmMessageId;
  }

  return {
    hasPayloadObject: true,
    fcmMessageId,
    title,
    body,
    regionCodes,
    customPayload: {
      ['data']: metadata,
    },
  };
}

export class DidimdolPushReceiverService {
  #status = 'idle';
  #stopping = false;
  #fcmClient = null;
  #deliveryQueue = Promise.resolve();
  #reconnectTimer = null;
  #processedCountSincePrune = 0;
  #nowEpochSecondsProvider;

  constructor({
    fcmReceiverRepository,
    safekoreaFcmClient,
    pushNotificationService,
    alertsService = null,
    seedCredentialsFilePath = null,
    seedPersistentIdsFilePath = null,
    maxPersistentIds = DEFAULT_MAX_PERSISTENT_IDS,
    reconnectDelaysMs = DEFAULT_RECONNECT_DELAYS_MS,
    nowEpochSecondsProvider = () => Math.floor(Date.now() / 1000),
    logger = null,
  }) {
    this.fcmReceiverRepository = fcmReceiverRepository;
    this.safekoreaFcmClient = safekoreaFcmClient;
    this.pushNotificationService = pushNotificationService;
    this.alertsService = alertsService;
    this.seedCredentialsFilePath = seedCredentialsFilePath;
    this.seedPersistentIdsFilePath = seedPersistentIdsFilePath;
    this.maxPersistentIds = maxPersistentIds;
    this.reconnectDelaysMs =
      Array.isArray(reconnectDelaysMs) && reconnectDelaysMs.length > 0
        ? [...reconnectDelaysMs]
        : [5_000];
    this.#nowEpochSecondsProvider = nowEpochSecondsProvider;
    this.logger = logger;
  }

  get status() {
    return this.#status;
  }

  get isActive() {
    return this.#status !== 'idle' && this.#status !== 'stopped';
  }

  get isReady() {
    return this.#status === 'listening';
  }

  async resolveOrRegisterCredentials() {
    const storedCredentials = await this.fcmReceiverRepository.getCredentials();
    if (storedCredentials !== null) {
      if (!isPushCredentials(storedCredentials)) {
        throw new Error('Stored FCM receiver credentials in database are invalid');
      }
      return storedCredentials;
    }

    const seededCredentials = await this.#tryLoadSeedCredentials();
    if (seededCredentials !== null) {
      await this.fcmReceiverRepository.saveCredentials(seededCredentials);
      await this.#tryLoadSeedPersistentIds();
      this.logger?.info?.('Seeded SafeKorea FCM credentials into PostgreSQL');
      return seededCredentials;
    }

    const freshCredentials = await this.safekoreaFcmClient.createAndRegisterCredentials();
    await this.fcmReceiverRepository.saveCredentials(freshCredentials);
    this.logger?.info?.('Registered and persisted new single SafeKorea FCM token');
    return freshCredentials;
  }

  async start() {
    if (
      this.#status === 'connecting' ||
      this.#status === 'listening' ||
      this.#status === 'reconnecting'
    ) {
      return;
    }

    this.#stopping = false;
    this.#status = 'connecting';

    try {
      await this.#connectListenerOnce();
    } catch (startupError) {
      this.logger?.warn?.(
        { err: startupError },
        'Initial SafeKorea FCM receiver connection failed; scheduling background retry',
      );
      if (!this.#stopping) {
        this.#status = 'reconnecting';
        this.#scheduleReconnect(0);
      }
    }
  }

  async stop() {
    if (this.#stopping) {
      await this.#deliveryQueue;
      return;
    }

    this.#stopping = true;
    if (this.#reconnectTimer) {
      clearTimeout(this.#reconnectTimer);
      this.#reconnectTimer = null;
    }

    if (this.#fcmClient) {
      try {
        this.#fcmClient.destroy();
      } catch (destroyError) {
        this.logger?.warn?.({ err: destroyError }, 'Error while destroying FCM push client');
      }
      this.#fcmClient = null;
    }

    await this.#deliveryQueue;
    this.#status = 'stopped';
  }

  processNotificationEvent(incomingEvent) {
    const queuedTask = this.#deliveryQueue.then(() =>
      this.#processSingleNotification(incomingEvent),
    );

    this.#deliveryQueue = queuedTask.catch((processingError) => {
      const messageId = incomingEvent?.notification?.fcmMessageId || 'unknown';
      this.logger?.error?.(
        { err: processingError, messageId },
        'APNs distribution for SafeKorea FCM notification failed',
      );
    });

    return queuedTask;
  }

  async #connectListenerOnce() {
    const credentials = await this.resolveOrRegisterCredentials();
    const persistentIds = await this.fcmReceiverRepository.listRecentPersistentIds(
      this.maxPersistentIds,
    );

    if (this.#stopping) {
      return;
    }

    const client = await this.safekoreaFcmClient.startListening({
      credentials,
      persistentIds,
      onNotification: (incomingEvent) => {
        void this.processNotificationEvent(incomingEvent).catch(() => {
          // 오류 로깅은 #deliveryQueue 체인 내부에서 처리됩니다.
        });
      },
      onConnect: () => {
        if (!this.#stopping) {
          this.#status = 'listening';
          this.logger?.info?.('SafeKorea FCM receiver socket connected');
        }
      },
      onDisconnect: () => {
        if (!this.#stopping) {
          this.#status = 'reconnecting';
          this.logger?.warn?.('SafeKorea FCM receiver socket disconnected; reconnecting');
        }
      },
      onError: (socketError) => {
        this.logger?.warn?.(
          { err: socketError },
          'SafeKorea FCM receiver reconnect attempt failed',
        );
      },
    });

    if (this.#stopping) {
      client?.destroy?.();
      return;
    }

    this.#fcmClient = client;
    this.#status = 'listening';
    this.logger?.info?.('SafeKorea FCM receiver listening for disaster notifications');
  }

  #scheduleReconnect(attemptIndex) {
    if (this.#stopping || this.#reconnectTimer) {
      return;
    }

    const delayMs =
      this.reconnectDelaysMs[Math.min(attemptIndex, this.reconnectDelaysMs.length - 1)];

    this.#reconnectTimer = setTimeout(async () => {
      this.#reconnectTimer = null;
      if (this.#stopping) {
        return;
      }

      try {
        await this.#connectListenerOnce();
      } catch (retryError) {
        this.logger?.warn?.(
          { err: retryError, attempt: attemptIndex + 1 },
          'SafeKorea FCM receiver retry failed',
        );
        if (!this.#stopping) {
          this.#status = 'reconnecting';
          this.#scheduleReconnect(attemptIndex + 1);
        }
      }
    }, delayMs);

    this.#reconnectTimer.unref?.();
  }

  async #processSingleNotification(incomingEvent) {
    const fcmNotification = incomingEvent?.notification;
    const rawPersistentId = incomingEvent?.persistentId;
    const details = extractDidimdolNotificationDetails(fcmNotification);
    const messageId = details.fcmMessageId || 'unknown';

    if (typeof rawPersistentId === 'string' && rawPersistentId.trim().length > 0) {
      const isFirstReceipt = await this.fcmReceiverRepository.recordProcessedMessage({
        persistentId: rawPersistentId.trim(),
        fcmMessageId: details.fcmMessageId,
      });

      if (!isFirstReceipt) {
        return {
          status: 'duplicate',
          messageId,
          persistentId: rawPersistentId.trim(),
        };
      }

      this.#processedCountSincePrune += 1;
      if (this.#processedCountSincePrune >= PRUNE_INTERVAL_MESSAGES) {
        this.#processedCountSincePrune = 0;
        await this.fcmReceiverRepository
          .pruneOldProcessedMessages(this.maxPersistentIds)
          .catch((pruneError) => {
            this.logger?.warn?.({ err: pruneError }, 'Failed to prune old FCM persistentIds');
          });
      }
    }

    this.logger?.info?.(
      { messageId, regionCodes: details.regionCodes },
      'SafeKorea FCM notification received',
    );

    if (!details.hasPayloadObject || (!details.title && !details.body)) {
      this.logger?.warn?.(
        { messageId },
        'SafeKorea FCM notification skipped: notification title or body was not found',
      );
      return {
        status: 'skipped_invalid_payload',
        messageId,
      };
    }

    if (details.regionCodes.length === 0) {
      this.logger?.warn?.(
        { messageId },
        'SafeKorea FCM notification skipped: valid bAddrCd was not found',
      );
      return {
        status: 'skipped_missing_region',
        messageId,
      };
    }

    // 푸시를 받은 사용자가 바로 탭해도 상세 조회가 되도록 APNs 재배포보다 먼저 캐시에 반영합니다.
    await this.#publishToAlertsCache(details, messageId);

    const expirationEpochSeconds =
      this.#nowEpochSecondsProvider() + DEFAULT_APNS_EXPIRATION_SECONDS;

    const summary = await this.pushNotificationService.broadcastAlert({
      title: details.title,
      body: details.body,
      regionCodes: details.regionCodes,
      customPayload: details.customPayload,
      expirationEpochSeconds,
    });

    this.logger?.info?.(
      {
        messageId,
        regionCodes: details.regionCodes,
        matchedCount: summary.matchedCount,
        filteredOutCount: summary.filteredOutCount,
        emergencyOverrideCount: summary.emergencyOverrideCount,
        sentCount: summary.sentCount,
        normalCount: summary.normalCount,
        criticalCount: summary.criticalCount,
        invalidTokenRemovedCount: summary.invalidTokenRemovedCount,
        failedCount: summary.failedCount,
        failureReasons: summary.failureReasons,
      },
      'SafeKorea APNs distribution completed',
    );

    return {
      status: 'distributed',
      messageId,
      regionCodes: details.regionCodes,
      summary,
    };
  }

  // 캐시 반영 실패가 APNs 재배포를 막지 않도록 오류는 기록만 합니다.
  async #publishToAlertsCache(details, messageId) {
    if (!this.alertsService) {
      return;
    }

    const metadata = details.customPayload['data'];
    try {
      await this.alertsService.registerRealtimeAlert({
        alertId: metadata.smsTrsmSn,
        title: details.title,
        body: details.body,
        rawCategoryName: metadata.dsstrSeNm,
        regionCodes: details.regionCodes,
      });
      this.alertsService.requestBackgroundSync();
    } catch (cacheError) {
      this.logger?.warn?.(
        { err: cacheError, messageId },
        'Failed to publish SafeKorea FCM notification to alerts cache',
      );
    }
  }

  async #tryLoadSeedCredentials() {
    if (!this.seedCredentialsFilePath) {
      return null;
    }

    let rawCredentialsText;
    try {
      rawCredentialsText = await fs.readFile(this.seedCredentialsFilePath, 'utf8');
    } catch (readError) {
      if (readError && typeof readError === 'object' && readError.code === 'ENOENT') {
        return null;
      }
      throw readError;
    }

    const parsedCredentials = JSON.parse(rawCredentialsText);
    if (!isPushCredentials(parsedCredentials)) {
      throw new Error(`Seed FCM credentials file "${this.seedCredentialsFilePath}" is invalid`);
    }

    return parsedCredentials;
  }

  async #tryLoadSeedPersistentIds() {
    if (!this.seedPersistentIdsFilePath) {
      return;
    }

    try {
      const rawPersistentIdsText = await fs.readFile(this.seedPersistentIdsFilePath, 'utf8');
      const parsedIds = JSON.parse(rawPersistentIdsText);
      if (Array.isArray(parsedIds)) {
        await this.fcmReceiverRepository.seedPersistentIds(parsedIds.slice(-this.maxPersistentIds));
      }
    } catch (seedError) {
      if (!seedError || typeof seedError !== 'object' || seedError.code !== 'ENOENT') {
        this.logger?.warn?.({ err: seedError }, 'Failed to seed initial FCM persistentIds file');
      }
    }
  }
}
