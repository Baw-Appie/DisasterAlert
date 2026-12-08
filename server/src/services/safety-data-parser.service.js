const SEVERITY_MAP = new Map([
  ['위급재난', 'emergency'],
  ['긴급재난', 'urgent'],
  ['안전안내', 'safety'],
]);

const EXACT_CATEGORY_MAP = new Map([
  ['지진', 'earthquake'],
  ['지진해일', 'earthquake'],
  ['태풍', 'typhoon'],
  ['호우', 'heavyRain'],
  ['홍수', 'heavyRain'],
  ['산사태', 'heavyRain'],
  ['화재', 'fire'],
  ['산불', 'forestFire'],
  ['대설', 'heavySnow'],
  ['폭설', 'heavySnow'],
  ['폭염', 'heatWave'],
  ['한파', 'coldWave'],
  ['미세먼지', 'fineDust'],
  ['황사', 'fineDust'],
  ['민방공', 'civilDefense'],
  ['민방위', 'civilDefense'],
  ['비상사태', 'civilDefense'],
  ['테러', 'civilDefense'],
  ['화생방사고', 'civilDefense'],
  ['교통', 'trafficControl'],
  ['교통통제', 'trafficControl'],
  ['교통사고', 'trafficControl'],
]);

const MESSAGE_CATEGORY_RULES = [
  { category: 'earthquake', keywords: ['지진 발생', '규모 ', '여진'] },
  { category: 'forestFire', keywords: ['산불'] },
  { category: 'fire', keywords: ['화재 발생', '화재로 연기', '공장 화재', '건물 화재'] },
  { category: 'typhoon', keywords: ['태풍'] },
  {
    category: 'heavyRain',
    keywords: ['호우주의보', '호우경보', '집중호우', '하천 범람', '침수 우려'],
  },
  { category: 'heavySnow', keywords: ['대설주의보', '대설경보', '강설'] },
  { category: 'heatWave', keywords: ['폭염주의보', '폭염경보', '온열질환'] },
  { category: 'coldWave', keywords: ['한파주의보', '한파경보', '한랭질환'] },
  { category: 'fineDust', keywords: ['초미세먼지', '미세먼지 비상저감조치', '황사'] },
  { category: 'civilDefense', keywords: ['민방위', '공습경보', '경계경보'] },
  {
    category: 'trafficControl',
    keywords: [
      '교통통제',
      '차선 통제',
      '도로가 통제',
      '도로 통제',
      '우회 도로',
      '우회이용',
      '추돌사고',
    ],
  },
];

const NON_AGENCY_BRACKET_TAGS = new Set([
  '실제',
  '훈련',
  '테스트',
  '긴급',
  '위급',
  '안전',
  '안내',
  '공지',
  '정정',
  '취소',
  '해제',
  '대피명령',
  '사전 대피권고',
]);

