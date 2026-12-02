const DEFAULT_NUM_OF_ROWS = 300;
const NORMAL_RESULT_CODE = '00';

export class SafetyDataConfigError extends Error {
  constructor(message = 'SAFETYDATA_API_KEY is not configured') {
    super(message);
    this.name = 'SafetyDataConfigError';
    this.statusCode = 503;
  }
}

export class SafetyDataUpstreamError extends Error {
  constructor(message, { statusCode = 502, resultCode = null } = {}) {
    super(message);
    this.name = 'SafetyDataUpstreamError';
    this.statusCode = statusCode;
    this.resultCode = resultCode;
  }
}

export function formatKstYearMonth(dateInstance, monthOffset = 0) {
  const kstShifted = new Date(dateInstance.getTime() + 9 * 60 * 60 * 1000);
  const year = kstShifted.getUTCFullYear();
  const monthIndex = kstShifted.getUTCMonth() + monthOffset;
  const adjustedDate = new Date(Date.UTC(year, monthIndex, 1));
  const adjustedYear = adjustedDate.getUTCFullYear();
  const adjustedMonth = String(adjustedDate.getUTCMonth() + 1).padStart(2, '0');
  return `${adjustedYear}${adjustedMonth}`;
}

export class SafetyDataClient {
  constructor({
    apiKey,
    baseUrl = 'https://www.safetydata.go.kr/V2/api/DSSP-IF-00247',
    timeoutMs = 10_000,
    fetchImpl = globalThis.fetch,
  } = {}) {
    this.apiKey = typeof apiKey === 'string' && apiKey.trim().length > 0 ? apiKey.trim() : null;
    this.baseUrl = baseUrl;
    this.timeoutMs = timeoutMs;
    this.fetchImpl = fetchImpl;
  }

  isConfigured() {
    return this.apiKey !== null;
  }

  async fetchPage({
    pageNo = 1,
    numOfRows = DEFAULT_NUM_OF_ROWS,
    crtDt = null,
    rgnNm = null,
  } = {}) {
    if (!this.apiKey) {
      throw new SafetyDataConfigError();
    }

    const requestUrl = new URL(this.baseUrl);
    requestUrl.searchParams.set('serviceKey', this.apiKey);
    requestUrl.searchParams.set('returnType', 'json');
    requestUrl.searchParams.set('pageNo', String(pageNo));
    requestUrl.searchParams.set('numOfRows', String(numOfRows));

    if (typeof crtDt === 'string' && crtDt.trim().length > 0) {
      requestUrl.searchParams.set('crtDt', crtDt.trim());
    }
    if (typeof rgnNm === 'string' && rgnNm.trim().length > 0) {
      requestUrl.searchParams.set('rgnNm', rgnNm.trim());
    }

    let response;
    try {
      response = await this.fetchImpl(requestUrl.toString(), {
        method: 'GET',
        headers: {
          accept: 'application/json',
        },
        signal: AbortSignal.timeout(this.timeoutMs),
      });
    } catch (networkError) {
      throw new SafetyDataUpstreamError(
        `Failed to reach SafetyData API: ${networkError.message || 'network timeout'}`,
      );
    }

    if (!response.ok) {
      throw new SafetyDataUpstreamError(`SafetyData API responded with HTTP ${response.status}`);
    }

    let parsedBody;
    try {
      parsedBody = await response.json();
    } catch {
      throw new SafetyDataUpstreamError('SafetyData API returned malformed JSON');
    }

    const resultCode = parsedBody?.header?.resultCode ?? null;
    if (resultCode !== NORMAL_RESULT_CODE) {
      const upstreamReason =
        parsedBody?.header?.errorMsg || parsedBody?.header?.resultMsg || 'Unknown upstream error';
      throw new SafetyDataUpstreamError(
        `SafetyData API error (${resultCode ?? 'UNKNOWN'}): ${upstreamReason}`,
        { resultCode },
      );
    }

    const rows = Array.isArray(parsedBody.body) ? parsedBody.body : [];
    const totalCount =
      typeof parsedBody.totalCount === 'number' && Number.isFinite(parsedBody.totalCount)
        ? parsedBody.totalCount
        : rows.length;

    return {
      rows,
      totalCount,
      pageNo: parsedBody.pageNo ?? pageNo,
      numOfRows: parsedBody.numOfRows ?? numOfRows,
    };
  }

  /**
   * DSSP-IF-00247은 오래된 순(오름차순)으로 페이징되므로,
   * 한 달(또는 특정 조건) 건수가 numOfRows를 초과할 경우 마지막 페이지를 추가로 조회해 최신 데이터를 보장합니다.
   */
  async fetchLatestRowsForCriteria({
    crtDt = null,
    rgnNm = null,
    numOfRows = DEFAULT_NUM_OF_ROWS,
  } = {}) {
    const firstPage = await this.fetchPage({
      pageNo: 1,
      numOfRows,
      crtDt,
      rgnNm,
    });

    if (firstPage.totalCount <= firstPage.rows.length || firstPage.rows.length === 0) {
      return firstPage.rows;
    }

    const effectivePageSize = Math.max(1, Math.min(numOfRows, firstPage.rows.length));
    const lastPageNo = Math.ceil(firstPage.totalCount / effectivePageSize);
    if (lastPageNo <= 1) {
      return firstPage.rows;
    }

    const pagesToFetch = lastPageNo >= 3 ? [lastPageNo - 1, lastPageNo] : [lastPageNo];
    const extraPages = await Promise.all(
      pagesToFetch.map((targetPageNo) =>
        this.fetchPage({
          pageNo: targetPageNo,
          numOfRows: effectivePageSize,
          crtDt,
          rgnNm,
        }),
      ),
    );

    if (lastPageNo === 2) {
      return [...firstPage.rows, ...extraPages.flatMap((pageResult) => pageResult.rows)];
    }

    return extraPages.flatMap((pageResult) => pageResult.rows);
  }
}
