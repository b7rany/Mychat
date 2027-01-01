import 'dotenv/config';
import { createServer } from 'node:http';
import { Server as SocketIOServer } from 'socket.io';
import express, { type NextFunction, type Request, type Response } from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { z } from 'zod';
import { PrismaClient } from '@prisma/client';
import multer from 'multer';
import { randomUUID, randomBytes, createHash, createHmac } from 'node:crypto';
import { cert, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { mkdirSync, createReadStream, readdirSync, readFileSync, writeFileSync, statSync, cpSync, existsSync, statfsSync } from 'node:fs';
import { gzipSync, gunzipSync } from 'node:zlib';
import path from 'node:path';
import os from 'node:os';

const prisma = new PrismaClient();
let firebaseAdminApp: ReturnType<typeof initializeApp> | null = null;
try {
  const serviceAccount = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (serviceAccount) firebaseAdminApp = initializeApp({ credential: cert(JSON.parse(serviceAccount)) }, 'esterahaati-fcm');
} catch (error) {
  console.error('Firebase Admin initialization failed:', error instanceof Error ? error.name : 'UnknownError');
}
async function sendPushToUsers(userIds: string[], title: string, body: string, data: Record<string, string>) {
  if (!firebaseAdminApp || userIds.length === 0) return;
  try {
    const tokens = await prisma.devicePushToken.findMany({
      where: { userId: { in: [...new Set(userIds)] } }, select: { token: true }
    });
    const messaging = getMessaging(firebaseAdminApp);
    for (let offset = 0; offset < tokens.length; offset += 500) {
      const batch = tokens.slice(offset, offset + 500);
      try {
        const result = await messaging.sendEachForMulticast({
          tokens: batch.map(item => item.token),
          notification: { title, body },
          data,
          android: { priority: 'high' }
        });
        const invalidTokens = result.responses.flatMap((response, index) =>
          !response.success && ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(response.error?.code ?? '')
            ? [batch[index].token] : []);
        if (invalidTokens.length) await prisma.devicePushToken.deleteMany({ where: { token: { in: invalidTokens } } });
      } catch (error) {
        console.error('FCM delivery failed:', error instanceof Error ? error.name : 'UnknownError');
      }
    }
  } catch (error) {
    // Push delivery is best-effort and must never roll back a successfully stored announcement.
    console.error('FCM token lookup failed:', error instanceof Error ? error.name : 'UnknownError');
  }
}
const app = express();
// Render terminates TLS and forwards requests through one trusted proxy hop.
app.set('trust proxy', 1);
const mediaDir = path.resolve(process.env.MEDIA_DIR ?? './uploads');
mkdirSync(mediaDir, { recursive: true });
const allowedMedia = new Set(['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4', 'video/quicktime', 'application/pdf', 'text/plain', 'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/wav', 'audio/webm']);
const backupDir = path.resolve(process.env.BACKUP_DIR ?? './backups');
mkdirSync(backupDir, { recursive: true });

async function createDatabaseBackup() {
  const tables = {
    users: await prisma.user.findMany(),
    conversations: await prisma.conversation.findMany(),
    globalFeatureSettings: await prisma.globalFeatureSetting.findMany(),
    conversationMembers: await prisma.conversationMember.findMany(),
    messages: await prisma.message.findMany(),
    messageReads: await prisma.messageRead.findMany(),
    pinnedMessages: await prisma.pinnedMessage.findMany(),
    polls: await prisma.poll.findMany(),
    pollOptions: await prisma.pollOption.findMany(),
    pollVotes: await prisma.pollVote.findMany(),
    pttRequests: await prisma.pttRequest.findMany(),
    liveBroadcasts: await prisma.liveBroadcast.findMany(),
    broadcastSpeakerRequests: await prisma.broadcastSpeakerRequest.findMany(),
    groupJoinRequests: await prisma.groupJoinRequest.findMany(),
    groupInvites: await prisma.groupInvite.findMany(),
    userBlocks: await prisma.userBlock.findMany(),
    userReports: await prisma.userReport.findMany(),
    adminUserActions: await prisma.adminUserAction.findMany(),
    supportTickets: await prisma.supportTicket.findMany(),
    supportMessages: await prisma.supportMessage.findMany(),
    announcements: await prisma.announcement.findMany(),
    messageMentions: await prisma.messageMention.findMany(),
    devicePushTokens: await prisma.devicePushToken.findMany()
  };
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const filename = `esterahaati-${stamp}.json.gz`;
  const fullPath = path.join(backupDir, filename);
  const payload = { version: 1, createdAt: new Date().toISOString(), tables };
  writeFileSync(fullPath, gzipSync(Buffer.from(JSON.stringify(payload))), { mode: 0o600 });
  const mediaBackup = path.join(backupDir, filename + '.media');
  cpSync(mediaDir, mediaBackup, { recursive: true, force: true });
  return { filename, createdAt: payload.createdAt, sizeBytes: statSync(fullPath).size };
}

function reviveBackupDates(value: any): any {
  if (Array.isArray(value)) return value.map(reviveBackupDates);
  if (value && typeof value === 'object') {
    const result: Record<string, unknown> = {};
    for (const [key, item] of Object.entries(value)) {
      result[key] = typeof item === 'string' && /(At|Until)$/.test(key) ? new Date(item) : reviveBackupDates(item);
    }
    return result;
  }
  return value;
}

async function restoreDatabaseBackup(filename: string) {
  const fullPath = path.join(backupDir, filename);
  const snapshot = JSON.parse(gunzipSync(readFileSync(fullPath)).toString('utf8')) as {
    version: number; createdAt: string; tables: Record<string, unknown>
  };
  const requiredTables = [
    'users', 'conversations', 'globalFeatureSettings', 'conversationMembers', 'messages',
    'messageReads', 'pinnedMessages', 'polls', 'pollOptions', 'pollVotes', 'pttRequests',
    'liveBroadcasts', 'broadcastSpeakerRequests', 'groupJoinRequests', 'groupInvites',
    'userBlocks', 'userReports', 'adminUserActions', 'supportTickets', 'supportMessages',
    'announcements', 'messageMentions'
  ];
  if (snapshot.version !== 1 || !snapshot.tables || !Number.isFinite(Date.parse(snapshot.createdAt)) ||
      requiredTables.some(key => !Array.isArray(snapshot.tables[key])) ||
      (snapshot.tables.devicePushTokens !== undefined && !Array.isArray(snapshot.tables.devicePushTokens))) {
    throw new Error('INVALID_BACKUP');
  }
  const mediaBackup = path.join(backupDir, filename + '.media');
  if (!existsSync(mediaBackup) || !statSync(mediaBackup).isDirectory()) throw new Error('BACKUP_MEDIA_MISSING');
  const t = snapshot.tables as Record<string, any[]>;
  const data = (key: string) => reviveBackupDates(t[key]);
  await prisma.$transaction(async tx => {
    await tx.devicePushToken.deleteMany();
    await tx.messageMention.deleteMany();
    await tx.messageRead.deleteMany();
    await tx.pinnedMessage.deleteMany();
    await tx.pollVote.deleteMany();
    await tx.pollOption.deleteMany();
    await tx.poll.deleteMany();
    await tx.pttRequest.deleteMany();
    await tx.broadcastSpeakerRequest.deleteMany();
    await tx.liveBroadcast.deleteMany();
    await tx.groupJoinRequest.deleteMany();
    await tx.groupInvite.deleteMany();
    await tx.userReport.deleteMany();
    await tx.userBlock.deleteMany();
    await tx.adminUserAction.deleteMany();
    await tx.supportMessage.deleteMany();
    await tx.supportTicket.deleteMany();
    await tx.announcement.deleteMany();
    await tx.message.deleteMany();
    await tx.conversationMember.deleteMany();
    await tx.conversation.deleteMany();
    await tx.globalFeatureSetting.deleteMany();
    await tx.user.deleteMany();
    const insert = async (model: any, key: string) => { const rows = data(key); if (rows.length) await model.createMany({ data: rows }); };
    await insert(tx.user, 'users');
    await insert(tx.conversation, 'conversations');
    await insert(tx.globalFeatureSetting, 'globalFeatureSettings');
    await insert(tx.conversationMember, 'conversationMembers');
    await insert(tx.message, 'messages');
    await insert(tx.messageRead, 'messageReads');
    await insert(tx.pinnedMessage, 'pinnedMessages');
    await insert(tx.poll, 'polls');
    await insert(tx.pollOption, 'pollOptions');
    await insert(tx.pollVote, 'pollVotes');
    await insert(tx.pttRequest, 'pttRequests');
    await insert(tx.liveBroadcast, 'liveBroadcasts');
    await insert(tx.broadcastSpeakerRequest, 'broadcastSpeakerRequests');
    await insert(tx.groupJoinRequest, 'groupJoinRequests');
    await insert(tx.groupInvite, 'groupInvites');
    await insert(tx.userBlock, 'userBlocks');
    await insert(tx.userReport, 'userReports');
    await insert(tx.adminUserAction, 'adminUserActions');
    await insert(tx.supportTicket, 'supportTickets');
    await insert(tx.supportMessage, 'supportMessages');
    await insert(tx.announcement, 'announcements');
    await insert(tx.messageMention, 'messageMentions');
    if (Array.isArray(t.devicePushTokens)) await insert(tx.devicePushToken, 'devicePushTokens');
  }, { timeout: 120000 });
  cpSync(mediaBackup, mediaDir, { recursive: true, force: true });
}

const mediaUpload = multer({
  storage: multer.diskStorage({ destination: mediaDir, filename: (_req, file, cb) => cb(null, `${randomUUID()}${path.extname(file.originalname).slice(0, 12)}`) }),
  limits: { fileSize: 50 * 1024 * 1024, files: 1 },
  fileFilter: (_req, file, cb) => cb(null, allowedMedia.has(file.mimetype))
});
const port = Number(process.env.PORT ?? 8080);
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret || jwtSecret.length < 32) {
  throw new Error('JWT_SECRET must be configured with at least 32 characters.');
}

app.use(helmet());
app.use(cors({ origin: process.env.CORS_ORIGIN?.split(',') ?? '*' }));
app.use(express.json({ limit: '32kb' }));
app.use('/api/auth', rateLimit({ windowMs: 15 * 60 * 1000, limit: 30, standardHeaders: 'draft-8', legacyHeaders: false }));
const recoveryRateLimit = rateLimit({ windowMs: 15 * 60 * 1000, limit: 5, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'RECOVERY_RATE_LIMITED' } });
const reportRateLimit = rateLimit({ windowMs: 60 * 60 * 1000, limit: 5, standardHeaders: 'draft-8', legacyHeaders: false, message: { error: 'REPORT_RATE_LIMITED' } });

type TokenPayload = { userId: string; role: 'MEMBER' | 'ADMIN' };
type AuthRequest = Request & { auth?: TokenPayload };

const httpServer = createServer(app);
const io = new SocketIOServer(httpServer, {
  cors: { origin: process.env.CORS_ORIGIN?.split(',') ?? '*' },
  transports: ['websocket', 'polling']
});
io.use((socket, next) => {
  const token = socket.handshake.auth?.token;
  if (typeof token !== 'string' || !token) return next(new Error('AUTH_REQUIRED'));
  let payload: TokenPayload;
  try { payload = jwt.verify(token, jwtSecret!) as TokenPayload; }
  catch { return next(new Error('INVALID_TOKEN')); }
  void prisma.user.findUnique({ where: { id: payload.userId }, select: { isActive: true, role: true } })
    .then(user => {
      if (!user?.isActive) return next(new Error('ACCOUNT_DISABLED'));
      socket.data.userId = payload.userId;
      socket.data.role = user.role;
      next();
    })
    .catch(() => next(new Error('AUTH_FAILED')));
});
async function evictUserFromConversation(conversationId: string, userId: string) {
  const room = `conversation:${conversationId}`;
  const now = new Date();
  await prisma.pttRequest.updateMany({
    where: { conversationId, userId, status: { in: ['PENDING', 'GRANTED'] } },
    data: { status: 'REVOKED', decidedAt: now, expiresAt: now }
  });
  const activeBroadcasts = await prisma.liveBroadcast.findMany({
    where: { conversationId, isActive: true },
    select: { id: true }
  });
  for (const broadcast of activeBroadcasts) {
    await prisma.broadcastSpeakerRequest.updateMany({
      where: { broadcastId: broadcast.id, userId, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: now }
    });
  }
  const releasedScreen = await prisma.liveBroadcast.updateMany({
    where: { conversationId, isActive: true, screenSharerId: userId },
    data: { screenSharerId: null }
  });
  if (releasedScreen.count > 0) {
    io.to(room).emit('broadcast:screen-sharer', { userId: null });
    io.to(`rtc:SCREEN:${conversationId}`).emit('screen:force-stop', { userId });
  }
  io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', { userId });
  io.to(`rtc:BROADCAST:${conversationId}`).emit('broadcast:force-stop', { userId });
  for (const client of io.sockets.sockets.values()) {
    if (client.data.userId !== userId) continue;
    for (const joinedRoom of [...client.rooms]) {
      if (joinedRoom === room || joinedRoom.endsWith(`:${conversationId}`) && joinedRoom.startsWith('rtc:')) {
        if (joinedRoom.startsWith('rtc:')) client.to(joinedRoom).emit('rtc:peer-left', { userId });
        await client.leave(joinedRoom);
      }
    }
    if (client.data.rtcConversationId === conversationId) {
      client.data.rtcRoom = undefined;
      client.data.rtcConversationId = undefined;
      client.data.rtcMode = undefined;
      client.data.rtcSpeaking = false;
    }
  }
  const stillOnline = [...io.sockets.sockets.values()].some(client =>
    client.data.userId === userId && client.rooms.has(room));
  if (!stillOnline) io.to(room).emit('presence:changed', { userId, online: false });
}

