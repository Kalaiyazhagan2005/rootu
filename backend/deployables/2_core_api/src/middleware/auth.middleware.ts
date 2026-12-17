import { FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { db, UserRecord } from '../../../../shared/src/database/db';
import { TokenService } from '../../../../shared/src/services/token.service';

const UuidSchema = z.string().uuid();

export function requireValidUuid(
  value: unknown,
  label: string,
  reply: FastifyReply
): string | null {
  const parsed = UuidSchema.safeParse(value);
  if (!parsed.success) {
    reply.status(400).send({
      error: 'Validation Error',
      details: [`Invalid ${label} format`],
    });
    return null;
  }
  return parsed.data;
}

export async function authenticateRequest(
  request: FastifyRequest,
  reply: FastifyReply
): Promise<UserRecord | null> {
  const authHeader = request.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    reply.status(401).send({ error: 'Missing or malformed authorization header' });
    return null;
  }

  const token = authHeader.substring(7);
  try {
    const payload = TokenService.verifyAccessToken(token);
    const user = await db.findUserById(payload.userId);
    if (!user) {
      reply.status(404).send({ error: 'User not found' });
      return null;
    }

    if (!user.isActive) {
      reply.status(403).send({ error: 'Account is deactivated' });
      return null;
    }

    if (user.passwordChangedAt && user.createdAt && user.passwordChangedAt.getTime() > user.createdAt.getTime()) {
      const tokenIssuedAtMs = payload.issuedAtMs || (payload.iat ? payload.iat * 1000 : 0);
      if (tokenIssuedAtMs < user.passwordChangedAt.getTime()) {
        reply.status(401).send({ error: 'Session invalidated due to password reset. Please log in again.' });
        return null;
      }
    }

    return user;
  } catch {
    reply.status(401).send({ error: 'Invalid or expired access token' });
    return null;
  }
}

