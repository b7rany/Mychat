ALTER TABLE "Announcement"
  ADD COLUMN "conversationIds" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  ADD COLUMN "recipientUserIds" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];
CREATE INDEX "Announcement_conversationIds_gin_idx" ON "Announcement" USING GIN ("conversationIds");
CREATE INDEX "Announcement_recipientUserIds_gin_idx" ON "Announcement" USING GIN ("recipientUserIds");
