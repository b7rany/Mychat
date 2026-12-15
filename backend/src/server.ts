import 'dotenv/config';
import express, { type NextFunction, type Request, type Response } from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { z } from 'zod';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const app = express();
const port = Number(process.env.PORT ?? 8080);
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret || jwtSecret.length < 32) {
  throw new Error('JWT_SECRET must be configured with at least 32 characters.');
}

app.use(helmet());
app.use(cors({ origin: process.env.CORS_ORIGIN?.split(',') ?? '*' }));
app.use(express.json({ limit: '32kb' }));
app.use('/api/auth', rateLimit({ windowMs: 15 * 60 * 1000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false }));

type TokenPayload = { userId: string; role: 'MEMBER' | 'ADMIN' };
type AuthRequest = Request & { auth?: TokenPayload };

function asyncRoute(handler: (req: AuthRequest, res: Response) => Promise<unknown>) {
  return (req: AuthRequest, res: Response, next: NextFunction) => {
    handler(req, res).catch(next);
  };
}

function authenticate(req: AuthRequest, res: Response, next: NextFunction) {
  const value = req.header('authorization');
  const token = value?.startsWith('Bearer ') ? value.slice(7) : undefined;
  if (!token) return res.status(401).json({ error: 'AUTH_REQUIRED' });
  try {
    req.auth = jwt.verify(token, jwtSecret!) as TokenPayload;
    next();
  } catch {
    return res.status(401).json({ error: 'INVALID_TOKEN' });
  }
}

const registerSchema = z.object({
  publicId: z.string().regex(/^\d{3}$/, 'المعرف يجب أن يتكون من ثلاثة أرقام'),
  displayName: z.string().trim().min(1).max(40),
  password: z.string().min(8).max(128),
  securityQuestion: z.string().trim().min(5).max(200),
  securityAnswer: z.string().trim().min(2).max(200)
});

app.get('/health', (_req, res) => res.json({ status: 'ok', service: 'esterahaati-api' }));

app.post('/api/auth/register', asyncRoute(async (req, res) => {
  const parsed = registerSchema.safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT', details: parsed.error.flatten() });

  const { publicId, displayName, password, securityQuestion, securityAnswer } = parsed.data;
  const existing = await prisma.user.findFirst({
    where: { OR: [{ publicId }, { username: publicId }] },
    select: { id: true }
  });
  if (existing) return res.status(409).json({ error: 'PUBLIC_ID_TAKEN' });

  const passwordHash = await bcrypt.hash(password, 12);
  const securityAnswerHash = await bcrypt.hash(securityAnswer.toLocaleLowerCase(), 12);
  const user = await prisma.user.create({
    data: {
      publicId,
      username: publicId,
      displayName,
      passwordHash,
      securityQuestion,
      securityAnswerHash
    },
    select: { id: true, publicId: true, displayName: true, role: true, createdAt: true }
  });
  return res.status(201).json({ user });
}));

app.post('/api/auth/recovery-question', asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\d{3}$/) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const user = await prisma.user.findUnique({
    where: { publicId: parsed.data.publicId },
    select: { securityQuestion: true }
  });
  if (!user?.securityQuestion) return res.status(404).json({ error: 'RECOVERY_NOT_AVAILABLE' });
  return res.json({ securityQuestion: user.securityQuestion });
}));

app.post('/api/auth/recover', asyncRoute(async (req, res) => {
  const parsed = z.object({
    publicId: z.string().regex(/^\d{3}$/),
    securityAnswer: z.string().trim().min(2).max(200),
    newPassword: z.string().min(10).max(128)
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });

  const user = await prisma.user.findUnique({ where: { publicId: parsed.data.publicId } });
  if (!user?.securityAnswerHash ||
      !(await bcrypt.compare(parsed.data.securityAnswer.toLocaleLowerCase(), user.securityAnswerHash))) {
    return res.status(401).json({ error: 'RECOVERY_VERIFICATION_FAILED' });
  }

  const passwordHash = await bcrypt.hash(parsed.data.newPassword, 12);
  await prisma.user.update({
    where: { id: user.id },
    data: { passwordHash, forcePasswordChange: false }
  });
  return res.json({ success: true });
}));

