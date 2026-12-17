import { config } from '../config/env';
import {
  db,
  SafeRideContactSnapshot,
  SafeRideDispatchRecord,
  SafeRideSessionRecord,
  SafetyContactRecord,
} from '../database/db';
import { PhoneService } from './phone.service';
import { LiveSmsDispatcher } from './sms_provider';
import { PushDispatcher } from '../../../deployables/3_workers/push/push_dispatcher';

export class SafeRideError extends Error {
  public readonly statusCode: number;

  constructor(message: string, statusCode: number = 400) {
    super(message);
    this.statusCode = statusCode;
    this.name = 'SafeRideError';
  }
}

export class SafeRideService {
  private static readonly MAX_CONTACTS_PER_USER = 5;

  public async listContacts(userId: string): Promise<SafetyContactRecord[]> {
    return db.listSafetyContacts(userId);
  }

  public async addContact(
    userId: string,
    input: { name: string; phone: string; relationship?: string; isPrimary?: boolean }
  ): Promise<SafetyContactRecord> {
    const existing = await db.listSafetyContacts(userId);
    const phoneE164 = PhoneService.normalizeToE164(input.phone);

    const alreadyExists = existing.some((c) => c.phoneE164 === phoneE164);
    if (!alreadyExists && existing.length >= SafeRideService.MAX_CONTACTS_PER_USER) {
      throw new SafeRideError(
        `Maximum ${SafeRideService.MAX_CONTACTS_PER_USER} emergency contacts allowed`,
        400
      );
    }

    const user = await db.findUserById(userId);
    if (user && user.phoneE164 === phoneE164) {
      throw new SafeRideError('You cannot add your own phone number as an emergency contact', 400);
    }

    return db.createSafetyContact({
      userId,
      name: input.name.trim(),
      phoneE164,
      relationship: (input.relationship || 'Emergency Contact').trim(),
      isPrimary: Boolean(input.isPrimary || existing.length === 0),
    });
  }

  public async removeContact(contactId: string, userId: string): Promise<void> {
    const deleted = await db.deleteSafetyContact(contactId, userId);
    if (!deleted) {
      throw new SafeRideError('Emergency contact not found', 404);
    }
  }

  public async startSession(
    userId: string,
    input: {
      checkinIntervalMinutes?: number;
      contactIds?: string[];
      latitude?: number;
      longitude?: number;
      locationLabel?: string;
      note?: string;
    }
  ): Promise<SafeRideSessionRecord> {
    const active = await db.getActiveSafeRideSession(userId);
    if (active) {
      throw new SafeRideError(
        'An active Safe Ride session is already running. Check in or stop the current ride first.',
        409
      );
    }

    const savedContacts = await db.listSafetyContacts(userId);
    let selected = savedContacts;
    if (input.contactIds && input.contactIds.length > 0) {
      const idSet = new Set(input.contactIds);
      selected = savedContacts.filter((c) => idSet.has(c.id));
    }

    if (selected.length === 0) {
      throw new SafeRideError(
        'Please save at least one emergency contact before turning on Safe Ride.',
        400
      );
    }

    const snapshots: SafeRideContactSnapshot[] = selected.map((c) => ({
      id: c.id,
      name: c.name,
      phoneE164: c.phoneE164,
      relationship: c.relationship,
    }));

    const intervalMinutes =
      input.checkinIntervalMinutes ?? config.safeRide.defaultCheckinIntervalMinutes;
    const nextDue = new Date(Date.now() + intervalMinutes * 60 * 1000);

    return db.createSafeRideSession({
      userId,
      checkinIntervalMinutes: intervalMinutes,
      nextCheckinDueAt: nextDue,
      emergencyContacts: snapshots,
      lastLat: input.latitude ?? null,
      lastLng: input.longitude ?? null,
      lastLocationLabel: input.locationLabel ?? null,
      note: input.note ?? null,
    });
  }

  public async checkin(
    userId: string,
    input: { latitude?: number; longitude?: number; locationLabel?: string }
  ): Promise<SafeRideSessionRecord> {
    const active = await db.getActiveSafeRideSession(userId);
    if (!active) {
      throw new SafeRideError('No active Safe Ride session found', 404);
    }

    const nextDue = new Date(Date.now() + active.checkinIntervalMinutes * 60 * 1000);
    const updated = await db.checkinSafeRideSession({
      sessionId: active.id,
      nextCheckinDueAt: nextDue,
      lastLat: input.latitude ?? null,
      lastLng: input.longitude ?? null,
      lastLocationLabel: input.locationLabel ?? null,
    });

    if (!updated) {
      throw new SafeRideError('Unable to check in; session already ended or escalated', 409);
    }

    return updated;
  }

