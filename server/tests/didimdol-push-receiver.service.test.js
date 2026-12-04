import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { describe, it } from 'node:test';
import {
  SAFEKOREA_FIREBASE_CONFIG,
  SAFEKOREA_MOBILE_REGISTRATION_URL,
  SafekoreaFcmClient,
} from '../src/clients/safekorea-fcm.client.js';
import { validateDeviceRegistrationPayload } from '../src/services/device-validation.service.js';
import { DidimdolPushReceiverService } from '../src/services/didimdol-push-receiver.service.js';
import { PushNotificationService } from '../src/services/push-notification.service.js';
import { InMemoryDeviceRepository } from './helpers/in-memory-device.repository.js';
import { InMemoryFcmReceiverRepository } from './helpers/in-memory-fcm-receiver.repository.js';

function makeDeviceToken(seedNumber) {
  return String(seedNumber).padStart(64, '0');
}

function createSamplePushCredentials(tokenValue = 'sample-fcm-token-001') {
  return {
    keys: {
      privateKey: 'sample-private-key',
      authSecret: 'sample-auth-secret',
    },
    gcm: {
      androidId: '9876543210123456',
      securityToken: '1234567890987654',
    },
    fcm: {
      token: tokenValue,
    },
  };
}

describe('SafekoreaFcmClient and DidimdolPushReceiverService', () => {
  it('registers a single FCM token with newsafekorea and reports rcvBAddrCdD=00000 to SafeKorea', async () => {
    const registerCalls = [];
    const fetchCalls = [];
    const generatedCredentials = createSamplePushCredentials('fcm-registered-token-xyz');

    const client = new SafekoreaFcmClient({
      async registerFn(registerOptions) {
        registerCalls.push(registerOptions);
        return generatedCredentials;
      },
      async fetchFn(requestUrl, requestInit) {
        fetchCalls.push({ requestUrl, requestInit });
        return {
          ok: true,
          status: 200,
          statusText: 'OK',
          async json() {
            return { status: 'success' };
          },
        };
      },
    });

    const resolvedCredentials = await client.createAndRegisterCredentials();
    assert.deepEqual(resolvedCredentials, generatedCredentials);
    assert.equal(registerCalls.length, 1);
    assert.deepEqual(registerCalls[0].firebase, SAFEKOREA_FIREBASE_CONFIG);

    assert.equal(fetchCalls.length, 1);
    assert.equal(fetchCalls[0].requestUrl, SAFEKOREA_MOBILE_REGISTRATION_URL);
    assert.equal(fetchCalls[0].requestInit.method, 'POST');
    assert.equal(fetchCalls[0].requestInit.headers['user-agent'], 'Dart/3.11 (dart:io)');

    const submittedForm = new URLSearchParams(fetchCalls[0].requestInit.body.toString());
    assert.equal(submittedForm.get('fcmToken'), 'fcm-registered-token-xyz');
    assert.equal(submittedForm.get('rcvBAddrCdD'), '00000');
    assert.equal(submittedForm.get('disasterPushRcvYn'), 'Y');
    assert.equal(submittedForm.get('weatherPushRcvYn'), 'N');
    assert.equal(submittedForm.get('platformId'), '2');

    const failingClient = new SafekoreaFcmClient({
      async registerFn() {
        return generatedCredentials;
      },
      async fetchFn() {
        return {
          ok: true,
          status: 200,
          statusText: 'OK',
          async json() {
            return { status: 'fail' };
          },
        };
      },
    });

    await assert.rejects(() => failingClient.createAndRegisterCredentials(), /registration failed/);
  });

  it('seeds initial credentials.json and persistentIds.json into repository without creating duplicate FCM tokens', async () => {
    const tempDir = await fs.mkdtemp(path.join(os.tmpdir(), 'didimdol-seed-'));
    const credentialsPath = path.join(tempDir, 'credentials.json');
    const persistentIdsPath = path.join(tempDir, 'persistentIds.json');

    try {
      const seededCredentials = createSamplePushCredentials('seeded-single-token');
      await fs.writeFile(credentialsPath, JSON.stringify(seededCredentials), 'utf8');
      await fs.writeFile(persistentIdsPath, JSON.stringify(['seed-pid-1', 'seed-pid-2']), 'utf8');

      const fcmRepository = new InMemoryFcmReceiverRepository();
      const deviceRepository = new InMemoryDeviceRepository();
      let registerInvocations = 0;
      let listenedPayload = null;

      const safekoreaFcmClient = new SafekoreaFcmClient({
        async registerFn() {
          registerInvocations += 1;
          return createSamplePushCredentials('unexpected-new-token');
        },
        async listenFn(listenCredentials) {
          listenedPayload = listenCredentials;
          return { destroy() {} };
        },
      });

      const pushNotificationService = new PushNotificationService({
        deviceRepository,
        apnsClient: { async sendNotification() {} },
      });

      const receiverService = new DidimdolPushReceiverService({
        fcmReceiverRepository: fcmRepository,
        safekoreaFcmClient,
        pushNotificationService,
        seedCredentialsFilePath: credentialsPath,
        seedPersistentIdsFilePath: persistentIdsPath,
      });

      await receiverService.start();
      assert.equal(receiverService.isReady, true);
      assert.equal(registerInvocations, 0);
      assert.equal(listenedPayload.fcm.token, 'seeded-single-token');
      assert.deepEqual(
        new Set(listenedPayload.persistentIds),
        new Set(['seed-pid-1', 'seed-pid-2']),
      );

      const storedInDb = await fcmRepository.getCredentials();
      assert.equal(storedInDb.fcm.token, 'seeded-single-token');

      await receiverService.stop();
      assert.equal(receiverService.status, 'stopped');
    } finally {
      await fs.rm(tempDir, { recursive: true, force: true });
    }
  });

  it('receives SafeKorea FCM notifications, deduplicates persistentId, skips missing bAddrCd, attaches APNs metadata, and distributes per device rules', async () => {
    const deviceRepository = new InMemoryDeviceRepository();
    const fcmRepository = new InMemoryFcmReceiverRepository({
      initialCredentials: createSamplePushCredentials('persisted-fcm-token'),
    });

    const tokenGangseoIncludeWins = makeDeviceToken(1);
    const tokenBusanEmergencyOverride = makeDeviceToken(2);
    const tokenDeadGangseo = makeDeviceToken(3);

    await deviceRepository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenGangseoIncludeWins,
          environment: 'production',
          regionCodes: ['11500'],
          alertMode: 'critical',
          soundName: 'warning.caf',
          criticalVolume: 0.9,
          keywordFilterMode: 'include_and_exclude',
          includeKeywords: ['호우'],
          excludeKeywords: ['훈련'],
        },
        'production',
      ),
    );

    await deviceRepository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenBusanEmergencyOverride,
          environment: 'sandbox',
          regionCodes: ['26440'],
          alertMode: 'critical',
          soundName: 'siren.caf',
          criticalVolume: 1,
          isEmergencyOverrideEnabled: true,
          keywordFilterMode: 'block',
          keywords: ['대피'],
        },
        'production',
      ),
    );

    await deviceRepository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenDeadGangseo,
          environment: 'production',
          regionCodes: ['11500'],
          alertMode: 'normal',
          soundName: 'default',
        },
        'production',
      ),
    );

    const apnsCalls = [];
    const mockApnsClient = {
      async sendNotification(callArgs) {
        apnsCalls.push(callArgs);
        if (callArgs.token === tokenDeadGangseo) {
          return {
            ok: false,
            isInvalidToken: true,
            statusCode: 410,
            reason: 'Unregistered',
            apnsId: null,
          };
        }
        return {
          ok: true,
          isInvalidToken: false,
          statusCode: 200,
          reason: null,
          apnsId: 'apns-msg-id',
        };
      },
    };

    let capturedNotificationHandler = null;
    const fakePushClient = Object.assign(new EventEmitter(), {
      destroyed: false,
      destroy() {
        this.destroyed = true;
      },
    });

    const safekoreaFcmClient = new SafekoreaFcmClient({
      async listenFn(_credentials, onNotification) {
        capturedNotificationHandler = onNotification;
        return fakePushClient;
      },
    });

    const pushNotificationService = new PushNotificationService({
      deviceRepository,
      apnsClient: mockApnsClient,
    });

    const receiverService = new DidimdolPushReceiverService({
      fcmReceiverRepository: fcmRepository,
      safekoreaFcmClient,
      pushNotificationService,
      nowEpochSecondsProvider: () => 1_700_000_000,
    });

    await receiverService.start();
    assert.equal(typeof capturedNotificationHandler, 'function');

    // 1) 유효한 bAddrCd가 없는 알림은 오발송 방지를 위해 건너뜀
    const skippedRegionOutcome = await receiverService.processNotificationEvent({
      persistentId: 'pid-missing-region',
      notification: {
        fcmMessageId: 'fcm-msg-0',
        ['data']: {
          title: '[안전안내] 안내 문자',
          body: '지역 코드 누락 알림',
          bAddrCd: 'invalid',
        },
      },
    });
    assert.equal(skippedRegionOutcome.status, 'skipped_missing_region');
    assert.equal(apnsCalls.length, 0);

    // 2) [위급재난] 알림 수신 → 지역 일치(11500, 포함 우선 적용) + 타 지역 위급재난 예외 On(26440) 전달 + 무효 토큰 제거
    const emergencyEvent = {
      persistentId: 'pid-emergency-1',
      notification: {
        fcmMessageId: 'fcm-msg-1',
        ['data']: {
          title: '[위급재난] 서울 강서구 극한 호우 대피 명령',
          body: '훈련 상황이 아닌 실제 대피 발령입니다.',
          dsstrSeId: '02',
          type: 'DISASTER',
          dsstrSeNm: '호우',
          smsTrsmSn: '20261204001',
          bAddrCd: '11500, 11500',
        },
      },
    };

    const distributedOutcome = await receiverService.processNotificationEvent(emergencyEvent);
    assert.equal(distributedOutcome.status, 'distributed');
    assert.deepEqual(distributedOutcome.regionCodes, ['11500']);
    assert.equal(distributedOutcome.summary.sentCount, 2);
    assert.equal(distributedOutcome.summary.emergencyOverrideCount, 1);
    assert.equal(distributedOutcome.summary.invalidTokenRemovedCount, 1);
    assert.equal(await deviceRepository.findDeviceByToken(tokenDeadGangseo), null);

    const gangseoApnsCall = apnsCalls.find((entry) => entry.token === tokenGangseoIncludeWins);
    assert.equal(gangseoApnsCall.expirationEpochSeconds, 1_700_003_600);
    assert.deepEqual(gangseoApnsCall.payload['data'], {
      dsstrSeId: '02',
      type: 'DISASTER',
      dsstrSeNm: '호우',
      smsTrsmSn: '20261204001',
      bAddrCd: '11500, 11500',
      fcmMessageId: 'fcm-msg-1',
    });
    assert.deepEqual(gangseoApnsCall.payload.aps.sound, {
      critical: 1,
      name: 'warning.caf',
      volume: 0.9,
    });

    // 3) 동일한 persistentId 재수신 시 중복 발송 방지
    apnsCalls.length = 0;
    const duplicateOutcome = await receiverService.processNotificationEvent(emergencyEvent);
    assert.equal(duplicateOutcome.status, 'duplicate');
    assert.equal(apnsCalls.length, 0);

    await receiverService.stop();
    assert.equal(fakePushClient.destroyed, true);
  });

  it('transitions to reconnecting and retries cleanly when initial FCM connection fails', async () => {
    const fcmRepository = new InMemoryFcmReceiverRepository({
      initialCredentials: createSamplePushCredentials('retry-fcm-token'),
    });
    const deviceRepository = new InMemoryDeviceRepository();

    let listenAttempts = 0;
    const safekoreaFcmClient = new SafekoreaFcmClient({
      async listenFn() {
        listenAttempts += 1;
        if (listenAttempts === 1) {
          throw new Error('Temporary network failure');
        }
        return { destroy() {} };
      },
    });

    const receiverService = new DidimdolPushReceiverService({
      fcmReceiverRepository: fcmRepository,
      safekoreaFcmClient,
      pushNotificationService: new PushNotificationService({
        deviceRepository,
        apnsClient: { async sendNotification() {} },
      }),
      reconnectDelaysMs: [15],
    });

    await receiverService.start();
    assert.equal(receiverService.status, 'reconnecting');
    assert.equal(receiverService.isReady, false);

    await new Promise((resolve) => setTimeout(resolve, 50));
    assert.equal(receiverService.status, 'listening');
    assert.equal(receiverService.isReady, true);
    assert.equal(listenAttempts, 2);

    await receiverService.stop();
  });
});
