import assert from 'node:assert/strict';
import { afterEach, describe, it } from 'node:test';
import { buildApp } from '../src/app.js';
import { SafetyDataClient, SafetyDataUpstreamError } from '../src/clients/safety-data.client.js';
import { loadServerConfig } from '../src/config/env.config.js';
import { AlertsService } from '../src/services/alerts.service.js';
import { RegionCatalogService } from '../src/services/region-catalog.service.js';
import { SafetyDataParserService } from '../src/services/safety-data-parser.service.js';
import { InMemoryDeviceRepository } from './helpers/in-memory-device.repository.js';

const SAMPLE_ROWS_DEC = [
  {
    SN: 270432,
    CRT_DT: '2026/12/02 12:51:39',
    MSG_CN:
      '서해안고속도로 서울 방향 포승JC부근 콘크리트 구조물 제거작업 중이오니 교통안전에 유의하여 우회이용바랍니다. [당진시]',
    RCPTN_RGN_NM: '충청남도 당진시 ',
    EMRG_STEP_NM: '안전안내',
    DST_SE_NM: '기타',
  },
  {
    SN: 270404,
    CRT_DT: '2026/12/01 04:01:30',
    MSG_CN:
      '(대피명령 발령) 03:09 금산리산70-1금산교회 뒤편 산불 확산. 인근주민 금산1리경로당으로 즉시 대피. [강릉시]',
    RCPTN_RGN_NM: '강원특별자치도 강릉시 성산면',
    EMRG_STEP_NM: '긴급재난',
    DST_SE_NM: '산불',
  },
];

const SAMPLE_ROWS_NOV = [
  {
    SN: 270254,
    CRT_DT: '2026/11/24 08:00:13',
    MSG_CN: '[기상청] 경북 경주시 남남서쪽 규모 4.3 지진 발생. 낙하물 주의 바랍니다.',
    RCPTN_RGN_NM: '경상북도 경주시 ,울산광역시  ',
    EMRG_STEP_NM: '위급재난',
    DST_SE_NM: '지진',
  },
];

const SAMPLE_ROWS_AUG = [
  {
    SN: 265100,
    CRT_DT: '2026/08/15 14:20:00',
    MSG_CN: '제9호 태풍 북상으로 해안가 강풍 및 폭우 예상. 저지대 접근 금지 바랍니다. [부산광역시]',
    RCPTN_RGN_NM: '부산광역시 해운대구 우동',
    EMRG_STEP_NM: '긴급재난',
    DST_SE_NM: '태풍',
  },
];