  public async stopSession(userId: string): Promise<SafeRideSessionRecord> {
    const active = await db.getActiveSafeRideSession(userId);
    if (!active) {
      throw new SafeRideError('No active Safe Ride session found', 404);
    }

    const stopped = await db.stopSafeRideSession(active.id, userId);
    if (!stopped) {
      throw new SafeRideError('Unable to stop Safe Ride session', 400);
    }

    return stopped;
  }

  public async getActiveStatus(userId: string): Promise<{
    activeSession: SafeRideSessionRecord | null;
    dispatches: SafeRideDispatchRecord[];
    recentSessions: SafeRideSessionRecord[];
  }> {
    const active = (await db.getActiveSafeRideSession(userId)) ?? null;
    const recentSessions = await db.listSafeRideSessions(userId, 10);
    const targetSessionId = active?.id || recentSessions[0]?.id;
    const dispatches = targetSessionId ? await db.listSafeRideDispatches(targetSessionId) : [];

    return {
      activeSession: active,
      dispatches,
      recentSessions,
    };
  }

  public async triggerManualSos(
    userId: string,
    input: { latitude?: number; longitude?: number; locationLabel?: string; details?: string }
  ): Promise<{ session: SafeRideSessionRecord; dispatches: SafeRideDispatchRecord[] }> {
    const now = new Date();
    let active = await db.getActiveSafeRideSession(userId);

    if (!active) {
      // Allow emergency SOS using saved contacts even if timer wasn't started beforehand
      const saved = await db.listSafetyContacts(userId);
      if (saved.length === 0) {
        throw new SafeRideError('Please save at least one emergency contact to send SOS', 400);
      }
      active = await db.createSafeRideSession({
        userId,
        checkinIntervalMinutes: config.safeRide.defaultCheckinIntervalMinutes,
        nextCheckinDueAt: now,
        emergencyContacts: saved.map((c) => ({
          id: c.id,
          name: c.name,
          phoneE164: c.phoneE164,
          relationship: c.relationship,
        })),
        lastLat: input.latitude ?? null,
        lastLng: input.longitude ?? null,
        lastLocationLabel: input.locationLabel ?? null,
        note: input.details ?? 'Manual SOS triggered',
      });
    }

    const updated = await db.forceEscalateSafeRideSession(
      active.id,
      userId,
      now,
      input.latitude ?? null,
      input.longitude ?? null,
      input.locationLabel ?? null
    );
    if (!updated) {
      throw new SafeRideError('Failed to escalate Safe Ride SOS', 409);
    }

    const dispatches = await this.dispatchEmergencyToContacts(
      updated,
      'SOS',
      input.details || 'Rider manually triggered SOS alert'
    );
    return { session: updated, dispatches };
  }

