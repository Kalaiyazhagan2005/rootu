import { FastifyInstance, FastifyPluginAsync } from 'fastify';
import { friendsService } from '../../../../shared/src/services/friends.service';
import {
  UsernameSchema,
  FriendRequestSchema,
  FriendRespondSchema,
  MatchContactsSchema,
} from '../../../../shared/src/models/group_trip.schemas';
import { authenticateRequest, requireValidUuid } from '../middleware/auth.middleware';

export const friendsRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  // Set or update @username handle
  fastify.put('/username', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = UsernameSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const updated = await friendsService.setUsername(user.id, parseResult.data.username);
      return reply.status(200).send({ user: updated });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to update username',
      });
    }
  });

  // Search users by @username or full name (privacy-safe: never exposes phone numbers)
  fastify.get('/search', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const query = String((request.query as any)?.q || '');
    const results = await friendsService.searchUsers(query, user.id);
    return reply.status(200).send({ users: results });
  });

  // Match contacts from user's address book to existing RootU accounts
  fastify.post('/match-contacts', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = MatchContactsSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    const matches = await friendsService.matchContacts(parseResult.data.phones, user.id);
    return reply.status(200).send({ users: matches });
  });

  // List accepted friends and pending incoming/outgoing requests
  fastify.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const data = await friendsService.listFriends(user.id);
    return reply.status(200).send(data);
  });

  // Send a friend request
  fastify.post('/request', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = FriendRequestSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const result = await friendsService.sendFriendRequest(user.id, parseResult.data);
      return reply.status(201).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to send friend request',
      });
    }
  });

  // Accept, decline, or block an incoming friend request
  fastify.post('/respond', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = FriendRespondSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const result = await friendsService.respondToRequest(
        user.id,
        parseResult.data.requesterId,
        parseResult.data.action
      );
      return reply.status(200).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to respond to friend request',
      });
    }
  });

  // Remove a friend or cancel an outgoing friend request
  fastify.delete('/:peerId', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const peerId = requireValidUuid((request.params as any)?.peerId, 'peer ID', reply);
    if (!peerId) return;

    try {
      const result = await friendsService.removeFriend(user.id, peerId);
      return reply.status(200).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to remove friend',
      });
    }
  });
};

