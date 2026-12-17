import Redis from 'ioredis';
import { config } from '../config/env';
import { ChatMessageRecord } from '../database/db';

/**
 * Lightweight optional Redis Pub/Sub publisher used by Core API REST endpoints
 * to broadcast live chat & trip events to connected Realtime Gateway WebSocket clients.
 * Failures never block REST writes (PostgreSQL remains the source of truth).
 */
class RealtimeBridge {
  private pubClient: Redis | null = null;
  private isUnavailable = false;

  private ensureClient(): Redis | null {
    if (this.isUnavailable || !config.redis.url) return null;
    if (this.pubClient) return this.pubClient;

    try {
      this.pubClient = new Redis(config.redis.url, {
        lazyConnect: true,
        maxRetriesPerRequest: 1,
        retryStrategy: () => null,
        enableOfflineQueue: false,
      });
      this.pubClient.on('error', () => {
        this.isUnavailable = true;
      });
      return this.pubClient;
    } catch {
      this.isUnavailable = true;
      return null;
    }
  }

  public async publishTripChat(tripId: string, msg: ChatMessageRecord): Promise<void> {
    await this.safePublish(
      `rootu:trip:${tripId}:chat`,
      JSON.stringify({
        type: 'chat:trip_message',
        tripId,
        message: msg,
      })
    );
  }

  public async publishStrangerTripChat(strangerTripId: string, msg: ChatMessageRecord): Promise<void> {
    await this.safePublish(
      `rootu:stranger_trip:${strangerTripId}:chat`,
      JSON.stringify({
        type: 'chat:stranger_message',
        strangerTripId,
        message: msg,
      })
    );
  }

  public async publishStrangerTripUserRemoved(
    strangerTripId: string,
    targetUserId: string
  ): Promise<void> {
    await this.safePublish(
      `rootu:stranger_trip:${strangerTripId}:alerts`,
      JSON.stringify({
        type: 'stranger_trip:member_removed',
        strangerTripId,
        targetUserId,
        timestamp: Date.now(),
      })
    );
  }

  public async publishUserEvent(userId: string, payload: Record<string, any>): Promise<void> {
    await this.safePublish(`rootu:user:${userId}:dm`, JSON.stringify(payload));
  }

  public async publishDirectMessage(
    senderId: string,
    recipientId: string,
    msg: ChatMessageRecord
  ): Promise<void> {
    const payload = JSON.stringify({
      type: 'chat:dm_message',
      peerId: senderId,
      recipientId,
      message: msg,
    });
    await this.safePublish(`rootu:user:${recipientId}:dm`, payload);
    await this.safePublish(`rootu:user:${senderId}:dm`, payload);
  }

  public async publishTripMemberRemoved(tripId: string, targetUserId: string): Promise<void> {
    await this.safePublish(
      `rootu:trip:${tripId}:alerts`,
      JSON.stringify({
        type: 'trip:member_removed',
        tripId,
        targetUserId,
        timestamp: Date.now(),
      })
    );
  }

  private async safePublish(channel: string, payload: string): Promise<void> {
    const client = this.ensureClient();
    if (!client) return;
    try {
      if (client.status === 'wait') {
        await client.connect();
      }
      if (client.status === 'ready') {
        await client.publish(channel, payload);
      }
    } catch {
      // Non-fatal: clients still retrieve persisted history from PostgreSQL
    }
  }

  public async close(): Promise<void> {
    if (this.pubClient) {
      try {
        await this.pubClient.quit();
      } catch {
        this.pubClient.disconnect();
      }
      this.pubClient = null;
    }
  }
}

export const realtimeBridge = new RealtimeBridge();