  /**
   * Core dead-man's switch sweep executed periodically by SafeRideScheduler:
   *  - ACTIVE overdue     -> sends Gentle Reminder #1, status = REMINDER_1
   *  - REMINDER_1 overdue -> sends Gentle Reminder #2, status = REMINDER_2
   *  - REMINDER_2 overdue -> ESCALATED: sends last known GPS + rider details to emergency contacts
   */
  public async processDueSessions(
    now: Date = new Date(),
    reminderGraceMinutes: number = config.safeRide.reminderGraceMinutes
  ): Promise<{ remindersSent: number; escalationsTriggered: number }> {
    const dueSessions = await db.listDueSafeRideSessions(now);
    const graceMs = Math.max(1, reminderGraceMinutes) * 60 * 1000;

    let remindersSent = 0;
    let escalationsTriggered = 0;

    for (const session of dueSessions) {
      if (session.status === 'ACTIVE') {
        const nextDue = new Date(now.getTime() + graceMs);
        const transitioned = await db.transitionSafeRideState(
          session.id,
          'ACTIVE',
          'REMINDER_1',
          1,
          nextDue,
          now
        );
        if (!transitioned) continue;

        const body =
          'Safe Ride Gentle Reminder (1/2): We noticed you have not checked in. Tap Check In to confirm you are safe.';
        await PushDispatcher.notifyUser({
          userId: session.userId,
          category: 'SAFE_RIDE_REMINDER_1',
          title: 'Safe Ride Check-In Reminder',
          body,
          data: { sessionId: session.id, reminderNumber: 1 },
        });
        await db.createSafeRideDispatch({
          sessionId: session.id,
          userId: session.userId,
          dispatchType: 'REMINDER_1',
          messageBody: body,
          deliveryStatus: 'SENT',
        });
        remindersSent++;
      } else if (session.status === 'REMINDER_1') {
        const nextDue = new Date(now.getTime() + graceMs);
        const transitioned = await db.transitionSafeRideState(
          session.id,
          'REMINDER_1',
          'REMINDER_2',
          2,
          nextDue,
          now
        );
        if (!transitioned) continue;

        const body =
          'Safe Ride Reminder (2/2): Final reminder before we share your last location and trip details with your emergency contact.';
        await PushDispatcher.notifyUser({
          userId: session.userId,
          category: 'SAFE_RIDE_REMINDER_2',
          title: 'Final Safe Ride Check-In Warning',
          body,
          data: { sessionId: session.id, reminderNumber: 2 },
        });
        await db.createSafeRideDispatch({
          sessionId: session.id,
          userId: session.userId,
          dispatchType: 'REMINDER_2',
          messageBody: body,
          deliveryStatus: 'SENT',
        });
        remindersSent++;
      } else if (session.status === 'REMINDER_2') {
        const transitioned = await db.transitionSafeRideState(
          session.id,
          'REMINDER_2',
          'ESCALATED',
          2,
          now,
          now
        );
        if (!transitioned) continue;

        await this.dispatchEmergencyToContacts(
          transitioned,
          'EMERGENCY_SMS',
          'Rider did not respond after 2 Safe Ride check-in reminders'
        );
        await PushDispatcher.notifyUser({
          userId: session.userId,
          category: 'SAFE_RIDE_ESCALATED',
          title: 'Emergency Contacts Notified',
          body: 'You missed 2 Safe Ride reminders. Your latest location was shared with your saved emergency contacts.',
          data: { sessionId: session.id },
        });
        escalationsTriggered++;
      }
    }

    return { remindersSent, escalationsTriggered };
  }

  private async resolveLatestLocation(session: SafeRideSessionRecord): Promise<{
    lat: number | null;
    lng: number | null;
    recordedAt: Date | null;
  }> {
    const recentCrumbs = await db.getRecentBreadcrumbs(session.userId, 1);
    if (recentCrumbs.length > 0) {
      return {
        lat: recentCrumbs[0].latitude,
        lng: recentCrumbs[0].longitude,
        recordedAt: recentCrumbs[0].recordedAt,
      };
    }

    if (session.lastLat != null && session.lastLng != null) {
      return {
        lat: session.lastLat,
        lng: session.lastLng,
        recordedAt: session.lastCheckinAt,
      };
    }

    return { lat: null, lng: null, recordedAt: null };
  }

  private async dispatchEmergencyToContacts(
    session: SafeRideSessionRecord,
    dispatchType: 'EMERGENCY_SMS' | 'SOS',
    reason: string
  ): Promise<SafeRideDispatchRecord[]> {
    const user = await db.findUserById(session.userId);
    const riderName = user?.fullName || 'RootU Rider';
    const riderPhone = user?.phoneE164 || 'Unknown';

    const loc = await this.resolveLatestLocation(session);
    const locationPart =
      loc.lat != null && loc.lng != null
        ? `Location: ${loc.lat.toFixed(5)}, ${loc.lng.toFixed(5)} (https://maps.google.com/?q=${loc.lat.toFixed(5)},${loc.lng.toFixed(5)})`
        : session.lastLocationLabel
          ? `Last area: ${session.lastLocationLabel}`
          : 'Last GPS coordinates unavailable';

    const notePart = session.note ? ` Note: ${session.note}.` : '';
    const messageBody =
      `ROOTU SAFE RIDE ALERT: ${riderName} (${riderPhone}) - ${reason}. ` +
      `${locationPart}. Last check-in: ${session.lastCheckinAt.toISOString()}.${notePart}`;

    const dispatches: SafeRideDispatchRecord[] = [];
    for (const contact of session.emergencyContacts) {
      const smsRes = await LiveSmsDispatcher.sendSafetyAlertSms(contact.phoneE164, messageBody);
      const saved = await db.createSafeRideDispatch({
        sessionId: session.id,
        userId: session.userId,
        dispatchType,
        recipientPhoneE164: contact.phoneE164,
        messageBody,
        deliveryStatus: smsRes.status,
      });
      dispatches.push(saved);
    }

    return dispatches;
  }
}

export const safeRideService = new SafeRideService();

