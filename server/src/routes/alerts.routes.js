import rateLimit from '@fastify/rate-limit';

const ALERTS_READ_RATE_LIMIT_MAX = 120;
const ONE_MINUTE_MS = 60_000;

export async function registerAlertRoutes(
  fastify,
  {
    alertsController,
    alertsRateLimitMax = ALERTS_READ_RATE_LIMIT_MAX,
    rateLimitWindowMs = ONE_MINUTE_MS,
  },
) {
  await fastify.register(async function alertReadRoutes(alertsScope) {
    await alertsScope.register(rateLimit, {
      global: true,
      max: alertsRateLimitMax,
      timeWindow: rateLimitWindowMs,
      keyGenerator: (request) => request.ip,
    });

    for (const prefix of ['/api/alerts', '/v1/alerts']) {
      alertsScope.get(prefix, (request, reply) => alertsController.listAlerts(request, reply));

      alertsScope.get(`${prefix}/search`, (request, reply) =>
        alertsController.searchAlerts(request, reply),
      );

      alertsScope.get(`${prefix}/:id`, (request, reply) =>
        alertsController.getAlertDetail(request, reply),
      );
    }
  });
}
