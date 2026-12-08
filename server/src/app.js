import Fastify from 'fastify';
import { fileURLToPath } from 'node:url';
import { ApnsJwtSigner } from './clients/apns-jwt.signer.js';
import { ApnsClient } from './clients/apns.client.js';
import { SafekoreaFcmClient } from './clients/safekorea-fcm.client.js';
import { SafetyDataClient } from './clients/safety-data.client.js';
import { loadServerConfig } from './config/env.config.js';
import { AlertsController } from './controllers/alerts.controller.js';
import { DevicesController } from './controllers/devices.controller.js';
import { DeviceRepository } from './db/device.repository.js';
import { FcmReceiverRepository } from './db/fcm-receiver.repository.js';
import { createPrismaConnection } from './db/prisma.connection.js';
import { registerAlertRoutes } from './routes/alerts.routes.js';
import { registerDeviceRoutes } from './routes/devices.routes.js';
import { registerHealthRoutes } from './routes/health.routes.js';
import { AlertsService } from './services/alerts.service.js';
import { ValidationError } from './services/device-validation.service.js';
import { DidimdolPushReceiverService } from './services/didimdol-push-receiver.service.js';
import { PushNotificationService } from './services/push-notification.service.js';
import { RegionCatalogService } from './services/region-catalog.service.js';
import { SafetyDataParserService } from './services/safety-data-parser.service.js';

const DEFAULT_ALERTS_CACHE_PATH = fileURLToPath(
  new URL('../data/alerts-cache.json', import.meta.url),
);
const DEFAULT_APNS_RETRY_DELAYS_MS = Object.freeze([1_000, 3_000]);

function createFallbackFcmReceiverRepository() {
  let cachedCredentials = null;
  const processedSet = new Set();

  return {
    async getCredentials() {
      return cachedCredentials;
    },
    async saveCredentials(credentials) {
      cachedCredentials = credentials;
    },
    async listRecentPersistentIds(limit = 2_000) {
      return Array.from(processedSet).slice(-limit).reverse();
    },
    async recordProcessedMessage({ persistentId }) {
      if (processedSet.has(persistentId)) {
        return false;
      }
      processedSet.add(persistentId);
      return true;
    },
    async seedPersistentIds(persistentIds) {
      let count = 0;
      for (const persistentId of persistentIds) {
        if (!processedSet.has(persistentId)) {
          processedSet.add(persistentId);
          count += 1;
        }
      }
      return count;
    },
    async pruneOldProcessedMessages() {
      return 0;
    },
  };
}

