import { DEFAULT_MAX_PERSISTENT_IDS } from '../../src/db/fcm-receiver.repository.js';

export class InMemoryFcmReceiverRepository {
  constructor({ initialCredentials = null, initialPersistentIds = [] } = {}) {
    this.credentials = initialCredentials ? structuredClone(initialCredentials) : null;
    this.processedMessages = new Map();

    let offsetMs = 0;
    for (const persistentId of initialPersistentIds) {
      if (typeof persistentId === 'string' && persistentId.trim().length > 0) {
        this.processedMessages.set(persistentId.trim(), {
          persistentId: persistentId.trim(),
          fcmMessageId: null,
          receivedAtMs: Date.now() + offsetMs,
        });
        offsetMs += 1;
      }
    }
  }

  async getCredentials() {
    return this.credentials ? structuredClone(this.credentials) : null;
  }

  async saveCredentials(credentials) {
    const fcmToken = credentials?.fcm?.token;
    if (typeof fcmToken !== 'string' || fcmToken.trim().length === 0) {
      throw new Error('Cannot persist FCM credentials without a valid fcm.token');
    }
    this.credentials = structuredClone(credentials);
  }

  async listRecentPersistentIds(limit = DEFAULT_MAX_PERSISTENT_IDS) {
    return Array.from(this.processedMessages.values())
      .sort((first, second) => second.receivedAtMs - first.receivedAtMs)
      .slice(0, limit)
      .map((entry) => entry.persistentId);
  }

  async recordProcessedMessage({ persistentId, fcmMessageId = null }) {
    const trimmedPersistentId = typeof persistentId === 'string' ? persistentId.trim() : '';
    if (trimmedPersistentId.length === 0 || this.processedMessages.has(trimmedPersistentId)) {
      return false;
    }

    this.processedMessages.set(trimmedPersistentId, {
      persistentId: trimmedPersistentId,
      fcmMessageId,
      receivedAtMs: Date.now() + this.processedMessages.size,
    });
    return true;
  }

  async seedPersistentIds(persistentIds) {
    let insertedCount = 0;
    for (const persistentId of persistentIds) {
      const added = await this.recordProcessedMessage({ persistentId });
      if (added) {
        insertedCount += 1;
      }
    }
    return insertedCount;
  }

  async pruneOldProcessedMessages(keepLatest = DEFAULT_MAX_PERSISTENT_IDS) {
    const ordered = Array.from(this.processedMessages.values()).sort(
      (first, second) => second.receivedAtMs - first.receivedAtMs,
    );
    const staleEntries = ordered.slice(keepLatest);
    for (const staleEntry of staleEntries) {
      this.processedMessages.delete(staleEntry.persistentId);
    }
    return staleEntries.length;
  }
}
