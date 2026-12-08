import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { RegionCatalogService } from '../src/services/region-catalog.service.js';
import { SafetyDataParserService } from '../src/services/safety-data-parser.service.js';

describe('RegionCatalogService and SafetyDataParserService', () => {
  const regionCatalogService = new RegionCatalogService();
  const parserService = new SafetyDataParserService({ regionCatalogService });

  it('parses real DSSP-IF-00247 rows including composite districts, Sejong, and Jeonnam-Gwangju', () => {
    const parsedHwaseong = parserService.parseSafetyDataRow({
      SN: 270025,
      CRT_DT: '2026/11/11 09:06:45',
      MSG_CN:
        '오늘 08:49경 만세구 장안면 석포리 761-16에서 화재가 발생하여 연기가 다량 발생 중. 인근 주민은 창문을 닫는 등 안전에 유의하여 주시기 바랍니다. [화성시청]',
      RCPTN_RGN_NM: '경기도 화성시 만세구 장안면',
      EMRG_STEP_NM: '안전안내',
      DST_SE_NM: '화재',
    });

    assert.equal(parsedHwaseong.id, '270025');
    assert.equal(parsedHwaseong.category, 'fire');
    assert.equal(parsedHwaseong.severity, 'safety');
    assert.equal(parsedHwaseong.senderName, '화성시청');
    assert.equal(parsedHwaseong.issuedAt, '2026-11-11T09:06:45+09:00');
    assert.deepEqual(parsedHwaseong.targetRegions, [
      {
        code: '4159135000',
        provinceName: '경기도',
        districtName: '화성시 만세구',
        neighborhoodName: '장안면',
      },
    ]);

    const parsedSejong = parserService.parseSafetyDataRow({
      SN: 270429,
      CRT_DT: '2026/12/02 10:00:06',
      MSG_CN:
        '세종지역 최근 산불 발생 증가 추세 ▲생활쓰레기 및 영농부산물 소각 금지 ▲산림지역 내 화기사용 금지 [세종시청]',
      RCPTN_RGN_NM: '세종특별자치시 조치원읍',
      EMRG_STEP_NM: '긴급재난',
      DST_SE_NM: '산불',
    });

    assert.equal(parsedSejong.category, 'forestFire');
    assert.equal(parsedSejong.severity, 'urgent');
    assert.equal(parsedSejong.senderName, '세종시청');
    assert.deepEqual(parsedSejong.targetRegions, [
      {
        code: '3611025000',
        provinceName: '세종특별자치시',
        districtName: '세종시',
        neighborhoodName: '조치원읍',
      },
    ]);
    assert.deepEqual(parsedSejong.actionGuidelines, [
      '생활쓰레기 및 영농부산물 소각 금지',
      '산림지역 내 화기사용 금지',
    ]);
  });

  it('prefers trailing agency name over leading status tags like [실제] and supports legacy province names', () => {
    const airDefenseRow = parserService.parseSafetyDataRow({
      SN: 270254,
      CRT_DT: '2026/11/24 08:00:13',
      MSG_CN:
        '[실제] 북한 항공기 추정 비행체 위험범위 이탈 07:58 울릉군지역 실제경보 해제, 일상으로 복귀 바랍니다. [경상북도]',
      RCPTN_RGN_NM: '경상북도 울릉군 ',
      EMRG_STEP_NM: '위급재난',
      DST_SE_NM: '민방공',
    });

    assert.equal(airDefenseRow.senderName, '경상북도');
    assert.equal(airDefenseRow.category, 'civilDefense');
    assert.equal(airDefenseRow.severity, 'emergency');

    const legacyRegions = regionCatalogService.parseRecipientRegions(
      '강원도 춘천시 ,전라북도 전주시 완산구 ,광주광역시 남구 ,경기도 수원시 ',
    );
    assert.equal(legacyRegions.length, 4);
    assert.equal(legacyRegions[0].provinceName, '강원특별자치도');
    assert.equal(legacyRegions[1].provinceName, '전북특별자치도');
    assert.equal(legacyRegions[2].provinceName, '전남광주통합특별시');
    assert.equal(legacyRegions[2].districtName, '남구');
    assert.deepEqual(legacyRegions[3], {
      code: '4111000000',
      provinceName: '경기도',
      districtName: '수원시',
      neighborhoodName: null,
    });

    // 수원시 전체 발령은 수원시 영통구 조회와 상호 매칭되어야 합니다.
    assert.equal(
      regionCatalogService.matchesRegionFilter([legacyRegions[3]], {
        regionQuery: '경기도 수원시 영통구',
      }),
      true,
    );
  });

  it('infers trafficControl from message text when DST_SE_NM is 기타', () => {
    const trafficRow = parserService.parseSafetyDataRow({
      SN: 270431,
      CRT_DT: '2026/12/02 11:30:38',
      MSG_CN:
        '구포대교(강서->구포방향) 끝지점 6중 추돌사고 현장 조치로 차량 정체 중 (사상 방향 등으로 우회 바랍니다) [북구]',
      RCPTN_RGN_NM: '부산광역시 북구 ',
      EMRG_STEP_NM: '안전안내',
      DST_SE_NM: '기타',
    });

    assert.equal(trafficRow.category, 'trafficControl');
    assert.equal(trafficRow.rawCategoryName, '기타');
    assert.equal(trafficRow.senderName, '북구');
  });

  it('builds a provisional alert from a realtime push and refuses payloads it cannot place', () => {
    const receivedAt = new Date('2026-12-08T03:15:20Z');
    const provisionalAlert = parserService.parseRealtimePushAlert({
      alertId: 270900,
      title: '[긴급재난] 서울 강서구 호우경보',
      body: '강서구 호우경보 발효. ▲하천변 접근 금지 ▲저지대 차량 이동 [강서구]',
      rawCategoryName: '호우',
      regionCodes: ['11500', '11999'],
      receivedAt,
    });

    assert.equal(provisionalAlert.id, '270900');
    assert.equal(provisionalAlert.isProvisional, true);
    assert.equal(provisionalAlert.category, 'heavyRain');
    assert.equal(provisionalAlert.severity, 'urgent');
    assert.equal(provisionalAlert.senderName, '강서구');
    assert.equal(provisionalAlert.issuedAt, '2026-12-08T12:15:20+09:00');
    assert.equal(provisionalAlert.issuedAtMs, receivedAt.getTime());
    assert.deepEqual(provisionalAlert.actionGuidelines, ['하천변 접근 금지', '저지대 차량 이동']);
    // 카탈로그에 없는 시·군·구 코드(11999)는 시·도 단위로 대체됩니다.
    assert.deepEqual(provisionalAlert.targetRegions, [
      {
        code: '1150000000',
        provinceName: '서울특별시',
        districtName: '강서구',
        neighborhoodName: null,
      },
      {
        code: '1100000000',
        provinceName: '서울특별시',
        districtName: null,
        neighborhoodName: null,
      },
    ]);
    assert.equal(parserService.serializeAlert(provisionalAlert).isProvisional, true);

    const nationwideAlert = parserService.parseRealtimePushAlert({
      alertId: '270901',
      title: '[위급재난] 전국 민방위 경보',
      body: '',
      regionCodes: ['00000'],
      receivedAt,
    });
    assert.deepEqual(nationwideAlert.targetRegions, []);
    assert.equal(nationwideAlert.severity, 'emergency');
    assert.equal(nationwideAlert.message, '[위급재난] 전국 민방위 경보');

    const basePush = { title: '안내', body: '본문', regionCodes: ['11500'], receivedAt };
    assert.equal(parserService.parseRealtimePushAlert({ ...basePush, alertId: undefined }), null);
    assert.equal(parserService.parseRealtimePushAlert({ ...basePush, alertId: '  ' }), null);
    // 해석할 수 없는 지역만 있으면 전국 발령(빈 배열)으로 오인되지 않도록 만들지 않습니다.
    assert.equal(
      parserService.parseRealtimePushAlert({ ...basePush, alertId: '1', regionCodes: ['99999'] }),
      null,
    );
    assert.equal(
      parserService.serializeAlert(
        parserService.parseSafetyDataRow({
          SN: 1,
          CRT_DT: '2026/12/02 11:30:38',
          MSG_CN: '안내 [북구]',
        }),
      ).isProvisional,
      undefined,
    );
  });
});
