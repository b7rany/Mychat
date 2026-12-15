ALTER TABLE "Conversation" ADD COLUMN "memberEventsEnabled" BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE "Conversation" ADD COLUMN "welcomeEnabled" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "Conversation" ADD COLUMN "welcomeText" TEXT NOT NULL DEFAULT 'مرحباً {name}، نورت المجموعة!';
