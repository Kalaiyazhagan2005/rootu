import crypto from 'crypto';
import {
  db,
  TripMemberDetailedRecord,
  TripRecord,
  TripWithMembership,
} from '../database/db';

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const INVITE_TTL_MS = 7 * 24 * 60 * 60 * 1000;

function httpError(status: number, message: string): Error & { status: number } {
  const err: any = new Error(message);
  err.status = status;
  return err;
}

function generateJoinCode(length: number = 8): string {
  const bytes = crypto.randomBytes(length);
  let out = '';
  for (let i = 0; i < length; i++) {
    out += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
  }
  return out;
}

export interface TripInvitePayload {
  tripId: string;
  title: string;
  joinCode: string;
  deepLink: string;
  shareUrl: string;
  shareMessage: string;
  expiresAt: string | null;
}

export class TripsService {
  private buildInvitePayload(trip: TripRecord, basePublicUrl?: string): TripInvitePayload {
    const host = (basePublicUrl || process.env.PUBLIC_WEB_URL || 'https://rootu.app').replace(/\/$/, '');
    const shareUrl = `${host}/join/${trip.joinCode}`;
    const deepLink = `rootu://join/${trip.joinCode}`;
    const destText = trip.destinationName ? ` to ${trip.destinationName}` : '';
    const shareMessage =
      `Join my group trip "${trip.title}"${destText} on RootU.\n` +
      `Invite link: ${shareUrl}\n` +
      `Join code: ${trip.joinCode}`;

    return {
      tripId: trip.id,
      title: trip.title,
      joinCode: trip.joinCode,
      deepLink,
      shareUrl,
      shareMessage,
      expiresAt: trip.inviteExpiresAt ? trip.inviteExpiresAt.toISOString() : null,
    };
  }

  private async requireMember(tripId: string, userId: string): Promise<{ trip: TripRecord; role: string }> {
    const trip = await db.findTripById(tripId);
    if (!trip || !trip.isActive) {
      throw httpError(404, 'Group trip not found');
    }
    const role = await db.getTripMemberRole(tripId, userId);
    if (!role) {
      throw httpError(403, 'You are not a member of this group trip');
    }
    return { trip, role };
  }

  private async requireAdmin(tripId: string, userId: string): Promise<TripRecord> {
    const { trip, role } = await this.requireMember(tripId, userId);
    if (role !== 'ADMIN' && role !== 'CREATOR') {
      throw httpError(403, 'Only group admins can perform this action');
    }
    return trip;
  }

  public async createTrip(
    creatorId: string,
    data: {
      title: string;
      destinationName?: string;
      description?: string;
      friendIds?: string[];
    }
  ): Promise<{ trip: TripRecord; members: TripMemberDetailedRecord[]; invite: TripInvitePayload }> {
    const creator = await db.findUserById(creatorId);
    if (!creator || !creator.isActive) {
      throw httpError(404, 'Creator account not found');
    }

    const joinCode = generateJoinCode(8);
    const trip = await db.createTrip({
      title: data.title.trim(),
      joinCode,
      creatorId,
      destinationName: data.destinationName?.trim() || null,
      description: data.description?.trim() || null,
      inviteExpiresAt: new Date(Date.now() + INVITE_TTL_MS),
    });

    // Only accepted friends can be added directly during group creation
    if (data.friendIds && data.friendIds.length > 0) {
      const uniqueFriendIds = Array.from(new Set(data.friendIds)).filter((id) => id !== creatorId);
      for (const friendId of uniqueFriendIds) {
        const isFriend = await db.areUsersFriends(creatorId, friendId);
        if (isFriend) {
          await db.addTripMember(trip.id, friendId, 'RIDER');
        }
      }
    }

    await db.createChatMessage({
      roomType: 'TRIP',
      tripId: trip.id,
      senderId: creatorId,
      messageType: 'SYSTEM',
      body: `${creator.fullName} created "${trip.title}"`,
    });

    const members = await db.getTripMembersDetailed(trip.id);
    return {
      trip,
      members,
      invite: this.buildInvitePayload(trip),
    };
  }

  public async listMyTrips(userId: string): Promise<TripWithMembership[]> {
    return db.listTripsForUser(userId);
  }

  public async getTripDetail(
    tripId: string,
    userId: string,
    basePublicUrl?: string
  ): Promise<{
    trip: TripRecord;
    myRole: string;
    members: TripMemberDetailedRecord[];
    invite: TripInvitePayload;
  }> {
    const { trip, role } = await this.requireMember(tripId, userId);
    const members = await db.getTripMembersDetailed(tripId);
    return {
      trip,
      myRole: role,
      members,
      invite: this.buildInvitePayload(trip, basePublicUrl),
    };
  }

  public async addFriendToTrip(
    tripId: string,
    actorUserId: string,
    friendUserId: string
  ): Promise<TripMemberDetailedRecord[]> {
    await this.requireAdmin(tripId, actorUserId);

    const target = await db.findUserById(friendUserId);
    if (!target || !target.isActive) {
      throw httpError(404, 'Friend account not found');
    }

    const alreadyMember = await db.isTripMember(tripId, friendUserId);
    if (alreadyMember) {
      throw httpError(409, 'User is already in this group trip');
    }

    const areFriends = await db.areUsersFriends(actorUserId, friendUserId);
    if (!areFriends) {
      throw httpError(403, 'You can only add accepted friends directly. Share an invite link for others.');
    }

    await db.addTripMember(tripId, friendUserId, 'RIDER');
    await db.createChatMessage({
      roomType: 'TRIP',
      tripId,
      senderId: actorUserId,
      messageType: 'SYSTEM',
      body: `${target.fullName} joined the group trip`,
    });

    return db.getTripMembersDetailed(tripId);
  }

