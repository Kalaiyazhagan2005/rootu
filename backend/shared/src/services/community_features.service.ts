import {
  db,
  GeofenceAlarmRecord,
  PhotoPinCategory,
  PhotoPinRecord,
  PhotoPinVisibility,
  UserNotificationRecord,
} from '../database/db';

export class FeatureError extends Error {
  public readonly statusCode: number;

  constructor(message: string, statusCode: number = 400) {
    super(message);
    this.statusCode = statusCode;
    this.name = 'FeatureError';
  }
}

export class CommunityFeaturesService {
  // --- Geofence Alarms ---
  public async listGeofences(userId: string): Promise<GeofenceAlarmRecord[]> {
    return db.listGeofenceAlarms(userId);
  }

  public async createGeofence(
    userId: string,
    input: {
      placeName: string;
      latitude: number;
      longitude: number;
      radiusMeters: number;
      alarmType: 'ARRIVAL' | 'DEPARTURE';
    }
  ): Promise<GeofenceAlarmRecord> {
    return db.createGeofenceAlarm({
      userId,
      placeName: input.placeName,
      latitude: input.latitude,
      longitude: input.longitude,
      radiusMeters: input.radiusMeters,
      alarmType: input.alarmType,
    });
  }

  public async updateGeofence(
    alarmId: string,
    userId: string,
    updates: { isActive?: boolean; triggered?: boolean }
  ): Promise<GeofenceAlarmRecord> {
    const updated = await db.updateGeofenceAlarm(alarmId, userId, updates);
    if (!updated) {
      throw new FeatureError('Geofence alarm not found', 404);
    }
    return updated;
  }

  public async deleteGeofence(alarmId: string, userId: string): Promise<void> {
    const ok = await db.deleteGeofenceAlarm(alarmId, userId);
    if (!ok) {
      throw new FeatureError('Geofence alarm not found', 404);
    }
  }

  // --- Photo Map Pins & Moderation ---
  public async createPhotoPin(
    userId: string,
    input: {
      title: string;
      caption?: string;
      category: PhotoPinCategory;
      latitude: number;
      longitude: number;
      imageUrl?: string;
      visibility: PhotoPinVisibility;
      tripId?: string;
    }
  ): Promise<PhotoPinRecord> {
    if (input.visibility === 'TRIP') {
      if (!input.tripId) {
        throw new FeatureError('tripId is required when pin visibility is TRIP', 400);
      }
      const member = await db.isTripMember(input.tripId, userId);
      if (!member) {
        throw new FeatureError('You must be a member of that trip to attach a pin', 403);
      }
    }

    return db.createPhotoPin({
      userId,
      title: input.title,
      caption: input.caption ?? null,
      category: input.category,
      latitude: input.latitude,
      longitude: input.longitude,
      imageUrl: input.imageUrl ?? null,
      visibility: input.visibility,
      tripId: input.tripId ?? null,
    });
  }

  public async listNearbyPhotoPins(
    userId: string,
    lat: number,
    lng: number,
    radiusKm: number
  ): Promise<PhotoPinRecord[]> {
    return db.listNearbyPhotoPins(userId, lat, lng, radiusKm);
  }

  public async deletePhotoPin(pinId: string, userId: string): Promise<void> {
    const res = await db.deletePhotoPin(pinId, userId);
    if (res === 'NOT_FOUND') throw new FeatureError('Photo pin not found', 404);
    if (res === 'FORBIDDEN') throw new FeatureError('Only the pin creator can delete this pin', 403);
  }

  public async reportPhotoPin(
    pinId: string,
    reporterId: string,
    reason: string
  ): Promise<{ hidden: boolean }> {
    const res = await db.reportPhotoPin(pinId, reporterId, reason, 3);
    if (!res.exists) throw new FeatureError('Photo pin not found', 404);
    return { hidden: res.hidden };
  }

  // --- Notifications & Push Tokens ---
  public async registerPushToken(
    userId: string,
    platform: 'ANDROID' | 'IOS' | 'WEB',
    pushToken: string
  ) {
    return db.upsertPushToken(userId, platform, pushToken);
  }

  public async removePushToken(userId: string, pushToken: string) {
    await db.deactivatePushToken(userId, pushToken);
  }

  public async listNotifications(userId: string): Promise<UserNotificationRecord[]> {
    return db.listUserNotifications(userId, 50);
  }

  public async markNotificationRead(notificationId: string, userId: string): Promise<void> {
    const ok = await db.markNotificationRead(notificationId, userId);
    if (!ok) throw new FeatureError('Notification not found', 404);
  }

  // --- User Profile & Compliance ---
  public async getProfile(userId: string) {
    const user = await db.findUserById(userId);
    if (!user) throw new FeatureError('User not found', 404);
    return {
      id: user.id,
      phoneE164: user.phoneE164,
      fullName: user.fullName,
      username: user.username ?? null,
      termsAcceptedAt: user.termsAcceptedAt.toISOString(),
      createdAt: user.createdAt.toISOString(),
    };
  }

  public async updateProfile(
    userId: string,
    input: { fullName?: string; username?: string }
  ) {
    if (!input.fullName && !input.username) {
      throw new FeatureError('Provide fullName or username to update', 400);
    }

    if (input.username) {
      if (!/^[a-zA-Z0-9_]{3,24}$/.test(input.username.trim())) {
        throw new FeatureError(
          'Username must be 3-24 characters using only letters, numbers, and underscores',
          400
        );
      }
      await db.updateUsername(userId, input.username);
    }

    if (input.fullName) {
      await db.updateUserFullName(userId, input.fullName);
    }

    return this.getProfile(userId);
  }

  public async deactivateAccount(userId: string): Promise<void> {
    const ok = await db.deactivateUserAccount(userId);
    if (!ok) throw new FeatureError('Account not found', 404);
  }
}

export const communityFeaturesService = new CommunityFeaturesService();
