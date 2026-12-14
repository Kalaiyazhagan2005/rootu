import { ChatMessageRecord, DatabaseStore, db } from '../database/db';

function httpError(status: number, message: string): Error & { status: number } {
  const err: any = new Error(message);
  err.status = status;
  return err;
}

export class ChatService {
  public async getTripMessages(tripId: string, userId: string, limit: number = 50): Promise<ChatMessageRecord[]> {
    const trip = await db.findTripById(tripId);
    if (!trip || !trip.isActive) {
      throw httpError(404, 'Group trip not found');
    }

    const isMember = await db.isTripMember(tripId, userId);
    if (!isMember) {
      throw httpError(403, 'You must be a member of this group trip to view chat messages');
    }

    return db.getTripMessages(tripId, Math.min(Math.max(limit, 1), 100));
  }

  public async sendTripMessage(tripId: string, userId: string, body: string): Promise<ChatMessageRecord> {
    const trip = await db.findTripById(tripId);
    if (!trip || !trip.isActive) {
      throw httpError(404, 'Group trip not found');
    }

    const isMember = await db.isTripMember(tripId, userId);
    if (!isMember) {
      throw httpError(403, 'You must be a member of this group trip to send messages');
    }

    return db.createChatMessage({
      roomType: 'TRIP',
      tripId,
      senderId: userId,
      messageType: 'TEXT',
      body: body.trim(),
    });
  }

  public async getDmMessages(userId: string, friendId: string, limit: number = 50): Promise<ChatMessageRecord[]> {
    const areFriends = await db.areUsersFriends(userId, friendId);
    if (!areFriends) {
      throw httpError(403, 'You can only view direct messages with accepted friends');
    }

    return db.getDmMessages(userId, friendId, Math.min(Math.max(limit, 1), 100));
  }

  public async sendDmMessage(userId: string, friendId: string, body: string): Promise<ChatMessageRecord> {
    if (userId === friendId) {
      throw httpError(400, 'Cannot send a direct message to yourself');
    }

    const friend = await db.findUserById(friendId);
    if (!friend || !friend.isActive) {
      throw httpError(404, 'Friend account not found');
    }

    const areFriends = await db.areUsersFriends(userId, friendId);
    if (!areFriends) {
      throw httpError(403, 'Add this user as a friend first before sending direct messages');
    }

    return db.createChatMessage({
      roomType: 'DM',
      dmPairKey: DatabaseStore.makeDmPairKey(userId, friendId),
      senderId: userId,
      messageType: 'TEXT',
      body: body.trim(),
    });
  }
}

export const chatService = new ChatService();

