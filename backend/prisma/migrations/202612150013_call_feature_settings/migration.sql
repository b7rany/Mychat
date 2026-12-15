ALTER TABLE "GlobalFeatureSetting"
  ADD COLUMN "voiceCallsEnabled" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN "videoCallsEnabled" BOOLEAN NOT NULL DEFAULT true;
