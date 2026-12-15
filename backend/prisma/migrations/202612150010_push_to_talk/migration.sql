ALTER TABLE "Conversation" ADD COLUMN "pttEnabled" BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE "Conversation" ADD COLUMN "pttMode" TEXT NOT NULL DEFAULT 'SINGLE_SPEAKER';
ALTER TABLE "Conversation" ADD COLUMN "pttDurationSeconds" INTEGER NOT NULL DEFAULT 30;
ALTER TABLE "ConversationMember" ADD COLUMN "canPttDirectly" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "pttEnabled" BOOLEAN NOT NULL DEFAULT true;
CREATE TABLE "PttRequest" (
  "id" TEXT NOT NULL,
  "conversationId" TEXT NOT NULL,
  "userId" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'PENDING',
  "requestedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "decidedAt" TIMESTAMP(3),
  "expiresAt" TIMESTAMP(3),
  "decidedById" TEXT,
  CONSTRAINT "PttRequest_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "PttRequest_conversationId_status_requestedAt_idx" ON "PttRequest"("conversationId", "status", "requestedAt");
CREATE INDEX "PttRequest_userId_status_idx" ON "PttRequest"("userId", "status");
ALTER TABLE "PttRequest" ADD CONSTRAINT "PttRequest_conversationId_fkey" FOREIGN KEY ("conversationId") REFERENCES "Conversation"("id") ON DELETE CASCADE ON UPDATE CASCADE;
