process.env.NODE_ENV = 'test';
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert';
import { buildApp } from '../deployables/2_core_api/src/server';
import { db } from '../shared/src/database/db';
import { TokenService } from '../shared/src/services/token.service';
import { safeRideService } from '../shared/src/services/safe_ride.service';
import { placesService } from '../shared/src/services/places.service';
import { realtimeBridge } from '../shared/src/services/realtime_bridge';

describe('RootU Safe Ride, Contacts, Places, Geofence, Photo Pins, Push & Profile Suite', () => {
  const coreApp = buildApp();

  let rider: any;
  let friend: any;
  let stranger: any;
  let tokenRider: string;
  let tokenFriend: string;
  let tokenStranger: string;

  before(async () => {
    placesService.clearCache();
  });

  beforeEach(async () => {
    await db.clearAll();
    placesService.clearCache();
    placesService.setFetcherForTesting(null);

    rider = await db.createUser({
      phoneE164: '+919000000021',
      fullName: 'Meera Rider',
      username: 'meera_safe',
      passwordHash: 'hash_r',
      termsAcceptedAt: new Date(),
    });
    friend = await db.createUser({
      phoneE164: '+919000000022',
      fullName: 'Arjun Friend',
      username: 'arjun_f',
      passwordHash: 'hash_f',
      termsAcceptedAt: new Date(),
    });
    stranger = await db.createUser({
      phoneE164: '+919000000023',
      fullName: 'Vikram Other',
      username: 'vikram_o',
      passwordHash: 'hash_s',
      termsAcceptedAt: new Date(),
    });

    tokenRider = TokenService.signAccessToken(rider.id, rider.phoneE164);
    tokenFriend = TokenService.signAccessToken(friend.id, friend.phoneE164);
    tokenStranger = TokenService.signAccessToken(stranger.id, stranger.phoneE164);
  });

  after(async () => {
    placesService.setFetcherForTesting(null);
    await placesService.close();
    await coreApp.close();
    await realtimeBridge.close();
  });

  it('PF-01: Saves emergency contacts in E.164, blocks self-number, and enforces max 5 limit', async () => {
    // Reject adding own number
    const selfRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safety-contacts',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { name: 'Myself', phone: '9000000021', relationship: 'Self' },
    });
    assert.strictEqual(selfRes.statusCode, 400);

    // Save 5 contacts
    const contactsCreated: string[] = [];
    for (let i = 1; i <= 5; i++) {
      const res = await coreApp.inject({
        method: 'POST',
        url: '/api/v1/safety-contacts',
        headers: { authorization: `Bearer ${tokenRider}` },
        payload: {
          name: `Contact ${i}`,
          phone: `987650000${i}`,
          relationship: i === 1 ? 'Parent' : 'Friend',
          isPrimary: i === 1,
        },
      });
      assert.strictEqual(res.statusCode, 201);
      assert.strictEqual(res.json().contact.phoneE164, `+91987650000${i}`);
      contactsCreated.push(res.json().contact.id);
    }

    // 6th distinct contact must fail
    const sixthRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safety-contacts',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { name: 'Sixth', phone: '9876500009' },
    });
    assert.strictEqual(sixthRes.statusCode, 400);

    // Delete 1st contact and confirm 4 remain
    const delRes = await coreApp.inject({
      method: 'DELETE',
      url: `/api/v1/safety-contacts/${contactsCreated[0]}`,
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(delRes.statusCode, 200);

    const listRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/safety-contacts',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(listRes.json().contacts.length, 4);
  });

  it('PF-02: Safe Ride triggers 2 gentle reminders after 1hr inactivity then sends GPS details to emergency contact', async () => {
    // Cannot start Safe Ride without saving an emergency contact
    const noContactRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/start',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: {},
    });
    assert.strictEqual(noContactRes.statusCode, 400);

    // Save emergency contact
    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safety-contacts',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { name: 'Sister Kavya', phone: '+919888877771', relationship: 'Sister', isPrimary: true },
    });

    // Record recent GPS breadcrumb for rider
    await db.insertBreadcrumbsBatch([
      {
        userId: rider.id,
        latitude: 12.9815,
        longitude: 80.2544,
        speedKmh: 42.5,
        bearingDegrees: 180,
        recordedAt: new Date(),
      },
    ]);

    // Start Safe Ride (default 60 min check-in)
    const startRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/start',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { note: 'Night ride on ECR' },
    });
    assert.strictEqual(startRes.statusCode, 201);
    const session = startRes.json().session;
    assert.strictEqual(session.status, 'ACTIVE');
    assert.strictEqual(session.checkinIntervalMinutes, 60);

    // Duplicate start returns 409
    const dupStart = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/start',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: {},
    });
    assert.strictEqual(dupStart.statusCode, 409);

    // Sweep before 1 hour -> 0 reminders
    const earlySweep = await safeRideService.processDueSessions(new Date(Date.now() + 30 * 60 * 1000), 10);
    assert.strictEqual(earlySweep.remindersSent, 0);
    assert.strictEqual(earlySweep.escalationsTriggered, 0);

    // Sweep at +61 mins -> Reminder 1
    const t1 = new Date(Date.now() + 61 * 60 * 1000);
    const sweep1 = await safeRideService.processDueSessions(t1, 10);
    assert.strictEqual(sweep1.remindersSent, 1);
    assert.strictEqual(sweep1.escalationsTriggered, 0);

    let status1 = await safeRideService.getActiveStatus(rider.id);
    assert.strictEqual(status1.activeSession?.status, 'REMINDER_1');

    // Sweep at +72 mins -> Reminder 2
    const t2 = new Date(t1.getTime() + 11 * 60 * 1000);
    const sweep2 = await safeRideService.processDueSessions(t2, 10);
    assert.strictEqual(sweep2.remindersSent, 1);
    assert.strictEqual(sweep2.escalationsTriggered, 0);

    let status2 = await safeRideService.getActiveStatus(rider.id);
    assert.strictEqual(status2.activeSession?.status, 'REMINDER_2');

    // Sweep at +83 mins (after 2 unacknowledged reminders) -> ESCALATED + Emergency SMS
    const t3 = new Date(t2.getTime() + 11 * 60 * 1000);
    const sweep3 = await safeRideService.processDueSessions(t3, 10);
    assert.strictEqual(sweep3.escalationsTriggered, 1);

    const activeAfterRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/safe-ride/active',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(activeAfterRes.statusCode, 200);
    const body = activeAfterRes.json();
    assert.strictEqual(body.activeSession, null);
    assert.strictEqual(body.recentSessions[0].status, 'ESCALATED');

    const emergencySms = body.dispatches.find((d: any) => d.dispatchType === 'EMERGENCY_SMS');
    assert.ok(emergencySms);
    assert.strictEqual(emergencySms.recipientPhoneE164, '+919888877771');
    assert.ok(emergencySms.messageBody.includes('12.98150, 80.25440'));
    assert.ok(emergencySms.messageBody.includes('Night ride on ECR'));

    // Re-running sweep never duplicates escalation
    const sweep4 = await safeRideService.processDueSessions(new Date(t3.getTime() + 20 * 60 * 1000), 10);
    assert.strictEqual(sweep4.escalationsTriggered, 0);
  });

  it('PF-03: Check-in resets pending reminder cleanly; Stop & Manual SOS work properly', async () => {
    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safety-contacts',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { name: 'Brother', phone: '+919777766661' },
    });

    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/start',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { checkinIntervalMinutes: 60 },
    });

    // Trigger Reminder 1
    await safeRideService.processDueSessions(new Date(Date.now() + 61 * 60 * 1000), 10);

    // Rider checks in cleanly -> resets back to ACTIVE
    const checkinRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/checkin',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { latitude: 12.9, longitude: 80.2, locationLabel: 'Tea stall Kelambakkam' },
    });
    assert.strictEqual(checkinRes.statusCode, 200);
    assert.strictEqual(checkinRes.json().session.status, 'ACTIVE');
    assert.strictEqual(checkinRes.json().session.reminderCount, 0);

    // Stop ride
    const stopRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/stop',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(stopRes.statusCode, 200);
    assert.strictEqual(stopRes.json().session.status, 'COMPLETED');

    // Manual SOS dispatch even after stopping
    const sosRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/sos',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { latitude: 12.62, longitude: 80.19, details: 'Flat tire on dark highway' },
    });
    assert.strictEqual(sosRes.statusCode, 200);
    assert.strictEqual(sosRes.json().session.status, 'ESCALATED');
    assert.strictEqual(sosRes.json().dispatches[0].dispatchType, 'SOS');
    assert.ok(sosRes.json().dispatches[0].messageBody.includes('Flat tire on dark highway'));
  });

  it('PF-04: Backend Places Search Proxy normalizes abbreviations and caches hits', async () => {
    let fetchCalls = 0;
    placesService.setFetcherForTesting(async (normalizedQuery) => {
      fetchCalls++;
      return [
        {
          displayName: `${normalizedQuery}, Chennai, Tamil Nadu, India`,
          shortName: 'Old Mahabalipuram Road',
          latitude: 12.901,
          longitude: 80.2279,
          placeType: 'highway',
          score: 140,
        },
      ];
    });

    const firstRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/places/search?q=omr+chennai&lat=12.91&lng=80.23',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(firstRes.statusCode, 200);
    assert.strictEqual(firstRes.json().cached, false);
    assert.strictEqual(firstRes.json().results[0].shortName, 'Old Mahabalipuram Road');
    assert.strictEqual(fetchCalls, 1);

    const secondRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/places/search?q=omr+chennai&lat=12.91&lng=80.23',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(secondRes.statusCode, 200);
    assert.strictEqual(secondRes.json().cached, true);
    assert.strictEqual(fetchCalls, 1);
  });

  it('PF-05: Geofence Alarms CRUD prevents cross-user tampering', async () => {
    const createRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/geofences',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: {
        placeName: 'Mahabalipuram Toll',
        latitude: 12.6208,
        longitude: 80.1945,
        radiusMeters: 800,
        alarmType: 'ARRIVAL',
      },
    });
    assert.strictEqual(createRes.statusCode, 201);
    const alarmId = createRes.json().alarm.id;

    // Stranger cannot update or delete rider's geofence
    const hijackRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/geofences/${alarmId}`,
      headers: { authorization: `Bearer ${tokenStranger}` },
      payload: { isActive: false },
    });
    assert.strictEqual(hijackRes.statusCode, 404);

    // Owner triggers alarm
    const triggerRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/geofences/${alarmId}`,
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { triggered: true, isActive: false },
    });
    assert.strictEqual(triggerRes.statusCode, 200);
    assert.strictEqual(triggerRes.json().alarm.isActive, false);
    assert.ok(triggerRes.json().alarm.triggeredAt);

    const delRes = await coreApp.inject({
      method: 'DELETE',
      url: `/api/v1/geofences/${alarmId}`,
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(delRes.statusCode, 200);
  });

  it('PF-06: Photo Map Pins enforce visibility (PUBLIC vs FRIENDS) and auto-hide at 3 reports', async () => {
    // Connect rider & friend via friendship API
    const reqF = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/request',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { targetUserId: friend.id },
    });
    assert.strictEqual(reqF.statusCode, 201);
    const respF = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/respond',
      headers: { authorization: `Bearer ${tokenFriend}` },
      payload: { requesterId: rider.id, action: 'ACCEPT' },
    });
    assert.strictEqual(respF.statusCode, 200);

    // Rider creates PUBLIC pin & FRIENDS-only pin
    const pubRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/pins',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: {
        title: 'Sunrise Viewpoint',
        category: 'SCENIC',
        latitude: 13.001,
        longitude: 80.256,
        visibility: 'PUBLIC',
      },
    });
    assert.strictEqual(pubRes.statusCode, 201);
    const publicPinId = pubRes.json().pin.id;

    const friendsPinRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/pins',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: {
        title: 'Secret Tea Stall',
        category: 'TEA_BREAK',
        latitude: 13.002,
        longitude: 80.257,
        visibility: 'FRIENDS',
      },
    });
    assert.strictEqual(friendsPinRes.statusCode, 201);

    // Friend sees both pins; stranger sees only PUBLIC
    const friendList = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/pins/nearby?lat=13.001&lng=80.256&radiusKm=10',
      headers: { authorization: `Bearer ${tokenFriend}` },
    });
    assert.strictEqual(friendList.json().pins.length, 2);

    const strangerList = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/pins/nearby?lat=13.001&lng=80.256&radiusKm=10',
      headers: { authorization: `Bearer ${tokenStranger}` },
    });
    assert.strictEqual(strangerList.json().pins.length, 1);
    assert.strictEqual(strangerList.json().pins[0].id, publicPinId);

    // 3 distinct users report the public pin -> auto-hidden
    await coreApp.inject({
      method: 'POST',
      url: `/api/v1/pins/${publicPinId}/report`,
      headers: { authorization: `Bearer ${tokenFriend}` },
      payload: { reason: 'Duplicate location marker' },
    });
    await coreApp.inject({
      method: 'POST',
      url: `/api/v1/pins/${publicPinId}/report`,
      headers: { authorization: `Bearer ${tokenStranger}` },
      payload: { reason: 'Misleading road sign photo' },
    });
    const thirdReport = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/pins/${publicPinId}/report`,
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { reason: 'Closing temporary meetup pin' },
    });
    assert.strictEqual(thirdReport.statusCode, 201);
    assert.strictEqual(thirdReport.json().hidden, true);

    const afterMod = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/pins/nearby?lat=13.001&lng=80.256&radiusKm=10',
      headers: { authorization: `Bearer ${tokenStranger}` },
    });
    assert.strictEqual(afterMod.json().pins.length, 0);
  });

  it('PF-07: Registers push token, reads/marks notification inbox, updates profile & deactivates account', async () => {
    const tokenRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/notifications/token',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { platform: 'ANDROID', pushToken: 'fcm_device_token_1234567890_abcdef' },
    });
    assert.strictEqual(tokenRes.statusCode, 201);

    await db.createSafetyContact({
      userId: rider.id,
      name: 'Dad',
      phoneE164: '+919999988888',
      relationship: 'Father',
      isPrimary: true,
    });
    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/safe-ride/start',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { checkinIntervalMinutes: 60 },
    });
    await safeRideService.processDueSessions(new Date(Date.now() + 61 * 60 * 1000), 10);

    const notifList = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/notifications',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(notifList.statusCode, 200);
    assert.strictEqual(notifList.json().notifications.length, 1);
    const notifId = notifList.json().notifications[0].id;

    const readRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/notifications/${notifId}/read`,
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(readRes.statusCode, 200);

    const updateProf = await coreApp.inject({
      method: 'PATCH',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${tokenRider}` },
      payload: { fullName: 'Meera Krishnan', username: 'meera_k' },
    });
    assert.strictEqual(updateProf.statusCode, 200);
    assert.strictEqual(updateProf.json().profile.fullName, 'Meera Krishnan');

    const delAcc = await coreApp.inject({
      method: 'DELETE',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(delAcc.statusCode, 200);

    // Deactivated account must be rejected immediately with 403 Forbidden
    const postDelGet = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${tokenRider}` },
    });
    assert.strictEqual(postDelGet.statusCode, 403);
  });
});

