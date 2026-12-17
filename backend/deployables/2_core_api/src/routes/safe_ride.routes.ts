import { FastifyInstance } from 'fastify';
import { authenticateRequest } from '../middleware/auth.middleware';
import {
  SafeRideCheckinSchema,
  SafeRideSosSchema,
  StartSafeRideSchema,
} from '../../../../shared/src/models/platform_features.schemas';
import { SafeRideError, safeRideService } from '../../../../shared/src/services/safe_ride.service';

export async function safeRideRoutes(app: FastifyInstance) {
  function handleError(err: unknown, reply: any) {
    if (err instanceof SafeRideError) {
      return reply.status(err.statusCode).send({ error: err.message });
    }
    throw err;
  }

  app.get('/active', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const data = await safeRideService.getActiveStatus(user.id);
    return reply.status(200).send(data);
  });

  app.post('/start', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = StartSafeRideSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const session = await safeRideService.startSession(user.id, parsed.data);
      return reply.status(201).send({ session });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  app.post('/checkin', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = SafeRideCheckinSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const session = await safeRideService.checkin(user.id, parsed.data);
      return reply.status(200).send({ session, message: 'Check-in confirmed' });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  app.post('/stop', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    try {
      const session = await safeRideService.stopSession(user.id);
      return reply.status(200).send({ session, message: 'Safe Ride stopped safely' });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  app.post('/sos', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = SafeRideSosSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const result = await safeRideService.triggerManualSos(user.id, parsed.data);
      return reply.status(200).send(result);
    } catch (err) {
      return handleError(err, reply);
    }
  });
}

