import { FastifyInstance, FastifyPluginAsync } from 'fastify';
import { tripsService } from '../../../../shared/src/services/trips.service';
import { realtimeBridge } from '../../../../shared/src/services/realtime_bridge';
import {
  CreateTripSchema,
  AddTripMemberSchema,
  UpdateMemberRoleSchema,
  JoinTripByCodeSchema,
} from '../../../../shared/src/models/group_trip.schemas';
import { authenticateRequest, requireValidUuid } from '../middleware/auth.middleware';

export const tripsRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  // Public invite preview for non-app friends opening a link (strictly zero PII leaked)
  fastify.get('/invite/:code', async (request, reply) => {
    const code = String((request.params as any).code || '');
    try {
      const preview = await tripsService.previewInvite(code);
      return reply.status(200).send(preview);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to preview invite',
      });
    }
  });

  // Create a new group trip (organizer becomes ADMIN)
  fastify.post('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = CreateTripSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const result = await tripsService.createTrip(user.id, parseResult.data);
      return reply.status(201).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to create group trip',
      });
    }
  });

  // List all active group trips the authenticated user is part of
  fastify.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const trips = await tripsService.listMyTrips(user.id);
    return reply.status(200).send({ trips });
  });

  // Join an existing group trip using its invite code
  fastify.post('/join', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = JoinTripByCodeSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const result = await tripsService.joinTripByCode(user.id, parseResult.data.code);
      return reply.status(200).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to join group trip',
      });
    }
  });

  // Get detailed group trip info, member list with admin flags, and invite payload
  fastify.get('/:tripId', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = requireValidUuid((request.params as any)?.tripId, 'trip ID', reply);
    if (!tripId) return;

    try {
      const proto = (request.headers['x-forwarded-proto'] as string) || 'http';
      const host = request.headers.host;
      const basePublicUrl = host ? `${proto}://${host}` : undefined;
      const result = await tripsService.getTripDetail(tripId, user.id, basePublicUrl);
      return reply.status(200).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to load group trip',
      });
    }
  });

  // Admin: Add an accepted friend directly into the group trip
  fastify.post('/:tripId/members', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = requireValidUuid((request.params as any)?.tripId, 'trip ID', reply);
    if (!tripId) return;

    const parseResult = AddTripMemberSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const members = await tripsService.addFriendToTrip(
        tripId,
        user.id,
        parseResult.data.userId
      );
      return reply.status(201).send({ members });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to add member',
      });
    }
  });

  // Admin: Promote or demote a member between ADMIN and RIDER
  fastify.patch('/:tripId/members/:userId/role', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = requireValidUuid((request.params as any)?.tripId, 'trip ID', reply);
    if (!tripId) return;
    const targetUserId = requireValidUuid((request.params as any)?.userId, 'user ID', reply);
    if (!targetUserId) return;

    const parseResult = UpdateMemberRoleSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    try {
      const members = await tripsService.updateMemberRole(
        tripId,
        user.id,
        targetUserId,
        parseResult.data.role
      );
      return reply.status(200).send({ members });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to update member role',
      });
    }
  });

  // Admin removes a member, or a member leaves the group trip
  fastify.delete('/:tripId/members/:userId', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = requireValidUuid((request.params as any)?.tripId, 'trip ID', reply);
    if (!tripId) return;
    const targetUserId = requireValidUuid((request.params as any)?.userId, 'user ID', reply);
    if (!targetUserId) return;

    try {
      const result = await tripsService.removeMember(tripId, user.id, targetUserId);
      await realtimeBridge.publishTripMemberRemoved(tripId, targetUserId);
      return reply.status(200).send(result);
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to remove member',
      });
    }
  });

  // Admin: Regenerate / revoke old invite link and issue a fresh 7-day code
  fastify.post('/:tripId/invite/regenerate', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = requireValidUuid((request.params as any)?.tripId, 'trip ID', reply);
    if (!tripId) return;

    try {
      const proto = (request.headers['x-forwarded-proto'] as string) || 'http';
      const host = request.headers.host;
      const basePublicUrl = host ? `${proto}://${host}` : undefined;
      const invite = await tripsService.regenerateInvite(tripId, user.id, basePublicUrl);
      return reply.status(200).send({ invite });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to regenerate invite link',
      });
    }
  });
};