io.on('connection', (socket) => {
  const userId = socket.data.userId as string;
  void socket.join(`user:${userId}`);
  const alreadyOnline = [...io.sockets.sockets.values()].some(client => client.id !== socket.id && client.data.userId === userId);
  if (!alreadyOnline) {
    void prisma.conversationMember.findMany({
      where: { userId, leftAt: null }, select: { conversationId: true }
    }).then(memberships => {
      for (const membership of memberships) {
        io.to(`conversation:${membership.conversationId}`).emit('presence:changed', { userId, online: true });
      }
    }).catch(error => console.error('Presence broadcast failed:', error));
  }
  socket.on('conversation:join', async (conversationId: unknown, acknowledge?: (result: unknown) => void) => {
    if (typeof conversationId !== 'string' || conversationId.length < 1 || conversationId.length > 128) {
      acknowledge?.({ success: false, error: 'INVALID_CONVERSATION' });
      return;
    }
    try {
      const membership = await activeMembership(conversationId, userId);
      if (!membership) {
        acknowledge?.({ success: false, error: 'NOT_A_MEMBER' });
        return;
      }
      if (await privateConversationBlocked(conversationId, userId)) {
        acknowledge?.({ success: false, error: 'USER_BLOCKED' });
        return;
      }
      const room = `conversation:${conversationId}`;
      await socket.join(room);
      const user = await prisma.user.findUnique({ where: { id: userId }, select: { displayName: true } });
      io.to(room).emit('presence:changed', { userId, displayName: user?.displayName ?? '', online: true });
      const activeMembers = await prisma.conversationMember.findMany({
        where: { conversationId, leftAt: null }, select: { userId: true }
      });
      const activeIds = new Set(activeMembers.map(member => member.userId));
      const onlineIds = [...new Set([...io.sockets.sockets.values()]
        .map(client => client.data.userId as string).filter(id => !!id && activeIds.has(id)))];
      socket.emit('presence:snapshot', { conversationId, userIds: onlineIds });
      acknowledge?.({ success: true });
    } catch {
      acknowledge?.({ success: false, error: 'JOIN_FAILED' });
    }
  });
  socket.on('typing:start', async (conversationId: unknown) => {
    if (typeof conversationId !== 'string') return;
    const room = `conversation:${conversationId}`;
    if (!socket.rooms.has(room)) return;
    const membership = await activeMembership(conversationId, userId);
    if (!membership || await privateConversationBlocked(conversationId, userId)) { await socket.leave(room); return; }
    const user = await prisma.user.findUnique({ where: { id: userId }, select: { displayName: true } });
    socket.to(room).emit('typing:update', { conversationId, userId, displayName: user?.displayName ?? '', typing: true });
  });
  socket.on('typing:stop', async (conversationId: unknown) => {
    if (typeof conversationId !== 'string') return;
    const room = `conversation:${conversationId}`;
    if (!socket.rooms.has(room)) return;
    const membership = await activeMembership(conversationId, userId);
    if (!membership || await privateConversationBlocked(conversationId, userId)) {
      await socket.leave(room);
      return;
    }
    socket.to(room).emit('typing:update', { conversationId, userId, typing: false });
  });
  socket.on('rtc:join', async (raw: unknown, acknowledge?: (result: unknown) => void) => {
    const parsed = z.object({
      conversationId: z.string().min(1).max(128),
      mode: z.enum(['PTT', 'CALL_AUDIO', 'CALL_VIDEO', 'BROADCAST', 'SCREEN']),
      speaking: z.boolean().optional()
    }).safeParse(raw);
    if (!parsed.success) { acknowledge?.({ success: false, error: 'INVALID_RTC_SESSION' }); return; }
    const { conversationId, mode } = parsed.data;
    try {
      const membership = await activeMembership(conversationId, userId);
      if (!membership) { acknowledge?.({ success: false, error: 'NOT_A_MEMBER' }); return; }
      const conversation = await prisma.conversation.findUnique({
        where: { id: conversationId }, select: { type: true, isActive: true }
      });
      if (!conversation?.isActive) { acknowledge?.({ success: false, error: 'CONVERSATION_UNAVAILABLE' }); return; }
      if (mode === 'CALL_AUDIO' || mode === 'CALL_VIDEO') {
        if (conversation.type !== 'PRIVATE') { acknowledge?.({ success: false, error: 'PRIVATE_CALL_ONLY' }); return; }
      }
      if (conversation.type === 'PRIVATE') {
        const participants = await prisma.conversationMember.findMany({
          where: { conversationId, leftAt: null }, select: { userId: true }
        });
        if (participants.length !== 2 || !participants.some(member => member.userId === userId)) {
          acknowledge?.({ success: false, error: 'PRIVATE_CALL_UNAVAILABLE' }); return;
        }
        const other = participants.find(member => member.userId !== userId);
        if (other && await isBlockedBetween(userId, other.userId)) {
          acknowledge?.({ success: false, error: 'USER_BLOCKED' }); return;
        }
      }
      if (mode === 'PTT') {
        if (conversation.type !== 'GROUP') { acknowledge?.({ success: false, error: 'GROUP_ONLY' }); return; }
        const ptt = await getPttState(conversationId);
        if (!ptt.enabled) { acknowledge?.({ success: false, error: 'PTT_DISABLED' }); return; }
        if (parsed.data.speaking === true) {
          const member = await prisma.conversationMember.findUnique({
            where: { conversationId_userId: { conversationId, userId } },
            select: { pttMuted: true, pttBlockedUntil: true }
          });
          const grant = await prisma.pttRequest.findFirst({
            where: { conversationId, userId, status: 'GRANTED', expiresAt: { gt: new Date() } },
            select: { id: true }
          });
          if (member?.pttMuted || (member?.pttBlockedUntil && member.pttBlockedUntil > new Date()) || !grant) {
            acknowledge?.({ success: false, error: 'PTT_PERMISSION_REQUIRED' }); return;
          }
        }
      } else if (mode === 'BROADCAST' || mode === 'SCREEN') {
        if (conversation.type !== 'GROUP') { acknowledge?.({ success: false, error: 'GROUP_ONLY' }); return; }
        const [group, global] = await Promise.all([
          prisma.conversation.findUnique({ where: { id: conversationId },
            select: { liveBroadcastEnabled: true, screenSharingEnabled: true } }),
          prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } })
        ]);
        const broadcast = await prisma.liveBroadcast.findFirst({
          where: { conversationId, isActive: true }, orderBy: { startedAt: 'desc' }
        });
        if (!group?.liveBroadcastEnabled || global?.liveBroadcastEnabled === false || !broadcast) {
          acknowledge?.({ success: false, error: 'BROADCAST_UNAVAILABLE' }); return;
        }
        if (mode === 'BROADCAST' && parsed.data.speaking === true && membership.role !== 'OWNER') {
          const grant = await prisma.broadcastSpeakerRequest.findFirst({
            where: { broadcastId: broadcast.id, userId, status: 'GRANTED' }, select: { id: true }
          });
          if (!grant) { acknowledge?.({ success: false, error: 'BROADCAST_SPEAKER_PERMISSION_REQUIRED' }); return; }
        }
        if (mode === 'SCREEN') {
          if (!group.screenSharingEnabled || global?.screenSharingEnabled === false) {
            acknowledge?.({ success: false, error: 'SCREEN_SHARING_DISABLED' }); return;
          }
          if (parsed.data.speaking === true) {
            const claim = await prisma.liveBroadcast.updateMany({
              where: { id: broadcast.id, isActive: true, OR: [{ screenSharerId: null }, { screenSharerId: userId }] },
              data: { screenSharerId: userId }
            });
            if (!claim.count) {
              acknowledge?.({ success: false, error: 'SCREEN_ALREADY_SHARED' }); return;
            }
            io.to(`conversation:${conversationId}`).emit('broadcast:screen-sharer', { userId });
          }
        }
      } else {
        if (conversation.type !== 'PRIVATE') {
          acknowledge?.({ success: false, error: 'PRIVATE_CALLS_ONLY' }); return;
        }
        const settings = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
        if (mode === 'CALL_AUDIO' && settings?.voiceCallsEnabled === false) {
          acknowledge?.({ success: false, error: 'VOICE_CALLS_DISABLED' }); return;
        }
        if (mode === 'CALL_VIDEO' && settings?.videoCallsEnabled === false) {
          acknowledge?.({ success: false, error: 'VIDEO_CALLS_DISABLED' }); return;
        }
      }
      const previousRoom = socket.data.rtcRoom as string | undefined;
      const previousMode = socket.data.rtcMode as string | undefined;
      const previousConversationId = socket.data.rtcConversationId as string | undefined;
      if (previousRoom && socket.rooms.has(previousRoom) && previousRoom !== `rtc:${mode}:${conversationId}`) {
        await socket.leave(previousRoom);
        socket.to(previousRoom).emit('rtc:peer-left', { userId });
        if (previousMode === 'SCREEN' && previousConversationId) {
          await prisma.liveBroadcast.updateMany({
            where: { conversationId: previousConversationId, isActive: true, screenSharerId: userId },
            data: { screenSharerId: null }
          });
          io.to(`conversation:${previousConversationId}`).emit('broadcast:screen-sharer', { userId: null });
        }
      }
      const room = `rtc:${mode}:${conversationId}`;
      const peers = [...(io.sockets.adapter.rooms.get(room) ?? [])]
        .map(id => io.sockets.sockets.get(id))
        .filter((peer): peer is NonNullable<typeof peer> => !!peer && peer.data.userId !== userId)
        .map(peer => ({ userId: peer.data.userId, speaking: peer.data.rtcSpeaking === true }));
      socket.data.rtcRoom = room;
      socket.data.rtcMode = mode;
      socket.data.rtcConversationId = conversationId;
      socket.data.rtcSpeaking = parsed.data.speaking === true;
      await socket.join(room);
      socket.to(room).emit('rtc:peer-joined', { userId, speaking: socket.data.rtcSpeaking });
      if (mode === 'CALL_AUDIO' || mode === 'CALL_VIDEO') {
        socket.to(`conversation:${conversationId}`).emit('rtc:incoming-call', {
          conversationId, callerId: userId, mode
        });
      }
      acknowledge?.({ success: true, peers });
    } catch {
      acknowledge?.({ success: false, error: 'RTC_JOIN_FAILED' });
    }
  });
  socket.on('rtc:signal', async (raw: unknown) => {
    const parsed = z.object({
      toUserId: z.string().min(1),
      signalType: z.enum(['OFFER', 'ANSWER', 'ICE']),
      data: z.record(z.string(), z.unknown())
    }).safeParse(raw);
    const room = socket.data.rtcRoom as string | undefined;
    const conversationId = socket.data.rtcConversationId as string | undefined;
    if (!parsed.success || !room || !conversationId || !socket.rooms.has(room)) return;
    const membership = await activeMembership(conversationId, userId);
    if (!membership || await privateConversationBlocked(conversationId, userId)) {
      await socket.leave(room);
      socket.data.rtcRoom = undefined;
      socket.data.rtcMode = undefined;
      socket.data.rtcConversationId = undefined;
      socket.data.rtcSpeaking = false;
      socket.emit('rtc:access-revoked', { conversationId, reason: 'USER_BLOCKED' });
      return;
    }
    if (socket.data.rtcMode === 'CALL_AUDIO' || socket.data.rtcMode === 'CALL_VIDEO') {
      const participants = await prisma.conversationMember.findMany({
        where: { conversationId, leftAt: null }, select: { userId: true }
      });
      const other = participants.find(member => member.userId !== userId);
      if (participants.length !== 2 || !other || other.userId !== parsed.data.toUserId ||
          await isBlockedBetween(userId, other.userId)) {
        await socket.leave(room);
        socket.data.rtcRoom = undefined;
        socket.data.rtcMode = undefined;
        socket.data.rtcConversationId = undefined;
        socket.data.rtcSpeaking = false;
        socket.emit('rtc:access-revoked', { conversationId, reason: 'CALL_PARTICIPANT_UNAVAILABLE' });
        return;
      }
    }
    if (socket.data.rtcMode === 'PTT' && socket.data.rtcSpeaking === true) {
      const [ptt, member, grant] = await Promise.all([
        getPttState(conversationId),
        prisma.conversationMember.findUnique({
          where: { conversationId_userId: { conversationId, userId } },
          select: { pttMuted: true, pttBlockedUntil: true }
        }),
        prisma.pttRequest.findFirst({
          where: { conversationId, userId, status: 'GRANTED', expiresAt: { gt: new Date() } },
          select: { id: true }
        })
      ]);
      if (!ptt.enabled || member?.pttMuted || (member?.pttBlockedUntil && member.pttBlockedUntil > new Date()) || !grant) {
        await socket.leave(room);
        socket.data.rtcRoom = undefined;
        socket.data.rtcMode = undefined;
        socket.data.rtcConversationId = undefined;
        socket.data.rtcSpeaking = false;
        socket.emit('rtc:force-stop', { userId, reason: 'PTT_PERMISSION_REVOKED' });
        socket.emit('rtc:access-revoked', { conversationId, reason: 'PTT_PERMISSION_REVOKED' });
        return;
      }
    }
    const targetSockets = [...(io.sockets.adapter.rooms.get(room) ?? [])]
      .map(id => io.sockets.sockets.get(id))
      .filter(peer => peer?.data.userId === parsed.data.toUserId);
    for (const target of targetSockets) {
      target?.emit('rtc:signal', {
        fromUserId: userId, signalType: parsed.data.signalType, data: parsed.data.data
      });
    }
  });
  socket.on('rtc:leave', async () => {
    const room = socket.data.rtcRoom as string | undefined;
    const mode = socket.data.rtcMode as string | undefined;
    const conversationId = socket.data.rtcConversationId as string | undefined;
    if (!room || !socket.rooms.has(room)) return;
    await socket.leave(room);
    socket.to(room).emit('rtc:peer-left', { userId });
    if (mode === 'SCREEN' && conversationId) {
      const released = await prisma.liveBroadcast.updateMany({
        where: { conversationId, isActive: true, screenSharerId: userId },
        data: { screenSharerId: null }
      });
      if (released.count > 0) {
        io.to(`conversation:${conversationId}`).emit('broadcast:screen-sharer', { userId: null });
      }
    }
    socket.data.rtcRoom = undefined;
    socket.data.rtcMode = undefined;
    socket.data.rtcConversationId = undefined;
    socket.data.rtcSpeaking = false;
  });
  socket.on('disconnecting', async () => {
    const rtcRoom = socket.data.rtcRoom as string | undefined;
    const rtcMode = socket.data.rtcMode as string | undefined;
    const rtcConversationId = socket.data.rtcConversationId as string | undefined;
    if (rtcRoom && socket.rooms.has(rtcRoom)) socket.to(rtcRoom).emit('rtc:peer-left', { userId });
    if (rtcMode === 'SCREEN' && rtcConversationId) {
      const released = await prisma.liveBroadcast.updateMany({
        where: { conversationId: rtcConversationId, isActive: true, screenSharerId: userId },
        data: { screenSharerId: null }
      });
      if (released.count > 0) {
        io.to(`conversation:${rtcConversationId}`).emit('broadcast:screen-sharer', { userId: null });
      }
    }
    const otherSession = [...io.sockets.sockets.values()].some(other => other.id !== socket.id && other.data.userId === userId);
    if (!otherSession) {
      const lastSeenAt = new Date();
      await prisma.user.updateMany({ where: { id: userId }, data: { lastSeenAt } });
      const memberships = await prisma.conversationMember.findMany({
        where: { userId, leftAt: null }, select: { conversationId: true }
      });
      for (const membership of memberships) {
        io.to(`conversation:${membership.conversationId}`).emit('presence:changed', {
          userId, online: false, lastSeenAt: lastSeenAt.toISOString()
        });
      }
    }
  });
});

function asyncRoute(handler: (req: AuthRequest, res: Response) => Promise<unknown>) {
  return (req: AuthRequest, res: Response, next: NextFunction) => {
    handler(req, res).catch(next);
  };
}

function authenticate(req: AuthRequest, res: Response, next: NextFunction) {
  const value = req.header('authorization');
  const token = value?.startsWith('Bearer ') ? value.slice(7) : undefined;
  if (!token) return res.status(401).json({ error: 'AUTH_REQUIRED' });
  let payload: TokenPayload;
  try { payload = jwt.verify(token, jwtSecret!) as TokenPayload; }
  catch { return res.status(401).json({ error: 'INVALID_TOKEN' }); }
  void prisma.user.findUnique({ where: { id: payload.userId }, select: { isActive: true, role: true } })
    .then(user => {
      if (!user?.isActive) return res.status(403).json({ error: 'ACCOUNT_DISABLED' });
      req.auth = { userId: payload.userId, role: user.role as TokenPayload['role'] };
      next();
    })
    .catch(next);
}

const registerSchema = z.object({
  publicId: z.string().regex(/^\d{3}$/, 'المعرف يجب أن يتكون من ثلاثة أرقام'),
  displayName: z.string().trim().min(1).max(40),
  password: z.string().regex(/^\d{4,10}$/, 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام'),
  securityQuestion: z.string().trim().min(5).max(200),
  securityAnswer: z.string().trim().min(2).max(200)
});

app.get('/api/rtc/ice-servers', authenticate, asyncRoute(async (req, res) => {
  const iceServers: Array<Record<string, unknown>> = [
    { urls: ['stun:stun.l.google.com:19302'] }
  ];
  const turnUrls = process.env.TURN_URL?.split(',').map(value => value.trim()).filter(Boolean) ?? [];
  const sharedSecret = process.env.TURN_SHARED_SECRET;
  if (turnUrls.length > 0 && sharedSecret && sharedSecret.length >= 32) {
    // Coturn REST API credentials: username expiry is Unix seconds, password is
    // base64(HMAC-SHA1(sharedSecret, username)). Clients receive a one-hour credential.
    const expiresAt = Math.floor(Date.now() / 1000) + 60 * 60;
    const username = `${expiresAt}:${req.auth!.userId}`;
    const credential = createHmac('sha1', sharedSecret).update(username).digest('base64');
    iceServers.push({ urls: turnUrls, username, credential });
  } else if (turnUrls.length > 0 && process.env.TURN_USERNAME && process.env.TURN_CREDENTIAL) {
    // Legacy static credentials remain supported for existing deployments.
    iceServers.push({
      urls: turnUrls,
      username: process.env.TURN_USERNAME,
      credential: process.env.TURN_CREDENTIAL
    });
  }
  return res.json({ iceServers });
}));

app.post('/api/push-tokens', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ token: z.string().trim().min(20).max(4096), platform: z.enum(['ANDROID', 'IOS']).default('ANDROID') }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  await prisma.devicePushToken.upsert({
    where: { token: parsed.data.token },
    update: { userId: req.auth!.userId, platform: parsed.data.platform },
    create: { userId: req.auth!.userId, token: parsed.data.token, platform: parsed.data.platform }
  });
  return res.json({ success: true });
}));

app.delete('/api/push-tokens', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ token: z.string().trim().min(20).max(4096) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  await prisma.devicePushToken.deleteMany({ where: { token: parsed.data.token, userId: req.auth!.userId } });
  return res.json({ success: true });
}));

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
  const securityAnswerHash = await bcrypt.hash(securityAnswer.normalize('NFKC').trim().toLocaleLowerCase(), 12);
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

app.post('/api/auth/recovery-question', recoveryRateLimit, asyncRoute(async (req, res) => {
  const parsed = z.object({ identifier: z.string().trim().min(1).max(40) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const user = await prisma.user.findFirst({
    where: { OR: [{ publicId: parsed.data.identifier }, { username: parsed.data.identifier }] },
    select: { securityQuestion: true }
  });
  if (!user?.securityQuestion) return res.status(404).json({ error: 'RECOVERY_NOT_AVAILABLE' });
  return res.json({ securityQuestion: user.securityQuestion });
}));

app.post('/api/auth/recover', recoveryRateLimit, asyncRoute(async (req, res) => {
  const parsed = z.object({
    identifier: z.string().trim().min(1).max(40),
    securityAnswer: z.string().trim().min(2).max(200),
    newPassword: z.string().regex(/^\d{4,10}$/, 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام')
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });

  const user = await prisma.user.findFirst({ where: { OR: [{ publicId: parsed.data.identifier }, { username: parsed.data.identifier }] } });
  if (!user?.securityAnswerHash ||
      !(await bcrypt.compare(parsed.data.securityAnswer.normalize('NFKC').trim().toLocaleLowerCase(), user.securityAnswerHash))) {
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

  const user = await prisma.user.findFirst({ where: { OR: [{ username: parsed.data.username }, { publicId: parsed.data.username }] } });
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

app.get('/api/me', authenticate, asyncRoute(async (req, res) => {
  const user = await prisma.user.findUnique({
    where: { id: req.auth!.userId },
    select: { id: true, publicId: true, username: true, displayName: true, profileEmoji: true, bio: true, role: true, securityQuestion: true, createdAt: true }
  });
  if (!user) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  return res.json({ user });
}));

app.patch('/api/me/public-id', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\d{3}$/) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const existing = await prisma.user.findUnique({ where: { publicId: parsed.data.publicId }, select: { id: true } });
  if (existing && existing.id !== req.auth!.userId) return res.status(409).json({ error: 'PUBLIC_ID_TAKEN' });
  const user = await prisma.user.update({
    where: { id: req.auth!.userId }, data: { publicId: parsed.data.publicId },
    select: { id: true, publicId: true }
  });
  return res.json({ user });
}));

app.patch('/api/me/profile', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({
    displayName: z.string().trim().min(1).max(40).optional(),
    profileEmoji: z.string().trim().min(1).max(16).optional(),
    bio: z.string().trim().max(160).optional()
  }).refine(value => Object.keys(value).length > 0).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const user = await prisma.user.update({
    where: { id: req.auth!.userId }, data: parsed.data,
    select: { id: true, publicId: true, displayName: true, profileEmoji: true, bio: true }
  });
  return res.json({ user });
}));

app.patch('/api/me/security-question', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({
    currentPassword: z.string().min(1).max(128),
    securityQuestion: z.string().trim().min(5).max(200),
    securityAnswer: z.string().trim().min(2).max(200)
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const user = await prisma.user.findUnique({ where: { id: req.auth!.userId } });
  if (!user || !(await bcrypt.compare(parsed.data.currentPassword, user.passwordHash))) {
    return res.status(401).json({ error: 'CURRENT_PASSWORD_INCORRECT' });
  }
  const securityAnswerHash = await bcrypt.hash(parsed.data.securityAnswer.normalize('NFKC').trim().toLocaleLowerCase(), 12);
  await prisma.user.update({
    where: { id: user.id },
    data: { securityQuestion: parsed.data.securityQuestion, securityAnswerHash }
  });
  return res.json({ success: true });
}));

app.post('/api/me/delete', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ password: z.string().min(1).max(128) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const user = await prisma.user.findUnique({ where: { id: req.auth!.userId } });
  if (!user || !(await bcrypt.compare(parsed.data.password, user.passwordHash))) {
    return res.status(401).json({ error: 'CURRENT_PASSWORD_INCORRECT' });
  }

  // Preserve conversation history while permanently removing the account's
  // credentials and profile data. Messages and polls remain attributed to a
  // neutral deleted-account identity; personal activity and tokens are erased.
  const now = new Date();
  const replacementPasswordHash = await bcrypt.hash(randomBytes(48).toString('hex'), 12);
  const activeMemberships = await prisma.conversationMember.findMany({
    where: { userId: user.id, leftAt: null },
    select: { conversationId: true }
  });
  const ownedGroups = await prisma.conversation.findMany({
    where: { createdById: user.id, type: 'GROUP' },
    select: { id: true }
  });

  await prisma.$transaction(async tx => {
    for (const group of ownedGroups) {
      const successor = await tx.conversationMember.findFirst({
        where: { conversationId: group.id, userId: { not: user.id }, leftAt: null },
        orderBy: { joinedAt: 'asc' },
        select: { userId: true }
      });
      if (successor) {
        await tx.conversationMember.updateMany({
          where: { conversationId: group.id, role: 'OWNER', userId: { not: successor.userId } },
          data: { role: 'MEMBER' }
        });
        await tx.conversationMember.update({
          where: { conversationId_userId: { conversationId: group.id, userId: successor.userId } },
          data: { role: 'OWNER' }
        });
        await tx.conversation.update({
          where: { id: group.id },
          data: { createdById: successor.userId }
        });
      } else {
        // An ownerless group is closed instead of being left operational without an owner.
        await tx.conversation.update({
          where: { id: group.id },
          data: { isActive: false }
        });
      }
    }

    await tx.conversationMember.updateMany({
      where: { userId: user.id, leftAt: null },
      data: { leftAt: now, role: 'MEMBER', canPin: false, canPttDirectly: false, pttMuted: true }
    });
    await tx.devicePushToken.deleteMany({ where: { userId: user.id } });
    await tx.userBlock.deleteMany({
      where: { OR: [{ blockerId: user.id }, { blockedId: user.id }] }
    });
    await tx.messageRead.deleteMany({ where: { userId: user.id } });
    await tx.pollVote.deleteMany({ where: { userId: user.id } });
    await tx.messageMention.deleteMany({ where: { mentionedUserId: user.id } });
    await tx.pinnedMessage.deleteMany({ where: { pinnedByUserId: user.id } });
    await tx.groupJoinRequest.deleteMany({ where: { userId: user.id } });
    await tx.broadcastSpeakerRequest.deleteMany({ where: { userId: user.id } });
    await tx.pttRequest.deleteMany({ where: { userId: user.id } });
    await tx.pttRequest.updateMany({
      where: { decidedById: user.id },
      data: { decidedById: null }
    });
    await tx.groupInvite.updateMany({
      where: { createdById: user.id },
      data: { createdById: 'deleted' }
    });
    await tx.liveBroadcast.updateMany({
      where: { startedById: user.id, isActive: true },
      data: { isActive: false, endedAt: now }
    });
    await tx.liveBroadcast.updateMany({
      where: { startedById: user.id },
      data: { startedById: 'deleted', screenSharerId: null }
    });
    await tx.liveBroadcast.updateMany({
      where: { screenSharerId: user.id },
      data: { screenSharerId: null }
    });
    await tx.supportTicket.deleteMany({ where: { userId: user.id } });
    await tx.supportMessage.deleteMany({ where: { senderId: user.id } });
    await tx.userReport.deleteMany({
      where: { OR: [{ reporterId: user.id }, { targetUserId: user.id }] }
    });
    await tx.adminUserAction.deleteMany({
      where: { OR: [{ adminId: user.id }, { targetId: user.id }] }
    });
    await tx.announcement.updateMany({
      where: { createdById: user.id },
      data: { isActive: false }
    });
    await tx.user.update({
      where: { id: user.id },
      data: {
        publicId: null,
        username: `deleted_${user.id}`,
        displayName: 'حساب محذوف',
        profileEmoji: '👤',
        bio: '',
        passwordHash: replacementPasswordHash,
        securityQuestion: null,
        securityAnswerHash: null,
        role: 'MEMBER',
        forcePasswordChange: true,
        isActive: false,
        isWriteRestricted: false,
        warningCount: 0,
        lastSeenAt: now
      }
    });
  });

  for (const membership of activeMemberships) {
    await evictUserFromConversation(membership.conversationId, user.id);
  }
  for (const client of io.sockets.sockets.values()) {
    if (client.data.userId === user.id) client.disconnect(true);
  }
  return res.json({ success: true, historyPreserved: true });
}));

