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
  const parsed = z.object({ publicId: z.string().regex(/^\\d{3}$/) }).safeParse(req.body);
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
    publicId: z.string().regex(/^\\d{3}$/),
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
