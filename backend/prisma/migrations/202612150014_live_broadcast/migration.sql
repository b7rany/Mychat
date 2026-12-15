ALTER TABLE "Conversation"
  ADD COLUMN "liveBroadcastEnabled" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN "screenSharingEnabled" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN "broadcastAllowRequests" BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE "GlobalFeatureSetting"
  ADD COLUMN "liveBroadcastEnabled" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN "screenSharingEnabled" BOOLEAN NOT NULL DEFAULT true;

CREATE TABLE "LiveBroadcast" (
  "id" TEXT NOT NULL,
  "conversationId" TEXT NOT NULL,
  "startedById" TEXT NOT NULL,
  "isActive" BOOLEAN NOT NULL DEFAULT true,
  "allowRequests" BOOLEAN NOT NULL DEFAULT true,
  "screenSharerId" TEXT,
  "startedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "endedAt" TIMESTAMP(3),
  CONSTRAINT "LiveBroadcast_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "BroadcastSpeakerRequest" (
  "id" TEXT NOT NULL,
  "broadcastId" TEXT NOT NULL,
  "userId" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'PENDING',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "decidedAt" TIMESTAMP(3),
  CONSTRAINT "BroadcastSpeakerRequest_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "LiveBroadcast_conversationId_isActive_startedAt_idx" ON "LiveBroadcast"("conversationId", "isActive", "startedAt");
CREATE UNIQUE INDEX "BroadcastSpeakerRequest_broadcastId_userId_key" ON "BroadcastSpeakerRequest"("broadcastId", "userId");
CREATE INDEX "BroadcastSpeakerRequest_broadcastId_status_createdAt_idx" ON "BroadcastSpeakerRequest"("broadcastId", "status", "createdAt");
ALTER TABLE "LiveBroadcast" ADD CONSTRAINT "LiveBroadcast_conversationId_fkey" FOREIGN KEY ("conversationId") REFERENCES "Conversation"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "BroadcastSpeakerRequest" ADD CONSTRAINT "BroadcastSpeakerRequest_broadcastId_fkey" FOREIGN KEY ("broadcastId") REFERENCES "LiveBroadcast"("id") ON DELETE CASCADE ON UPDATE CASCADE;
