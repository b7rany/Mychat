ALTER TABLE "ConversationMember" ADD COLUMN "pttMuted" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "ConversationMember" ADD COLUMN "pttBlockedUntil" TIMESTAMP(3);