app.post('/api/auth/login', asyncRoute(async (req, res) => {
  const schema = z.object({ username: z.string().trim().min(1), password: z.string().min(1).max(128) });
  const parsed = schema.safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });

  const user = await prisma.user.findUnique({ where: { username: parsed.data.username } });
  if (!user || !user.isActive || !(await bcrypt.compare(parsed.data.password, user.passwordHash))) {
    return res.status(401).json({ error: 'INVALID_CREDENTIALS' });
  }

  const token = jwt.sign({ userId: user.id, role: user.role }, jwtSecret!, { expiresIn: '12h' });
  return res.json({
    token,
    mustChangePassword: user.forcePasswordChange,
    user: { id: user.id, publicId: user.publicId, username: user.username, displayName: user.displayName, role: user.role }
  });
}));

app.post('/api/auth/change-password', authenticate, asyncRoute(async (req, res) => {
  const schema = z.object({ currentPassword: z.string().min(1), newPassword: z.string().min(10).max(128) });
  const parsed = schema.safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });

  const user = await prisma.user.findUnique({ where: { id: req.auth!.userId } });
  if (!user || !(await bcrypt.compare(parsed.data.currentPassword, user.passwordHash))) {
    return res.status(401).json({ error: 'CURRENT_PASSWORD_INCORRECT' });
  }
  const passwordHash = await bcrypt.hash(parsed.data.newPassword, 12);
  await prisma.user.update({
    where: { id: user.id },
    data: { passwordHash, forcePasswordChange: false }
  });
  return res.json({ success: true });
}));


// Conversation membership is checked on every read/write request. joinedAt is the
// visibility boundary: a returning member cannot retrieve messages from their absence.
async function activeMembership(conversationId: string, userId: string) {
  return prisma.conversationMember.findFirst({
    where: { conversationId, userId, leftAt: null },
    select: { id: true, role: true, joinedAt: true, isMuted: true }
  });
}

app.get('/api/conversations', authenticate, asyncRoute(async (req, res) => {
  const memberships = await prisma.conversationMember.findMany({
    where: { userId: req.auth!.userId, leftAt: null, conversation: { isActive: true } },
    orderBy: { conversation: { updatedAt: 'desc' } },
    include: {
      conversation: {
        include: {
          members: { where: { leftAt: null }, include: { user: { select: { publicId: true, displayName: true } } } },
          messages: { where: { createdAt: { gte: new Date(0) } }, orderBy: { createdAt: 'desc' }, take: 1,
            include: { sender: { select: { displayName: true } } } }
        }
      }
    }
  });
  return res.json({ conversations: memberships.map((membership) => ({
    id: membership.conversation.id,
    type: membership.conversation.type,
    title: membership.conversation.title,
    description: membership.conversation.description,
    role: membership.role,
    joinedAt: membership.joinedAt,
    memberCount: membership.conversation.members.length,
    members: membership.conversation.members.map((m) => ({ publicId: m.user.publicId, displayName: m.user.displayName })),
    lastMessage: membership.conversation.messages[0] && membership.conversation.messages[0].createdAt >= membership.joinedAt ? membership.conversation.messages[0] : null
  })) });
}));

app.post('/api/conversations/private', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\\d{3}$/) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const target = await prisma.user.findUnique({ where: { publicId: parsed.data.publicId } });
  if (!target || !target.isActive) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.id === req.auth!.userId) return res.status(400).json({ error: 'CANNOT_MESSAGE_SELF' });

  const existing = await prisma.conversation.findFirst({
    where: {
      type: 'PRIVATE', isActive: true,
      AND: [
        { members: { some: { userId: req.auth!.userId, leftAt: null } } },
        { members: { some: { userId: target.id, leftAt: null } } }
      ]
    },
    select: { id: true }
  });
  if (existing) return res.json({ conversationId: existing.id, created: false });

  const conversation = await prisma.conversation.create({
    data: {
      type: 'PRIVATE',
      createdById: req.auth!.userId,
      members: { create: [
        { userId: req.auth!.userId, role: 'MEMBER' },
        { userId: target.id, role: 'MEMBER' }
      ] }
    },
    select: { id: true }
  });
  return res.status(201).json({ conversationId: conversation.id, created: true });
}));

