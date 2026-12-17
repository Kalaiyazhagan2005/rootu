process.env.NODE_ENV = 'test';
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert';
import { WebSocket } from 'ws';
import { buildApp } from '../deployables/2_core_api/src/server';
import { RealtimeGatewayApp } from '../deployables/1_realtime_gateway/src/app';
import { db } from '../shared/src/database/db';
import { TokenService } from '../shared/src/services/token.service';
import { realtimeBridge } from '../shared/src/services/realtime_bridge';

class WsTestHelper {
  private queue: any[] = [];
  private waiters: Array<{ type?: string; resolve: (msg: any) => void }> = [];

  constructor(public ws: WebSocket) {
    ws.on('message', (raw: any) => {
      try {
        const msg = JSON.parse(typeof raw === 'string' ? raw : raw.toString('utf8'));
        const idx = this.waiters.findIndex((w) => !w.type || w.type === msg.type);
        if (idx >= 0) {
          this.waiters.splice(idx, 1)[0].resolve(msg);
        } else {
          this.queue.push(msg);
        }
      } catch {
        // Ignore malformed
      }
    });
  }

  public nextMessage(type?: string, timeoutMs: number = 3000): Promise<any> {
    const qIdx = this.queue.findIndex((m) => !type || m.type === type);
    if (qIdx >= 0) {
      return Promise.resolve(this.queue.splice(qIdx, 1)[0]);
    }
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const wIdx = this.waiters.findIndex((w) => w.resolve === wrappedResolve);
        if (wIdx >= 0) this.waiters.splice(wIdx, 1);
        reject(new Error(`Timed out waiting for WS message type=${type || 'ANY'}`));
      }, timeoutMs);

      const wrappedResolve = (msg: any) => {
        clearTimeout(timer);
        resolve(msg);
      };
      this.waiters.push({ type, resolve: wrappedResolve });
    });
  }

  public close(): void {
    this.ws.close();
  }
}