export async function buildApp({
  config = loadServerConfig(),
  prismaClient = null,
  deviceRepository = null,
  fcmReceiverRepository = null,
  apnsClient = null,
  safekoreaFcmClient = null,
  safetyDataClient = null,
  alertsService = null,
  didimdolPushReceiverService = null,
  enableDiskAlertCache = false,
  logger = false,
  rateLimitOptions = {},
} = {}) {
  let ownedPrismaConnection = null;
  let resolvedPrismaClient = prismaClient;
  let resolvedDeviceRepository = deviceRepository;

  if (!resolvedDeviceRepository) {
    if (!resolvedPrismaClient) {
      ownedPrismaConnection = createPrismaConnection(config.databaseUrl);
      resolvedPrismaClient = ownedPrismaConnection.prisma;
    }
    resolvedDeviceRepository = new DeviceRepository(resolvedPrismaClient);
  }

  const resolvedFcmReceiverRepository =
    fcmReceiverRepository ??
    (resolvedPrismaClient
      ? new FcmReceiverRepository(resolvedPrismaClient)
      : createFallbackFcmReceiverRepository());

  let resolvedApnsClient = apnsClient;
  if (!resolvedApnsClient) {
    if (config.apns) {
      const jwtSigner = ApnsJwtSigner.fromKeyFile({
        teamId: config.apns.teamId,
        keyId: config.apns.keyId,
        privateKeyPath: config.apns.privateKeyPath,
      });
      resolvedApnsClient = new ApnsClient({
        topic: config.apns.topic,
        jwtSigner,
        retryDelaysMs: DEFAULT_APNS_RETRY_DELAYS_MS,
      });
    } else {
      resolvedApnsClient = new ApnsClient();
    }
  }

  const regionCatalogService = new RegionCatalogService();

  const pushNotificationService = new PushNotificationService({
    deviceRepository: resolvedDeviceRepository,
    apnsClient: resolvedApnsClient,
    regionCatalogService,
  });

  const devicesController = new DevicesController({
    config,
    deviceRepository: resolvedDeviceRepository,
    pushNotificationService,
  });

  const resolvedSafetyDataClient =
    safetyDataClient ??
    new SafetyDataClient({
      apiKey: config.safetyDataApiKey,
      baseUrl: config.safetyDataBaseUrl,
      timeoutMs: config.safetyDataTimeoutMs,
    });

  const resolvedSafekoreaFcmClient = safekoreaFcmClient ?? new SafekoreaFcmClient();

  const app = Fastify({
    logger,
    trustProxy: config.trustProxy,
    bodyLimit: config.bodyLimitBytes,
  });

  let resolvedAlertsService = alertsService;
  if (!resolvedAlertsService) {
    const parserService = new SafetyDataParserService({ regionCatalogService });
    resolvedAlertsService = new AlertsService({
      safetyDataClient: resolvedSafetyDataClient,
      parserService,
      regionCatalogService,
      cacheFilePath: enableDiskAlertCache ? DEFAULT_ALERTS_CACHE_PATH : null,
      logger: app.log,
    });
  }

  const resolvedDidimdolPushReceiverService =
    didimdolPushReceiverService ??
    new DidimdolPushReceiverService({
      fcmReceiverRepository: resolvedFcmReceiverRepository,
      safekoreaFcmClient: resolvedSafekoreaFcmClient,
      pushNotificationService,
      alertsService: resolvedAlertsService,
      seedCredentialsFilePath: config.didimdolCredentialsFile,
      seedPersistentIdsFilePath: config.didimdolPersistentIdsFile,
      logger: app.log,
    });

  const alertsController = new AlertsController({
    alertsService: resolvedAlertsService,
  });

  app.decorate('prisma', resolvedPrismaClient);
  app.decorate('deviceRepository', resolvedDeviceRepository);
  app.decorate('fcmReceiverRepository', resolvedFcmReceiverRepository);
  app.decorate('pushNotificationService', pushNotificationService);
  app.decorate('apnsClient', resolvedApnsClient);
  app.decorate('safekoreaFcmClient', resolvedSafekoreaFcmClient);
  app.decorate('didimdolPushReceiverService', resolvedDidimdolPushReceiverService);
  app.decorate('safetyDataClient', resolvedSafetyDataClient);
  app.decorate('alertsService', resolvedAlertsService);

  app.setErrorHandler((error, request, reply) => {
    if (error instanceof ValidationError) {
      return reply.code(400).send({
        error: 'Bad Request',
        message: error.message,
      });
    }

    if (error.statusCode === 413) {
      return reply.code(413).send({
        error: 'Payload Too Large',
        message: 'Request body must not exceed 8KB',
      });
    }

    if (error.statusCode === 429) {
      return reply.code(429).send({
        error: 'Too Many Requests',
        message: error.message,
      });
    }

    if (typeof error.statusCode === 'number' && error.statusCode >= 400 && error.statusCode < 500) {
      return reply.code(error.statusCode).send({
        error: error.name || 'Client Error',
        message: error.message,
      });
    }

    request.log.error(error);
    return reply.code(500).send({
      error: 'Internal Server Error',
      message: 'Unexpected server error',
    });
  });

  await registerHealthRoutes(app, {
    deviceRepository: resolvedDeviceRepository,
    didimdolPushReceiverService: resolvedDidimdolPushReceiverService,
  });
  await registerAlertRoutes(app, {
    alertsController,
    ...rateLimitOptions,
  });
  await registerDeviceRoutes(app, {
    devicesController,
    ...rateLimitOptions,
  });

  app.addHook('onClose', async () => {
    resolvedAlertsService.stopPeriodicSync?.();
    await resolvedDidimdolPushReceiverService.stop?.();
    await resolvedApnsClient.close();
    if (ownedPrismaConnection) {
      await ownedPrismaConnection.close();
    }
  });

  return app;
}