app.post('/api/auth/change-password', authenticate, asyncRoute(async (req, res) => {
  const schema = z.object({ currentPassword: z.string().min(1), newPassword: z.string().regex(/^\d{4,10}$/, 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام') });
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
async function isBlockedBetween(userA: string, userB: string): Promise<boolean> {
  const block = await prisma.userBlock.findFirst({
    where: {
      OR: [
        { blockerId: userA, blockedId: userB },
        { blockerId: userB, blockedId: userA }
      ]
    },
    select: { id: true }
  });
  return block !== null;
}

async function privateConversationBlocked(conversationId: string, userId: string): Promise<boolean> {
  const conversation = await prisma.conversation.findUnique({
    where: { id: conversationId }, select: { type: true }
  });
  if (conversation?.type !== 'PRIVATE') return false;
  const members = await prisma.conversationMember.findMany({
    where: { conversationId, leftAt: null }, select: { userId: true }
  });
  const other = members.find(member => member.userId !== userId);
  if (members.length !== 2 || !members.some(member => member.userId === userId) || !other) return true;
  return isBlockedBetween(userId, other.userId);
}

async function activeMembership(conversationId: string, userId: string) {
  return prisma.conversationMember.findFirst({
    where: {
      conversationId, userId, leftAt: null,
      conversation: { is: { isActive: true } }
    },
    select: { id: true, role: true, joinedAt: true, isMuted: true, canPin: true }
  });
}

app.post('/api/rooms/general/enter', authenticate, asyncRoute(async (req, res) => {
  const result = await prisma.$transaction(async tx => {
    await tx.$queryRaw`SELECT pg_advisory_xact_lock(731904221)`;
    const defaultRooms = ['غرفة التعارف', 'غرفة الأصدقاء', 'غرفة النقاش', 'غرفة الهوايات', 'غرفة الألعاب'];
    for (const title of defaultRooms) {
      let defaultRoom = await tx.conversation.findFirst({
        where: { type: 'GROUP', title, isActive: true },
        orderBy: { createdAt: 'asc' }, select: { id: true }
      });
      if (!defaultRoom) {
        defaultRoom = await tx.conversation.create({
          data: { type: 'GROUP', title, description: 'غرفة افتراضية لجميع الأعضاء.',
            isPublic: true, createdById: req.auth!.userId },
          select: { id: true }
        });
      }
      const defaultMembership = await tx.conversationMember.findUnique({
        where: { conversationId_userId: { conversationId: defaultRoom.id, userId: req.auth!.userId } },
        select: { leftAt: true }
      });
      if (!defaultMembership) {
        await tx.conversationMember.create({ data: { conversationId: defaultRoom.id, userId: req.auth!.userId } });
      } else if (defaultMembership.leftAt !== null) {
        await tx.conversationMember.update({
          where: { conversationId_userId: { conversationId: defaultRoom.id, userId: req.auth!.userId } },
          data: { joinedAt: new Date(), leftAt: null, role: 'MEMBER', isMuted: false }
        });
      }
    }
    let room = await tx.conversation.findFirst({
      where: { type: 'GROUP', title: 'الغرفة العامة', isActive: true },
      orderBy: { createdAt: 'asc' }, select: { id: true, title: true }
    });
    if (!room) {
      room = await tx.conversation.create({
        data: { type: 'GROUP', title: 'الغرفة العامة', description: 'المساحة العامة لجميع أعضاء دردشتى.',
          isPublic: true, createdById: req.auth!.userId,
          members: { create: { userId: req.auth!.userId, role: 'OWNER' } } },
        select: { id: true, title: true }
      });
      return { room, joined: true };
    }
    const previous = await tx.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId: room.id, userId: req.auth!.userId } },
      select: { leftAt: true }
    });
    if (previous && previous.leftAt !== null) {
      await tx.conversationMember.update({
        where: { conversationId_userId: { conversationId: room.id, userId: req.auth!.userId } },
        data: { joinedAt: new Date(), leftAt: null, role: 'MEMBER', isMuted: false }
      });
    } else if (!previous) {
      await tx.conversationMember.create({ data: { conversationId: room.id, userId: req.auth!.userId } });
    }
    return { room, joined: !previous || previous.leftAt !== null };
  });
  if (result.joined) await recordGroupJoin(result.room.id, req.auth!.userId);
  return res.json({ conversationId: result.room.id, title: result.room.title });
}));

app.post('/api/admin/conversations/:id/enter', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const conversationId = String(req.params.id);
  const group = await prisma.conversation.findFirst({
    where: { id: conversationId, type: 'GROUP', isActive: true }, select: { id: true, title: true }
  });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const previous = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }, select: { leftAt: true }
  });
  if (previous && previous.leftAt !== null) {
    await prisma.conversationMember.update({
      where: { conversationId_userId: { conversationId, userId: req.auth!.userId } },
      data: { joinedAt: new Date(), leftAt: null, role: 'MEMBER', isMuted: false }
    });
  } else if (!previous) {
    await prisma.conversationMember.create({ data: { conversationId, userId: req.auth!.userId, role: 'MEMBER' } });
  }
  if (!previous || previous.leftAt !== null) await recordGroupJoin(conversationId, req.auth!.userId);
  return res.json({ conversationId, title: group.title });
}));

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
  const visibleMemberships = await Promise.all(memberships.map(async membership => {
    if (membership.conversation.type !== 'PRIVATE') return membership;
    const otherMemberId = await prisma.conversationMember.findFirst({
      where: { conversationId: membership.conversation.id, userId: { not: req.auth!.userId }, leftAt: null },
      select: { userId: true }
    });
    if (otherMemberId && await isBlockedBetween(req.auth!.userId, otherMemberId.userId)) return null;
    return membership;
  }));
  return res.json({ conversations: visibleMemberships.flatMap(membership => membership ? [membership] : []).map((membership) => ({
    id: membership.conversation.id,
    type: membership.conversation.type,
    title: membership.conversation.title,
    description: membership.conversation.description,
    role: membership.role,
    canPin: membership.canPin,
    joinedAt: membership.joinedAt,
    memberCount: membership.conversation.members.length,
    members: membership.conversation.members.map((m) => ({ userId: m.userId, publicId: m.user.publicId, displayName: m.user.displayName })),
    lastMessage: membership.conversation.messages[0] && membership.conversation.messages[0].createdAt >= membership.joinedAt ? membership.conversation.messages[0] : null
  })) });
}));

app.post('/api/conversations/private', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\d{3}$/) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const target = await prisma.user.findUnique({ where: { publicId: parsed.data.publicId } });
  if (!target || !target.isActive) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.id === req.auth!.userId) return res.status(400).json({ error: 'CANNOT_MESSAGE_SELF' });
  if (await isBlockedBetween(req.auth!.userId, target.id)) {
    return res.status(403).json({ error: 'USER_BLOCKED' });
  }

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
  for (const participantId of [req.auth!.userId, target.id]) {
    io.to(`user:${participantId}`).emit('conversation:refresh', { conversationId: conversation.id });
  }
  return res.status(201).json({ conversationId: conversation.id, created: true });
}));

app.post('/api/conversations/groups', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({
    title: z.string().trim().min(2).max(80),
    description: z.string().trim().max(300).optional(),
    isPublic: z.boolean().optional().default(false)
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversation = await prisma.conversation.create({
    data: {
      type: 'GROUP',
      title: parsed.data.title,
      description: parsed.data.description,
      isPublic: parsed.data.isPublic,
      createdById: req.auth!.userId,
      members: { create: { userId: req.auth!.userId, role: 'OWNER' } }
    },
    select: { id: true, title: true, description: true, createdAt: true }
  });
  return res.status(201).json({ conversation });
}));



const inviteBaseUrl = process.env.INVITE_BASE_URL?.replace(/\/+$/, '');

app.get('/api/conversations/:id/invite', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const invite = await prisma.groupInvite.findUnique({ where: { conversationId }, select: { createdAt: true, revokedAt: true } });
  return res.json({ active: !!invite && invite.revokedAt === null, createdAt: invite?.createdAt ?? null });
}));

app.post('/api/conversations/:id/invite', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const group = await prisma.conversation.findFirst({
    where: { id: conversationId, type: 'GROUP', isActive: true },
    select: { id: true, title: true }
  });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const token = randomBytes(32).toString('hex');
  const tokenHash = createHash('sha256').update(token).digest('hex');
  await prisma.groupInvite.upsert({
    where: { conversationId },
    create: { conversationId, tokenHash, createdById: req.auth!.userId, revokedAt: null },
    update: { tokenHash, createdById: req.auth!.userId, createdAt: new Date(), revokedAt: null }
  });
  return res.status(201).json({
    code: token,
    url: inviteBaseUrl ? inviteBaseUrl + '/join?code=' + token : null,
    groupTitle: group.title,
    unlimited: true
  });
}));

app.delete('/api/conversations/:id/invite', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  await prisma.groupInvite.updateMany({
    where: { conversationId, revokedAt: null },
    data: { revokedAt: new Date() }
  });
  return res.json({ success: true });
}));

app.post('/api/invites/:code/join', authenticate, asyncRoute(async (req, res) => {
  const code = String(req.params.code);
  if (!/^[a-f0-9]{64}$/.test(code)) return res.status(404).json({ error: 'INVITE_NOT_FOUND' });
  const tokenHash = createHash('sha256').update(code).digest('hex');
  const invite = await prisma.groupInvite.findUnique({
    where: { tokenHash },
    include: { conversation: { select: { id: true, title: true, type: true, isActive: true, isPublic: true } } }
  });
  if (!invite || invite.revokedAt || invite.conversation.type !== 'GROUP' || !invite.conversation.isActive) {
    return res.status(404).json({ error: 'INVITE_NOT_FOUND' });
  }
  const conversationId = invite.conversationId;
  const existing = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }
  });
  if (existing?.leftAt === null) return res.status(409).json({ error: 'ALREADY_MEMBER' });
  if (!invite.conversation.isPublic) {
    const previousRequest = await prisma.groupJoinRequest.findUnique({
      where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }
    });
    if (previousRequest?.status === 'PENDING') return res.status(409).json({ error: 'JOIN_REQUEST_PENDING' });
    const request = await prisma.groupJoinRequest.upsert({
      where: { conversationId_userId: { conversationId, userId: req.auth!.userId } },
      create: { conversationId, userId: req.auth!.userId },
      update: { status: 'PENDING', createdAt: new Date() },
      select: { id: true, status: true }
    });
    return res.status(202).json({ success: true, requestPending: true, requestId: request.id,
      conversationId, groupTitle: invite.conversation.title });
  }
  if (existing) {
    await prisma.conversationMember.update({
      where: { id: existing.id },
      data: {
        joinedAt: new Date(), leftAt: null, role: 'MEMBER',
        isMuted: false, canPin: false, canPttDirectly: false,
        pttMuted: false, pttBlockedUntil: null
      }
    });
  } else {
    await prisma.conversationMember.create({
      data: { conversationId, userId: req.auth!.userId, role: 'MEMBER' }
    });
  }
  await recordGroupJoin(conversationId, req.auth!.userId);
  return res.json({ success: true, conversationId, groupTitle: invite.conversation.title });
}));

app.get('/api/groups/public', authenticate, asyncRoute(async (req, res) => {
  // Ensure the built-in public channels exist as soon as the Groups section loads.
  const defaultChannels = [
    { title: 'غرفة التعارف', description: 'تعرّف على أعضاء دردشتي وابدأ محادثات جديدة.' },
    { title: 'غرفة الأصدقاء', description: 'مساحة للتواصل الودي وتكوين الصداقات.' },
    { title: 'غرفة النقاش', description: 'ناقش الأفكار والموضوعات باحترام.' },
    { title: 'غرفة الهوايات', description: 'شارك اهتماماتك وهواياتك مع الآخرين.' },
    { title: 'غرفة الألعاب', description: 'تحدث عن الألعاب والتحديات.' }
  ];
  await prisma.$transaction(async tx => {
    await tx.$queryRaw`SELECT pg_advisory_xact_lock(731904221)`;
    for (const channel of defaultChannels) {
      const existing = await tx.conversation.findFirst({
        where: { type: 'GROUP', title: channel.title, isActive: true },
        orderBy: { createdAt: 'asc' }, select: { id: true }
      });
      if (!existing) {
        await tx.conversation.create({
          data: { type: 'GROUP', title: channel.title, description: channel.description,
            isPublic: true, createdById: req.auth!.userId }
        });
      }
    }
  });
  const groups = await prisma.conversation.findMany({
    where: { type: 'GROUP', isPublic: true, isActive: true },
    orderBy: [{ createdAt: 'asc' }], take: 100,
    select: { id: true, title: true, description: true, createdAt: true,
      members: { where: { userId: req.auth!.userId }, select: { leftAt: true } },
      _count: { select: { members: { where: { leftAt: null } } } } }
  });
  return res.json({ groups: groups.map(g => ({
    id: g.id, title: g.title, description: g.description,
    createdAt: g.createdAt, memberCount: g._count.members,
    isMember: g.members.some(member => member.leftAt === null)
  })) });
}));

app.post('/api/groups/:id/join', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const group = await prisma.conversation.findFirst({
    where: { id: conversationId, type: 'GROUP', isPublic: true, isActive: true },
    select: { id: true }
  });
  if (!group) return res.status(404).json({ error: 'PUBLIC_GROUP_NOT_FOUND' });
  const previous = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }
  });
  if (previous?.leftAt === null) return res.status(409).json({ error: 'ALREADY_MEMBER' });
  if (previous) {
    await prisma.conversationMember.update({
      where: { id: previous.id },
      data: {
        joinedAt: new Date(), leftAt: null, role: 'MEMBER',
        isMuted: false, canPin: false, canPttDirectly: false,
        pttMuted: false, pttBlockedUntil: null
      }
    });
  } else {
    await prisma.conversationMember.create({
      data: { conversationId, userId: req.auth!.userId, role: 'MEMBER' }
    });
  }
  await recordGroupJoin(conversationId, req.auth!.userId);
  return res.json({ success: true, conversationId });
}));


app.post('/api/groups/:id/request', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const group = await prisma.conversation.findFirst({
    where: { id: conversationId, type: 'GROUP', isPublic: false, isActive: true },
    select: { id: true }
  });
  if (!group) return res.status(404).json({ error: 'PRIVATE_GROUP_NOT_FOUND' });
  const member = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }
  });
  if (member?.leftAt === null) return res.status(409).json({ error: 'ALREADY_MEMBER' });
  const previous = await prisma.groupJoinRequest.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } }
  });
  if (previous?.status === 'PENDING') return res.status(409).json({ error: 'JOIN_REQUEST_PENDING' });
  const request = await prisma.groupJoinRequest.upsert({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } },
    create: { conversationId, userId: req.auth!.userId },
    update: { status: 'PENDING', createdAt: new Date() },
    select: { id: true, status: true, createdAt: true }
  });
  return res.status(201).json({ request });
}));