app.post('/api/conversations/groups', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({
    title: z.string().trim().min(2).max(80),
    description: z.string().trim().max(300).optional()
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversation = await prisma.conversation.create({
    data: {
      type: 'GROUP',
      title: parsed.data.title,
      description: parsed.data.description,
      createdById: req.auth!.userId,
      members: { create: { userId: req.auth!.userId, role: 'OWNER' } }
    },
    select: { id: true, title: true, description: true, createdAt: true }
  });
  return res.status(201).json({ conversation });
}));

app.post('/api/conversations/:id/members', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\\d{3}$/) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const actor = await activeMembership(conversationId, req.auth!.userId);
  if (!actor || !['OWNER', 'MODERATOR'].includes(actor.role)) return res.status(403).json({ error: 'GROUP_MODERATOR_ONLY' });
  const conversation = await prisma.conversation.findUnique({ where: { id: conversationId }, select: { type: true } });
  if (!conversation || conversation.type !== 'GROUP') return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const target = await prisma.user.findUnique({ where: { publicId: parsed.data.publicId } });
  if (!target || !target.isActive) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  const previous = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: target.id } }
  });
  if (previous?.leftAt === null) return res.status(409).json({ error: 'ALREADY_MEMBER' });
  if (previous) {
    await prisma.conversationMember.update({
      where: { id: previous.id },
      data: { joinedAt: new Date(), leftAt: null, role: 'MEMBER' }
    });
  } else {
    await prisma.conversationMember.create({ data: { conversationId, userId: target.id, role: 'MEMBER' } });
  }
  return res.json({ success: true });
}));

app.get('/api/conversations/:id/messages', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  const before = req.query.before ? new Date(String(req.query.before)) : undefined;
  if (before && Number.isNaN(before.getTime())) return res.status(400).json({ error: 'INVALID_CURSOR' });
  const messages = await prisma.message.findMany({
    where: {
      conversationId,
      createdAt: { gte: membership.joinedAt, ...(before ? { lt: before } : {}) }
    },
    orderBy: { createdAt: 'desc' },
    take: 50,
    include: {
      sender: { select: { id: true, publicId: true, displayName: true } },
      reads: { select: { userId: true, readAt: true, user: { select: { displayName: true } } } }
    }
  });
  return res.json({ messages: messages.reverse(), joinedAt: membership.joinedAt });
}));

app.post('/api/conversations/:id/messages', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ content: z.string().trim().min(1).max(4000) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (membership.isMuted) return res.status(403).json({ error: 'MEMBER_MUTED' });
  const message = await prisma.message.create({
    data: { conversationId, senderId: req.auth!.userId, content: parsed.data.content },
    include: { sender: { select: { id: true, publicId: true, displayName: true } } }
  });
  await prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
  return res.status(201).json({ message });
}));

app.post('/api/conversations/:id/read', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ messageIds: z.array(z.string().min(1)).max(100) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  const visibleMessages = await prisma.message.findMany({
    where: { id: { in: parsed.data.messageIds }, conversationId, createdAt: { gte: membership.joinedAt } },
    select: { id: true }
  });
  await prisma.messageRead.createMany({
    data: visibleMessages.map((message) => ({ messageId: message.id, userId: req.auth!.userId })),
    skipDuplicates: true
  });
  return res.json({ success: true, marked: visibleMessages.length });
}));

app.post('/api/conversations/:id/leave', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(404).json({ error: 'NOT_A_MEMBER' });
  if (membership.role === 'OWNER') return res.status(400).json({ error: 'OWNER_CANNOT_LEAVE' });
  await prisma.conversationMember.update({
    where: { id: membership.id },
    data: { leftAt: new Date() }
  });
  return res.json({ success: true });
}));

app.get('/api/admin/overview', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const [users, activeUsers] = await Promise.all([
    prisma.user.count(),
    prisma.user.count({ where: { isActive: true } })
  ]);
  return res.json({ users, activeUsers });
}));

app.use((error: unknown, _req: Request, res: Response, _next: NextFunction) => {
  // Keep internal error details in server logs only.
  console.error(error);
  return res.status(500).json({ error: 'INTERNAL_SERVER_ERROR' });
});

app.listen(port, () => {
  console.log(`Esterahti API listening on port ${port}`);
});

process.on('SIGINT', async () => { await prisma.$disconnect(); process.exit(0); });
process.on('SIGTERM', async () => { await prisma.$disconnect(); process.exit(0); });
