ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "appVersionName" TEXT NOT NULL DEFAULT '0.1.0';
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "appVersionCode" INTEGER NOT NULL DEFAULT 1;
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "appDownloadUrl" TEXT NOT NULL DEFAULT '';
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "appChangelog" TEXT NOT NULL DEFAULT '';
ALTER TABLE "GlobalFeatureSetting" ADD COLUMN "forceUpdate" BOOLEAN NOT NULL DEFAULT false;