const DEFAULT_GUIDELINES_BY_CATEGORY = {
  earthquake: [
    '튼튼한 탁자 아래로 들어가 몸과 머리를 보호하세요.',
    '흔들림이 멈춘 뒤 가스와 전기를 차단하고 계단으로 대피하세요.',
  ],
  typhoon: [
    '간판·창문 등 날아갈 우려가 있는 시설물을 미리 고정하세요.',
    '해안가·하천변·저지대 접근을 삼가고 기상 특보를 확인하세요.',
  ],
  heavyRain: [
    '하천변 산책로, 지하차도, 저지대 침수 우려 구역 접근을 삼가세요.',
    '산사태·옹벽 붕괴 위험 지역 주민은 대피 장소를 미리 확인하세요.',
  ],
  fire: [
    '연기가 유입되지 않도록 창문을 닫고 현장 주변 접근을 자제하세요.',
    '소방차 진입로 확보를 위해 주변 도로를 우회해 주세요.',
  ],
  forestFire: [
    '산림 인접 지역 주민은 안내에 따라 지정 대피소로 신속히 이동하세요.',
    '논·밭두렁 및 쓰레기 소각과 화기 사용을 절대 금지해 주세요.',
  ],
  heavySnow: [
    '빙판길 미끄럼 사고에 유의하고 가급적 대중교통을 이용하세요.',
    '내 집 앞 눈 치우기와 취약 시설물 안전 점검에 동참해 주세요.',
  ],
  heatWave: [
    '한낮 야외 활동을 자제하고 충분한 수분을 섭취하세요.',
    '어르신·어린이 등 온열질환 취약계층의 안부를 수시로 확인하세요.',
  ],
  coldWave: [
    '외출 시 방한용품을 착용하고 수도계량기 동파에 대비하세요.',
    '난방기구 과열 및 화재 예방 수칙을 준수하세요.',
  ],
  fineDust: [
    '외출 시 보건용 마스크를 착용하고 장시간 실외 활동을 줄이세요.',
    '귀가 후 손과 얼굴을 깨끗이 씻고 실내 공기질을 관리하세요.',
  ],
  civilDefense: ['가까운 지하 대피소 위치를 확인하고 방송 및 안내에 귀 기울이세요.'],
  trafficControl: ['실시간 교통정보를 확인하고 통제 구간 주변 우회 도로를 이용하세요.'],
  other: ['발송 기관의 안내 사항을 확인하고 주변 안전에 유의하세요.'],
};

export const VALID_DISASTER_CATEGORIES = new Set([
  'earthquake',
  'typhoon',
  'heavyRain',
  'fire',
  'forestFire',
  'heavySnow',
  'heatWave',
  'coldWave',
  'fineDust',
  'civilDefense',
  'trafficControl',
  'other',
]);

export const VALID_SEVERITY_LEVELS = new Set(['emergency', 'urgent', 'safety']);

const KST_OFFSET_MS = 9 * 60 * 60 * 1000;
const NATIONWIDE_PUSH_REGION_CODE = '00000';
const MAX_ALERT_ID_LENGTH = 64;

export function mapSeverityLevel(rawEmergencyStepName) {
  if (typeof rawEmergencyStepName !== 'string') {
    return 'safety';
  }
  return SEVERITY_MAP.get(rawEmergencyStepName.trim()) ?? 'safety';
}

// 실시간 푸시에는 긴급 단계 필드가 없어 제목의 `[위급재난]`·`[긴급재난]` 표기로 추정합니다.
export function inferSeverityFromPushTitle(rawTitle) {
  if (typeof rawTitle !== 'string') {
    return 'safety';
  }
  const normalizedTitle = rawTitle.normalize('NFKC');
  for (const [emergencyStepName, severity] of SEVERITY_MAP) {
    if (normalizedTitle.includes(emergencyStepName)) {
      return severity;
    }
  }
  return 'safety';
}

export function formatKstIsoTimestamp(date) {
  const kstShiftedDate = new Date(date.getTime() + KST_OFFSET_MS);
  return `${kstShiftedDate.toISOString().slice(0, 19)}+09:00`;
}

export function mapDisasterCategory(rawDisasterTypeName, rawMessageText = '') {
  const normalizedType = typeof rawDisasterTypeName === 'string' ? rawDisasterTypeName.trim() : '';

  const exactCategory = EXACT_CATEGORY_MAP.get(normalizedType);
  if (exactCategory) {
    return exactCategory;
  }

  if (normalizedType === '' || normalizedType === '기타') {
    const messageBody = typeof rawMessageText === 'string' ? rawMessageText : '';
    for (const rule of MESSAGE_CATEGORY_RULES) {
      if (rule.keywords.some((keyword) => messageBody.includes(keyword))) {
        return rule.category;
      }
    }
  }

  return 'other';
}

