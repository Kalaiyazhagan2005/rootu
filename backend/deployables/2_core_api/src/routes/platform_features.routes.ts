import { FastifyInstance } from 'fastify';
import { authenticateRequest, requireValidUuid } from '../middleware/auth.middleware';
import {
  CreateGeofenceSchema,
  CreatePhotoPinSchema,
  NearbyPinsQuerySchema,
  RegisterPushTokenSchema,
  RemovePushTokenSchema,
  ReportPhotoPinSchema,
  UpdateGeofenceSchema,
  UpdateProfileSchema,
} from '../../../../shared/src/models/platform_features.schemas';
import {
  communityFeaturesService,
  FeatureError,
} from '../../../../shared/src/services/community_features.service';

function handleFeatureError(err: any, reply: any) {
  if (err instanceof FeatureError || err?.status) {
    return reply.status(err.statusCode || err.status).send({ error: err.message });
  }
  throw err;
}

export async function geofencesRoutes(app: FastifyInstance) {
  app.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const alarms = await communityFeaturesService.listGeofences(user.id);
    return reply.status(200).send({ alarms });
  });

  app.post('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = CreateGeofenceSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    const alarm = await communityFeaturesService.createGeofence(user.id, parsed.data);
    return reply.status(201).send({ alarm });
  });

  app.patch('/:id', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const id = requireValidUuid((request.params as any).id, 'geofence ID', reply);
    if (!id) return;
    const parsed = UpdateGeofenceSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    try {
      const alarm = await communityFeaturesService.updateGeofence(id, user.id, parsed.data);
      return reply.status(200).send({ alarm });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });

  app.delete('/:id', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const id = requireValidUuid((request.params as any).id, 'geofence ID', reply);
    if (!id) return;
    try {
      await communityFeaturesService.deleteGeofence(id, user.id);
      return reply.status(200).send({ message: 'Geofence alarm deleted' });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });
}

export async function photoPinsRoutes(app: FastifyInstance) {
  app.get('/nearby', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = NearbyPinsQuerySchema.safeParse(request.query);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    const pins = await communityFeaturesService.listNearbyPhotoPins(
      user.id,
      parsed.data.lat,
      parsed.data.lng,
      parsed.data.radiusKm
    );
    return reply.status(200).send({ pins });
  });

  app.post('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = CreatePhotoPinSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    try {
      const pin = await communityFeaturesService.createPhotoPin(user.id, parsed.data);
      return reply.status(201).send({ pin });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });

  app.delete('/:id', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const id = requireValidUuid((request.params as any).id, 'pin ID', reply);
    if (!id) return;
    try {
      await communityFeaturesService.deletePhotoPin(id, user.id);
      return reply.status(200).send({ message: 'Photo pin deleted' });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });

  app.post('/:id/report', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const id = requireValidUuid((request.params as any).id, 'pin ID', reply);
    if (!id) return;
    const parsed = ReportPhotoPinSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    try {
      const res = await communityFeaturesService.reportPhotoPin(id, user.id, parsed.data.reason);
      return reply.status(201).send(res);
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });
}

export async function notificationsRoutes(app: FastifyInstance) {
  app.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const notifications = await communityFeaturesService.listNotifications(user.id);
    return reply.status(200).send({ notifications });
  });

  app.post('/token', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = RegisterPushTokenSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    const token = await communityFeaturesService.registerPushToken(
      user.id,
      parsed.data.platform,
      parsed.data.pushToken
    );
    return reply.status(201).send({ token });
  });

  app.delete('/token', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = RemovePushTokenSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    await communityFeaturesService.removePushToken(user.id, parsed.data.pushToken);
    return reply.status(200).send({ message: 'Push token unregistered' });
  });

  app.patch('/:id/read', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const id = requireValidUuid((request.params as any).id, 'notification ID', reply);
    if (!id) return;
    try {
      await communityFeaturesService.markNotificationRead(id, user.id);
      return reply.status(200).send({ message: 'Marked as read' });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });
}

export async function profileRoutes(app: FastifyInstance) {
  app.get('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    try {
      const profile = await communityFeaturesService.getProfile(user.id);
      return reply.status(200).send({ profile });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });

  app.patch('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    const parsed = UpdateProfileSchema.safeParse(request.body ?? {});
    if (!parsed.success) {
      return reply.status(400).send({ error: 'Validation failed', details: parsed.error.flatten().fieldErrors });
    }
    try {
      const profile = await communityFeaturesService.updateProfile(user.id, parsed.data);
      return reply.status(200).send({ profile });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });

  app.delete('/', async (request, reply) => {
    const user = await authenticateRequest(request, reply);
    if (!user) return;
    try {
      await communityFeaturesService.deactivateAccount(user.id);
      return reply.status(200).send({ message: 'Account deactivated and tokens revoked' });
    } catch (err) {
      return handleFeatureError(err, reply);
    }
  });
}

