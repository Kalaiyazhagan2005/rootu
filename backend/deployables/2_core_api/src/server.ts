import dns from 'dns';
dns.setDefaultResultOrder('ipv4first');
import Fastify, { FastifyInstance } from 'fastify';
import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import { config } from '../../../shared/src/config/env';
import { authRoutes } from './routes/auth.routes';
import { friendsRoutes } from './routes/friends.routes';
import { tripsRoutes } from './routes/trips.routes';
import { chatRoutes } from './routes/chat.routes';
import { strangerTripsRoutes } from './routes/stranger_trips.routes';
import { safetyContactsRoutes } from './routes/safety_contacts.routes';
import { safeRideRoutes } from './routes/safe_ride.routes';
import { placesRoutes } from './routes/places.routes';
import {
  geofencesRoutes,
  notificationsRoutes,
  photoPinsRoutes,
  profileRoutes,
} from './routes/platform_features.routes';
import { tripsService } from '../../../shared/src/services/trips.service';
import { safeRideScheduler } from '../../4_safe_ride_scheduler/src/scheduler';

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function buildApp(): FastifyInstance {
  const app = Fastify({
    logger: config.env === 'development',
    trustProxy: true,
  });

  // CORS configuration
  app.register(cors, {
    origin: true,
    credentials: true,
  });

  // Anti-DDoS and SMS Pumping IP Rate Limiter
  const isTest = process.env.NODE_ENV === 'test' || config.env === 'test';
  app.register(rateLimit, {
    max: isTest ? 10000 : config.security.maxOtpRequestsPerIpPerHour * 5,
    timeWindow: '1 hour',
    allowList: isTest ? ['127.0.0.1'] : [],
  });


  // Health check endpoint
  app.get('/health', async () => {
    return {
      status: 'ok',
      service: 'rootu-core-api',
      timestamp: new Date().toISOString(),
    };
  });

  // Register Core API Routes
  app.register(authRoutes, { prefix: '/api/v1/auth' });
  app.register(friendsRoutes, { prefix: '/api/v1/friends' });
  app.register(tripsRoutes, { prefix: '/api/v1/trips' });
  app.register(chatRoutes, { prefix: '/api/v1/chat' });
  app.register(strangerTripsRoutes, { prefix: '/api/v1/stranger-trips' });
  app.register(safetyContactsRoutes, { prefix: '/api/v1/safety-contacts' });
  app.register(safeRideRoutes, { prefix: '/api/v1/safe-ride' });
  app.register(placesRoutes, { prefix: '/api/v1/places' });
  app.register(geofencesRoutes, { prefix: '/api/v1/geofences' });
  app.register(photoPinsRoutes, { prefix: '/api/v1/pins' });
  app.register(notificationsRoutes, { prefix: '/api/v1/notifications' });
  app.register(profileRoutes, { prefix: '/api/v1/profile' });

  // Public invite landing page for friends who do not yet have the RootU app installed
  app.get('/join/:code', async (request, reply) => {
    const code = String((request.params as any).code || '').trim().toUpperCase();
    try {
      const preview = await tripsService.previewInvite(code);
      const title = escapeHtml(preview.title);
      const organizer = escapeHtml(preview.organizerName);
      const destination = preview.destinationName ? `<p>Destination: ${escapeHtml(preview.destinationName)}</p>` : '';
      const safeCode = escapeHtml(code);
      const deepLink = `rootu://join/${encodeURIComponent(code)}`;

      return reply.type('text/html').send(`<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Join ${title} - RootU</title></head>
<body style="font-family:sans-serif;max-width:480px;margin:40px auto;padding:20px;">
  <h2>You are invited to a RootU Group Trip</h2>
  <h3>${title}</h3>
  <p>Organized by ${organizer} (${preview.memberCount} members)</p>
  ${destination}
  <p>Join Code: <strong>${safeCode}</strong></p>
  <p><a href="${deepLink}">Open in RootU App</a></p>
  <p>Do not have RootU installed yet? Install RootU, create your account, and enter code <strong>${safeCode}</strong> in Group Trips.</p>
</body>
</html>`);
    } catch {
      return reply.status(404).type('text/html').send(
        '<!DOCTYPE html><html><body style="font-family:sans-serif;padding:20px;"><h3>Invite link is invalid or expired.</h3></body></html>'
      );
    }
  });

  return app;
}

export async function startServer() {
  const app = buildApp();
  try {
    const address = await app.listen({
      port: config.port,
      host: config.host,
    });
    safeRideScheduler.start();
    console.log(`[RootU Core API] Server listening on ${address}`);
  } catch (err) {
    console.error('[RootU Core API] Failed to start server:', err);
    process.exit(1);
  }
}

// Start if executed directly
if (require.main === module) {
  startServer();
}

