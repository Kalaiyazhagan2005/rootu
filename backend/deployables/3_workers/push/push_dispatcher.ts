import { config } from '../../../shared/src/config/env';
import { db, UserNotificationRecord } from '../../../shared/src/database/db';
import { realtimeBridge } from '../../../shared/src/services/realtime_bridge';
import { resilientTelecomRequest } from '../../../shared/src/services/sms_provider';

export class PushDispatcher {
  /**
   * Persists a user notification in PostgreSQL, broadcasts over Realtime Gateway WebSocket,
   * and forwards to registered FCM device tokens when FCM_SERVER_KEY is configured.
   */
  public static async notifyUser(params: {
    userId: string;
    category: string;
    title: string;
    body: string;
    data?: Record<string, any>;
  }): Promise<UserNotificationRecord> {
    let deliveryStatus = 'DELIVERED_IN_APP';
    const tokens = await db.listActivePushTokens(params.userId);

    if (config.push.fcmServerKey && tokens.length > 0 && process.env.NODE_ENV !== 'test') {
      let sentAny = false;
      for (const tokenRec of tokens) {
        try {
          const resp = await resilientTelecomRequest(
            'https://fcm.googleapis.com/fcm/send',
            {
              method: 'POST',
              headers: {
                Authorization: `key=${config.push.fcmServerKey}`,
                'Content-Type': 'application/json',
              },
              body: JSON.stringify({
                to: tokenRec.pushToken,
                notification: {
                  title: params.title,
                  body: params.body,
                },
                data: {
                  category: params.category,
                  ...(params.data || {}),
                },
              }),
              timeoutMs: 5000,
              maxRetries: 1,
            },
            'FCM Push'
          );
          if (resp.ok) sentAny = true;
        } catch {
          // Non-fatal: notification still saved in DB inbox and pushed via WebSocket
        }
      }
      if (sentAny) {
        deliveryStatus = 'SENT_FCM';
      }
    }

    const saved = await db.createUserNotification({
      userId: params.userId,
      category: params.category,
      title: params.title,
      body: params.body,
      data: params.data || {},
      deliveryStatus,
    });

    await realtimeBridge.publishUserEvent(params.userId, {
      type: 'notification:new',
      notification: saved,
    });

    return saved;
  }
}