export function parseSafetyDataTimestamp(rawTimestamp) {
  if (typeof rawTimestamp !== 'string') {
    return null;
  }

  const trimmed = rawTimestamp.trim();
  const match =
    /^(\d{4})[/-](\d{2})[/-](\d{2})(?:\s+|T)(\d{2}):(\d{2}):(\d{2})/.exec(trimmed) ??
    /^(\d{4})[/-](\d{2})[/-](\d{2})$/.exec(trimmed);

  if (!match) {
    const fallbackDate = new Date(trimmed);
    if (Number.isNaN(fallbackDate.getTime())) {
      return null;
    }
    return {
      isoString: fallbackDate.toISOString(),
      epochMs: fallbackDate.getTime(),
    };
  }

  const [, year, month, day, hour = '00', minute = '00', second = '00'] = match;
  const isoKstString = `${year}-${month}-${day}T${hour}:${minute}:${second}+09:00`;
  const parsedDate = new Date(isoKstString);
  if (Number.isNaN(parsedDate.getTime())) {
    return null;
  }

  return {
    isoString: isoKstString,
    epochMs: parsedDate.getTime(),
  };
}

export function cleanAlertMessage(rawMessage) {
  if (typeof rawMessage !== 'string') {
    return '';
  }

  return rawMessage
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .replace(/\s*\/\/\s*/g, '\n')
    .replace(/[ \t]{2,}/g, ' ')
    .trim();
}

export function extractSenderName(cleanedMessage, targetRegions = []) {
  if (typeof cleanedMessage === 'string' && cleanedMessage.length > 0) {
    const trailingMatch = /\[([^\][]{1,30})\]\s*$/.exec(cleanedMessage);
    if (trailingMatch) {
      const trailingCandidate = trailingMatch[1].trim();
      if (trailingCandidate.length > 0 && !NON_AGENCY_BRACKET_TAGS.has(trailingCandidate)) {
        return trailingCandidate;
      }
    }

    const leadingMatch = /^\s*\[([^\][]{1,30})\]/.exec(cleanedMessage);
    if (leadingMatch) {
      const leadingCandidate = leadingMatch[1].trim();
      if (leadingCandidate.length > 0 && !NON_AGENCY_BRACKET_TAGS.has(leadingCandidate)) {
        return leadingCandidate;
      }
    }
  }

  if (Array.isArray(targetRegions) && targetRegions.length === 1) {
    const [singleRegion] = targetRegions;
    return singleRegion.districtName ?? singleRegion.provinceName;
  }

  if (Array.isArray(targetRegions) && targetRegions.length > 1) {
    const uniqueProvinces = new Set(targetRegions.map((region) => region.provinceName));
    if (uniqueProvinces.size === 1) {
      return targetRegions[0].provinceName;
    }
  }

  return '행정안전부';
}

export function extractActionGuidelines(cleanedMessage, category) {
  if (typeof cleanedMessage === 'string' && /[▲△]/.test(cleanedMessage)) {
    const withoutTrailingAgency = cleanedMessage.replace(/\s*\[[^\][]{1,30}\]\s*$/, '').trim();
    const parts = withoutTrailingAgency.split(/[▲△]+/);
    const extracted = parts
      .slice(1)
      .map((segment) => segment.replace(/\s+/g, ' ').trim())
      .filter((segment) => segment.length >= 4);

    if (extracted.length > 0) {
      return Array.from(new Set(extracted)).slice(0, 5);
    }
  }

  return DEFAULT_GUIDELINES_BY_CATEGORY[category] ?? DEFAULT_GUIDELINES_BY_CATEGORY.other;
}

export class SafetyDataParserService {
  constructor({ regionCatalogService }) {
    this.regionCatalogService = regionCatalogService;
  }

