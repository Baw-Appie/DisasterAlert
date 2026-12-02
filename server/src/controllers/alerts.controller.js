import { SafetyDataConfigError, SafetyDataUpstreamError } from '../clients/safety-data.client.js';
import { ValidationError } from '../services/device-validation.service.js';
import {
  VALID_DISASTER_CATEGORIES,
  VALID_SEVERITY_LEVELS,
} from '../services/safety-data-parser.service.js';

const DEFAULT_PAGE_LIMIT = 100;
const MAX_PAGE_LIMIT = 500;
const MAX_OFFSET = 50_000;
const MAX_QUERY_TEXT_LENGTH = 100;

function parseBoundedInteger(rawValue, defaultValue, fieldName, { min = 0, max = MAX_PAGE_LIMIT }) {
  if (rawValue === undefined || rawValue === null || rawValue === '') {
    return defaultValue;
  }
  const textValue = String(rawValue).trim();
  if (!/^[0-9]+$/.test(textValue)) {
    throw new ValidationError(`${fieldName} must be a non-negative integer`);
  }
  const parsed = Number.parseInt(textValue, 10);
  if (!Number.isInteger(parsed) || parsed < min || parsed > max) {
    throw new ValidationError(`${fieldName} must be between ${min} and ${max}`);
  }
  return parsed;
}

function parseOptionalBoolean(rawValue, fieldName) {
  if (rawValue === undefined || rawValue === null || rawValue === '') {
    return false;
  }
  const normalized = String(rawValue).trim().toLowerCase();
  if (normalized === 'true' || normalized === '1') {
    return true;
  }
  if (normalized === 'false' || normalized === '0') {
    return false;
  }
  throw new ValidationError(`${fieldName} must be "true" or "false"`);
}

function parseOptionalCategories(rawCategory) {
  if (rawCategory === undefined || rawCategory === null || rawCategory === '') {
    return null;
  }
  const rawItems = Array.isArray(rawCategory) ? rawCategory : String(rawCategory).split(',');
  const categories = rawItems
    .map((entry) => String(entry).trim())
    .filter((entry) => entry.length > 0);
  if (categories.length === 0) {
    return null;
  }
  for (const category of categories) {
    if (!VALID_DISASTER_CATEGORIES.has(category)) {
      throw new ValidationError(`Unsupported disaster category "${category}"`);
    }
  }
  return Array.from(new Set(categories));
}

function parseOptionalSeverity(rawSeverity) {
  if (rawSeverity === undefined || rawSeverity === null || rawSeverity === '') {
    return null;
  }
  const trimmed = String(rawSeverity).trim();
  if (!VALID_SEVERITY_LEVELS.has(trimmed)) {
    throw new ValidationError(`Unsupported severity level "${trimmed}"`);
  }
  return trimmed;
}

function parseOptionalDateString(rawDate, fieldName) {
  if (rawDate === undefined || rawDate === null || rawDate === '') {
    return null;
  }
  const trimmed = String(rawDate).trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    throw new ValidationError(`${fieldName} must be in YYYY-MM-DD format`);
  }
  const [year, month, day] = trimmed.split('-').map((segment) => Number.parseInt(segment, 10));
  const candidateDate = new Date(Date.UTC(year, month - 1, day));
  if (
    candidateDate.getUTCFullYear() !== year ||
    candidateDate.getUTCMonth() + 1 !== month ||
    candidateDate.getUTCDate() !== day
  ) {
    throw new ValidationError(`${fieldName} is not a valid calendar date`);
  }
  return trimmed;
}

function parseOptionalText(rawText, fieldName) {
  if (rawText === undefined || rawText === null) {
    return null;
  }
  const trimmed = String(rawText).trim();
  if (trimmed.length === 0) {
    return null;
  }
  if (trimmed.length > MAX_QUERY_TEXT_LENGTH) {
    throw new ValidationError(`${fieldName} must not exceed ${MAX_QUERY_TEXT_LENGTH} characters`);
  }
  return trimmed;
}

