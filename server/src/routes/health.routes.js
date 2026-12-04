export async function registerHealthRoutes(
  fastify,
  { deviceRepository, didimdolPushReceiverService = null },
) {
  fastify.get('/health', async (_request, reply) => {
    const databaseAlive = await deviceRepository.ping();
    if (!databaseAlive) {
      return reply.code(503).send({ status: 'unavailable' });
    }

    if (didimdolPushReceiverService?.isActive) {
      if (!didimdolPushReceiverService.isReady) {
        return reply.code(503).send({
          status: 'starting',
          receiver: didimdolPushReceiverService.status,
        });
      }

      return reply.code(200).send({
        status: 'ok',
        receiver: 'listening',
      });
    }

    return reply.code(200).send({ status: 'ok' });
  });
}
