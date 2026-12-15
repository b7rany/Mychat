ALTER TABLE "Message" ADD COLUMN "retentionExempted" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "messageRetentionDays" INTEGER NOT NULL DEFAULT 0;