app.get('/api/conversations/:id/join-requests', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const requests = await prisma.groupJoinRequest.findMany({
    where: { conversationId, status: 'PENDING' },
    orderBy: { createdAt: 'asc' },
    include: { user: { select: { id: true, publicId: true, displayName: true, lastSeenAt: true } } }
  });
  return res.json({ requests: requests.map(r => ({
    id: r.id, userId: r.user.id, publicId: r.user.publicId,
    displayName: r.user.displayName, createdAt: r.createdAt
  })) });
}));

app.patch('/api/conversations/:id/join-requests/:requestId', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ decision: z.enum(['APPROVE', 'REJECT']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const request = await prisma.groupJoinRequest.findFirst({
    where: { id: String(req.params.requestId), conversationId, status: 'PENDING' }
  });
  if (!request) return res.status(404).json({ error: 'JOIN_REQUEST_NOT_FOUND' });
  if (parsed.data.decision === 'REJECT') {
    await prisma.groupJoinRequest.update({ where: { id: request.id }, data: { status: 'REJECTED' } });
    return res.json({ success: true, status: 'REJECTED' });
  }
  const existing = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: request.userId } }
  });
  if (existing) {
    await prisma.conversationMember.update({
      where: { id: existing.id },
      data: {
        joinedAt: new Date(), leftAt: null, role: 'MEMBER',
        isMuted: false, canPin: false, canPttDirectly: false,
        pttMuted: false, pttBlockedUntil: null
      }
    });
  } else {
    await prisma.conversationMember.create({ data: { conversationId, userId: request.userId, role: 'MEMBER' } });
  }
  await prisma.groupJoinRequest.update({ where: { id: request.id }, data: { status: 'APPROVED' } });
  await recordGroupJoin(conversationId, request.userId);
  return res.json({ success: true, status: 'APPROVED' });
}));

app.post('/api/conversations/:id/members', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ publicId: z.string().regex(/^\d{3}$/) }).safeParse(req.body);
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
      data: {
        joinedAt: new Date(), leftAt: null, role: 'MEMBER',
        isMuted: false, canPin: false, canPttDirectly: false,
        pttMuted: false, pttBlockedUntil: null
      }
    });
  } else {
    await prisma.conversationMember.create({ data: { conversationId, userId: target.id, role: 'MEMBER' } });
  }
  await recordGroupJoin(conversationId, target.id);
  return res.json({ success: true });
}));

app.get('/api/conversations/:id/messages', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (await privateConversationBlocked(conversationId, req.auth!.userId)) return res.status(403).json({ error: 'USER_BLOCKED' });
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
  const senderAccount = await prisma.user.findUnique({
    where: { id: req.auth!.userId }, select: { isWriteRestricted: true, isActive: true }
  });
  if (!senderAccount?.isActive) return res.status(403).json({ error: 'ACCOUNT_DISABLED' });
  if (senderAccount.isWriteRestricted) return res.status(403).json({ error: 'WRITING_RESTRICTED' });
  const conversation = await prisma.conversation.findUnique({
    where: { id: conversationId },
    select: { type: true, title: true, members: { where: { leftAt: null }, select: { userId: true } } }
  });
  if (conversation?.type === 'PRIVATE') {
    const other = conversation.members.find(member => member.userId !== req.auth!.userId);
    if (other && await isBlockedBetween(req.auth!.userId, other.userId)) {
      return res.status(403).json({ error: 'USER_BLOCKED' });
    }
  }
  const message = await prisma.message.create({
    data: { conversationId, senderId: req.auth!.userId, content: parsed.data.content },
    include: { sender: { select: { id: true, publicId: true, displayName: true } } }
  });
  let mentionedUserIds: string[] = [];
  if (conversation?.type === 'GROUP') {
    if (/@all\b/i.test(parsed.data.content)) {
      mentionedUserIds = conversation.members.map(member => member.userId).filter(id => id !== req.auth!.userId);
    } else {
      const names = [...parsed.data.content.matchAll(/@\{([^}]{1,80})\}/g)].map(match => match[1].trim().toLowerCase());
      if (names.length) {
        const matches = await prisma.conversationMember.findMany({
          where: { conversationId, leftAt: null, userId: { not: req.auth!.userId }, user: { displayName: { in: names, mode: 'insensitive' } } },
          select: { userId: true }
        });
        mentionedUserIds = [...new Set(matches.map(item => item.userId))];
      }
    }
    if (mentionedUserIds.length) {
      await prisma.messageMention.createMany({
        data: mentionedUserIds.map(mentionedUserId => ({ messageId: message.id, mentionedUserId })),
        skipDuplicates: true
      });

    }
  }
  await prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
  io.to(`conversation:${conversationId}`).emit('message:new', message);
  for (const member of conversation?.members ?? []) {
    io.to(`user:${member.userId}`).emit('conversation:refresh', { conversationId });
  }
  if (mentionedUserIds.length) {
    const mentionPayload = {
      conversationId, messageId: message.id, senderId: req.auth!.userId,
      senderName: message.sender.displayName, mentionedUserIds, content: message.content
    };
    for (const mentionedUserId of mentionedUserIds) {
      io.to(`user:${mentionedUserId}`).emit('mention:new', mentionPayload);
    }
    await sendPushToUsers(
      mentionedUserIds,
      `إشارة جديدة في ${conversation?.title ?? 'المجموعة'}`,
      `${message.sender.displayName}: ${message.content.slice(0, 120)}`,
      { type: 'MENTION', conversationId, messageId: message.id }
    );
  }
  return res.status(201).json({ message });
}));

app.delete('/api/conversations/:id/messages/:messageId', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const messageId = String(req.params.messageId);
  if (req.auth?.role !== 'ADMIN') {
    const access = await groupMembership(conversationId, req.auth!.userId);
    if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
    if (!['OWNER', 'MODERATOR'].includes(access.membership.role)) {
      return res.status(403).json({ error: 'MESSAGE_MODERATION_REQUIRED' });
    }
  }
  const message = await prisma.message.findFirst({
    where: { id: messageId, conversationId, deletedAt: null },
    select: { id: true, mediaPath: true }
  });
  if (!message) return res.status(404).json({ error: 'MESSAGE_NOT_FOUND' });
  const deletedAt = new Date();
  await prisma.$transaction(async tx => {
    await tx.message.update({
      where: { id: messageId },
      data: { deletedAt, content: '', mediaPath: null, mediaName: null, mediaMimeType: null, mediaSize: null, isAnnouncement: false }
    });
    await tx.pinnedMessage.deleteMany({ where: { conversationId, messageId } });
    await tx.messageMention.deleteMany({ where: { messageId } });
  });
  if (message.mediaPath) {
    const fs = await import('node:fs/promises');
    await fs.unlink(path.join(mediaDir, path.basename(message.mediaPath))).catch(() => undefined);
  }
  io.to(`conversation:${conversationId}`).emit('message:deleted', {
    conversationId, messageId, deletedAt: deletedAt.toISOString()
  });
  return res.json({ success: true, deletedAt });
}));

app.get('/api/notifications/mentions', authenticate, asyncRoute(async (req, res) => {
  const mentions = await prisma.messageMention.findMany({
    where: { mentionedUserId: req.auth!.userId },
    orderBy: { createdAt: 'desc' }, take: 100,
    include: { message: { include: {
      sender: { select: { id: true, displayName: true, publicId: true } },
      conversation: { select: { id: true, title: true, type: true } }
    } } }
  });
  return res.json({ mentions });
}));

app.patch('/api/notifications/mentions/:id/read', authenticate, asyncRoute(async (req, res) => {
  const result = await prisma.messageMention.updateMany({
    where: { id: String(req.params.id), mentionedUserId: req.auth!.userId, readAt: null },
    data: { readAt: new Date() }
  });
  if (!result.count) {
    const existing = await prisma.messageMention.findFirst({
      where: { id: String(req.params.id), mentionedUserId: req.auth!.userId }, select: { id: true }
    });
    if (!existing) return res.status(404).json({ error: 'NOTIFICATION_NOT_FOUND' });
  }
  return res.json({ success: true });
}));

app.post('/api/conversations/:id/read', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ messageIds: z.array(z.string().min(1)).max(100) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (await privateConversationBlocked(conversationId, req.auth!.userId)) return res.status(403).json({ error: 'USER_BLOCKED' });
  const visibleMessages = await prisma.message.findMany({
    where: { id: { in: parsed.data.messageIds }, conversationId, createdAt: { gte: membership.joinedAt } },
    select: { id: true }
  });
  await prisma.messageRead.createMany({
    data: visibleMessages.map((message) => ({ messageId: message.id, userId: req.auth!.userId })),
    skipDuplicates: true
  });
  const reader = await prisma.user.findUnique({
    where: { id: req.auth!.userId }, select: { displayName: true }
  });
  io.to(`conversation:${conversationId}`).emit('messages:read', {
    userId: req.auth!.userId,
    displayName: reader?.displayName ?? '',
    readAt: new Date().toISOString(),
    messageIds: visibleMessages.map(message => message.id)
  });
  return res.json({ success: true, marked: visibleMessages.length });
}));

app.post('/api/conversations/:id/leave', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const conversation = await prisma.conversation.findUnique({ where: { id: conversationId }, select: { type: true } });
  if (conversation?.type !== 'GROUP') return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const membership = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: req.auth!.userId, leftAt: null },
    select: { id: true, role: true }
  });
  if (!membership) return res.status(404).json({ error: 'NOT_A_MEMBER' });
  if (membership.role === 'OWNER') return res.status(400).json({ error: 'OWNER_CANNOT_LEAVE' });
  await recordGroupLeave(conversationId, req.auth!.userId);
  await prisma.conversationMember.update({ where: { id: membership.id }, data: { leftAt: new Date() } });
  await evictUserFromConversation(conversationId, req.auth!.userId);
  return res.json({ success: true });
}));


async function groupMembership(conversationId: string, userId: string) {
  const [conversation, membership] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { type: true, isActive: true } }),
    activeMembership(conversationId, userId)
  ]);
  if (!conversation || !conversation.isActive || conversation.type !== 'GROUP') return { error: 'GROUP_NOT_FOUND' as const };
  if (!membership) return { error: 'NOT_A_MEMBER' as const };
  return { conversation, membership };
}



async function recordGroupJoin(conversationId: string, userId: string) {
  const [group, user] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId },
      select: { title: true, createdById: true, memberEventsEnabled: true, welcomeEnabled: true, welcomeText: true } }),
    prisma.user.findUnique({ where: { id: userId }, select: { displayName: true } })
  ]);
  if (!group || !user) return;
  if (group.memberEventsEnabled) {
    const eventMessage = await prisma.message.create({
      data: { conversationId, senderId: userId, type: 'SYSTEM',
        content: `${user.displayName} انضم إلى المجموعة.` },
      include: { sender: { select: { id: true, publicId: true, displayName: true } } }
    });
    io.to(`conversation:${conversationId}`).emit('message:new', eventMessage);
  }
  if (group.welcomeEnabled && group.welcomeText.trim()) {
    const welcomeMessage = await prisma.message.create({
      data: { conversationId, senderId: group.createdById, type: 'SYSTEM',
        content: group.welcomeText.replaceAll('{name}', user.displayName).slice(0, 500) },
      include: { sender: { select: { id: true, publicId: true, displayName: true } } }
    });
    io.to(`conversation:${conversationId}`).emit('message:new', welcomeMessage);
  }
}

async function recordGroupLeave(conversationId: string, userId: string) {
  const [group, user] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { type: true, memberEventsEnabled: true } }),
    prisma.user.findUnique({ where: { id: userId }, select: { displayName: true } })
  ]);
  if (group?.type === 'GROUP' && group.memberEventsEnabled && user) {
    const eventMessage = await prisma.message.create({
      data: { conversationId, senderId: userId, type: 'SYSTEM',
        content: `${user.displayName} غادر المجموعة.` },
      include: { sender: { select: { id: true, publicId: true, displayName: true } } }
    });
    io.to(`conversation:${conversationId}`).emit('message:new', eventMessage);
  }
}

app.get('/api/conversations/:id/broadcast', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  const [group, global, broadcast] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId },
      select: { liveBroadcastEnabled: true, screenSharingEnabled: true, broadcastAllowRequests: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } }),
    prisma.liveBroadcast.findFirst({
      where: { conversationId, isActive: true }, orderBy: { startedAt: 'desc' },
      include: { requests: { where: access.membership.role === 'OWNER' ? {} : { userId: req.auth!.userId },
        orderBy: { createdAt: 'asc' },
        include: { user: { select: { id: true, publicId: true, displayName: true } } } } }
    })
  ]);
  return res.json({
    enabled: group?.liveBroadcastEnabled !== false && global?.liveBroadcastEnabled !== false,
    screenSharingEnabled: group?.screenSharingEnabled !== false && global?.screenSharingEnabled !== false,
    allowRequests: group?.broadcastAllowRequests !== false,
    broadcast
  });
}));

