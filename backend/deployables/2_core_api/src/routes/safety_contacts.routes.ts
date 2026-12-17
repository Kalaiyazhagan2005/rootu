import { FastifyInstance } from 'fastify';
import { authenticateRequest, requireValidUuid } from '../middleware/auth.middleware';
import { CreateSafetyContactSchema } from '../../../../shared/src/models/platform_features.schemas';
import { SafeRideError, safeRideService } from '../../../../shared/src/services/safe_ride.service';

export async function safetyContactsRoutes(app: FastifyInstance) {
  app.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const contacts = await safeRideService.listContacts(user.id);
    return reply.status(200).send({ contacts });
  });

  app.post('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = CreateSafetyContactSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    try {
      const contact = await safeRideService.addContact(user.id, parsed.data);
      return reply.status(201).send({ contact });
    } catch (err: any) {
      if (err instanceof SafeRideError || err?.status) {
        return reply.status(err.statusCode || err.status).send({ error: err.message });
      }
      throw err;
    }
  });

  app.delete('/:id', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const id = requireValidUuid((request.params as any).id, 'safety contact ID', reply);
    if (!id) return;

    try {
      await safeRideService.removeContact(id, user.id);
      return reply.status(200).send({ message: 'Emergency contact removed' });
    } catch (err: any) {
      if (err instanceof SafeRideError) {
        return reply.status(err.statusCode).send({ error: err.message });
      }
      throw err;
    }
  });
}

