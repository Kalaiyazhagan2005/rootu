import { FastifyInstance } from 'fastify';
import { authenticateRequest } from '../middleware/auth.middleware';
import {
  PlacesSearchQuerySchema,
  ReverseGeocodeQuerySchema,
} from '../../../../shared/src/models/platform_features.schemas';
import { placesService } from '../../../../shared/src/services/places.service';

export async function placesRoutes(app: FastifyInstance) {
  app.get('/search', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = PlacesSearchQuerySchema.safeParse(request.query);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    const result = await placesService.searchPlaces(
      parsed.data.q,
      parsed.data.lat,
      parsed.data.lng,
      parsed.data.limit
    );
    return reply.status(200).send(result);
  });

  app.get('/reverse', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;

    const parsed = ReverseGeocodeQuerySchema.safeParse(request.query);
    if (!parsed.success) {
      return reply.status(400).send({
        error: 'Validation failed',
        details: parsed.error.flatten().fieldErrors,
      });
    }

    const label = await placesService.reverseGeocode(parsed.data.lat, parsed.data.lng);
    return reply.status(200).send({ label });
  });
}

