import { FastifyInstance } from 'fastify';
import { authenticateRequest, requireValidUuid } from '../middleware/auth.middleware';
import {
  CreateStrangerTripSchema,
  JoinStrangerTripSchema,
  NearbyStrangerTripsQuerySchema,
  ReportStrangerTripSchema,
  RespondStrangerRequestSchema,
  StrangerTripChatSendSchema,
  UpdateStrangerTripStatusSchema,
} from '../../../../shared/src/models/stranger_trip.schemas';
import { StrangerTripError, strangerTripsService } from '../../../../shared/src/services/stranger_trips.service';

export async function strangerTripsRoutes(app: FastifyInstance) {
  function handleError(err: unknown, reply: any) {
    if (err instanceof StrangerTripError) {
      return reply.status(err.statusCode).send({ error: err.message });
    }
    throw err;
  }

  // 1. Create / Post a new Stranger Trip (Meet Point + Date/Time + Travel Destination)
  app.post('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = CreateStrangerTripSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const trip = await strangerTripsService.createTrip(user.id, parsed.data);
      return reply.status(201).send({ trip });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 2. Discover nearby Stranger Trips around the user's location
  app.get('/nearby', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = NearbyStrangerTripsQuerySchema.safeParse(request.query);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    const trips = await strangerTripsService.listNearby(
      user.id,
      parsed.data.lat,
      parsed.data.lng,
      parsed.data.radiusKm,
      parsed.data.date
    );
    return reply.status(200).send({ trips });
  });

  // 3. List Stranger Trips I host or requested to join
  app.get('/mine', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const trips = await strangerTripsService.listMine(user.id);
    return reply.status(200).send({ trips });
  });

  // 4. Get full Stranger Trip details (includes requests if caller is host)
  app.get('/:id', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    try {
      const data = await strangerTripsService.getTripDetails(id, user.id);
      return reply.status(200).send(data);
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 5. Update trip status (Host only: OPEN, FULL, STARTED, COMPLETED, CANCELLED)
  app.patch('/:id/status', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    const parsed = UpdateStrangerTripStatusSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const trip = await strangerTripsService.updateStatus(id, user.id, parsed.data.status);
      return reply.status(200).send({ trip });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 6. Send a Double Opt-In join request
  app.post('/:id/request', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    const parsed = JoinStrangerTripSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const result = await strangerTripsService.requestToJoin(id, user.id, parsed.data.note);
      return reply.status(200).send(result);
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 7. Host views incoming join requests
  app.get('/:id/requests', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    try {
      const requests = await strangerTripsService.listRequests(id, user.id);
      return reply.status(200).send({ requests });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 8. Host Accepts / Declines / Blocks a requester
  app.patch('/:id/requests/:requesterId', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const params = request.params as any;
    const id = requireValidUuid(params.id, 'stranger trip ID', reply);
    if (!id) return;
    const requesterId = requireValidUuid(params.requesterId, 'requester ID', reply);
    if (!requesterId) return;

    const parsed = RespondStrangerRequestSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const updated = await strangerTripsService.respondToRequest(
        id,
        requesterId,
        user.id,
        parsed.data.action
      );
      return reply.status(200).send({ request: updated });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 9. Get encrypted Stranger Trip chat history (Host + ACCEPTED riders only)
  app.get('/:id/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    const limitParam = Number((request.query as any)?.limit || 50);
    const limit = Number.isFinite(limitParam) ? Math.min(Math.max(limitParam, 1), 200) : 50;

    try {
      const messages = await strangerTripsService.getMessages(id, user.id, limit);
      return reply.status(200).send({ messages });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 10. Send encrypted message to Stranger Trip chat (Host + ACCEPTED riders only)
  app.post('/:id/messages', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    const parsed = StrangerTripChatSendSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const message = await strangerTripsService.sendMessage(id, user.id, parsed.data.body);
      return reply.status(201).send({ message });
    } catch (err) {
      return handleError(err, reply);
    }
  });

  // 11. Report a Stranger Trip
  app.post('/:id/report', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'stranger trip ID', reply);
    if (!id) return;

    const parsed = ReportStrangerTripSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const report = await strangerTripsService.reportTrip(id, user.id, parsed.data.reason);
      return reply.status(201).send({ report });
    } catch (err) {
      return handleError(err, reply);
    }
  });
}