  public async updateMemberRole(
    tripId: string,
    actorUserId: string,
    targetUserId: string,
    role: 'ADMIN' | 'RIDER'
  ): Promise<TripMemberDetailedRecord[]> {
    const trip = await this.requireAdmin(tripId, actorUserId);

    if (targetUserId === trip.creatorId && role !== 'ADMIN') {
      throw httpError(403, 'The trip organizer cannot be demoted from Admin');
    }

    const updated = await db.updateTripMemberRole(tripId, targetUserId, role);
    if (!updated) {
      throw httpError(404, 'Member not found in this group trip');
    }

    const targetUser = await db.findUserById(targetUserId);
    await db.createChatMessage({
      roomType: 'TRIP',
      tripId,
      senderId: actorUserId,
      messageType: 'SYSTEM',
      body:
        role === 'ADMIN'
          ? `${targetUser?.fullName || 'Member'} is now a group admin`
          : `${targetUser?.fullName || 'Member'} is no longer a group admin`,
    });

    return db.getTripMembersDetailed(tripId);
  }

  public async removeMember(
    tripId: string,
    actorUserId: string,
    targetUserId: string
  ): Promise<{ removed: boolean; members: TripMemberDetailedRecord[] }> {
    const { trip, role } = await this.requireMember(tripId, actorUserId);
    const isSelfLeave = actorUserId === targetUserId;

    if (!isSelfLeave && role !== 'ADMIN' && role !== 'CREATOR') {
      throw httpError(403, 'Only group admins can remove other members');
    }

    if (!isSelfLeave && targetUserId === trip.creatorId) {
      throw httpError(403, 'The trip organizer cannot be removed by another admin');
    }

    if (isSelfLeave && targetUserId === trip.creatorId) {
      const members = await db.getTripMembers(tripId);
      const otherAdmins = members.filter((m) => m.userId !== targetUserId && m.role === 'ADMIN');
      if (members.length > 1 && otherAdmins.length === 0) {
        throw httpError(400, 'Promote another friend to Admin before leaving the group trip');
      }
    }

    const removed = await db.removeTripMember(tripId, targetUserId);
    if (!removed) {
      throw httpError(404, 'Member not found in this group trip');
    }

    const targetUser = await db.findUserById(targetUserId);
    await db.createChatMessage({
      roomType: 'TRIP',
      tripId,
      senderId: actorUserId,
      messageType: 'SYSTEM',
      body: isSelfLeave
        ? `${targetUser?.fullName || 'A rider'} left the group trip`
        : `${targetUser?.fullName || 'A rider'} was removed from the group trip`,
    });

    const members = await db.getTripMembersDetailed(tripId);
    return { removed: true, members };
  }

  public async regenerateInvite(
    tripId: string,
    actorUserId: string,
    basePublicUrl?: string
  ): Promise<TripInvitePayload> {
    await this.requireAdmin(tripId, actorUserId);
    const newCode = generateJoinCode(8);
    const newExpiry = new Date(Date.now() + INVITE_TTL_MS);
    const updated = await db.regenerateTripInvite(tripId, newCode, newExpiry);
    if (!updated) {
      throw httpError(404, 'Group trip not found');
    }
    return this.buildInvitePayload(updated, basePublicUrl);
  }

  public async previewInvite(code: string) {
    const trip = await db.findTripByJoinCode(code);
    if (!trip || !trip.isActive) {
      throw httpError(404, 'Invite link is invalid or trip is closed');
    }

    const isExpired = Boolean(trip.inviteExpiresAt && trip.inviteExpiresAt.getTime() < Date.now());
    const [creator, members] = await Promise.all([
      db.findUserById(trip.creatorId),
      db.getTripMembers(trip.id),
    ]);

    return {
      tripId: trip.id,
      title: trip.title,
      destinationName: trip.destinationName ?? null,
      description: trip.description ?? null,
      organizerName: creator?.fullName || 'RootU Rider',
      memberCount: members.length,
      expiresAt: trip.inviteExpiresAt ? trip.inviteExpiresAt.toISOString() : null,
      isExpired,
    };
  }

  public async joinTripByCode(
    userId: string,
    code: string
  ): Promise<{ trip: TripRecord; members: TripMemberDetailedRecord[] }> {
    const trip = await db.findTripByJoinCode(code);
    if (!trip || !trip.isActive) {
      throw httpError(404, 'Invalid or inactive trip invite code');
    }

    if (trip.inviteExpiresAt && trip.inviteExpiresAt.getTime() < Date.now()) {
      throw httpError(410, 'This invite link has expired. Ask a group admin for a new invite.');
    }

    const user = await db.findUserById(userId);
    if (!user || !user.isActive) {
      throw httpError(404, 'User account not found');
    }

    const alreadyMember = await db.isTripMember(trip.id, userId);
    if (!alreadyMember) {
      await db.addTripMember(trip.id, userId, 'RIDER');
      await db.createChatMessage({
        roomType: 'TRIP',
        tripId: trip.id,
        senderId: userId,
        messageType: 'SYSTEM',
        body: `${user.fullName} joined via invite link`,
      });
    }

    const members = await db.getTripMembersDetailed(trip.id);
    return { trip, members };
  }
}

export const tripsService = new TripsService();