  parseSafetyDataRow(rawRow) {
    if (!rawRow || typeof rawRow !== 'object') {
      return null;
    }

    const serialNumber =
      rawRow.SN !== undefined && rawRow.SN !== null ? String(rawRow.SN).trim() : '';
    const cleanedMessage = cleanAlertMessage(rawRow.MSG_CN);
    if (serialNumber.length === 0 || cleanedMessage.length === 0) {
      return null;
    }

    const parsedTimestamp =
      parseSafetyDataTimestamp(rawRow.CRT_DT) ?? parseSafetyDataTimestamp(rawRow.REG_YMD);
    if (!parsedTimestamp) {
      return null;
    }

    const rawCategoryName =
      typeof rawRow.DST_SE_NM === 'string' && rawRow.DST_SE_NM.trim().length > 0
        ? rawRow.DST_SE_NM.trim()
        : '기타';
    const category = mapDisasterCategory(rawCategoryName, cleanedMessage);
    const severity = mapSeverityLevel(rawRow.EMRG_STEP_NM);
    const targetRegions = this.regionCatalogService.parseRecipientRegions(rawRow.RCPTN_RGN_NM);
    const senderName = extractSenderName(cleanedMessage, targetRegions);
    const actionGuidelines = extractActionGuidelines(cleanedMessage, category);

    return {
      id: serialNumber,
      category,
      rawCategoryName,
      severity,
      message: cleanedMessage,
      targetRegions,
      issuedAt: parsedTimestamp.isoString,
      issuedAtMs: parsedTimestamp.epochMs,
      senderName,
      actionGuidelines,
    };
  }

  /**
   * 안전디딤돌 실시간 푸시 내용으로 임시 재난문자를 만듭니다.
   * 공공 API(DSSP-IF-00247)에 같은 일련번호가 반영되면 정식 데이터로 교체됩니다.
   */
  parseRealtimePushAlert({
    alertId,
    title,
    body,
    rawCategoryName = null,
    regionCodes = [],
    receivedAt,
  }) {
    const serialNumber =
      typeof alertId === 'string' || typeof alertId === 'number' ? String(alertId).trim() : '';
    const cleanedMessage = cleanAlertMessage(body) || cleanAlertMessage(title);
    if (
      serialNumber.length === 0 ||
      serialNumber.length > MAX_ALERT_ID_LENGTH ||
      cleanedMessage.length === 0
    ) {
      return null;
    }

    const targetRegions = this.#resolvePushTargetRegions(regionCodes);
    if (targetRegions === null) {
      return null;
    }

    const normalizedCategoryName =
      typeof rawCategoryName === 'string' && rawCategoryName.trim().length > 0
        ? rawCategoryName.trim()
        : '기타';
    const category = mapDisasterCategory(normalizedCategoryName, cleanedMessage);

    return {
      id: serialNumber,
      category,
      rawCategoryName: normalizedCategoryName,
      severity: inferSeverityFromPushTitle(title),
      message: cleanedMessage,
      targetRegions,
      issuedAt: formatKstIsoTimestamp(receivedAt),
      issuedAtMs: receivedAt.getTime(),
      senderName: extractSenderName(cleanedMessage, targetRegions),
      actionGuidelines: extractActionGuidelines(cleanedMessage, category),
      isProvisional: true,
    };
  }

  // 빈 배열은 전국 발령을 뜻하므로, 해석할 수 있는 지역이 없으면 전국으로 오인되지 않게 null을 돌려줍니다.
  #resolvePushTargetRegions(regionCodes) {
    if (!Array.isArray(regionCodes) || regionCodes.length === 0) {
      return null;
    }
    if (regionCodes.includes(NATIONWIDE_PUSH_REGION_CODE)) {
      return [];
    }

    const regionsByCode = new Map();
    for (const regionCode of regionCodes) {
      // 10자리 형태로 조회해 카탈로그에 없는 시·군·구 코드는 시·도 단위로 대체합니다.
      const matchedRegion = this.regionCatalogService.lookupRegionByCode(`${regionCode}00000`);
      if (matchedRegion) {
        regionsByCode.set(matchedRegion.code, matchedRegion);
      }
    }
    return regionsByCode.size > 0 ? Array.from(regionsByCode.values()) : null;
  }

  serializeAlert(parsedAlert) {
    return {
      id: parsedAlert.id,
      category: parsedAlert.category,
      rawCategoryName: parsedAlert.rawCategoryName,
      severity: parsedAlert.severity,
      message: parsedAlert.message,
      targetRegions: parsedAlert.targetRegions,
      issuedAt: parsedAlert.issuedAt,
      senderName: parsedAlert.senderName,
      actionGuidelines: parsedAlert.actionGuidelines,
      ...(parsedAlert.isProvisional ? { isProvisional: true } : {}),
    };
  }
}
