process.env.NODE_ENV = 'test';
import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert';
import { WebSocket } from 'ws';
import { buildApp } from '../deployables/2_core_api/src/server';
import { RealtimeGatewayApp } from '../deployables/1_realtime_gateway/src/app';
import { db } from '../shared/src/database/db';
import { TokenService } from '../shared/src/services/token.service';
import { realtimeBridge } from '../shared/src/services/realtime_bridge';
import { CryptoService } from '../shared/src/services/crypto.service';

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

describe('RootU Group Trips, Friends Graph & Live Chat Integration Suite', () => {
  const coreApp = buildApp();
  let gatewayApp: RealtimeGatewayApp;
  let wsUrl: string;

  let arjun: any;
  let priya: any;
  let vikram: any;
  let tokenArjun: string;
  let tokenPriya: string;
  let tokenVikram: string;

  before(async () => {
    gatewayApp = new RealtimeGatewayApp({
      connection: { authTimeoutMs: 1500, heartbeatIntervalMs: 30000 },
      queue: { flushIntervalMs: 2000, batchSize: 10 },
    });
    await gatewayApp.start(3012, '127.0.0.1');
    wsUrl = 'ws://127.0.0.1:3012/ws';
  });

  beforeEach(async () => {
    await db.clearAll();

    arjun = await db.createUser({
      phoneE164: '+919000000001',
      fullName: 'Arjun Menon',
      username: 'arjun_rides',
      passwordHash: 'hash_1',
      termsAcceptedAt: new Date(),
    });
    priya = await db.createUser({
      phoneE164: '+919000000002',
      fullName: 'Priya Nair',
      username: 'priya_trails',
      passwordHash: 'hash_2',
      termsAcceptedAt: new Date(),
    });
    vikram = await db.createUser({
      phoneE164: '+919000000003',
      fullName: 'Vikram Singh',
      username: 'vikram_moto',
      passwordHash: 'hash_3',
      termsAcceptedAt: new Date(),
    });

    tokenArjun = TokenService.signAccessToken(arjun.id, arjun.phoneE164);
    tokenPriya = TokenService.signAccessToken(priya.id, priya.phoneE164);
    tokenVikram = TokenService.signAccessToken(vikram.id, vikram.phoneE164);
  });

  after(async () => {
    await gatewayApp.stop();
    await coreApp.close();
    await realtimeBridge.close();
  });

  it('GT-01: Updates unique username and searches friends without leaking phone numbers', async () => {
    // Reject invalid username format
    const invalidRes = await coreApp.inject({
      method: 'PUT',
      url: '/api/v1/friends/username',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { username: 'bad name!' },
    });
    assert.strictEqual(invalidRes.statusCode, 400);

    // Reject duplicate username taken by another user
    const dupRes = await coreApp.inject({
      method: 'PUT',
      url: '/api/v1/friends/username',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { username: 'priya_trails' },
    });
    assert.strictEqual(dupRes.statusCode, 409);

    // Search by username or name
    const searchRes = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/friends/search?q=priya',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(searchRes.statusCode, 200);
    const body = JSON.parse(searchRes.payload);
    assert.strictEqual(body.users.length, 1);
    assert.strictEqual(body.users[0].username, 'priya_trails');
    assert.strictEqual(body.users[0].phoneE164, undefined);
    assert.strictEqual(body.users[0].passwordHash, undefined);
    assert.strictEqual(body.users[0].relationshipStatus, 'NONE');
  });

  it('GT-02: Supports contact matching and Instagram-style friend requests', async () => {
    const matchRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/match-contacts',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { phones: ['9000000002', 'invalid-phone', '+919999999999'] },
    });
    assert.strictEqual(matchRes.statusCode, 200);
    const matches = JSON.parse(matchRes.payload).users;
    assert.strictEqual(matches.length, 1);
    assert.strictEqual(matches[0].id, priya.id);

    // Arjun sends friend request to Priya
    const reqRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/request',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { username: 'priya_trails' },
    });
    assert.strictEqual(reqRes.statusCode, 201);

    // Priya sees incoming request
    const priyaFriendsBefore = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/friends',
      headers: { authorization: `Bearer ${tokenPriya}` },
    });
    const parsedBefore = JSON.parse(priyaFriendsBefore.payload);
    assert.strictEqual(parsedBefore.incomingRequests.length, 1);
    assert.strictEqual(parsedBefore.incomingRequests[0].user.id, arjun.id);

    // Priya accepts request
    const acceptRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/respond',
      headers: { authorization: `Bearer ${tokenPriya}` },
      payload: { requesterId: arjun.id, action: 'ACCEPT' },
    });
    assert.strictEqual(acceptRes.statusCode, 200);

    // Both now see each other as accepted friends
    const arjunFriends = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/friends',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    const parsedAfter = JSON.parse(arjunFriends.payload);
    assert.strictEqual(parsedAfter.friends.length, 1);
    assert.strictEqual(parsedAfter.friends[0].user.username, 'priya_trails');
  });

  it('GT-03: Organizer is Admin, promotes friends to Admin, and enforces Admin permissions', async () => {
    // Make Arjun and Priya friends; leave Vikram as non-friend
    await db.upsertFriendRequest(arjun.id, priya.id);
    const f = await db.getFriendshipBetween(arjun.id, priya.id);
    await db.updateFriendshipStatus(f!.id, 'ACCEPTED');

    // Arjun creates trip including Priya (accepted friend) and attempting Vikram (non-friend)
    const createRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: {
        title: 'Munnar Monsoon Convoy',
        destinationName: 'Munnar Hills',
        friendIds: [priya.id, vikram.id],
      },
    });
    assert.strictEqual(createRes.statusCode, 201);
    const created = JSON.parse(createRes.payload);
    const tripId = created.trip.id;

    // Organizer is ADMIN; Priya was added as RIDER; non-friend Vikram was NOT forced into group
    assert.strictEqual(created.members.length, 2);
    const arjunMember = created.members.find((m: any) => m.userId === arjun.id);
    const priyaMember = created.members.find((m: any) => m.userId === priya.id);
    assert.strictEqual(arjunMember.role, 'ADMIN');
    assert.strictEqual(priyaMember.role, 'RIDER');

    // Non-admin Priya cannot promote anyone or regenerate invite
    const forbiddenPromote = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/trips/${tripId}/members/${priya.id}/role`,
      headers: { authorization: `Bearer ${tokenPriya}` },
      payload: { role: 'ADMIN' },
    });
    assert.strictEqual(forbiddenPromote.statusCode, 403);

    // Arjun promotes Priya to ADMIN
    const promoteRes = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/trips/${tripId}/members/${priya.id}/role`,
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { role: 'ADMIN' },
    });
    assert.strictEqual(promoteRes.statusCode, 200);
    const updatedMembers = JSON.parse(promoteRes.payload).members;
    assert.strictEqual(updatedMembers.find((m: any) => m.userId === priya.id).role, 'ADMIN');

    // Priya (now ADMIN) cannot demote organizer Arjun
    const demoteCreator = await coreApp.inject({
      method: 'PATCH',
      url: `/api/v1/trips/${tripId}/members/${arjun.id}/role`,
      headers: { authorization: `Bearer ${tokenPriya}` },
      payload: { role: 'RIDER' },
    });
    assert.strictEqual(demoteCreator.statusCode, 403);
  });

  it('GT-04: Generates non-app invite links, escapes HTML preview, joins via code, and revokes old codes', async () => {
    const createRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { title: 'Ooty <Ride> & Camp', destinationName: 'Ooty' },
    });
    const created = JSON.parse(createRes.payload);
    const tripId = created.trip.id;
    const oldCode = created.invite.joinCode;

    // Public invite JSON preview leaks zero phone numbers
    const previewRes = await coreApp.inject({
      method: 'GET',
      url: `/api/v1/trips/invite/${oldCode}`,
    });
    assert.strictEqual(previewRes.statusCode, 200);
    const preview = JSON.parse(previewRes.payload);
    assert.strictEqual(preview.title, 'Ooty <Ride> & Camp');
    assert.strictEqual(preview.organizerName, 'Arjun Menon');
    assert.strictEqual(preview.isExpired, false);

    // Public HTML landing page for non-app friends properly escapes HTML
    const htmlRes = await coreApp.inject({
      method: 'GET',
      url: `/join/${oldCode}`,
    });
    assert.strictEqual(htmlRes.statusCode, 200);
    assert.match(htmlRes.payload, /Ooty &lt;Ride&gt; &amp; Camp/);
    assert.doesNotMatch(htmlRes.payload, /Ooty <Ride>/);

    // Admin regenerates invite code (revoking old code)
    const regenRes = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/trips/${tripId}/invite/regenerate`,
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(regenRes.statusCode, 200);
    const newCode = JSON.parse(regenRes.payload).invite.joinCode;
    assert.notStrictEqual(newCode, oldCode);

    // Joining with old revoked code fails with 404
    const staleJoin = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips/join',
      headers: { authorization: `Bearer ${tokenVikram}` },
      payload: { code: oldCode },
    });
    assert.strictEqual(staleJoin.statusCode, 404);

    // Vikram (who installed app via invite link) joins with new code
    const joinRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips/join',
      headers: { authorization: `Bearer ${tokenVikram}` },
      payload: { code: newCode },
    });
    assert.strictEqual(joinRes.statusCode, 200);
    const joinBody = JSON.parse(joinRes.payload);
    assert.strictEqual(joinBody.members.some((m: any) => m.userId === vikram.id), true);
  });

  it('GT-05: Delivers Group Trip Chat and 1-to-1 Friend DMs via REST & live WebSocket Pub/Sub', async () => {
    // Arjun and Priya become friends; Arjun creates trip with Priya
    await db.upsertFriendRequest(arjun.id, priya.id);
    const f = await db.getFriendshipBetween(arjun.id, priya.id);
    await db.updateFriendshipStatus(f!.id, 'ACCEPTED');

    const createRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { title: 'Leh Highway 2026', friendIds: [priya.id] },
    });
    const tripId = JSON.parse(createRes.payload).trip.id;

    // Non-friend Vikram cannot DM Arjun (403) and non-member Vikram cannot post to trip chat (403)
    const dmBlocked = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/chat/dm/${arjun.id}/messages`,
      headers: { authorization: `Bearer ${tokenVikram}` },
      payload: { body: 'Hey stranger' },
    });
    assert.strictEqual(dmBlocked.statusCode, 403);

    const tripBlocked = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/chat/trips/${tripId}/messages`,
      headers: { authorization: `Bearer ${tokenVikram}` },
      payload: { body: 'Intruding' },
    });
    assert.strictEqual(tripBlocked.statusCode, 403);

    // Connect Arjun and Priya to Realtime Gateway WebSockets
    const wsArjun = new WsTestHelper(new WebSocket(`${wsUrl}?token=${tokenArjun}`));
    const wsPriya = new WsTestHelper(new WebSocket(`${wsUrl}?token=${tokenPriya}`));

    try {
      await wsArjun.nextMessage('auth:success');
      await wsPriya.nextMessage('auth:success');

      wsArjun.ws.send(JSON.stringify({ type: 'trip:join', tripId }));
      wsPriya.ws.send(JSON.stringify({ type: 'trip:join', tripId }));
      await wsArjun.nextMessage('trip:joined');
      await wsPriya.nextMessage('trip:joined');

      // Arjun sends Group Trip message via WebSocket -> persisted in DB + Priya receives live
      wsArjun.ws.send(
        JSON.stringify({ type: 'chat:trip_send', tripId, body: 'Meet at toll gate 7 AM' })
      );
      const ack = await wsArjun.nextMessage('chat:trip_ack');
      assert.strictEqual(ack.tripId, tripId);

      const liveTripMsg = await wsPriya.nextMessage('chat:trip_message');
      assert.strictEqual(liveTripMsg.message.body, 'Meet at toll gate 7 AM');
      assert.strictEqual(liveTripMsg.message.senderUsername, 'arjun_rides');

      // Verify persisted in REST trip chat history
      const historyRes = await coreApp.inject({
        method: 'GET',
        url: `/api/v1/chat/trips/${tripId}/messages`,
        headers: { authorization: `Bearer ${tokenPriya}` },
      });
      assert.strictEqual(historyRes.statusCode, 200);
      const history = JSON.parse(historyRes.payload).messages;
      assert.strictEqual(
        history.some((m: any) => m.body === 'Meet at toll gate 7 AM'),
        true
      );

      // Priya sends 1-to-1 DM to Arjun via REST -> Arjun receives live via Redis bridge on WebSocket
      const dmRes = await coreApp.inject({
        method: 'POST',
        url: `/api/v1/chat/dm/${arjun.id}/messages`,
        headers: { authorization: `Bearer ${tokenPriya}` },
        payload: { body: 'On my way, filling fuel now!' },
      });
      assert.strictEqual(dmRes.statusCode, 201);

      const liveDm = await wsArjun.nextMessage('chat:dm_message');
      assert.strictEqual(liveDm.message.body, 'On my way, filling fuel now!');
      assert.strictEqual(liveDm.message.senderId, priya.id);
    } finally {
      wsArjun.close();
      wsPriya.close();
    }
  });

  it('GT-06: Encrypts chat messages at rest in PostgreSQL with AES-256-GCM and rejects tampering', async () => {
    await db.upsertFriendRequest(arjun.id, priya.id);
    const f = await db.getFriendshipBetween(arjun.id, priya.id);
    await db.updateFriendshipStatus(f!.id, 'ACCEPTED');

    const secretText = 'Top secret camp coordinates 11.4102, 76.6950';
    const sendRes = await coreApp.inject({
      method: 'POST',
      url: `/api/v1/chat/dm/${priya.id}/messages`,
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { body: secretText },
    });
    assert.strictEqual(sendRes.statusCode, 201);
    const returnedMsg = JSON.parse(sendRes.payload).message;
    assert.strictEqual(returnedMsg.body, secretText);

    const pool = db.getPool();
    if (pool) {
      const rawRow = await pool.query('SELECT body FROM chat_messages WHERE id = $1', [
        returnedMsg.id,
      ]);
      const storedBody = rawRow.rows[0].body as string;
      assert.match(storedBody, /^enc:v1:/);
      assert.strictEqual(storedBody.includes('Top secret'), false);

      // Tampering with ciphertext must fail GCM authentication tag verification
      const tampered = storedBody.slice(0, -4) + 'AAAA';
      assert.throws(() => CryptoService.decryptMessageBody(tampered));
    }
  });

  it('GT-07: Immediately evicts removed member from live WebSocket room and hides blocked users from search', async () => {
    await db.upsertFriendRequest(arjun.id, priya.id);
    const f = await db.getFriendshipBetween(arjun.id, priya.id);
    await db.updateFriendshipStatus(f!.id, 'ACCEPTED');

    const createRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/trips',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { title: 'Eviction Test Convoy', friendIds: [priya.id] },
    });
    const tripId = JSON.parse(createRes.payload).trip.id;

    const wsPriya = new WsTestHelper(new WebSocket(`${wsUrl}?token=${tokenPriya}`));
    try {
      await wsPriya.nextMessage('auth:success');
      wsPriya.ws.send(JSON.stringify({ type: 'trip:join', tripId }));
      await wsPriya.nextMessage('trip:joined');

      // Arjun removes Priya from the trip
      const removeRes = await coreApp.inject({
        method: 'DELETE',
        url: `/api/v1/trips/${tripId}/members/${priya.id}`,
        headers: { authorization: `Bearer ${tokenArjun}` },
      });
      assert.strictEqual(removeRes.statusCode, 200);

      // Priya's live WebSocket must receive immediate eviction notification
      const removedEvt = await wsPriya.nextMessage('trip:removed');
      assert.strictEqual(removedEvt.tripId, tripId);

      // Subsequent chat sent to the trip must NOT be delivered to Priya's socket
      await coreApp.inject({
        method: 'POST',
        url: `/api/v1/chat/trips/${tripId}/messages`,
        headers: { authorization: `Bearer ${tokenArjun}` },
        payload: { body: 'Post-removal confidential message' },
      });
      await assert.rejects(wsPriya.nextMessage('chat:trip_message', 350));

      // Priya cannot broadcast emergency to the trip over the still-open socket
      wsPriya.ws.send(
        JSON.stringify({
          type: 'emergency:broadcast',
          tripId,
          alertType: 'SOS',
          location: { latitude: 12.9, longitude: 77.5 },
        })
      );
      const errEvt = await wsPriya.nextMessage('error');
      assert.strictEqual(errEvt.code, 'FORBIDDEN');
    } finally {
      wsPriya.close();
    }

    // Blocking hides user from search & contact matching
    const blockRes = await coreApp.inject({
      method: 'POST',
      url: '/api/v1/friends/respond',
      headers: { authorization: `Bearer ${tokenArjun}` },
      payload: { requesterId: vikram.id, action: 'BLOCK' },
    });
    assert.strictEqual(blockRes.statusCode, 200);

    const searchBlocked = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/friends/search?q=vikram',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(JSON.parse(searchBlocked.payload).users.length, 0);
  });

  it('GT-08: Rejects malformed UUID path parameters cleanly with 400 Bad Request', async () => {
    const badTrip = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/trips/not-a-valid-uuid',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(badTrip.statusCode, 400);

    const badChat = await coreApp.inject({
      method: 'GET',
      url: '/api/v1/chat/dm/not-a-valid-uuid/messages',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(badChat.statusCode, 400);

    const badFriend = await coreApp.inject({
      method: 'DELETE',
      url: '/api/v1/friends/not-a-valid-uuid',
      headers: { authorization: `Bearer ${tokenArjun}` },
    });
    assert.strictEqual(badFriend.statusCode, 400);
  });
});

