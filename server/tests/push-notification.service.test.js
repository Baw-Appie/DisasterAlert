import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { validateDeviceRegistrationPayload } from '../src/services/device-validation.service.js';
import { PushNotificationService } from '../src/services/push-notification.service.js';
import { InMemoryDeviceRepository } from './helpers/in-memory-device.repository.js';

function makeToken(seedNumber) {
  return String(seedNumber).padStart(64, '0');
}

describe('PushNotificationService', () => {
  it('filters by region (00000, province, district) and keywords (block/allow), resolves Critical Alerts, and prunes invalid tokens', async () => {
    const repository = new InMemoryDeviceRepository();

    const tokenSandboxCritical = makeToken(1);
    const tokenProdNormal = makeToken(2);
    const tokenBlockedByKeyword = makeToken(3);
    const tokenAllowedByKeyword = makeToken(4);
    const tokenAllowedUnmatched = makeToken(5);
    const tokenOtherRegion = makeToken(6);
    const tokenInvalidDead = makeToken(7);

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenSandboxCritical,
          environment: 'sandbox',
          regionCodes: ['11500'],
          alertMode: 'critical',
          soundName: 'warning.caf',
          criticalVolume: 0.85,
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenProdNormal,
          environment: 'production',
          regionCodes: ['11000'],
          alertMode: 'normal',
          soundName: 'default',
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenBlockedByKeyword,
          environment: 'production',
          regionCodes: ['00000'],
          alertMode: 'normal',
          soundName: 'default',
          keywordFilterMode: 'block',
          keywords: ['훈련', 'test'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenAllowedByKeyword,
          environment: 'production',
          regionCodes: ['00000'],
          alertMode: 'critical',
          soundName: 'siren.caf',
          criticalVolume: 1,
          keywordFilterMode: 'allow',
          keywords: ['호우'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenAllowedUnmatched,
          environment: 'production',
          regionCodes: ['11500'],
          alertMode: 'normal',
          soundName: 'default',
          keywordFilterMode: 'allow',
          keywords: ['지진'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenOtherRegion,
          environment: 'production',
          regionCodes: ['26440'],
          alertMode: 'normal',
          soundName: 'default',
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenInvalidDead,
          environment: 'sandbox',
          regionCodes: ['11500'],
          alertMode: 'normal',
          soundName: 'default',
        },
        'production',
      ),
    );

    const dispatchedCalls = [];
    const fakeApnsClient = {
      async sendNotification(callArgs) {
        dispatchedCalls.push(callArgs);
        if (callArgs.token === tokenInvalidDead) {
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
          apnsId: 'mock-id',
        };
      },
    };

    const service = new PushNotificationService({
      deviceRepository: repository,
      apnsClient: fakeApnsClient,
    });

    const nfdTrainingWord = '훈련'.normalize('NFD');
    const summary = await service.broadcastAlert({
      title: '[긴급재난] 서울 강서구 호우 경보',
      body: `저지대 침수 주의 (${nfdTrainingWord} 아님 안내 TESt 표기 포함)`,
      regionCodes: ['11500'],
    });

    assert.equal(summary.matchedCount, 6);
    assert.equal(summary.filteredOutCount, 2);
    assert.equal(summary.sentCount, 3);
    assert.equal(summary.invalidTokenRemovedCount, 1);
    assert.equal(summary.failedCount, 0);

    const sentByToken = new Map(dispatchedCalls.map((entry) => [entry.token, entry]));
    assert.equal(sentByToken.has(tokenBlockedByKeyword), false);
    assert.equal(sentByToken.has(tokenAllowedUnmatched), false);
    assert.equal(sentByToken.has(tokenOtherRegion), false);

    const sandboxCriticalCall = sentByToken.get(tokenSandboxCritical);
    assert.equal(sandboxCriticalCall.environment, 'sandbox');
    assert.deepEqual(sandboxCriticalCall.payload.aps.sound, {
      critical: 1,
      name: 'warning.caf',
      volume: 0.85,
    });

    const prodNormalCall = sentByToken.get(tokenProdNormal);
    assert.equal(prodNormalCall.environment, 'production');
    assert.equal(prodNormalCall.payload.aps.sound, 'default');

    assert.equal(await repository.findDeviceByToken(tokenInvalidDead), null);

    dispatchedCalls.length = 0;
    await service.broadcastAlert({
      title: '[안전안내] 서울 강서구 도로 통제 안내',
      body: '우회 도로를 이용해 주세요.',
      regionCodes: ['11500'],
    });

    const downgradedCriticalCall = dispatchedCalls.find(
      (entry) => entry.token === tokenSandboxCritical,
    );
    assert.equal(downgradedCriticalCall.payload.aps.sound, 'warning.caf');

    dispatchedCalls.length = 0;
    const provinceSummary = await service.broadcastAlert({
      title: '[안전안내] 서울 전역 호우 주의',
      body: '서울 지역 하천 출입을 자제해 주세요.',
      regionCodes: ['11000'],
    });
    assert.equal(provinceSummary.matchedCount, 5);
    assert.equal(provinceSummary.filteredOutCount, 1);
    assert.equal(provinceSummary.sentCount, 4);
  });

  it('enforces IncludeKeyword > ExcludeKeyword priority, user-selectable emergency override, and multi-gu parent city matching', async () => {
    const repository = new InMemoryDeviceRepository();

    const tokenIncludePriority = makeToken(10);
    const tokenEmergencyOverrideOn = makeToken(11);
    const tokenEmergencyOverrideOff = makeToken(12);
    const tokenSuwonYeongtong = makeToken(13);

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenIncludePriority,
          environment: 'production',
          regionCodes: ['11500'],
          alertMode: 'normal',
          soundName: 'default',
          keywordFilterMode: 'include_and_exclude',
          includeKeywords: ['침수'],
          excludeKeywords: ['훈련', '점검'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenEmergencyOverrideOn,
          environment: 'sandbox',
          regionCodes: ['26440'],
          alertMode: 'critical',
          soundName: 'siren.caf',
          criticalVolume: 1,
          isEmergencyOverrideEnabled: true,
          keywordFilterMode: 'block',
          keywords: ['훈련'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenEmergencyOverrideOff,
          environment: 'sandbox',
          regionCodes: ['26440'],
          alertMode: 'critical',
          soundName: 'siren.caf',
          criticalVolume: 1,
          isEmergencyOverrideEnabled: false,
          keywordFilterMode: 'block',
          keywords: ['훈련'],
        },
        'production',
      ),
    );

    await repository.upsertDevice(
      validateDeviceRegistrationPayload(
        {
          token: tokenSuwonYeongtong,
          environment: 'production',
          regionCodes: ['41117'],
          alertMode: 'normal',
          soundName: 'default',
        },
        'production',
      ),
    );

    const dispatchedCalls = [];
    const service = new PushNotificationService({
      deviceRepository: repository,
      apnsClient: {
        async sendNotification(callArgs) {
          dispatchedCalls.push(callArgs);
          return { ok: true, isInvalidToken: false, statusCode: 200, reason: null, apnsId: 'id' };
        },
      },
    });

    // 1) 포함 키워드('침수')와 제외 키워드('훈련')가 동시에 포함된 경우 → 포함 우선 전달
    await service.broadcastAlert({
      title: '[안전안내] 강서구 배수펌프 훈련 및 침수 대비 안내',
      body: '저지대 주민은 유의하시기 바랍니다.',
      regionCodes: ['11500'],
    });
    assert.equal(dispatchedCalls.length, 1);
    assert.equal(dispatchedCalls[0].token, tokenIncludePriority);

    // 2) 제외 키워드('점검')만 매칭되고 포함 키워드는 없는 경우 → 제외됨
    dispatchedCalls.length = 0;
    await service.broadcastAlert({
      title: '[안전안내] 강서구 시설물 정기 점검 안내',
      body: '안전 유의 바랍니다.',
      regionCodes: ['11500'],
    });
    assert.equal(dispatchedCalls.length, 0);

    // 3) [위급재난] 발생 시 isEmergencyOverrideEnabled=true 기기는 타 지역(26440)·제외 키워드('훈련')와 무관하게 Critical Alert 수신
    dispatchedCalls.length = 0;
    const emergencySummary = await service.broadcastAlert({
      title: '[위급재난] 민방공 대피 훈련 발령',
      body: '가까운 대피소로 이동하세요.',
      regionCodes: ['11500'],
    });
    assert.equal(emergencySummary.emergencyOverrideCount, 1);
    const emergencyTokens = dispatchedCalls.map((entry) => entry.token);
    assert.deepEqual(emergencyTokens, [tokenEmergencyOverrideOn]);
    assert.deepEqual(dispatchedCalls[0].payload.aps.sound, {
      critical: 1,
      name: 'siren.caf',
      volume: 1,
    });

    // 4) 경기도 수원시 전체('41110') 발령 → 수원시 영통구('41117') 구독자에게 매칭 전달
    dispatchedCalls.length = 0;
    await service.broadcastAlert({
      title: '[안전안내] 수원시 전역 강풍 주의',
      body: '시설물 관리에 유의하세요.',
      regionCodes: ['41110'],
    });
    assert.equal(dispatchedCalls.length, 1);
    assert.equal(dispatchedCalls[0].token, tokenSuwonYeongtong);
  });
});
