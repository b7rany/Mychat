ALTER TABLE "Conversation" ADD COLUMN "audioMessagesEnabled" BOOLEAN NOT NULL DEFAULT true;

CREATE TABLE "GlobalFeatureSetting" (
  "id" TEXT NOT NULL DEFAULT 'global',
  "audioMessagesEnabled" BOOLEAN NOT NULL DEFAULT true,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "GlobalFeatureSetting_pkey" PRIMARY KEY ("id")
);