describe('RootU Stranger Trip Discovery, Double Opt-In & Safety Suite', () => {
  const coreApp = buildApp();
  let gatewayApp: RealtimeGatewayApp;
  let wsUrl: string;

  let host: any;
  let riderA: any;
  let riderB: any;
  let tokenHost: string;
  let tokenRiderA: string;
  let tokenRiderB: string;

  before(async () => {
    gatewayApp = new RealtimeGatewayApp({
      connection: { authTimeoutMs: 1500, heartbeatIntervalMs: 30000 },
      queue: { flushIntervalMs: 2000, batchSize: 10 },
    });
    await gatewayApp.start(3013, '127.0.0.1');
    wsUrl = 'ws://127.0.0.1:3013/ws';
  });

  beforeEach(async () => {
    await db.clearAll();

    host = await db.createUser({
      phoneE164: '+919000000011',
      fullName: 'Karthik Host',
      username: 'karthik_host',
      passwordHash: 'hash_host',
      termsAcceptedAt: new Date(),
    });
    riderA = await db.createUser({
      phoneE164: '+919000000012',
      fullName: 'Ananya Rider',
      username: 'ananya_ride',
      passwordHash: 'hash_a',
      termsAcceptedAt: new Date(),
    });
    riderB = await db.createUser({
      phoneE164: '+919000000013',
      fullName: 'Rohan Traveler',
      username: 'rohan_t',
      passwordHash: 'hash_b',
      termsAcceptedAt: new Date(),
    });

    tokenHost = TokenService.signAccessToken(host.id, host.phoneE164);
    tokenRiderA = TokenService.signAccessToken(riderA.id, riderA.phoneE164);
    tokenRiderB = TokenService.signAccessToken(riderB.id, riderB.phoneE164);
  });

  after(async () => {
    await gatewayApp.stop();
    await coreApp.close();
    await realtimeBridge.close();
  });

  it('ST-01: Posts Stranger Trip with Meet Point + Time & Travel Destination, rejecting invalid/past inputs', async () => {
    const pastIso = new Date(Date.now() - 2 * 3600 * 1000).toISOString();
    const pastRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Past Ride',
        meetName: 'Guindy',
        meetLat: 13.0067,
        meetLng: 80.2206,
        destName: 'Mahabalipuram',
        destLat: 12.6208,
        destLng: 80.1945,
        departureAt: pastIso,
      },
    });
    assert.strictEqual(pastRes.statusCode, 400);

    const invalidCoords = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Bad Coords',
        meetName: 'Nowhere',
        meetLat: 120.0,
        meetLng: 80.0,
        destName: 'Mars',
        destLat: 12.0,
        destLng: 80.0,
        departureAt: new Date(Date.now() + 3600 * 1000).toISOString(),
      },
    });
    assert.strictEqual(invalidCoords.statusCode, 400);

    const futureIso = new Date(Date.now() + 4 * 3600 * 1000).toISOString();
    const okRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'ECR Dawn Ride',
        meetName: 'Thiruvanmiyur Signal',
        meetLat: 12.983,
        meetLng: 80.2594,
        destName: 'Mahabalipuram Shore',
        destLat: 12.6208,
        destLng: 80.1945,
        departureAt: futureIso,
        maxSeats: 2,
        vehicleType: 'BIKE',
        notes: 'Full riding gear mandatory',
      },
    });
    assert.strictEqual(okRes.statusCode, 201);
    const body = okRes.json();
    assert.strictEqual(body.trip.meetName, 'Thiruvanmiyur Signal');
    assert.strictEqual(body.trip.destName, 'Mahabalipuram Shore');
    assert.strictEqual(body.trip.maxSeats, 2);
    assert.strictEqual(body.trip.status, 'OPEN');
    assert.strictEqual(body.trip.hostPhoneE164, undefined);
    assert.strictEqual(body.trip.phoneE164, undefined);
  });

  it('ST-02: Nearby discovery filters by Haversine radius and date without leaking host phone number', async () => {
    const depTomorrow = new Date(Date.now() + 24 * 3600 * 1000);
    const datePrefix = depTomorrow.toISOString().slice(0, 10);

    // Near Chennai (~2km from search origin)
    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Near Trip',
        meetName: 'Adyar Depot',
        meetLat: 13.0012,
        meetLng: 80.2565,
        destName: 'Pondicherry',
        destLat: 11.9416,
        destLng: 79.8083,
        departureAt: depTomorrow.toISOString(),
        maxSeats: 3,
        vehicleType: 'BIKE',
      },
    });

    // Far Bengaluru trip (~290km away)
    await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Far Bengaluru Ride',
        meetName: 'Silk Board',
        meetLat: 12.9177,
        meetLng: 77.6238,
        destName: 'Nandi Hills',
        destLat: 13.3702,
        destLng: 77.6835,
        departureAt: depTomorrow.toISOString(),
        maxSeats: 3,
        vehicleType: 'CAR',
      },
    });

    const nearRes = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/nearby?lat=13.0100&lng=80.2600&radiusKm=25&date=${datePrefix}`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
    });
    assert.strictEqual(nearRes.statusCode, 200);
    const trips = nearRes.json().trips;
    assert.strictEqual(trips.length, 1);
    assert.strictEqual(trips[0].title, 'Near Trip');
    assert.strictEqual(trips[0].hostName, 'Karthik Host');
    assert.strictEqual(trips[0].hostUsername, 'karthik_host');
    assert.ok(trips[0].distanceKm < 5);

    const rawText = nearRes.body;
    assert.strictEqual(rawText.includes('919000000011'), false);
    assert.strictEqual(rawText.includes('passwordHash'), false);
  });

  it('ST-03: Double Opt-In blocks unaccepted and pending riders from Stranger Trip chat (REST & WS)', async () => {
    const tripRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Coimbatore Run',
        meetName: 'Koyambedu',
        meetLat: 13.0694,
        meetLng: 80.1948,
        destName: 'Vellore Fort',
        destLat: 12.9202,
        destLng: 79.1333,
        departureAt: new Date(Date.now() + 6 * 3600 * 1000).toISOString(),
        maxSeats: 2,
      },
    });
    const tripId = tripRes.json().trip.id;

    // Rider A requests to join (PENDING)
    const reqRes = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/request`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
      payload: { note: 'Riding Royal Enfield 350' },
    });
    assert.strictEqual(reqRes.statusCode, 200);
    assert.strictEqual(reqRes.json().request.status, 'PENDING');

    // Pending rider A CANNOT read or send chat messages yet
    const pendingGet = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/${tripId}/messages`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
    });
    assert.strictEqual(pendingGet.statusCode, 403);

    const pendingPost = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/messages`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
      payload: { body: 'Can I sneak in?' },
    });
    assert.strictEqual(pendingPost.statusCode, 403);

    // WebSocket attempt by Pending rider A must fail with stranger_trip:join_error / FORBIDDEN
    const ws = new WebSocket(`${wsUrl}?token=${tokenRiderA}`);
    const helper = new WsTestHelper(ws);
    await new Promise<void>((resolve) => ws.on('open', () => resolve()));
    ws.send(JSON.stringify({ type: 'stranger_trip:join', strangerTripId: tripId }));
    const joinErr = await helper.nextMessage('stranger_trip:join_error');
    assert.ok(joinErr.error.includes('Double Opt-In'));
    ws.send(JSON.stringify({ type: 'chat:stranger_send', strangerTripId: tripId, body: 'Bypass test' }));
    const sendErr = await helper.nextMessage('error');
    assert.strictEqual(sendErr.code, 'FORBIDDEN');
    helper.close();
  });

  it('ST-04: Host accepts request, unlocking AES-256-GCM encrypted REST + WS Stranger Trip chat', async () => {
    const tripRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: 'Yelagiri Breakfast Ride',
        meetName: 'Tambaram Gate',
        meetLat: 12.9249,
        meetLng: 80.1,
        destName: 'Yelagiri Hills',
        destLat: 12.5856,
        destLng: 78.6347,
        departureAt: new Date(Date.now() + 8 * 3600 * 1000).toISOString(),
        maxSeats: 3,
      },
    });
    const tripId = tripRes.json().trip.id;

    // Host cannot request their own trip
    const selfReq = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/request`,
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {},
    });
    assert.strictEqual(selfReq.statusCode, 400);

    // Rider A requests join
    await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/request`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
      payload: { note: 'Can join at Tambaram by 6am' },
    });

    // Non-host Rider B cannot list requests
    const unauthList = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/${tripId}/requests`,
      headers: { authorization: `Bearer ${tokenRiderB}` },
    });
    assert.strictEqual(unauthList.statusCode, 403);

    // Host reviews & accepts Rider A
    const hostList = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/${tripId}/requests`,
      headers: { authorization: `Bearer ${tokenHost}` },
    });
    assert.strictEqual(hostList.statusCode, 200);
    assert.strictEqual(hostList.json().requests.length, 1);

    const acceptRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/stranger-trips/${tripId}/requests/${riderA.id}`,
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: { action: 'ACCEPT' },
    });
    assert.strictEqual(acceptRes.statusCode, 200);
    assert.strictEqual(acceptRes.json().request.status, 'ACCEPTED');

    // Host & Accepted Rider A connect over WS
    const wsHost = new WebSocket(`${wsUrl}?token=${tokenHost}`);
    const wsRider = new WebSocket(`${wsUrl}?token=${tokenRiderA}`);
    const hostHelper = new WsTestHelper(wsHost);
    const riderHelper = new WsTestHelper(wsRider);
    await Promise.all([
      new Promise<void>((r) => wsHost.on('open', () => r())),
      new Promise<void>((r) => wsRider.on('open', () => r())),
    ]);

    wsHost.send(JSON.stringify({ type: 'stranger_trip:join', strangerTripId: tripId }));
    wsRider.send(JSON.stringify({ type: 'stranger_trip:join', strangerTripId: tripId }));
    await hostHelper.nextMessage('stranger_trip:joined');
    await riderHelper.nextMessage('stranger_trip:joined');

    const secretText = 'Meet near fuel bunk next to Tambaram flyover at 05:45.';
    wsHost.send(
      JSON.stringify({
        type: 'chat:stranger_send',
        strangerTripId: tripId,
        body: secretText,
      })
    );

    const broadcast = await riderHelper.nextMessage('chat:stranger_message');
    assert.strictEqual(broadcast.message.body, secretText);
    await hostHelper.nextMessage('chat:stranger_ack');

    // Verify encrypted storage in database (ciphertext starts with v1: if pool active)
    if ((db as any).pool) {
      const rawRow = await (db as any).pool.query(
        `SELECT body FROM chat_messages WHERE stranger_trip_id = $1`,
        [tripId]
      );
      assert.strictEqual(rawRow.rows.length, 1);
      assert.ok(String(rawRow.rows[0].body).startsWith('enc:v1:'));
      assert.strictEqual(String(rawRow.rows[0].body).includes('Tambaram'), false);
    }

    // Verify decrypted REST fetch
    const histRes = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/${tripId}/messages`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
    });
    assert.strictEqual(histRes.statusCode, 200);
    assert.strictEqual(histRes.json().messages[0].body, secretText);

    hostHelper.close();
    riderHelper.close();
  });

  it('ST-05: Enforces maxSeats FULL state, BLOCK visibility exclusion, and Safety Report + UUID 400 checks', async () => {
    const tripRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/stranger-trips',
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: {
        title: '1-Seat Pillion Ride',
        meetName: 'Velachery',
        meetLat: 12.9759,
        meetLng: 80.2212,
        destName: 'Chengalpattu',
        destLat: 12.6919,
        destLng: 79.9765,
        departureAt: new Date(Date.now() + 5 * 3600 * 1000).toISOString(),
        maxSeats: 1,
      },
    });
    const tripId = tripRes.json().trip.id;

    // Rider A requests & Host accepts -> trip becomes FULL
    await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/request`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
      payload: {},
    });
    await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/stranger-trips/${tripId}/requests/${riderA.id}`,
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: { action: 'ACCEPT' },
    });

    // Rider B tries to request full trip -> 400
    const fullReq = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/request`,
      headers: { authorization: `Bearer ${tokenRiderB}` },
      payload: {},
    });
    assert.strictEqual(fullReq.statusCode, 400);

    // Host blocks Rider A -> chat revoked (403) & hidden from nearby & trip reopens OPEN
    await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/stranger-trips/${tripId}/requests/${riderA.id}`,
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: { action: 'BLOCK' },
    });

    const revokedChat = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/stranger-trips/${tripId}/messages`,
      headers: { authorization: `Bearer ${tokenRiderA}` },
    });
    assert.strictEqual(revokedChat.statusCode, 403);

    const nearbyBlocked = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/stranger-trips/nearby?lat=12.9759&lng=80.2212&radiusKm=10',
      headers: { authorization: `Bearer ${tokenRiderA}` },
    });
    assert.strictEqual(nearbyBlocked.json().trips.length, 0);

    // Rider B submits safety report
    const reportRes = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/stranger-trips/${tripId}/report`,
      headers: { authorization: `Bearer ${tokenRiderB}` },
      payload: { reason: 'Suspicious meeting location description' },
    });
    assert.strictEqual(reportRes.statusCode, 201);

    // Host marks STARTED
    const statusRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/stranger-trips/${tripId}/status`,
      headers: { authorization: `Bearer ${tokenHost}` },
      payload: { status: 'STARTED' },
    });
    assert.strictEqual(statusRes.statusCode, 200);
    assert.strictEqual(statusRes.json().trip.status, 'STARTED');

    // Malformed UUID rejected cleanly with 400
    const badIdRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/stranger-trips/not-a-uuid',
      headers: { authorization: `Bearer ${tokenHost}` },
    });
    assert.strictEqual(badIdRes.statusCode, 400);
  });
});