describe('SafetyDataClient pagination and Fastify /api/alerts routes', () => {
  const activeApps = [];

  afterEach(async () => {
    while (activeApps.length > 0) {
      const instance = activeApps.pop();
      await instance.close();
    }
  });

  it('fetches the trailing pages when DSSP-IF-00247 totalCount exceeds numOfRows', async () => {
    const requestedUrls = [];
    const client = new SafetyDataClient({
      apiKey: 'TEST_KEY',
      fetchImpl: async (urlString) => {
        requestedUrls.push(urlString);
        const parsed = new URL(urlString);
        const pageNo = Number.parseInt(parsed.searchParams.get('pageNo'), 10);

        const rowsByPage = {
          1: [{ SN: 100, CRT_DT: '2026/11/01 09:00:00', MSG_CN: '오래된 알림 [서울특별시]' }],
          2: [{ SN: 200, CRT_DT: '2026/11/15 09:00:00', MSG_CN: '중간 알림 [서울특별시]' }],
          3: [{ SN: 300, CRT_DT: '2026/11/30 09:00:00', MSG_CN: '최신 알림 [서울특별시]' }],
        };

        return {
          ok: true,
          status: 200,
          async json() {
            return {
              header: { resultCode: '00', resultMsg: 'NORMAL SERVICE' },
              pageNo,
              numOfRows: 1,
              totalCount: 3,
              body: rowsByPage[pageNo] ?? [],
            };
          },
        };
      },
    });

    const latestRows = await client.fetchLatestRowsForCriteria({
      crtDt: '202611',
      numOfRows: 1,
    });

    assert.equal(requestedUrls.length, 3);
    assert.deepEqual(
      latestRows.map((row) => row.SN),
      [200, 300],
    );
  });

  it('serves GET /api/alerts, GET /api/alerts/search, and GET /api/alerts/:id with multi-condition filtering', async () => {
    const requestedMonths = [];
    const mockSafetyDataClient = {
      isConfigured: () => true,
      async fetchLatestRowsForCriteria({ crtDt }) {
        requestedMonths.push(crtDt);
        if (crtDt === '202612') {
          return SAMPLE_ROWS_DEC;
        }
        if (crtDt === '202611') {
          return SAMPLE_ROWS_NOV;
        }
        if (crtDt === '202608') {
          return SAMPLE_ROWS_AUG;
        }
        return [];
      },
    };

    const regionCatalogService = new RegionCatalogService();
    const parserService = new SafetyDataParserService({ regionCatalogService });
    const alertsService = new AlertsService({
      safetyDataClient: mockSafetyDataClient,
      parserService,
      regionCatalogService,
      nowProvider: () => new Date('2026-12-02T04:50:00Z'),
    });

    const config = loadServerConfig({
      SAFETYDATA_API_KEY: 'MOCK_KEY',
      SAFETYDATA_SYNC_INTERVAL_MS: '0',
    });

    const app = await buildApp({
      config,
      deviceRepository: new InMemoryDeviceRepository(),
      safetyDataClient: mockSafetyDataClient,
      alertsService,
    });
    activeApps.push(app);

    const listRes = await app.inject({
      method: 'GET',
      url: '/api/alerts?limit=10',
    });
    assert.equal(listRes.statusCode, 200);
    const listBody = listRes.json();
    assert.equal(listBody.totalCount, 3);
    assert.deepEqual(
      listBody.alerts.map((item) => item.id),
      ['270432', '270404', '270254'],
    );
    assert.equal(listBody.alerts[0].category, 'trafficControl');

    // 상세 단건 조회 (200 및 404)
    const detailRes = await app.inject({
      method: 'GET',
      url: '/api/alerts/270404',
    });
    assert.equal(detailRes.statusCode, 200);
    assert.equal(detailRes.json().alert.senderName, '강릉시');

    const missingDetailRes = await app.inject({
      method: 'GET',
      url: '/api/alerts/9999999',
    });
    assert.equal(missingDetailRes.statusCode, 404);

    // 다조건 검색: 과거 연월(2026-08) 동적 페치 + 지역 + 재난 종류 + 키워드
    const historicalSearchRes = await app.inject({
      method: 'GET',
      url: '/api/alerts/search?startDate=2026-08-01&endDate=2026-08-31&region=%EB%B6%80%EC%82%B0%EA%B4%91%EC%97%AD%EC%8B%9C%20%ED%95%B4%EC%9A%B4%EB%8C%80%EA%B5%AC&category=typhoon&keyword=%ED%8F%AD%EC%9A%B0',
    });
    assert.equal(historicalSearchRes.statusCode, 200);
    const historicalBody = historicalSearchRes.json();
    assert.equal(historicalBody.totalCount, 1);
    assert.equal(historicalBody.alerts[0].id, '265100');
    assert.ok(requestedMonths.includes('202608'));

    // 잘못된 쿼리 파라미터 검증 (400 Bad Request)
    const invalidDateRangeRes = await app.inject({
      method: 'GET',
      url: '/api/alerts/search?startDate=2026-12-10&endDate=2026-12-01',
    });
    assert.equal(invalidDateRangeRes.statusCode, 400);

    const invalidCategoryRes = await app.inject({
      method: 'GET',
      url: '/api/alerts?category=volcano',
    });
    assert.equal(invalidCategoryRes.statusCode, 400);
  });

  it('serves a realtime push alert immediately and replaces it once DSSP-IF-00247 catches up', async () => {
    let currentTime = new Date('2026-12-02T04:50:00Z');
    let upstreamDecemberRows = SAMPLE_ROWS_DEC;
    let upstreamFetchCount = 0;
    const mockSafetyDataClient = {
      isConfigured: () => true,
      async fetchLatestRowsForCriteria({ crtDt }) {
        upstreamFetchCount += 1;
        return crtDt === '202612' ? upstreamDecemberRows : [];
      },
    };

    const regionCatalogService = new RegionCatalogService();
    const alertsService = new AlertsService({
      safetyDataClient: mockSafetyDataClient,
      parserService: new SafetyDataParserService({ regionCatalogService }),
      regionCatalogService,
      nowProvider: () => currentTime,
    });

    const app = await buildApp({
      config: loadServerConfig({
        SAFETYDATA_API_KEY: 'MOCK_KEY',
        SAFETYDATA_SYNC_INTERVAL_MS: '0',
      }),
      deviceRepository: new InMemoryDeviceRepository(),
      safetyDataClient: mockSafetyDataClient,
      alertsService,
    });
    activeApps.push(app);

    const advanceClock = (elapsedMs) => {
      currentTime = new Date(currentTime.getTime() + elapsedMs);
    };
    const receivePush = (payloadFields) =>
      app.didimdolPushReceiverService.processNotificationEvent({
        persistentId: `pid-${payloadFields.smsTrsmSn}`,
        notification: {
          fcmMessageId: `fcm-${payloadFields.smsTrsmSn}`,
          ['data']: payloadFields,
        },
      });
    const listAlertIds = async (query = '') => {
      const listRes = await app.inject({ method: 'GET', url: `/api/alerts${query}` });
      assert.equal(listRes.statusCode, 200);
      return listRes.json().alerts.map((item) => item.id);
    };

    assert.deepEqual(await listAlertIds(), ['270432', '270404']);
    const fetchCountBeforePush = upstreamFetchCount;

    // 1) 공공 API에 아직 없는 일련번호의 푸시를 받으면 곧바로 상세·목록에 노출됩니다.
    advanceClock(60_000);
    const pushOutcome = await receivePush({
      title: '[긴급재난] 서울 강서구 호우경보',
      body: '강서구 호우경보 발효. 하천변 접근을 삼가 바랍니다. [강서구]',
      dsstrSeNm: '호우',
      smsTrsmSn: '270500',
      bAddrCd: '11500',
    });
    assert.equal(pushOutcome.status, 'distributed');

    const provisionalRes = await app.inject({ method: 'GET', url: '/api/alerts/270500' });
    assert.equal(provisionalRes.statusCode, 200);
    const provisionalAlert = provisionalRes.json().alert;
    assert.equal(provisionalAlert.isProvisional, true);
    assert.equal(provisionalAlert.severity, 'urgent');
    assert.equal(provisionalAlert.category, 'heavyRain');
    assert.equal(provisionalAlert.targetRegions[0].districtName, '강서구');
    assert.deepEqual(await listAlertIds('?regionCode=11500'), ['270500']);

    // 푸시 수신이 TTL을 기다리지 않고 공공 API 동기화를 다시 요청합니다.
    assert.ok(upstreamFetchCount > fetchCountBeforePush);
    assert.deepEqual(await listAlertIds(), ['270500', '270432', '270404']);

    // 2) 같은 일련번호의 정식 데이터가 반영되면 임시 알림을 덮어씁니다.
    upstreamDecemberRows = [
      ...SAMPLE_ROWS_DEC,
      {
        SN: 270500,
        CRT_DT: '2026/12/02 13:50:40',
        MSG_CN: '강서구 호우경보 발효. 하천변 접근을 삼가 바랍니다. [강서구청]',
        RCPTN_RGN_NM: '서울특별시 강서구 ',
        EMRG_STEP_NM: '긴급재난',
        DST_SE_NM: '호우',
      },
    ];
    advanceClock(15_000);
    assert.deepEqual(await listAlertIds('?refresh=true'), ['270500', '270432', '270404']);
    const officialAlert = (await app.inject({ method: 'GET', url: '/api/alerts/270500' })).json()
      .alert;
    assert.equal(officialAlert.isProvisional, undefined);
    assert.equal(officialAlert.senderName, '강서구청');
    assert.equal(officialAlert.issuedAt, '2026-12-02T13:50:40+09:00');

    // 3) 정식 데이터가 다른 일련번호로 반영돼도 같은 본문이면 목록에 중복으로 남지 않습니다.
    advanceClock(15_000);
    await receivePush({
      title: '[안전안내] 부산 강서구 교통 통제',
      body: '명지동 일대 도로 통제 중이니  우회 바랍니다. [강서구]',
      smsTrsmSn: 'PUSH-ONLY-1',
      bAddrCd: '26440',
    });
    await receivePush({
      title: '[안전안내] 정식 데이터가 끝내 반영되지 않는 알림',
      body: '공공 API에 반영되지 않는 알림입니다. [강서구]',
      smsTrsmSn: 'PUSH-ONLY-2',
      bAddrCd: '26440',
    });
    upstreamDecemberRows = [
      ...upstreamDecemberRows,
      {
        SN: 270600,
        CRT_DT: '2026/12/02 13:51:00',
        MSG_CN: '명지동 일대 도로 통제 중이니 우회 바랍니다. [강서구]',
        RCPTN_RGN_NM: '부산광역시 강서구 ',
        EMRG_STEP_NM: '안전안내',
        DST_SE_NM: '기타',
      },
    ];
    advanceClock(15_000);
    assert.deepEqual(await listAlertIds('?refresh=true'), [
      'PUSH-ONLY-2',
      '270600',
      '270500',
      '270432',
      '270404',
    ]);

    // 4) 끝내 정식 데이터로 확인되지 않은 임시 알림은 보존 기간이 지나면 정리됩니다.
    advanceClock(25 * 60 * 60 * 1000);
    assert.deepEqual(await listAlertIds(), ['270600', '270500', '270432', '270404']);
    const expiredRes = await app.inject({ method: 'GET', url: '/api/alerts/PUSH-ONLY-2' });
    assert.equal(expiredRes.statusCode, 404);
  });

  it('returns 503 when SAFETYDATA_API_KEY is missing and 502 on upstream outage without cache', async () => {
    const unconfiguredApp = await buildApp({
      config: loadServerConfig({ SAFETYDATA_API_KEY: '' }),
      deviceRepository: new InMemoryDeviceRepository(),
    });
    activeApps.push(unconfiguredApp);

    const missingKeyRes = await unconfiguredApp.inject({
      method: 'GET',
      url: '/api/alerts',
    });
    assert.equal(missingKeyRes.statusCode, 503);

    const failingClient = {
      isConfigured: () => true,
      async fetchLatestRowsForCriteria() {
        throw new SafetyDataUpstreamError('Upstream timeout');
      },
    };
    const upstreamFailApp = await buildApp({
      config: loadServerConfig({ SAFETYDATA_API_KEY: 'VALID_KEY' }),
      deviceRepository: new InMemoryDeviceRepository(),
      safetyDataClient: failingClient,
    });
    activeApps.push(upstreamFailApp);

    const badGatewayRes = await upstreamFailApp.inject({
      method: 'GET',
      url: '/api/alerts',
    });
    assert.equal(badGatewayRes.statusCode, 502);
  });
});