app.patch('/api/conversations/:id/broadcast/settings', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({
    enabled: z.boolean().optional(),
    screenSharingEnabled: z.boolean().optional(),
    allowRequests: z.boolean().optional()
  }).refine(v => v.enabled !== undefined || v.screenSharingEnabled !== undefined || v.allowRequests !== undefined).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const data: { liveBroadcastEnabled?: boolean; screenSharingEnabled?: boolean; broadcastAllowRequests?: boolean } = {};
  if (parsed.data.enabled !== undefined) data.liveBroadcastEnabled = parsed.data.enabled;
  if (parsed.data.screenSharingEnabled !== undefined) data.screenSharingEnabled = parsed.data.screenSharingEnabled;
  if (parsed.data.allowRequests !== undefined) data.broadcastAllowRequests = parsed.data.allowRequests;
  const group = await prisma.conversation.update({ where: { id: conversationId }, data });
  const active = await prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } });
  if (active && parsed.data.allowRequests !== undefined) {
    await prisma.liveBroadcast.update({ where: { id: active.id }, data: { allowRequests: parsed.data.allowRequests } });
  }
  if (active && parsed.data.enabled === false) {
    const endedAt = new Date();
    await prisma.liveBroadcast.update({
      where: { id: active.id }, data: { isActive: false, endedAt, screenSharerId: null }
    });
    await prisma.broadcastSpeakerRequest.updateMany({
      where: { broadcastId: active.id, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: endedAt }
    });
    io.to(`conversation:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
    io.to(`rtc:BROADCAST:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
    io.to(`rtc:SCREEN:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
  } else if (active && parsed.data.screenSharingEnabled === false && active.screenSharerId) {
    const stoppedUserId = active.screenSharerId;
    io.to(`rtc:SCREEN:${conversationId}`).emit('screen:force-stop', { userId: stoppedUserId });
    await prisma.liveBroadcast.update({ where: { id: active.id }, data: { screenSharerId: null } });
    io.to(`conversation:${conversationId}`).emit('broadcast:screen-sharer', { userId: null });
  }
  return res.json({
    enabled: group.liveBroadcastEnabled,
    screenSharingEnabled: group.screenSharingEnabled,
    allowRequests: group.broadcastAllowRequests
  });
}));

app.post('/api/conversations/:id/broadcast/start', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const [group, global, active] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { liveBroadcastEnabled: true, broadcastAllowRequests: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } }),
    prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } })
  ]);
  if (!group?.liveBroadcastEnabled || global?.liveBroadcastEnabled === false) return res.status(403).json({ error: 'BROADCAST_DISABLED' });
  if (active) return res.status(409).json({ error: 'BROADCAST_ALREADY_ACTIVE' });
  const broadcast = await prisma.liveBroadcast.create({
    data: { conversationId, startedById: req.auth!.userId, allowRequests: group.broadcastAllowRequests }
  });
  io.to(`conversation:${conversationId}`).emit('broadcast:started', { broadcastId: broadcast.id, startedById: req.auth!.userId });
  return res.status(201).json({ broadcast });
}));

app.post('/api/conversations/:id/broadcast/end', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const active = await prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } });
  if (!active) return res.status(404).json({ error: 'NO_ACTIVE_BROADCAST' });
  await prisma.liveBroadcast.update({ where: { id: active.id }, data: { isActive: false, endedAt: new Date(), screenSharerId: null } });
  io.to(`conversation:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
  io.to(`rtc:BROADCAST:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
  io.to(`rtc:SCREEN:${conversationId}`).emit('broadcast:ended', { broadcastId: active.id });
  return res.json({ success: true });
}));

app.post('/api/conversations/:id/broadcast/request', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  const [group, global, broadcast] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { liveBroadcastEnabled: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } }),
    prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } })
  ]);
  if (!group?.liveBroadcastEnabled || global?.liveBroadcastEnabled === false || !broadcast) return res.status(403).json({ error: 'BROADCAST_UNAVAILABLE' });
  if (!broadcast.allowRequests) return res.status(403).json({ error: 'BROADCAST_REQUESTS_DISABLED' });
  const existingRequest = await prisma.broadcastSpeakerRequest.findUnique({
    where: { broadcastId_userId: { broadcastId: broadcast.id, userId: req.auth!.userId } },
    select: { status: true }
  });
  if (existingRequest && ['PENDING', 'GRANTED'].includes(existingRequest.status)) {
    return res.status(409).json({ error: 'BROADCAST_REQUEST_ALREADY_ACTIVE' });
  }
  const request = await prisma.broadcastSpeakerRequest.upsert({
    where: { broadcastId_userId: { broadcastId: broadcast.id, userId: req.auth!.userId } },
    create: { broadcastId: broadcast.id, userId: req.auth!.userId },
    update: { status: 'PENDING', decidedAt: null, createdAt: new Date() }
  });
  io.to(`conversation:${conversationId}`).emit('broadcast:request', { userId: req.auth!.userId, requestId: request.id });
  return res.status(201).json({ request });
}));

app.patch('/api/conversations/:id/broadcast/requests/:requestId', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ decision: z.enum(['GRANT', 'REJECT']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const active = await prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } });
  if (!active) return res.status(404).json({ error: 'NO_ACTIVE_BROADCAST' });
  const pendingRequest = await prisma.broadcastSpeakerRequest.findFirst({
    where: { id: String(req.params.requestId), broadcastId: active.id, status: 'PENDING' },
    select: { id: true }
  });
  if (!pendingRequest) return res.status(404).json({ error: 'BROADCAST_REQUEST_NOT_FOUND' });
  const request = await prisma.broadcastSpeakerRequest.update({
    where: { id: pendingRequest.id },
    data: { status: parsed.data.decision === 'GRANT' ? 'GRANTED' : 'REJECTED', decidedAt: new Date() }
  });
  io.to(`conversation:${conversationId}`).emit('broadcast:request-updated', { userId: request.userId, status: request.status });
  return res.json({ request });
}));

app.post('/api/conversations/:id/broadcast/stop-screen', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const active = await prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } });
  if (!active || !active.screenSharerId) return res.status(404).json({ error: 'NO_ACTIVE_SCREEN_SHARE' });
  const userId = active.screenSharerId;
  await prisma.liveBroadcast.update({ where: { id: active.id }, data: { screenSharerId: null } });
  io.to(`rtc:SCREEN:${conversationId}`).emit('screen:force-stop', { userId });
  io.to(`conversation:${conversationId}`).emit('broadcast:screen-sharer', { userId: null });
  return res.json({ success: true });
}));

app.post('/api/conversations/:id/broadcast/stop-speaker', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ userId: z.string().min(1) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const active = await prisma.liveBroadcast.findFirst({ where: { conversationId, isActive: true } });
  if (!active) return res.status(404).json({ error: 'NO_ACTIVE_BROADCAST' });
  await prisma.broadcastSpeakerRequest.updateMany({
    where: { broadcastId: active.id, userId: parsed.data.userId, status: 'GRANTED' },
    data: { status: 'REVOKED', decidedAt: new Date() }
  });
  io.to(`rtc:BROADCAST:${conversationId}`).emit('broadcast:force-stop', { userId: parsed.data.userId });
  return res.json({ success: true });
}));

app.patch('/api/admin/media-features', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ imagesEnabled: z.boolean().optional(), videosEnabled: z.boolean().optional(), filesEnabled: z.boolean().optional() })
    .refine(value => Object.keys(value).length > 0).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({ where: { id: 'global' }, create: { id: 'global', ...parsed.data }, update: parsed.data });
  return res.json({ imagesEnabled: setting.imagesEnabled, videosEnabled: setting.videosEnabled, filesEnabled: setting.filesEnabled });
}));

app.get('/api/conversations/:id/media-settings', authenticate, asyncRoute(async (req, res) => {
  const id = String(req.params.id);
  const membership = await activeMembership(id, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (await privateConversationBlocked(id, req.auth!.userId)) return res.status(403).json({ error: 'USER_BLOCKED' });
  const [group, global] = await Promise.all([
    prisma.conversation.findUnique({ where: { id }, select: { imagesEnabled: true, videosEnabled: true, filesEnabled: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } })
  ]);
  return res.json({
    imagesEnabled: global?.imagesEnabled !== false && group?.imagesEnabled !== false,
    videosEnabled: global?.videosEnabled !== false && group?.videosEnabled !== false,
    filesEnabled: global?.filesEnabled !== false && group?.filesEnabled !== false,
    group: group
  });
}));

app.patch('/api/conversations/:id/media-settings', authenticate, asyncRoute(async (req, res) => {
  const id = String(req.params.id);
  const access = await groupMembership(id, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ imagesEnabled: z.boolean().optional(), videosEnabled: z.boolean().optional(), filesEnabled: z.boolean().optional() })
    .refine(value => Object.keys(value).length > 0).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const group = await prisma.conversation.update({ where: { id }, data: parsed.data });
  return res.json({ imagesEnabled: group.imagesEnabled, videosEnabled: group.videosEnabled, filesEnabled: group.filesEnabled });
}));

app.get('/api/conversations/:id/group-settings', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const group = await prisma.conversation.findUnique({ where: { id: conversationId },
    select: { memberEventsEnabled: true, welcomeEnabled: true, welcomeText: true } });
  return res.json(group);
}));

app.patch('/api/conversations/:id/group-settings', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({
    memberEventsEnabled: z.boolean().optional(),
    welcomeEnabled: z.boolean().optional(),
    welcomeText: z.string().trim().min(1).max(500).optional()
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const group = await prisma.conversation.update({ where: { id: conversationId }, data: parsed.data,
    select: { memberEventsEnabled: true, welcomeEnabled: true, welcomeText: true } });
  return res.json(group);
}));


function pttError(res: Response, error: string) {
  const status = error === 'NOT_A_MEMBER' ? 403 : error === 'GROUP_NOT_FOUND' ? 404 :
    error === 'PTT_DISABLED' ? 403 : error === 'PTT_BUSY' ? 409 : 400;
  return res.status(status).json({ error });
}

async function getPttState(conversationId: string) {
  const now = new Date();
  const expiredSpeakers = await prisma.pttRequest.findMany({
    where: { conversationId, status: 'GRANTED', expiresAt: { lte: now } },
    select: { userId: true }
  });
  await prisma.pttRequest.updateMany({
    where: { conversationId, status: 'GRANTED', expiresAt: { lte: now } },
    data: { status: 'EXPIRED', decidedAt: now }
  });
  for (const speaker of expiredSpeakers) {
    io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', {
      userId: speaker.userId, reason: 'PTT_PERMISSION_EXPIRED'
    });
  }
  const [group, global, speakers, queue] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId },
      select: { pttEnabled: true, pttMode: true, pttDurationSeconds: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' }, select: { pttEnabled: true } }),
    prisma.pttRequest.findMany({ where: { conversationId, status: 'GRANTED', expiresAt: { gt: now } },
      orderBy: { decidedAt: 'asc' } }),
    prisma.pttRequest.findMany({ where: { conversationId, status: 'PENDING' },
      orderBy: { requestedAt: 'asc' }, take: 100 })
  ]);
  const speakerIds = speakers.map(s => s.userId);
  const queueIds = queue.map(q => q.userId);
  const users = await prisma.user.findMany({
    where: { id: { in: [...new Set([...speakerIds, ...queueIds])] } },
    select: { id: true, displayName: true, publicId: true }
  });
  const byId = new Map(users.map(u => [u.id, u]));
  return {
    enabled: (group?.pttEnabled ?? true) && (global?.pttEnabled ?? true),
    globallyEnabled: global?.pttEnabled ?? true,
    groupEnabled: group?.pttEnabled ?? true,
    mode: group?.pttMode ?? 'SINGLE_SPEAKER',
    durationSeconds: group?.pttDurationSeconds ?? 30,
    speakers: speakers.map(s => ({ id: s.id, userId: s.userId, user: byId.get(s.userId), expiresAt: s.expiresAt })),
    queue: queue.map(q => ({ id: q.id, userId: q.userId, user: byId.get(q.userId), requestedAt: q.requestedAt }))
  };
}

app.get('/api/conversations/:id/ptt', authenticate, asyncRoute(async (req, res) => {
  const access = await groupMembership(String(req.params.id), req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  return res.json(await getPttState(String(req.params.id)));
}));

app.patch('/api/conversations/:id/ptt/settings', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({
    enabled: z.boolean().optional(),
    mode: z.enum(['ALL_AT_ONCE', 'SINGLE_SPEAKER']).optional(),
    durationSeconds: z.number().int().min(15).max(120).optional()
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const data: Record<string, unknown> = {};
  if (parsed.data.enabled !== undefined) data.pttEnabled = parsed.data.enabled;
  if (parsed.data.mode !== undefined) data.pttMode = parsed.data.mode;
  if (parsed.data.durationSeconds !== undefined) data.pttDurationSeconds = parsed.data.durationSeconds;
  const group = await prisma.conversation.update({ where: { id: conversationId }, data,
    select: { pttEnabled: true, pttMode: true, pttDurationSeconds: true } });
  if (parsed.data.enabled === false) {
    const active = await prisma.pttRequest.findMany({
      where: { conversationId, status: { in: ['PENDING', 'GRANTED'] } },
      select: { userId: true }
    });
    await prisma.pttRequest.updateMany({
      where: { conversationId, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: new Date(), expiresAt: new Date() }
    });
    for (const speaker of active) {
      io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', { userId: speaker.userId });
    }
  }
  return res.json({ enabled: group.pttEnabled, mode: group.pttMode, durationSeconds: group.pttDurationSeconds });
}));

app.patch('/api/admin/ptt', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ enabled: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' }, create: { id: 'global', pttEnabled: parsed.data.enabled },
    update: { pttEnabled: parsed.data.enabled }
  });
  if (!parsed.data.enabled) {
    const active = await prisma.pttRequest.findMany({
      where: { status: { in: ['PENDING', 'GRANTED'] } },
      select: { conversationId: true, userId: true }
    });
    await prisma.pttRequest.updateMany({
      where: { status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: new Date(), expiresAt: new Date() }
    });
    for (const session of active) {
      io.to(`rtc:PTT:${session.conversationId}`).emit('rtc:force-stop', { userId: session.userId });
    }
  }
  return res.json({ enabled: setting.pttEnabled });
}));

app.patch('/api/admin/calls', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    voiceCallsEnabled: z.boolean().optional(),
    videoCallsEnabled: z.boolean().optional()
  }).refine(value => value.voiceCallsEnabled !== undefined || value.videoCallsEnabled !== undefined).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' },
    create: { id: 'global', ...parsed.data },
    update: parsed.data
  });
  for (const client of io.sockets.sockets.values()) {
    const mode = client.data.rtcMode as string | undefined;
    const shouldStop = (mode === 'CALL_AUDIO' && parsed.data.voiceCallsEnabled === false) ||
      (mode === 'CALL_VIDEO' && parsed.data.videoCallsEnabled === false);
    if (!shouldStop) continue;
    const room = client.data.rtcRoom as string | undefined;
    const conversationId = client.data.rtcConversationId as string | undefined;
    if (room && client.rooms.has(room)) {
      client.to(room).emit('rtc:peer-left', { userId: client.data.userId });
      await client.leave(room);
    }
    client.data.rtcRoom = undefined;
    client.data.rtcMode = undefined;
    client.data.rtcConversationId = undefined;
    client.data.rtcSpeaking = false;
    client.emit('rtc:access-revoked', { conversationId, reason: 'CALL_FEATURE_DISABLED' });
  }
  return res.json({
    voiceCallsEnabled: setting.voiceCallsEnabled,
    videoCallsEnabled: setting.videoCallsEnabled
  });
}));

app.patch('/api/admin/broadcast', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    liveBroadcastEnabled: z.boolean().optional(),
    screenSharingEnabled: z.boolean().optional()
  }).refine(value => value.liveBroadcastEnabled !== undefined || value.screenSharingEnabled !== undefined).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' }, create: { id: 'global', ...parsed.data }, update: parsed.data
  });
  if (parsed.data.liveBroadcastEnabled === false) {
    const active = await prisma.liveBroadcast.findMany({ where: { isActive: true }, select: { id: true, conversationId: true } });
    const endedAt = new Date();
    await prisma.liveBroadcast.updateMany({
      where: { isActive: true }, data: { isActive: false, endedAt, screenSharerId: null }
    });
    await prisma.broadcastSpeakerRequest.updateMany({
      where: { broadcastId: { in: active.map(broadcast => broadcast.id) }, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: endedAt }
    });
    for (const broadcast of active) {
      io.to(`conversation:${broadcast.conversationId}`).emit('broadcast:ended', { broadcastId: broadcast.id });
      io.to(`rtc:BROADCAST:${broadcast.conversationId}`).emit('broadcast:ended', { broadcastId: broadcast.id });
      io.to(`rtc:SCREEN:${broadcast.conversationId}`).emit('broadcast:ended', { broadcastId: broadcast.id });
    }
  } else if (parsed.data.screenSharingEnabled === false) {
    const active = await prisma.liveBroadcast.findMany({
      where: { isActive: true, screenSharerId: { not: null } },
      select: { conversationId: true, screenSharerId: true }
    });
    await prisma.liveBroadcast.updateMany({
      where: { isActive: true }, data: { screenSharerId: null }
    });
    for (const broadcast of active) {
      io.to(`rtc:SCREEN:${broadcast.conversationId}`).emit('screen:force-stop', { userId: broadcast.screenSharerId });
      io.to(`conversation:${broadcast.conversationId}`).emit('broadcast:screen-sharer', { userId: null });
    }
  }
  return res.json({
    liveBroadcastEnabled: setting.liveBroadcastEnabled,
    screenSharingEnabled: setting.screenSharingEnabled
  });
}));

app.post('/api/conversations/:id/ptt/request', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  const state = await getPttState(conversationId);
  if (!state.enabled) return pttError(res, 'PTT_DISABLED');
  const memberControls = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } },
    select: { pttMuted: true, pttBlockedUntil: true }
  });
  if (memberControls?.pttMuted) return res.status(403).json({ error: 'PTT_MUTED' });
  if (memberControls?.pttBlockedUntil && memberControls.pttBlockedUntil > new Date()) {
    return res.status(403).json({ error: 'PTT_TEMPORARILY_BLOCKED', blockedUntil: memberControls.pttBlockedUntil });
  }
  const current = await prisma.pttRequest.findFirst({
    where: { conversationId, userId: req.auth!.userId, status: { in: ['PENDING', 'GRANTED'] } }
  });
  if (current && current.status === 'PENDING') return res.json({ requestId: current.id, status: current.status });
  if (current && current.status === 'GRANTED' && current.expiresAt && current.expiresAt > new Date()) {
    return res.json({ requestId: current.id, status: current.status, expiresAt: current.expiresAt });
  }
  const directPermission = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId: req.auth!.userId } },
    select: { canPttDirectly: true }
  });
  const hasDirectAccess = access.membership.role === 'OWNER' || directPermission?.canPttDirectly === true;
  if (state.mode === 'SINGLE_SPEAKER' && state.speakers.length > 0 && hasDirectAccess) {
    return pttError(res, 'PTT_BUSY');
  }
  const granted = state.mode === 'ALL_AT_ONCE' || (hasDirectAccess && state.speakers.length === 0);
  const request = await prisma.pttRequest.create({
    data: {
      conversationId, userId: req.auth!.userId,
      status: granted ? 'GRANTED' : 'PENDING',
      decidedAt: granted ? new Date() : null,
      expiresAt: granted ? new Date(Date.now() + state.durationSeconds * 1000) : null,
      decidedById: granted ? req.auth!.userId : null
    }
  });
  return res.status(201).json({ requestId: request.id, status: request.status, expiresAt: request.expiresAt });
}));

app.delete('/api/conversations/:id/ptt/request', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  const active = await prisma.pttRequest.findMany({
    where: { conversationId, userId: req.auth!.userId, status: 'GRANTED' },
    select: { userId: true }
  });
  await prisma.pttRequest.updateMany({
    where: { conversationId, userId: req.auth!.userId, status: { in: ['PENDING', 'GRANTED'] } },
    data: { status: 'CANCELLED', decidedAt: new Date(), expiresAt: new Date() }
  });
  if (active.length > 0) {
    io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', {
      userId: req.auth!.userId, reason: 'PTT_REQUEST_CANCELLED'
    });
  }
  io.to(`conversation:${conversationId}`).emit('ptt:request-updated', {
    userId: req.auth!.userId, status: 'CANCELLED'
  });
  return res.json({ success: true });
}));

app.patch('/api/conversations/:id/ptt/requests/:requestId', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ decision: z.enum(['GRANT', 'REJECT']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const state = await getPttState(conversationId);
  const request = await prisma.pttRequest.findFirst({
    where: { id: String(req.params.requestId), conversationId, status: 'PENDING' }
  });
  if (!request) return res.status(404).json({ error: 'PTT_REQUEST_NOT_FOUND' });
  if (parsed.data.decision === 'GRANT' && state.mode === 'SINGLE_SPEAKER' && state.speakers.length > 0) {
    return pttError(res, 'PTT_BUSY');
  }
  const updated = await prisma.pttRequest.update({
    where: { id: request.id },
    data: {
      status: parsed.data.decision === 'GRANT' ? 'GRANTED' : 'REJECTED',
      decidedAt: new Date(), decidedById: req.auth!.userId,
      expiresAt: parsed.data.decision === 'GRANT' ? new Date(Date.now() + state.durationSeconds * 1000) : null
    }
  });
  io.to(`conversation:${conversationId}`).emit('ptt:request-updated', {
    requestId: updated.id, userId: updated.userId, status: updated.status,
    expiresAt: updated.expiresAt
  });
  return res.json({ requestId: updated.id, status: updated.status, expiresAt: updated.expiresAt });
}));

app.post('/api/conversations/:id/ptt/stop-speaker', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ userId: z.string().min(1) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const target = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: parsed.data.userId, leftAt: null },
    select: { id: true }
  });
  if (!target) return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  await prisma.pttRequest.updateMany({
    where: { conversationId, userId: parsed.data.userId, status: 'GRANTED' },
    data: { status: 'REVOKED', decidedAt: new Date(), expiresAt: new Date() }
  });
  io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', { userId: parsed.data.userId });
  return res.json({ success: true });
}));

app.patch('/api/conversations/:id/ptt/member-controls', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({
    userId: z.string().min(1),
    muted: z.boolean().optional(),
    blockMinutes: z.number().int().min(1).max(1440).optional(),
    unblock: z.boolean().optional()
  }).refine(v => v.muted !== undefined || v.blockMinutes !== undefined || v.unblock === true).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const target = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: parsed.data.userId, leftAt: null, role: { not: 'OWNER' } },
    select: { id: true }
  });
  if (!target) return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  const data: { pttMuted?: boolean; pttBlockedUntil?: Date | null } = {};
  if (parsed.data.muted !== undefined) data.pttMuted = parsed.data.muted;
  if (parsed.data.blockMinutes !== undefined) data.pttBlockedUntil = new Date(Date.now() + parsed.data.blockMinutes * 60_000);
  if (parsed.data.unblock === true) data.pttBlockedUntil = null;
  const updated = await prisma.conversationMember.update({
    where: { id: target.id }, data,
    select: { pttMuted: true, pttBlockedUntil: true }
  });
  if (updated.pttMuted || (updated.pttBlockedUntil && updated.pttBlockedUntil > new Date())) {
    await prisma.pttRequest.updateMany({
      where: { conversationId, userId: parsed.data.userId, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: new Date(), expiresAt: new Date() }
    });
    io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', { userId: parsed.data.userId });
  }
  return res.json({ success: true, userId: parsed.data.userId, ...updated });
}));

app.patch('/api/conversations/:id/ptt/direct-access', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return pttError(res, access.error ?? 'GROUP_NOT_FOUND');
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const parsed = z.object({ userId: z.string().min(1), allowed: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const member = await prisma.conversationMember.updateMany({
    where: { conversationId, userId: parsed.data.userId, leftAt: null, role: { not: 'OWNER' } },
    data: { canPttDirectly: parsed.data.allowed }
  });
  if (!member.count) return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  if (!parsed.data.allowed) {
    await prisma.pttRequest.updateMany({
      where: { conversationId, userId: parsed.data.userId, status: { in: ['PENDING', 'GRANTED'] } },
      data: { status: 'REVOKED', decidedAt: new Date(), expiresAt: new Date() }
    });
    io.to(`rtc:PTT:${conversationId}`).emit('rtc:force-stop', { userId: parsed.data.userId });
  }
  return res.json({ success: true, allowed: parsed.data.allowed });
}));


app.get('/api/conversations/:id/audio-settings', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const [conversation, globalSetting] = await Promise.all([
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { audioMessagesEnabled: true } }),
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } })
  ]);
  return res.json({ enabled: conversation?.audioMessagesEnabled ?? true, globallyEnabled: globalSetting?.audioMessagesEnabled ?? true });
}));

app.patch('/api/conversations/:id/audio-settings', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ enabled: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const globalSetting = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
  if (parsed.data.enabled && globalSetting?.audioMessagesEnabled === false) {
    return res.status(403).json({ error: 'AUDIO_MESSAGES_DISABLED_GLOBALLY' });
  }
  const conversation = await prisma.conversation.update({
    where: { id: conversationId }, data: { audioMessagesEnabled: parsed.data.enabled },
    select: { audioMessagesEnabled: true }
  });
  return res.json({ success: true, enabled: conversation.audioMessagesEnabled });
}));

app.get('/api/announcements', authenticate, asyncRoute(async (req, res) => {
  const memberships = await prisma.conversationMember.findMany({
    where: {
      userId: req.auth!.userId, leftAt: null,
      conversation: { is: { type: 'GROUP', isActive: true } }
    },
    select: { conversationId: true, joinedAt: true }
  });
  // A member only sees group-targeted announcements published after their latest join.
  const groupAnnouncementFilters = memberships.flatMap(item => [
    { audience: 'GROUP', conversationId: item.conversationId, createdAt: { gte: item.joinedAt } },
    { audience: { in: ['GROUPS', 'GROUPS_AND_MEMBERS'] }, conversationIds: { has: item.conversationId }, createdAt: { gte: item.joinedAt } }
  ]);
  const announcements = await prisma.announcement.findMany({
    where: {
      isActive: true,
      OR: [
        { audience: 'ALL', conversationId: null },
        ...groupAnnouncementFilters,
        { audience: { in: ['MEMBERS', 'GROUPS_AND_MEMBERS'] }, recipientUserIds: { has: req.auth!.userId } }
      ]
    },
    orderBy: { createdAt: 'desc' },
    take: 100,
    include: { createdBy: { select: { displayName: true } }, conversation: { select: { title: true } } }
  });
  return res.json({ announcements });
}));

app.post('/api/admin/announcements', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    title: z.string().trim().min(3).max(120),
    body: z.string().trim().min(3).max(4000),
    audience: z.enum(['ALL', 'GROUPS', 'GROUPS_AND_MEMBERS', 'MEMBERS']),
    conversationIds: z.array(z.string().min(1)).max(100).default([]),
    recipientUserIds: z.array(z.string().min(1)).max(500).default([])
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const { audience, conversationIds, recipientUserIds } = parsed.data;
  const needsGroups = audience === 'GROUPS' || audience === 'GROUPS_AND_MEMBERS';
  const needsMembers = audience === 'MEMBERS' || audience === 'GROUPS_AND_MEMBERS';
  if ((needsGroups && conversationIds.length === 0) || (!needsGroups && conversationIds.length > 0) ||
      (needsMembers && recipientUserIds.length === 0) || (!needsMembers && recipientUserIds.length > 0) ||
      new Set(conversationIds).size !== conversationIds.length ||
      new Set(recipientUserIds).size !== recipientUserIds.length) {
    return res.status(400).json({ error: 'INVALID_AUDIENCE_RECIPIENTS' });
  }
  if (needsGroups) {
    const groups = await prisma.conversation.findMany({
      where: { id: { in: conversationIds }, type: 'GROUP', isActive: true }, select: { id: true }
    });
    if (groups.length !== conversationIds.length) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  }
  if (needsMembers) {
    const users = await prisma.user.findMany({
      where: { id: { in: recipientUserIds }, isActive: true }, select: { id: true }
    });
    if (users.length !== recipientUserIds.length) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  }
  const announcement = await prisma.announcement.create({
    data: { title: parsed.data.title, body: parsed.data.body, audience, conversationIds, recipientUserIds, createdById: req.auth.userId }
  });
  const targetIds = new Set<string>(recipientUserIds);
  if (needsGroups) {
    const members = await prisma.conversationMember.findMany({
      where: { conversationId: { in: conversationIds }, leftAt: null, user: { isActive: true } },
      select: { userId: true }
    });
    for (const member of members) targetIds.add(member.userId);
  }
  if (audience === 'ALL') {
    const users = await prisma.user.findMany({ where: { isActive: true }, select: { id: true } });
    for (const user of users) targetIds.add(user.id);
  }
  const payload = { ...announcement, kind: 'ANNOUNCEMENT' };
  for (const recipientId of targetIds) io.to(`user:${recipientId}`).emit('announcement:new', payload);
  await sendPushToUsers([...targetIds], announcement.title, announcement.body.slice(0, 180), {
    type: 'ANNOUNCEMENT', announcementId: announcement.id
  });
  return res.status(201).json({ announcement, recipientsCount: targetIds.size });
}));

app.get('/api/admin/announcements', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const announcements = await prisma.announcement.findMany({ orderBy: { createdAt: 'desc' }, take: 100 });
  return res.json({ announcements });
}));

app.delete('/api/admin/announcements/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const result = await prisma.announcement.updateMany({ where: { id: String(req.params.id) }, data: { isActive: false } });
  if (!result.count) return res.status(404).json({ error: 'ANNOUNCEMENT_NOT_FOUND' });
  return res.json({ success: true });
}));

app.post('/api/support/tickets', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({
    subject: z.string().trim().min(3).max(120),
    message: z.string().trim().min(3).max(4000)
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const ticket = await prisma.supportTicket.create({
    data: {
      userId: req.auth!.userId,
      subject: parsed.data.subject,
      messages: { create: { senderId: req.auth!.userId, content: parsed.data.message } }
    },
    include: { messages: { orderBy: { createdAt: 'asc' } } }
  });
  return res.status(201).json({ ticket });
}));

app.get('/api/support/tickets', authenticate, asyncRoute(async (req, res) => {
  const tickets = await prisma.supportTicket.findMany({
    where: { userId: req.auth!.userId },
    orderBy: { updatedAt: 'desc' },
    include: { _count: { select: { messages: true } } }
  });
  return res.json({ tickets });
}));

app.get('/api/support/tickets/:id/messages', authenticate, asyncRoute(async (req, res) => {
  const ticket = await prisma.supportTicket.findUnique({
    where: { id: String(req.params.id) }, select: { id: true, userId: true }
  });
  if (!ticket) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });
  if (ticket.userId !== req.auth!.userId && req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'FORBIDDEN' });
  const messages = await prisma.supportMessage.findMany({
    where: { ticketId: ticket.id },
    orderBy: { createdAt: 'asc' },
    include: { sender: { select: { id: true, displayName: true, role: true } } }
  });
  return res.json({ messages });
}));

app.post('/api/support/tickets/:id/messages', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ content: z.string().trim().min(1).max(4000) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const ticket = await prisma.supportTicket.findUnique({ where: { id: String(req.params.id) } });
  if (!ticket) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });
  if (ticket.userId !== req.auth!.userId && req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'FORBIDDEN' });
  if (ticket.status === 'CLOSED') return res.status(400).json({ error: 'TICKET_CLOSED' });
  const message = await prisma.supportMessage.create({
    data: { ticketId: ticket.id, senderId: req.auth!.userId, content: parsed.data.content },
    include: { sender: { select: { id: true, displayName: true, role: true } } }
  });
  await prisma.supportTicket.update({
    where: { id: ticket.id },
    data: { updatedAt: new Date(), ...(req.auth?.role === 'ADMIN' ? { status: 'REPLIED' } : { status: 'IN_PROGRESS' }) }
  });
  const eventPayload = { ticketId: ticket.id, subject: ticket.subject, message };
  io.to(`user:${ticket.userId}`).emit('support:message', eventPayload);
  const adminUsers = await prisma.user.findMany({ where: { role: 'ADMIN', isActive: true }, select: { id: true } });
  for (const admin of adminUsers) io.to(`user:${admin.id}`).emit('support:message', eventPayload);
  return res.status(201).json({ message });
}));

app.get('/api/admin/support/tickets', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const tickets = await prisma.supportTicket.findMany({
    orderBy: { updatedAt: 'desc' }, take: 100,
    include: { user: { select: { id: true, displayName: true, publicId: true } }, _count: { select: { messages: true } } }
  });
  return res.json({ tickets });
}));

app.patch('/api/admin/support/tickets/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ status: z.enum(['NEW', 'IN_PROGRESS', 'REPLIED', 'CLOSED']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const existingTicket = await prisma.supportTicket.findUnique({ where: { id: String(req.params.id) }, select: { id: true } });
  if (!existingTicket) return res.status(404).json({ error: 'TICKET_NOT_FOUND' });
  const ticket = await prisma.supportTicket.update({
    where: { id: existingTicket.id },
    data: { status: parsed.data.status },
    select: { id: true, status: true, updatedAt: true }
  });
  return res.json({ ticket });
}));

app.post('/api/reports', authenticate, reportRateLimit, asyncRoute(async (req, res) => {
  const parsed = z.object({
    targetUserId: z.string().min(1).max(128),
    conversationId: z.string().min(1).max(128).optional(),
    messageId: z.string().min(1).max(128).optional(),
    reason: z.enum(['SPAM', 'HARASSMENT', 'INAPPROPRIATE', 'IMPERSONATION', 'OTHER']),
    details: z.string().trim().max(1000).optional().default('')
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const data = parsed.data;
  if (data.targetUserId === req.auth!.userId) return res.status(400).json({ error: 'CANNOT_REPORT_SELF' });
  const target = await prisma.user.findUnique({ where: { id: data.targetUserId }, select: { id: true, isActive: true } });
  if (!target) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  let conversationId = data.conversationId;
  if (data.messageId) {
    const message = await prisma.message.findUnique({
      where: { id: data.messageId },
      select: { id: true, senderId: true, conversationId: true, createdAt: true }
    });
    if (!message || message.senderId !== data.targetUserId) return res.status(404).json({ error: 'MESSAGE_NOT_FOUND' });
    conversationId = message.conversationId;
    const membership = await activeMembership(conversationId, req.auth!.userId);
    if (!membership || message.createdAt < membership.joinedAt) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  } else if (conversationId) {
    const [reporterMembership, targetMembership] = await Promise.all([
      activeMembership(conversationId, req.auth!.userId),
      activeMembership(conversationId, data.targetUserId)
    ]);
    if (!reporterMembership || !targetMembership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  }
  const report = await prisma.userReport.create({
    data: {
      reporterId: req.auth!.userId,
      targetUserId: data.targetUserId,
      conversationId,
      messageId: data.messageId,
      reason: data.reason,
      details: data.details
    },
    select: { id: true, status: true, reason: true, createdAt: true }
  });
  const admins = await prisma.user.findMany({ where: { role: 'ADMIN', isActive: true }, select: { id: true } });
  const eventPayload = { reportId: report.id, reason: report.reason, createdAt: report.createdAt };
  for (const admin of admins) io.to(`user:${admin.id}`).emit('report:new', eventPayload);
  return res.status(201).json({ report });
}));

app.get('/api/users/blocked', authenticate, asyncRoute(async (req, res) => {
  const blocks = await prisma.userBlock.findMany({
    where: { blockerId: req.auth!.userId },
    orderBy: { createdAt: 'desc' },
    include: { blocked: { select: { id: true, publicId: true, displayName: true, profileEmoji: true, bio: true } } }
  });
  return res.json({ users: blocks.map(block => ({
    userId: block.blocked.id,
    publicId: block.blocked.publicId,
    displayName: block.blocked.displayName,
    profileEmoji: block.blocked.profileEmoji,
    bio: block.blocked.bio,
    blockedAt: block.createdAt
  })) });
}));

app.get('/api/users/:userId/block-status', authenticate, asyncRoute(async (req, res) => {
  const targetId = String(req.params.userId);
  if (targetId === req.auth!.userId) return res.json({ blocked: false, blockedByOther: false });
  const [mine, theirs] = await Promise.all([
    prisma.userBlock.findUnique({ where: { blockerId_blockedId: { blockerId: req.auth!.userId, blockedId: targetId } }, select: { id: true } }),
    prisma.userBlock.findUnique({ where: { blockerId_blockedId: { blockerId: targetId, blockedId: req.auth!.userId } }, select: { id: true } })
  ]);
  return res.json({ blocked: !!mine, blockedByOther: !!theirs });
}));

app.post('/api/users/:userId/block', authenticate, asyncRoute(async (req, res) => {
  const targetId = String(req.params.userId);
  if (targetId === req.auth!.userId) return res.status(400).json({ error: 'CANNOT_BLOCK_SELF' });
  const target = await prisma.user.findUnique({ where: { id: targetId }, select: { id: true, isActive: true } });
  if (!target?.isActive) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  await prisma.userBlock.upsert({
    where: { blockerId_blockedId: { blockerId: req.auth!.userId, blockedId: targetId } },
    create: { blockerId: req.auth!.userId, blockedId: targetId },
    update: {}
  });
  // Immediately close existing private chat and RTC sessions after a new block.
  const privateConversations = await prisma.conversation.findMany({
    where: {
      type: 'PRIVATE',
      members: { some: { userId: req.auth!.userId, leftAt: null } },
      AND: [{ members: { some: { userId: targetId, leftAt: null } } }]
    },
    select: { id: true }
  });
  for (const conversation of privateConversations) {
    await evictUserFromConversation(conversation.id, req.auth!.userId);
    await evictUserFromConversation(conversation.id, targetId);
  }
  return res.json({ success: true });
}));

app.delete('/api/users/:userId/block', authenticate, asyncRoute(async (req, res) => {
  const targetId = String(req.params.userId);
  await prisma.userBlock.deleteMany({ where: { blockerId: req.auth!.userId, blockedId: targetId } });
  return res.json({ success: true });
}));

app.get('/api/conversations/:id/users/:userId/profile', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const targetUserId = String(req.params.userId);
  const [viewerMembership, targetMembership] = await Promise.all([
    activeMembership(conversationId, req.auth!.userId),
    activeMembership(conversationId, targetUserId)
  ]);
  if (!viewerMembership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (!targetMembership) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  const user = await prisma.user.findUnique({
    where: { id: targetUserId },
    select: { id: true, publicId: true, displayName: true, profileEmoji: true, bio: true, role: true, createdAt: true, lastSeenAt: true }
  });
  if (!user) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  return res.json({ user });
}));

app.get('/api/conversations/:id/members', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const members = await prisma.conversationMember.findMany({
    where: { conversationId, leftAt: null },
    orderBy: [{ role: 'asc' }, { joinedAt: 'asc' }],
    include: { user: { select: { id: true, publicId: true, displayName: true, lastSeenAt: true } } }
  });
  return res.json({ members: members.map((m) => ({
    userId: m.user.id, publicId: m.user.publicId, displayName: m.user.displayName, lastSeenAt: m.user.lastSeenAt,
    role: m.role, canPin: m.canPin, canPttDirectly: m.canPttDirectly, joinedAt: m.joinedAt
  })) });
}));

app.patch('/api/conversations/:id/members/:userId/role', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ role: z.enum(['MODERATOR', 'MEMBER']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const targetUserId = String(req.params.userId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const target = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: targetUserId, leftAt: null }
  });
  if (!target || target.role === 'OWNER') return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  const updated = await prisma.conversationMember.update({
    where: { id: target.id },
    data: { role: parsed.data.role, ...(parsed.data.role === 'MEMBER' ? { canPin: false } : {}) }
  });
  return res.json({ success: true, role: updated.role, canPin: updated.canPin });
}));

app.patch('/api/conversations/:id/members/:userId/pin-permission', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ canPin: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const targetUserId = String(req.params.userId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'GROUP_OWNER_ONLY' });
  const target = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: targetUserId, leftAt: null, role: 'MODERATOR' }
  });
  if (!target) return res.status(404).json({ error: 'MODERATOR_NOT_FOUND' });
  await prisma.conversationMember.update({ where: { id: target.id }, data: { canPin: parsed.data.canPin } });
  return res.json({ success: true, canPin: parsed.data.canPin });
}));

app.delete('/api/conversations/:id/members/:userId', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const targetUserId = String(req.params.userId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const target = await prisma.conversationMember.findFirst({
    where: { conversationId, userId: targetUserId, leftAt: null }
  });
  if (!target || target.role === 'OWNER') return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  const isOwner = access.membership.role === 'OWNER';
  const isModerator = access.membership.role === 'MODERATOR';
  if (!isOwner && !isModerator) return res.status(403).json({ error: 'GROUP_MODERATOR_ONLY' });
  if (isModerator && target.role !== 'MEMBER') return res.status(403).json({ error: 'CANNOT_REMOVE_MODERATOR' });
  await prisma.conversationMember.update({ where: { id: target.id }, data: { leftAt: new Date() } });
  await evictUserFromConversation(conversationId, targetUserId);
  return res.json({ success: true });
}));

app.get('/api/conversations/:id/pins', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const pins = await prisma.pinnedMessage.findMany({
    where: { conversationId, message: { createdAt: { gte: access.membership.joinedAt }, deletedAt: null } },
    orderBy: { pinnedAt: 'desc' },
    include: {
      message: { include: { sender: { select: { id: true, displayName: true } } } },
      pinnedBy: { select: { displayName: true } }
    }
  });
  return res.json({ pins });
}));

app.post('/api/conversations/:id/messages/:messageId/pin', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const messageId = String(req.params.messageId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const mayPin = access.membership.role === 'OWNER' ||
    (access.membership.role === 'MODERATOR' && access.membership.canPin);
  if (!mayPin) return res.status(403).json({ error: 'PIN_PERMISSION_REQUIRED' });
  const message = await prisma.message.findFirst({
    where: { id: messageId, conversationId, createdAt: { gte: access.membership.joinedAt }, deletedAt: null },
    select: { id: true }
  });
  if (!message) return res.status(404).json({ error: 'MESSAGE_NOT_FOUND' });
  await prisma.pinnedMessage.upsert({
    where: { conversationId_messageId: { conversationId, messageId } },
    create: { conversationId, messageId, pinnedByUserId: req.auth!.userId },
    update: { pinnedByUserId: req.auth!.userId, pinnedAt: new Date() }
  });
  return res.json({ success: true });
}));

app.delete('/api/conversations/:id/messages/:messageId/pin', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const messageId = String(req.params.messageId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const mayPin = access.membership.role === 'OWNER' ||
    (access.membership.role === 'MODERATOR' && access.membership.canPin);
  if (!mayPin) return res.status(403).json({ error: 'PIN_PERMISSION_REQUIRED' });
  await prisma.pinnedMessage.deleteMany({ where: { conversationId, messageId } });
  return res.json({ success: true });
}));


const pollCreateSchema = z.object({
  question: z.string().trim().min(3).max(240),
  options: z.array(z.string().trim().min(1).max(100)).min(2).max(8)
}).refine((value) => new Set(value.options.map((option) => option.toLocaleLowerCase())).size === value.options.length);

app.get('/api/conversations/:id/polls', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const polls = await prisma.poll.findMany({
    where: { conversationId, createdAt: { gte: access.membership.joinedAt } },
    orderBy: { createdAt: 'desc' },
    include: {
      createdBy: { select: { displayName: true } },
      options: { include: { _count: { select: { votes: true } } } },
      votes: { where: { userId: req.auth!.userId }, select: { optionId: true } },
      _count: { select: { votes: true } }
    }
  });
  return res.json({ polls: polls.map((poll) => {
    const myVote = poll.votes[0]?.optionId ?? null;
    // Results are deliberately withheld until this member casts their vote.
    return {
      id: poll.id, question: poll.question, createdAt: poll.createdAt,
      createdBy: poll.createdBy.displayName, totalVotes: myVote ? poll._count.votes : null,
      myVote,
      options: poll.options.map((option) => ({
        id: option.id, text: option.text, votes: myVote ? option._count.votes : null
      }))
    };
  }) });
}));

app.post('/api/conversations/:id/polls', authenticate, asyncRoute(async (req, res) => {
  const parsed = pollCreateSchema.safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_POLL' });
  const conversationId = String(req.params.id);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  if (access.membership.role !== 'OWNER') return res.status(403).json({ error: 'POLL_CREATOR_OWNER_ONLY' });
  const poll = await prisma.poll.create({
    data: {
      conversationId, createdById: req.auth!.userId, question: parsed.data.question,
      options: { create: parsed.data.options.map((text) => ({ text })) }
    },
    select: { id: true, question: true, createdAt: true }
  });
  return res.status(201).json({ poll });
}));

app.post('/api/conversations/:id/polls/:pollId/vote', authenticate, asyncRoute(async (req, res) => {
  const parsed = z.object({ optionId: z.string().min(1) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const pollId = String(req.params.pollId);
  const access = await groupMembership(conversationId, req.auth!.userId);
  if ('error' in access) return res.status(access.error === 'NOT_A_MEMBER' ? 403 : 404).json({ error: access.error });
  const poll = await prisma.poll.findFirst({
    where: { id: pollId, conversationId, createdAt: { gte: access.membership.joinedAt } },
    select: { id: true }
  });
  if (!poll) return res.status(404).json({ error: 'POLL_NOT_FOUND' });
  const option = await prisma.pollOption.findFirst({ where: { id: parsed.data.optionId, pollId }, select: { id: true } });
  if (!option) return res.status(400).json({ error: 'INVALID_POLL_OPTION' });
  try {
    await prisma.pollVote.create({
      data: { pollId, optionId: option.id, userId: req.auth!.userId }
    });
  } catch (error) {
    if (error && typeof error === 'object' && 'code' in error && error.code === 'P2002') {
      return res.status(409).json({ error: 'POLL_ALREADY_VOTED' });
    }
    throw error;
  }
  return res.json({ success: true });
}));


app.post('/api/conversations/:id/attachments', authenticate, (req, res, next) => {
  mediaUpload.single('file')(req, res, (error) => {
    if (error) return res.status(400).json({ error: error instanceof multer.MulterError && error.code === 'LIMIT_FILE_SIZE' ? 'FILE_TOO_LARGE' : 'INVALID_FILE' });
    next();
  });
}, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) {
    if (req.file) { const fs = await import('node:fs/promises'); await fs.unlink(req.file.path).catch(() => undefined); }
    return res.status(403).json({ error: 'NOT_A_MEMBER' });
  }
  if (membership.isMuted) {
    if (req.file) { const fs = await import('node:fs/promises'); await fs.unlink(req.file.path).catch(() => undefined); }
    return res.status(403).json({ error: 'MEMBER_MUTED' });
  }
  const account = await prisma.user.findUnique({ where: { id: req.auth!.userId }, select: { isActive: true, isWriteRestricted: true } });
  if (!account?.isActive || account.isWriteRestricted) {
    if (req.file) { const fs = await import('node:fs/promises'); await fs.unlink(req.file.path).catch(() => undefined); }
    return res.status(403).json({ error: account?.isActive ? 'WRITING_RESTRICTED' : 'ACCOUNT_DISABLED' });
  }
  const privateConversation = await prisma.conversation.findUnique({
    where: { id: conversationId },
    select: { type: true, members: { where: { leftAt: null }, select: { userId: true } } }
  });
  if (privateConversation?.type === 'PRIVATE' && await privateConversationBlocked(conversationId, req.auth!.userId)) {
    if (req.file) { const fs = await import('node:fs/promises'); await fs.unlink(req.file.path).catch(() => undefined); }
    return res.status(403).json({ error: 'USER_BLOCKED' });
  }
  if (!req.file) return res.status(400).json({ error: 'INVALID_FILE' });
  const mime = req.file.mimetype;
  const category = mime.startsWith('image/') ? 'images' : mime.startsWith('video/') ? 'videos' : mime.startsWith('audio/') ? 'audio' : 'files';
  const [globalSetting, conversation] = await Promise.all([
    prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } }),
    prisma.conversation.findUnique({ where: { id: conversationId }, select: { type: true, title: true, audioMessagesEnabled: true, imagesEnabled: true, videosEnabled: true, filesEnabled: true } })
  ]);
  const globalEnabled = category === 'images' ? globalSetting?.imagesEnabled !== false :
    category === 'videos' ? globalSetting?.videosEnabled !== false :
    category === 'audio' ? globalSetting?.audioMessagesEnabled !== false : globalSetting?.filesEnabled !== false;
  const groupEnabled = conversation?.type !== 'GROUP' || (category === 'images' ? conversation.imagesEnabled :
    category === 'videos' ? conversation.videosEnabled :
    category === 'audio' ? conversation.audioMessagesEnabled : conversation.filesEnabled);
  if (!globalEnabled || !groupEnabled) {
    const fs = await import('node:fs/promises');
    await fs.unlink(req.file.path).catch(() => undefined);
    return res.status(403).json({ error: 'MEDIA_TYPE_DISABLED' });
  }
  const type = mime.startsWith('image/') ? 'IMAGE' : mime.startsWith('video/') ? 'VIDEO' : mime.startsWith('audio/') ? 'AUDIO' : 'FILE';
  const isAnnouncement = req.body.announcement === 'true';
  if (isAnnouncement && (type !== 'AUDIO' || conversation?.type !== 'GROUP' || membership.role !== 'OWNER')) {
    const fs = await import('node:fs/promises');
    await fs.unlink(req.file.path).catch(() => undefined);
    return res.status(403).json({ error: 'ANNOUNCEMENT_OWNER_ONLY' });
  }
  const caption = typeof req.body.caption === 'string' ? req.body.caption.trim().slice(0, 1000) : '';
  const message = await prisma.message.create({
    data: {
      conversationId, senderId: req.auth!.userId, type, isAnnouncement,
      content: caption || req.file.originalname.slice(0, 255),
      mediaPath: req.file.filename, mediaName: path.basename(req.file.originalname).slice(0, 255),
      mediaMimeType: mime, mediaSize: req.file.size
    },
    include: { sender: { select: { id: true, publicId: true, displayName: true } } }
  });
  await prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
  io.to(`conversation:${conversationId}`).emit('message:new', message);
  if (isAnnouncement) {
    const recipients = await prisma.conversationMember.findMany({
      where: { conversationId, leftAt: null, userId: { not: req.auth!.userId }, user: { isActive: true } },
      select: { userId: true }
    });
    await sendPushToUsers(
      recipients.map(item => item.userId),
      `إعلان صوتي في ${conversation?.title ?? 'المجموعة'}`,
      `${message.sender.displayName} أرسل إعلاناً صوتياً.`,
      { type: 'AUDIO_ANNOUNCEMENT', conversationId, messageId: message.id }
    );
  }
  return res.status(201).json({ message });
}));

app.get('/api/conversations/:id/media/:filename', authenticate, asyncRoute(async (req, res) => {
  const conversationId = String(req.params.id);
  const membership = await activeMembership(conversationId, req.auth!.userId);
  if (!membership) return res.status(403).json({ error: 'NOT_A_MEMBER' });
  if (await privateConversationBlocked(conversationId, req.auth!.userId)) return res.status(403).json({ error: 'USER_BLOCKED' });
  const filename = path.basename(String(req.params.filename));
  const media = await prisma.message.findFirst({
    where: { conversationId, mediaPath: filename, createdAt: { gte: membership.joinedAt } },
    select: { mediaPath: true, mediaMimeType: true, mediaName: true }
  });
  if (!media?.mediaPath) return res.status(404).json({ error: 'MEDIA_NOT_FOUND' });
  res.setHeader('Content-Type', media.mediaMimeType ?? 'application/octet-stream');
  res.setHeader('Content-Disposition', `inline; filename*=UTF-8''${encodeURIComponent(media.mediaName ?? 'attachment')}`);
  return createReadStream(path.join(mediaDir, media.mediaPath)).pipe(res);
}));

app.get('/api/features', authenticate, asyncRoute(async (_req, res) => {
  const setting = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
  return res.json({
    audioMessagesEnabled: setting?.audioMessagesEnabled ?? true,
    imagesEnabled: setting?.imagesEnabled ?? true,
    videosEnabled: setting?.videosEnabled ?? true,
    filesEnabled: setting?.filesEnabled ?? true,
    pttEnabled: setting?.pttEnabled ?? true,
    voiceCallsEnabled: setting?.voiceCallsEnabled ?? true,
    videoCallsEnabled: setting?.videoCallsEnabled ?? true,
    liveBroadcastEnabled: setting?.liveBroadcastEnabled ?? true,
    screenSharingEnabled: setting?.screenSharingEnabled ?? true
  });
}));

app.patch('/api/admin/features', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ audioMessagesEnabled: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' },
    create: { id: 'global', audioMessagesEnabled: parsed.data.audioMessagesEnabled },
    update: { audioMessagesEnabled: parsed.data.audioMessagesEnabled }
  });
  return res.json({ success: true, audioMessagesEnabled: setting.audioMessagesEnabled });
}));

app.post('/api/admin/users/:id/reset-password', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const targetId = String(req.params.id);
  if (targetId === req.auth.userId) return res.status(400).json({ error: 'CANNOT_MODERATE_SELF' });
  const target = await prisma.user.findUnique({ where: { id: targetId }, select: { id: true, role: true } });
  if (!target) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.role === 'ADMIN') return res.status(403).json({ error: 'CANNOT_MODERATE_ADMIN' });
  const temporaryPassword = String(100000 + (randomBytes(4).readUInt32BE(0) % 900000));
  const passwordHash = await bcrypt.hash(temporaryPassword, 12);
  await prisma.$transaction([
    prisma.user.update({ where: { id: targetId }, data: { passwordHash, forcePasswordChange: true } }),
    prisma.adminUserAction.create({ data: { adminId: req.auth!.userId, targetId, action: 'RESET_PASSWORD', note: 'تم إنشاء كلمة مرور مؤقتة' } })
  ]);
  for (const client of io.sockets.sockets.values()) if (client.data.userId === targetId) client.disconnect(true);
  return res.json({ success: true, temporaryPassword, mustChangePassword: true });
}));

app.patch('/api/admin/users/:id/security-answer', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ question: z.string().trim().min(5).max(200), answer: z.string().trim().min(2).max(200) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const targetId = String(req.params.id);
  if (targetId === req.auth.userId) return res.status(400).json({ error: 'CANNOT_MODERATE_SELF' });
  const target = await prisma.user.findUnique({ where: { id: targetId }, select: { id: true, role: true } });
  if (!target) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.role === 'ADMIN') return res.status(403).json({ error: 'CANNOT_MODERATE_ADMIN' });
  const securityAnswerHash = await bcrypt.hash(parsed.data.answer.toLowerCase(), 12);
  await prisma.$transaction([
    prisma.user.update({ where: { id: targetId }, data: { securityQuestion: parsed.data.question, securityAnswerHash } }),
    prisma.adminUserAction.create({ data: { adminId: req.auth!.userId, targetId, action: 'RESET_SECURITY', note: 'تم تحديث سؤال وإجابة الأمان' } })
  ]);
  return res.json({ success: true });
}));

app.delete('/api/admin/users/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const targetId = String(req.params.id);
  if (targetId === req.auth.userId) return res.status(400).json({ error: 'CANNOT_MODERATE_SELF' });
  const target = await prisma.user.findUnique({ where: { id: targetId }, select: { id: true, role: true } });
  if (!target) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.role === 'ADMIN') return res.status(403).json({ error: 'CANNOT_MODERATE_ADMIN' });
  const randomHash = await bcrypt.hash(randomBytes(32).toString('hex'), 12);
  await prisma.$transaction([
    prisma.user.update({ where: { id: targetId }, data: {
      publicId: null, username: 'deleted_' + targetId, displayName: 'حساب محذوف',
      profileEmoji: '👤', bio: '', passwordHash: randomHash, securityQuestion: null,
      securityAnswerHash: null, forcePasswordChange: true, isActive: false,
      isWriteRestricted: false
    } }),
    prisma.adminUserAction.create({ data: { adminId: req.auth!.userId, targetId, action: 'DELETE_ACCOUNT', note: 'حذف منطقي وإخفاء بيانات الحساب' } })
  ]);
  for (const client of io.sockets.sockets.values()) if (client.data.userId === targetId) client.disconnect(true);
  return res.json({ success: true });
}));

app.get('/api/admin/users/:id/actions', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const actions = await prisma.adminUserAction.findMany({
    where: { targetId: String(req.params.id) },
    orderBy: { createdAt: 'desc' }, take: 100,
    include: { admin: { select: { displayName: true, publicId: true } } }
  });
  return res.json({ actions });
}));

app.patch('/api/admin/users/:id/action', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    action: z.enum(['WARN', 'RESTRICT_WRITING', 'RESTORE_WRITING', 'BAN', 'UNBAN']),
    note: z.string().trim().max(500).optional().default('')
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const targetId = String(req.params.id);
  if (targetId === req.auth.userId) return res.status(400).json({ error: 'CANNOT_MODERATE_SELF' });
  const target = await prisma.user.findUnique({ where: { id: targetId }, select: { id: true, role: true } });
  if (!target) return res.status(404).json({ error: 'USER_NOT_FOUND' });
  if (target.role === 'ADMIN') return res.status(403).json({ error: 'CANNOT_MODERATE_ADMIN' });
  const update = parsed.data.action === 'WARN' ? { warningCount: { increment: 1 } }
    : parsed.data.action === 'RESTRICT_WRITING' ? { isWriteRestricted: true }
    : parsed.data.action === 'RESTORE_WRITING' ? { isWriteRestricted: false }
    : parsed.data.action === 'BAN' ? { isActive: false }
    : { isActive: true };
  const [user, action] = await prisma.$transaction([
    prisma.user.update({ where: { id: targetId }, data: update, select: { id: true, isActive: true, isWriteRestricted: true, warningCount: true } }),
    prisma.adminUserAction.create({ data: {
      adminId: req.auth.userId, targetId, action: parsed.data.action, note: parsed.data.note
    } })
  ]);
  if (parsed.data.action === 'BAN') {
    const sockets = await io.fetchSockets();
    for (const client of sockets) if (client.data.userId === targetId) client.disconnect(true);
  }
  return res.json({ user, action: { id: action.id, action: action.action, createdAt: action.createdAt } });
}));

app.get('/api/admin/reports', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const allowedStatuses = ['NEW', 'IN_REVIEW', 'RESOLVED', 'CLOSED'];
  if (req.query.status !== undefined && (typeof req.query.status !== 'string' || !allowedStatuses.includes(req.query.status))) {
    return res.status(400).json({ error: 'INVALID_REPORT_STATUS' });
  }
  const status = typeof req.query.status === 'string' ? req.query.status : undefined;
  const reports = await prisma.userReport.findMany({
    where: status && ['NEW', 'IN_REVIEW', 'RESOLVED', 'CLOSED'].includes(status) ? { status } : {},
    orderBy: { createdAt: 'desc' },
    take: 100,
    include: {
      reporter: { select: { id: true, publicId: true, displayName: true } },
      targetUser: { select: { id: true, publicId: true, displayName: true, isActive: true } },
      message: { select: { id: true, content: true, createdAt: true } },
      conversation: { select: { id: true, title: true, type: true } }
    }
  });
  return res.json({ reports });
}));

app.patch('/api/admin/reports/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ status: z.enum(['NEW', 'IN_REVIEW', 'RESOLVED', 'CLOSED']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const existing = await prisma.userReport.findUnique({ where: { id: String(req.params.id) }, select: { id: true } });
  if (!existing) return res.status(404).json({ error: 'REPORT_NOT_FOUND' });
  const report = await prisma.userReport.update({
    where: { id: String(req.params.id) },
    data: { status: parsed.data.status },
    select: { id: true, status: true, updatedAt: true }
  });
  return res.json({ report });
}));

app.get('/api/app/version', authenticate, asyncRoute(async (req, res) => {
  const setting = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
  const clientCode = Number.parseInt(String(req.query.versionCode ?? '0'), 10) || 0;
  const versionCode = setting?.appVersionCode ?? 1;
  return res.json({
    versionName: setting?.appVersionName ?? '0.1.0',
    versionCode,
    downloadUrl: setting?.appDownloadUrl ?? '',
    changelog: setting?.appChangelog ?? '',
    forceUpdate: setting?.forceUpdate ?? false,
    updateAvailable: clientCode < versionCode
  });
}));

app.patch('/api/admin/app-version', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    versionName: z.string().trim().min(1).max(30),
    versionCode: z.number().int().min(1),
    downloadUrl: z.string().trim().url().refine(value => value.startsWith('https://'), 'HTTPS required'),
    changelog: z.string().trim().max(4000).default(''),
    forceUpdate: z.boolean().default(false)
  }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const setting = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' },
    create: {
      id: 'global',
      appVersionName: parsed.data.versionName,
      appVersionCode: parsed.data.versionCode,
      appDownloadUrl: parsed.data.downloadUrl,
      appChangelog: parsed.data.changelog,
      forceUpdate: parsed.data.forceUpdate
    },
    update: {
      appVersionName: parsed.data.versionName,
      appVersionCode: parsed.data.versionCode,
      appDownloadUrl: parsed.data.downloadUrl,
      appChangelog: parsed.data.changelog,
      forceUpdate: parsed.data.forceUpdate
    }
  });
  return res.json({ success: true, versionName: setting.appVersionName, versionCode: setting.appVersionCode });
}));

app.get('/api/admin/retention', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const settings = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
  const exemptMessages = await prisma.message.findMany({
    where: { retentionExempted: true },
    orderBy: { createdAt: 'desc' }, take: 200,
    select: { id: true, content: true, createdAt: true, conversationId: true, sender: { select: { displayName: true } }, conversation: { select: { title: true, type: true } } }
  });
  return res.json({ retentionDays: settings?.messageRetentionDays ?? 0, exemptMessages });
}));

app.patch('/api/admin/retention', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ days: z.number().int().min(0).max(3650) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const settings = await prisma.globalFeatureSetting.upsert({
    where: { id: 'global' },
    create: { id: 'global', messageRetentionDays: parsed.data.days },
    update: { messageRetentionDays: parsed.data.days }
  });
  return res.json({ retentionDays: settings.messageRetentionDays });
}));

app.patch('/api/admin/messages/:id/retention-exemption', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ exempt: z.boolean() }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const result = await prisma.message.updateMany({
    where: { id: String(req.params.id) },
    data: { retentionExempted: parsed.data.exempt }
  });
  if (!result.count) return res.status(404).json({ error: 'MESSAGE_NOT_FOUND' });
  const message = await prisma.message.findUnique({
    where: { id: String(req.params.id) }, select: { id: true, retentionExempted: true }
  });
  return res.json({ message });
}));

app.delete('/api/admin/retention-exempt-messages', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  if (req.body?.confirm !== true) return res.status(400).json({ error: 'CONFIRMATION_REQUIRED' });
  const result = await prisma.message.deleteMany({ where: { retentionExempted: true, pinnedIn: { none: {} } } });
  return res.json({ deleted: result.count });
}));

async function runMessageRetentionCleanup() {
  try {
    const settings = await prisma.globalFeatureSetting.findUnique({ where: { id: 'global' } });
    const days = settings?.messageRetentionDays ?? 0;
    if (days <= 0) return;
    const cutoff = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const result = await prisma.message.deleteMany({
      where: {
        createdAt: { lt: cutoff },
        retentionExempted: false,
        pinnedIn: { none: {} }
      }
    });
    if (result.count > 0) console.log(`Retention cleanup removed ${result.count} old messages.`);
  } catch (error) { console.error('Message retention cleanup failed:', error); }
}

app.get('/api/admin/backups', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const backups = readdirSync(backupDir).filter(name => /^esterahaati-[0-9TZ-]+\.json\.gz$/.test(name)).map(filename => ({
    filename, sizeBytes: statSync(path.join(backupDir, filename)).size,
    createdAt: statSync(path.join(backupDir, filename)).mtime.toISOString()
  })).sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return res.json({ backups });
}));

app.post('/api/admin/backups', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const backup = await createDatabaseBackup();
  return res.status(201).json({ backup });
}));

app.post('/api/admin/backups/:filename/restore', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const filename = String(req.params.filename);
  if (!/^esterahaati-[0-9TZ-]+\.json\.gz$/.test(filename) || req.body?.confirm !== true) {
    return res.status(400).json({ error: 'BACKUP_RESTORE_CONFIRMATION_REQUIRED' });
  }
  await restoreDatabaseBackup(filename);
  return res.json({ success: true });
}));

app.get('/api/admin/users', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const query = typeof req.query.q === 'string' ? req.query.q.trim() : '';
  const users = await prisma.user.findMany({
    where: {
      NOT: { username: { startsWith: 'deleted_' } },
      ...(query ? { OR: [
        { displayName: { contains: query, mode: 'insensitive' } },
        { publicId: { contains: query } },
        { username: { contains: query, mode: 'insensitive' } }
      ] } : {})
    },
    orderBy: { createdAt: 'desc' }, take: 200,
    select: { id: true, publicId: true, username: true, displayName: true, role: true, isActive: true, isWriteRestricted: true, warningCount: true, createdAt: true }
  });
  return res.json({ users });
}));

app.get('/api/admin/groups/:id/members', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const conversationId = String(req.params.id);
  const group = await prisma.conversation.findFirst({ where: { id: conversationId, type: 'GROUP' }, select: { id: true } });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const members = await prisma.conversationMember.findMany({
    where: { conversationId, leftAt: null },
    orderBy: [{ role: 'asc' }, { joinedAt: 'asc' }],
    include: { user: { select: { id: true, publicId: true, displayName: true, role: true } } }
  });
  return res.json({ members: members.map(member => ({
    userId: member.userId, publicId: member.user.publicId,
    displayName: member.user.displayName, role: member.role, joinedAt: member.joinedAt
  })) });
}));

app.patch('/api/admin/groups/:id/members/:userId/role', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ role: z.enum(['OWNER', 'MODERATOR', 'MEMBER']) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const conversationId = String(req.params.id);
  const userId = String(req.params.userId);
  const group = await prisma.conversation.findFirst({ where: { id: conversationId, type: 'GROUP' }, select: { id: true } });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const membership = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId } },
    select: { id: true, leftAt: true }
  });
  if (!membership || membership.leftAt) return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  await prisma.$transaction(async tx => {
    if (parsed.data.role === 'OWNER') {
      await tx.conversationMember.updateMany({
        where: { conversationId, role: 'OWNER', leftAt: null, userId: { not: userId } },
        data: { role: 'MEMBER' }
      });
    }
    await tx.conversationMember.update({
      where: { conversationId_userId: { conversationId, userId } },
      data: { role: parsed.data.role }
    });
  });
  return res.json({ success: true, role: parsed.data.role });
}));

app.post('/api/admin/groups', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({ title: z.string().trim().min(2).max(80),
    description: z.string().trim().max(300).optional(), isPublic: z.boolean().optional().default(true) }).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const group = await prisma.conversation.create({
    data: { type: 'GROUP', title: parsed.data.title, description: parsed.data.description,
      isPublic: parsed.data.isPublic, createdById: req.auth!.userId,
      members: { create: { userId: req.auth!.userId, role: 'OWNER' } } },
    select: { id: true, title: true, description: true, isPublic: true, isActive: true }
  });
  return res.status(201).json({ group });
}));

app.delete('/api/admin/groups/:id/members/:userId', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const conversationId = String(req.params.id), userId = String(req.params.userId);
  const group = await prisma.conversation.findFirst({ where: { id: conversationId, type: 'GROUP', isActive: true }, select: { id: true } });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const membership = await prisma.conversationMember.findUnique({
    where: { conversationId_userId: { conversationId, userId } }, select: { leftAt: true }
  });
  if (!membership || membership.leftAt !== null) return res.status(404).json({ error: 'MEMBER_NOT_FOUND' });
  await prisma.conversationMember.update({
    where: { conversationId_userId: { conversationId, userId } },
    data: { leftAt: new Date(), isMuted: false, canPin: false, canPttDirectly: false, pttMuted: false, pttBlockedUntil: null }
  });
  await evictUserFromConversation(conversationId, userId);
  return res.json({ success: true });
}));

app.get('/api/admin/groups', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const groups = await prisma.conversation.findMany({
    where: { type: 'GROUP' }, orderBy: { updatedAt: 'desc' }, take: 200,
    include: { _count: { select: { members: true, messages: true } } }
  });
  return res.json({ groups });
}));

app.patch('/api/admin/groups/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const parsed = z.object({
    title: z.string().trim().min(2).max(80).optional(),
    description: z.string().trim().max(300).optional(),
    isPublic: z.boolean().optional(),
    isActive: z.boolean().optional()
  }).refine(value => Object.keys(value).length > 0).safeParse(req.body);
  if (!parsed.success) return res.status(400).json({ error: 'INVALID_INPUT' });
  const id = String(req.params.id);
  const existingGroup = await prisma.conversation.findFirst({ where: { id, type: 'GROUP' }, select: { id: true, isActive: true } });
  if (!existingGroup) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const group = await prisma.conversation.update({
    where: { id }, data: parsed.data,
    select: { id: true, title: true, description: true, isPublic: true, isActive: true }
  });
  if (existingGroup.isActive && parsed.data.isActive === false) {
    io.to(`conversation:${id}`).emit('group:deactivated', { conversationId: id });
    const members = await prisma.conversationMember.findMany({ where: { conversationId: id, leftAt: null }, select: { userId: true } });
    for (const member of members) await evictUserFromConversation(id, member.userId);
  }
  return res.json({ group });
}));

app.delete('/api/admin/groups/:id', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const id = String(req.params.id);
  const group = await prisma.conversation.findFirst({ where: { id, type: 'GROUP' }, select: { id: true } });
  if (!group) return res.status(404).json({ error: 'GROUP_NOT_FOUND' });
  const members = await prisma.conversationMember.findMany({ where: { conversationId: id, leftAt: null }, select: { userId: true } });
  for (const member of members) await evictUserFromConversation(id, member.userId);
  await prisma.conversation.delete({ where: { id } });
  return res.json({ success: true });
}));

type ServerErrorLogEntry = { at: string; method: string; path: string; type: string };
const recentServerErrors: ServerErrorLogEntry[] = [];

app.get('/api/admin/health', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const startedAt = new Date(Date.now() - process.uptime() * 1000).toISOString();
  let database = 'ok';
  const dbStarted = Date.now();
  try { await prisma.$queryRaw`SELECT 1`; } catch { database = 'error'; }
  const memory = process.memoryUsage();
  let disk: { totalBytes: number; freeBytes: number } | null = null;
  try {
    const stats = statfsSync(backupDir);
    disk = { totalBytes: stats.blocks * stats.bsize, freeBytes: stats.bavail * stats.bsize };
  } catch { disk = null; }
  const alerts: string[] = [];
  if (database !== 'ok') alerts.push('تعذر الاتصال بقاعدة البيانات.');
  if (disk && disk.totalBytes > 0 && disk.freeBytes / disk.totalBytes < 0.1) {
    alerts.push('المساحة الحرة على قرص النسخ الاحتياطي أقل من 10%.');
  }
  const memoryLimitBytes = Number(process.env.ALERT_MEMORY_LIMIT_MB ?? 1536) * 1024 * 1024;
  if (Number.isFinite(memoryLimitBytes) && memoryLimitBytes > 0 && memory.rss > memoryLimitBytes) {
    alerts.push('استهلاك ذاكرة الخادم تجاوز الحد المحدد.');
  }
  const cpuLoad = os.loadavg()[0];
  if (cpuLoad > os.cpus().length * 1.5) alerts.push('حمل المعالج مرتفع مقارنة بعدد الأنوية.');
  return res.json({
    status: alerts.length === 0 ? 'ok' : 'degraded',
    alerts,
    recentErrors: recentServerErrors.slice(0, 20),
    database,
    databaseResponseMs: Date.now() - dbStarted,
    uptimeSeconds: Math.floor(process.uptime()),
    startedAt,
    memory: { rssBytes: memory.rss, heapUsedBytes: memory.heapUsed, heapTotalBytes: memory.heapTotal },
    disk,
    cpu: { cores: os.cpus().length, loadAverage: os.loadavg() },
    platform: process.platform,
    nodeVersion: process.version,
    checkedAt: new Date().toISOString()
  });
}));

app.get('/api/admin/calls', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const clients = [...io.sockets.sockets.values()].filter(client =>
    (client.data.rtcMode === 'CALL_AUDIO' || client.data.rtcMode === 'CALL_VIDEO') &&
    typeof client.data.rtcRoom === 'string' && typeof client.data.userId === 'string');
  const userIds = [...new Set(clients.map(client => client.data.userId as string))];
  const users = await prisma.user.findMany({
    where: { id: { in: userIds } },
    select: { id: true, displayName: true, publicId: true }
  });
  const byId = new Map(users.map(user => [user.id, user]));
  const rooms = new Map<string, { roomId: string; mode: string; participants: { id: string; displayName: string; publicId: string | null }[] }>();
  for (const client of clients) {
    const roomId = client.data.rtcRoom as string;
    const user = byId.get(client.data.userId as string);
    if (!user) continue;
    const room = rooms.get(roomId) ?? { roomId, mode: String(client.data.rtcMode), participants: [] };
    if (!room.participants.some(item => item.id === user.id)) {
      room.participants.push({ id: user.id, displayName: user.displayName, publicId: user.publicId });
    }
    rooms.set(roomId, room);
  }
  return res.json({ calls: [...rooms.values()] });
}));

app.get('/api/admin/messages', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const period = typeof req.query.period === 'string' ? req.query.period : 'all';
  const now = new Date();
  const start = period === 'today'
    ? new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()))
    : period === 'last7Days' ? new Date(Date.now() - 7 * 24 * 60 * 60 * 1000)
    : period === 'thisMonth' ? new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1))
    : undefined;
  const messages = await prisma.message.findMany({
    where: start ? { createdAt: { gte: start } } : {},
    orderBy: { createdAt: 'desc' }, take: 100,
    select: {
      id: true, type: true, content: true, createdAt: true, deletedAt: true,
      sender: { select: { id: true, publicId: true, displayName: true } },
      conversation: { select: { id: true, title: true, type: true } }
    }
  });
  return res.json({ messages });
}));

app.get('/api/admin/broadcasts', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const period = typeof req.query.period === 'string' ? req.query.period : 'all';
  const now = new Date();
  const start = period === 'today'
    ? new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()))
    : period === 'last7Days' ? new Date(Date.now() - 7 * 24 * 60 * 60 * 1000)
    : period === 'thisMonth' ? new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1))
    : undefined;
  const broadcasts = await prisma.liveBroadcast.findMany({
    where: start ? { startedAt: { gte: start } } : {},
    orderBy: { startedAt: 'desc' }, take: 100,
    include: {
      conversation: { select: { id: true, title: true, type: true } },
      requests: { where: { status: 'APPROVED' }, select: { id: true } }
    }
  });
  const users = await prisma.user.findMany({
    where: { id: { in: [...new Set(broadcasts.map(item => item.startedById))] } },
    select: { id: true, displayName: true, publicId: true }
  });
  const byId = new Map(users.map(user => [user.id, user]));
  return res.json({ broadcasts: broadcasts.map(item => ({
    id: item.id, isActive: item.isActive, startedAt: item.startedAt, endedAt: item.endedAt,
    conversation: item.conversation, startedBy: byId.get(item.startedById) ?? null,
    approvedSpeakers: item.requests.length
  })) });
}));

app.get('/api/admin/overview', authenticate, asyncRoute(async (req, res) => {
  if (req.auth?.role !== 'ADMIN') return res.status(403).json({ error: 'ADMIN_ONLY' });
  const onlineUserIds = new Set([...io.sockets.sockets.values()].map(client => client.data.userId)
    .filter((id): id is string => typeof id === 'string'));
  const activeCallRooms = new Set([...io.sockets.sockets.values()]
    .filter(client => client.data.rtcMode === 'CALL_AUDIO' || client.data.rtcMode === 'CALL_VIDEO')
    .map(client => client.data.rtcRoom).filter((room): room is string => typeof room === 'string'));
  const now = new Date();
  const today = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const week = new Date(today.getTime() - 6 * 24 * 60 * 60 * 1000);
  const month = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
  const [users, activeUsers, groups, messages, broadcasts, activeBroadcasts,
    usersToday, usersThisWeek, usersThisMonth, messagesToday, messagesThisWeek, messagesThisMonth,
    groupsToday, groupsThisWeek, groupsThisMonth, broadcastsToday, broadcastsThisWeek, broadcastsThisMonth] = await Promise.all([
    prisma.user.count(), prisma.user.count({ where: { isActive: true } }),
    prisma.conversation.count({ where: { type: 'GROUP', isActive: true } }), prisma.message.count(),
    prisma.liveBroadcast.count(), prisma.liveBroadcast.count({ where: { isActive: true } }),
    prisma.user.count({ where: { createdAt: { gte: today } } }),
    prisma.user.count({ where: { createdAt: { gte: week } } }),
    prisma.user.count({ where: { createdAt: { gte: month } } }),
    prisma.message.count({ where: { createdAt: { gte: today } } }),
    prisma.message.count({ where: { createdAt: { gte: week } } }),
    prisma.message.count({ where: { createdAt: { gte: month } } }),
    prisma.conversation.count({ where: { type: 'GROUP', createdAt: { gte: today } } }),
    prisma.conversation.count({ where: { type: 'GROUP', createdAt: { gte: week } } }),
    prisma.conversation.count({ where: { type: 'GROUP', createdAt: { gte: month } } }),
    prisma.liveBroadcast.count({ where: { startedAt: { gte: today } } }),
    prisma.liveBroadcast.count({ where: { startedAt: { gte: week } } }),
    prisma.liveBroadcast.count({ where: { startedAt: { gte: month } } })
  ]);
  const onlineUsers = Math.min(activeUsers, onlineUserIds.size);
  return res.json({
    users, activeUsers, onlineUsers, offlineUsers: Math.max(0, activeUsers - onlineUsers),
    groups, messages, broadcasts, activeBroadcasts, activeCalls: activeCallRooms.size,
    periods: {
      today: { newUsers: usersToday, messages: messagesToday, newGroups: groupsToday, broadcasts: broadcastsToday },
      last7Days: { newUsers: usersThisWeek, messages: messagesThisWeek, newGroups: groupsThisWeek, broadcasts: broadcastsThisWeek },
      thisMonth: { newUsers: usersThisMonth, messages: messagesThisMonth, newGroups: groupsThisMonth, broadcasts: broadcastsThisMonth }
    }
  });
}));

app.use((error: unknown, req: Request, res: Response, _next: NextFunction) => {
  // Keep internal error details in server logs only; expose safe metadata to administrators.
  console.error(error);
  recentServerErrors.unshift({
    at: new Date().toISOString(),
    method: req.method,
    path: req.path,
    type: error instanceof Error ? error.name : 'UnknownError'
  });
  if (recentServerErrors.length > 100) recentServerErrors.length = 100;
  return res.status(500).json({ error: 'INTERNAL_SERVER_ERROR' });
});

async function ensureDailyBackup() {
  try {
    const latest = readdirSync(backupDir).filter(name => /^esterahaati-[0-9TZ-]+\.json\.gz$/.test(name))
      .map(name => statSync(path.join(backupDir, name)).mtimeMs).sort((a, b) => b - a)[0] ?? 0;
    if (Date.now() - latest >= 24 * 60 * 60 * 1000) await createDatabaseBackup();
  } catch (error) { console.error('Automatic backup failed:', error); }
}
void ensureDailyBackup();
setInterval(() => { void createDatabaseBackup().catch(error => console.error('Automatic backup failed:', error)); }, 24 * 60 * 60 * 1000).unref();
void runMessageRetentionCleanup();
setInterval(() => { void runMessageRetentionCleanup(); }, 24 * 60 * 60 * 1000).unref();

httpServer.listen(port, () => {
  console.log(`Esterahti API and realtime gateway listening on port ${port}`);
});

process.on('SIGINT', async () => { await new Promise<void>(resolve => httpServer.close(() => resolve())); await prisma.$disconnect(); process.exit(0); });
process.on('SIGTERM', async () => { await new Promise<void>(resolve => httpServer.close(() => resolve())); await prisma.$disconnect(); process.exit(0); });
