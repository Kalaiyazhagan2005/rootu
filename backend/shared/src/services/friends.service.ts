import { db, FriendWithProfile, PublicUserSummary } from '../database/db';
import { PhoneService } from './phone.service';

export type RelationshipStatus =
  | 'NONE'
  | 'FRIENDS'
  | 'PENDING_OUTGOING'
  | 'PENDING_INCOMING';

export interface UserSearchResult extends PublicUserSummary {
  relationshipStatus: RelationshipStatus;
}

function httpError(status: number, message: string): Error & { status: number } {
  const err: any = new Error(message);
  err.status = status;
  return err;
}

export class FriendsService {
  private async getRelationshipMap(userId: string): Promise<Map<string, RelationshipStatus>> {
    const friendships = await db.listFriendshipsForUser(userId);
    const map = new Map<string, RelationshipStatus>();
    for (const f of friendships) {
      if (f.status === 'ACCEPTED') {
        map.set(f.user.id, 'FRIENDS');
      } else if (f.direction === 'OUTGOING') {
        map.set(f.user.id, 'PENDING_OUTGOING');
      } else {
        map.set(f.user.id, 'PENDING_INCOMING');
      }
    }
    return map;
  }

  public async setUsername(userId: string, username: string): Promise<PublicUserSummary> {
    const updated = await db.updateUsername(userId, username);
    return {
      id: updated.id,
      fullName: updated.fullName,
      username: updated.username ?? null,
    };
  }

  public async searchUsers(query: string, currentUserId: string): Promise<UserSearchResult[]> {
    const trimmed = query.trim();
    if (trimmed.length < 2) {
      return [];
    }
    const [matches, relMap] = await Promise.all([
      db.searchUsers(trimmed, currentUserId, 25),
      this.getRelationshipMap(currentUserId),
    ]);

    return matches.map((u) => ({
      ...u,
      relationshipStatus: relMap.get(u.id) || 'NONE',
    }));
  }

  public async matchContacts(phones: string[], currentUserId: string): Promise<UserSearchResult[]> {
    const normalized: string[] = [];
    for (const raw of phones) {
      try {
        normalized.push(PhoneService.normalizeToE164(raw));
      } catch {
        // Ignore unparseable entries in phone address books
      }
    }
    if (normalized.length === 0) return [];

    const [matches, relMap] = await Promise.all([
      db.findUsersByPhones(normalized, currentUserId),
      this.getRelationshipMap(currentUserId),
    ]);

    return matches.map((u) => ({
      ...u,
      relationshipStatus: relMap.get(u.id) || 'NONE',
    }));
  }

  public async listFriends(userId: string): Promise<{
    friends: FriendWithProfile[];
    incomingRequests: FriendWithProfile[];
    outgoingRequests: FriendWithProfile[];
  }> {
    const all = await db.listFriendshipsForUser(userId);
    return {
      friends: all.filter((f) => f.status === 'ACCEPTED'),
      incomingRequests: all.filter((f) => f.status === 'PENDING' && f.direction === 'INCOMING'),
      outgoingRequests: all.filter((f) => f.status === 'PENDING' && f.direction === 'OUTGOING'),
    };
  }

  public async sendFriendRequest(
    requesterId: string,
    target: { targetUserId?: string; username?: string }
  ) {
    let targetUser = null;
    if (target.targetUserId) {
      targetUser = await db.findUserById(target.targetUserId);
    } else if (target.username) {
      targetUser = await db.findUserByUsername(target.username.replace(/^@/, ''));
    }

    if (!targetUser || !targetUser.isActive) {
      throw httpError(404, 'User not found');
    }

    if (targetUser.id === requesterId) {
      throw httpError(400, 'You cannot send a friend request to yourself');
    }

    const record = await db.upsertFriendRequest(requesterId, targetUser.id);
    return {
      friendshipId: record.id,
      status: record.status,
      user: {
        id: targetUser.id,
        fullName: targetUser.fullName,
        username: targetUser.username ?? null,
      },
    };
  }

  public async respondToRequest(
    currentUserId: string,
    requesterId: string,
    action: 'ACCEPT' | 'DECLINE' | 'BLOCK'
  ) {
    if (requesterId === currentUserId) {
      throw httpError(400, 'Invalid target user');
    }

    const existing = await db.getFriendshipBetween(currentUserId, requesterId);
    if (!existing) {
      if (action === 'BLOCK') {
        const targetUser = await db.findUserById(requesterId);
        if (!targetUser || !targetUser.isActive) {
          throw httpError(404, 'User not found');
        }
        const created = await db.upsertFriendRequest(currentUserId, requesterId);
        const blocked = await db.updateFriendshipStatus(created.id, 'BLOCKED');
        return { status: blocked.status, friendshipId: blocked.id };
      }
      throw httpError(404, 'Friend request not found');
    }

    if (action === 'DECLINE') {
      await db.removeFriendship(currentUserId, requesterId);
      return { status: 'DECLINED' as const };
    }

    if (action === 'ACCEPT') {
      if (existing.addresseeId !== currentUserId && existing.status === 'PENDING') {
        throw httpError(403, 'Only the recipient can accept a pending friend request');
      }
      const updated = await db.updateFriendshipStatus(existing.id, 'ACCEPTED');
      return { status: updated.status, friendshipId: updated.id };
    }

    const blocked = await db.updateFriendshipStatus(existing.id, 'BLOCKED');
    return { status: blocked.status, friendshipId: blocked.id };
  }

  public async removeFriend(currentUserId: string, peerUserId: string): Promise<{ removed: boolean }> {
    const removed = await db.removeFriendship(currentUserId, peerUserId);
    if (!removed) {
      throw httpError(404, 'Friendship or request not found');
    }
    return { removed: true };
  }
}

export const friendsService = new FriendsService();