function parseOptionalRegionCode(rawRegionCode) {
  if (rawRegionCode === undefined || rawRegionCode === null || rawRegionCode === '') {
    return null;
  }
  const trimmed = String(rawRegionCode).trim();
  if (!/^[0-9]{5}([0-9]{5})?$/.test(trimmed)) {
    throw new ValidationError('regionCode must be a 5-digit or 10-digit numeric code');
  }
  return trimmed;
}

function sendUpstreamError(error, request, reply) {
  if (error instanceof SafetyDataConfigError) {
    return reply.code(503).send({
      error: 'Service Unavailable',
      message: error.message,
    });
  }
  if (error instanceof SafetyDataUpstreamError) {
    request.log.warn({ err: error }, 'Upstream SafetyData API failure');
    return reply.code(502).send({
      error: 'Bad Gateway',
      message: error.message,
    });
  }
  throw error;
}

export class AlertsController {
  constructor({ alertsService }) {
    this.alertsService = alertsService;
  }

  async listAlerts(request, reply) {
    const queryParams = request.query ?? {};
    const limit = parseBoundedInteger(queryParams.limit, DEFAULT_PAGE_LIMIT, 'limit', {
      min: 1,
      max: MAX_PAGE_LIMIT,
    });
    const offset = parseBoundedInteger(queryParams.offset, 0, 'offset', {
      min: 0,
      max: MAX_OFFSET,
    });
    const region = parseOptionalText(queryParams.region, 'region');
    const regionCode = parseOptionalRegionCode(queryParams.regionCode);
    const categories = parseOptionalCategories(queryParams.category);
    const severity = parseOptionalSeverity(queryParams.severity);
    const refresh = parseOptionalBoolean(queryParams.refresh, 'refresh');

    try {
      const listResponse = await this.alertsService.listRecentAlerts({
        limit,
        offset,
        region,
        regionCode,
        categories,
        severity,
        refresh,
      });
      return reply.code(200).send(listResponse);
    } catch (error) {
      return sendUpstreamError(error, request, reply);
    }
  }

  async searchAlerts(request, reply) {
    const queryParams = request.query ?? {};
    const limit = parseBoundedInteger(queryParams.limit, DEFAULT_PAGE_LIMIT, 'limit', {
      min: 1,
      max: MAX_PAGE_LIMIT,
    });
    const offset = parseBoundedInteger(queryParams.offset, 0, 'offset', {
      min: 0,
      max: MAX_OFFSET,
    });
    const startDate = parseOptionalDateString(queryParams.startDate, 'startDate');
    const endDate = parseOptionalDateString(queryParams.endDate, 'endDate');
    if (startDate && endDate && startDate > endDate) {
      throw new ValidationError('startDate must be earlier than or equal to endDate');
    }

    const region = parseOptionalText(queryParams.region, 'region');
    const regionCode = parseOptionalRegionCode(queryParams.regionCode);
    const categories = parseOptionalCategories(queryParams.category);
    const severity = parseOptionalSeverity(queryParams.severity);
    const keyword = parseOptionalText(queryParams.keyword ?? queryParams.q, 'keyword');

    try {
      const searchResponse = await this.alertsService.searchAlerts({
        startDate,
        endDate,
        region,
        regionCode,
        categories,
        severity,
        keyword,
        limit,
        offset,
      });
      return reply.code(200).send(searchResponse);
    } catch (error) {
      return sendUpstreamError(error, request, reply);
    }
  }

  async getAlertDetail(request, reply) {
    const rawId = request.params?.id;
    const alertId = typeof rawId === 'string' ? rawId.trim() : '';
    if (alertId.length === 0 || alertId.length > 64) {
      throw new ValidationError('id must be a non-empty identifier up to 64 characters');
    }

    try {
      const matchedAlert = await this.alertsService.getAlertById(alertId);
      if (!matchedAlert) {
        return reply.code(404).send({
          error: 'Not Found',
          message: `DisasterAlert "${alertId}" was not found`,
        });
      }
      return reply.code(200).send({ alert: matchedAlert });
    } catch (error) {
      return sendUpstreamError(error, request, reply);
    }
  }
}
