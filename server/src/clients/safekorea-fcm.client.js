import { randomUUID } from 'node:crypto';
import { createRequire } from 'node:module';

const requireModule = createRequire(import.meta.url);
const { register: defaultRegisterPushCredentials } = requireModule('push-receiver-v2');
const PushReceiverClient = requireModule('push-receiver-v2/src/client.js');

export const SAFEKOREA_FIREBASE_CONFIG = Object.freeze({
  apiKey: 'AIzaSyDw6SBdwk9vjK_vuiw4ycPnBpr7FQERBh4',
  appID: '1:977105335379:ios:22a4a820d2d5ca920b02a6',
  projectID: 'newsafekorea',
});

export const SAFEKOREA_MOBILE_REGISTRATION_URL =
  'https://nmepv.safekorea.go.kr/safekorea-eng/mobileCmmn/updateDisasterMobileInfo.do';

const DEFAULT_REGISTRATION_TIMEOUT_MS = 15_000;

export function isPushCredentials(candidate) {
  if (!candidate || typeof candidate !== 'object' || Array.isArray(candidate)) {
    return false;
  }

  const { keys, gcm, fcm } = candidate;
  if (!keys || typeof keys !== 'object' || Array.isArray(keys)) {
    return false;
  }
  if (!gcm || typeof gcm !== 'object' || Array.isArray(gcm)) {
    return false;
  }
  if (!fcm || typeof fcm !== 'object' || Array.isArray(fcm)) {
    return false;
  }

  return (
    typeof keys.privateKey === 'string' &&
    keys.privateKey.length > 0 &&
    typeof keys.authSecret === 'string' &&
    keys.authSecret.length > 0 &&
    (typeof gcm.androidId === 'string' || typeof gcm.androidId === 'number') &&
    (typeof gcm.securityToken === 'string' || typeof gcm.securityToken === 'number') &&
    typeof fcm.token === 'string' &&
    fcm.token.trim().length > 0
  );
}

export class SafekoreaFcmClient {
  constructor({
    registerFn = defaultRegisterPushCredentials,
    listenFn = null,
    fetchFn = globalThis.fetch,
    firebaseConfig = SAFEKOREA_FIREBASE_CONFIG,
    registrationUrl = SAFEKOREA_MOBILE_REGISTRATION_URL,
    registrationTimeoutMs = DEFAULT_REGISTRATION_TIMEOUT_MS,
  } = {}) {
    this.registerFn = registerFn;
    this.listenFn = listenFn;
    this.fetchFn = fetchFn;
    this.firebaseConfig = firebaseConfig;
    this.registrationUrl = registrationUrl;
    this.registrationTimeoutMs = registrationTimeoutMs;
  }

  async registerTokenWithSafekorea(fcmToken) {
    if (typeof fcmToken !== 'string' || fcmToken.trim().length === 0) {
      throw new Error('fcmToken must be a non-empty string');
    }

    const formBody = new URLSearchParams({
      uuid: randomUUID(),
      platformId: '2',
      deviceModel: 'iPhone11,2',
      osVersion: '17.0',
      appVersion: '1.1.11',
      fcmToken: fcmToken.trim(),
      weatherPushRcvYn: 'N',
      disasterPushRcvYn: 'Y',
      rcvBAddrCdD: '00000',
      rcvBAddrCdW: '',
    });

    const response = await this.fetchFn(this.registrationUrl, {
      method: 'POST',
      headers: {
        'user-agent': 'Dart/3.11 (dart:io)',
        'content-type': 'application/x-www-form-urlencoded',
      },
      body: formBody,
      signal: AbortSignal.timeout(this.registrationTimeoutMs),
    });

    if (!response.ok) {
      throw new Error(
        `Failed to register SafeKorea FCM token: ${response.status} ${response.statusText}`,
      );
    }

    const responsePayload = await response.json();
    const responseStatus =
      responsePayload && typeof responsePayload === 'object' ? responsePayload.status : undefined;

    if (responseStatus !== 'success') {
      throw new Error(`SafeKorea FCM token registration failed: ${String(responseStatus)}`);
    }
  }

  async createAndRegisterCredentials() {
    const credentials = await this.registerFn({
      firebase: this.firebaseConfig,
      vapidKey: '',
    });

    if (!isPushCredentials(credentials)) {
      throw new Error('Generated FCM push credentials are invalid');
    }

    await this.registerTokenWithSafekorea(credentials.fcm.token);
    return credentials;
  }

  async startListening({
    credentials,
    persistentIds = [],
    onNotification,
    onConnect = null,
    onDisconnect = null,
    onError = null,
  }) {
    if (!isPushCredentials(credentials)) {
      throw new Error('Valid FCM push credentials are required to start listening');
    }

    if (typeof this.listenFn === 'function') {
      const customClient = await this.listenFn(
        {
          ...credentials,
          persistentIds: Array.isArray(persistentIds) ? [...persistentIds] : [],
        },
        onNotification,
      );
      if (customClient && typeof customClient.on === 'function') {
        if (onConnect) {
          customClient.on('connect', onConnect);
        }
        if (onDisconnect) {
          customClient.on('disconnect', onDisconnect);
        }
      }
      return customClient;
    }

    const normalizedCredentials = {
      ...credentials,
      gcm: {
        ...credentials.gcm,
        androidId: String(credentials.gcm.androidId),
        securityToken: String(credentials.gcm.securityToken),
      },
    };

    const client = new PushReceiverClient(
      normalizedCredentials,
      Array.isArray(persistentIds) ? [...persistentIds] : [],
    );

    client.on('ON_NOTIFICATION_RECEIVED', onNotification);
    if (onConnect) {
      client.on('connect', onConnect);
    }
    if (onDisconnect) {
      client.on('disconnect', onDisconnect);
    }

    const rawConnect = client.connect.bind(client);
    const rawDestroy = client.destroy.bind(client);
    let destroyed = false;
    let initialAttempt = true;

    client.connect = async () => {
      if (destroyed) {
        return;
      }
      if (initialAttempt) {
        initialAttempt = false;
        await rawConnect();
        return;
      }

      try {
        await rawConnect();
      } catch (reconnectError) {
        onError?.(reconnectError);
        if (!destroyed) {
          client._retry();
        }
      }
    };

    client.destroy = () => {
      destroyed = true;
      rawDestroy();
    };

    try {
      await client.connect();
    } catch (initialError) {
      client.destroy();
      throw initialError;
    }

    return client;
  }
}
