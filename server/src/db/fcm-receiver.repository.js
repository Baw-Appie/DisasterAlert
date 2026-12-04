export const SINGLETON_FCM_CREDENTIAL_ID = 'safekorea_default';
export const DEFAULT_MAX_PERSISTENT_IDS = 2_000;

export class FcmReceiverRepository {
  constructor(prismaClient) {
    this.prisma = prismaClient;
  }

  async getCredentials() {
    const credentialRecord = await this.prisma.fcmReceiverCredential.findUnique({
      where: { id: SINGLETON_FCM_CREDENTIAL_ID },
    });
    if (!credentialRecord) {
      return null;
    }
    return credentialRecord.credentialsJson;
  }

  async saveCredentials(credentials) {
    const fcmToken = credentials?.fcm?.token;
    if (typeof fcmToken !== 'string' || fcmToken.trim().length === 0) {
      throw new Error('Cannot persist FCM credentials without a valid fcm.token');
    }

    await this.prisma.fcmReceiverCredential.upsert({
      where: { id: SINGLETON_FCM_CREDENTIAL_ID },
      create: {
        id: SINGLETON_FCM_CREDENTIAL_ID,
        fcmToken: fcmToken.trim(),
        credentialsJson: credentials,
      },
      update: {
        fcmToken: fcmToken.trim(),
        credentialsJson: credentials,
      },
    });
  }

  async listRecentPersistentIds(limit = DEFAULT_MAX_PERSISTENT_IDS) {
    if (!Number.isInteger(limit) || limit <= 0) {
      return [];
    }

    const records = await this.prisma.fcmProcessedMessage.findMany({
      orderBy: { receivedAt: 'desc' },
      take: limit,
      select: { persistentId: true },
    });

    return records.map((record) => record.persistentId);
  }

  async recordProcessedMessage({ persistentId, fcmMessageId = null }) {
    const trimmedPersistentId = typeof persistentId === 'string' ? persistentId.trim() : '';
    if (trimmedPersistentId.length === 0) {
      return false;
    }

    const insertResult = await this.prisma.fcmProcessedMessage.createMany({
      ['data']: [
        {
          persistentId: trimmedPersistentId,
          fcmMessageId:
            typeof fcmMessageId === 'string' && fcmMessageId.trim().length > 0
              ? fcmMessageId.trim()
              : null,
        },
      ],
      skipDuplicates: true,
    });

    return insertResult.count > 0;
  }

  async seedPersistentIds(persistentIds) {
    if (!Array.isArray(persistentIds) || persistentIds.length === 0) {
      return 0;
    }

    const uniqueIds = Array.from(
      new Set(
        persistentIds
          .filter((idValue) => typeof idValue === 'string')
          .map((idValue) => idValue.trim())
          .filter((idValue) => idValue.length > 0),
      ),
    );

    if (uniqueIds.length === 0) {
      return 0;
    }

    const insertResult = await this.prisma.fcmProcessedMessage.createMany({
      ['data']: uniqueIds.map((persistentId) => ({
        persistentId,
        fcmMessageId: null,
      })),
      skipDuplicates: true,
    });

    return insertResult.count;
  }

  async pruneOldProcessedMessages(keepLatest = DEFAULT_MAX_PERSISTENT_IDS) {
    if (!Number.isInteger(keepLatest) || keepLatest < 1) {
      return 0;
    }

    const staleRows = await this.prisma.fcmProcessedMessage.findMany({
      orderBy: { receivedAt: 'desc' },
      skip: keepLatest,
      take: 500,
      select: { persistentId: true },
    });

    if (staleRows.length === 0) {
      return 0;
    }

    const deletionResult = await this.prisma.fcmProcessedMessage.deleteMany({
      where: {
        persistentId: {
          in: staleRows.map((row) => row.persistentId),
        },
      },
    });

    return deletionResult.count;
  }
}
