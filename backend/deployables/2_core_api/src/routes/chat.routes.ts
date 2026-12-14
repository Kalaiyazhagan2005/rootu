import { FastifyInstance, FastifyPluginAsync } from 'fastify';
import { chatService } from '../../../../shared/src/services/chat.service';
import { realtimeBridge } from '../../../../shared/src/services/realtime_bridge';
import { SendChatMessageSchema } from '../../../../shared/src/models/group_trip.schemas';
import { authenticateRequest } from '../middleware/auth.middleware';

export const chatRoutes: FastifyPluginAsync = async (fastify: FastifyInstance) => {
  // Fetch group trip chat history
  fastify.get('/trips/:tripId/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const tripId = String((request.params as any).tripId || '');
    const limit = parseInt(String((request.query as any)?.limit || '50'), 10) || 50;

    try {
      const messages = await chatService.getTripMessages(tripId, user.id, limit);
      return reply.status(200).send({ messages });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to fetch trip chat messages',
      });
    }
  });

  // Send a message into a group trip chat
  fastify.post('/trips/:tripId/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = SendChatMessageSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    const tripId = String((request.params as any).tripId || '');
    try {
      const message = await chatService.sendTripMessage(tripId, user.id, parseResult.data.body);
      await realtimeBridge.publishTripChat(tripId, message);
      return reply.status(201).send({ message });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to send trip message',
      });
    }
  });

  // Fetch 1-to-1 direct messages with an accepted friend
  fastify.get('/dm/:friendId/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const friendId = String((request.params as any).friendId || '');
    const limit = parseInt(String((request.query as any)?.limit || '50'), 10) || 50;

    try {
      const messages = await chatService.getDmMessages(user.id, friendId, limit);
      return reply.status(200).send({ messages });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to fetch direct messages',
      });
    }
  });

  // Send a 1-to-1 direct message to an accepted friend
  fastify.post('/dm/:friendId/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parseResult = SendChatMessageSchema.safeParse(request.body);
    if (!parseResult.success) {
      return reply.status(400).send({
        error: 'Validation Error',
        details: parseResult.error.errors.map((e) => e.message),
      });
    }

    const friendId = String((request.params as any).friendId || '');
    try {
      const message = await chatService.sendDmMessage(user.id, friendId, parseResult.data.body);
      await realtimeBridge.publishDirectMessage(user.id, friendId, message);
      return reply.status(201).send({ message });
    } catch (err: any) {
      return reply.status(err.status || 500).send({
        error: err.message || 'Failed to send direct message',
      });
    }
  });
};

