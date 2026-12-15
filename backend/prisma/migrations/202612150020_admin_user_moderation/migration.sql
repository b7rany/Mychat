ALTER TABLE "User" ADD COLUMN "isWriteRestricted" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "User" ADD COLUMN "warningCount" INTEGER NOT NULL DEFAULT 0;
CREATE TABLE "AdminUserAction" (
  "id" TEXT NOT NULL,
  "adminId" TEXT NOT NULL,
  "targetId" TEXT NOT NULL,
  "action" TEXT NOT NULL,
  "note" TEXT NOT NULL DEFAULT '',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "AdminUserAction_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "AdminUserAction_targetId_createdAt_idx" ON "AdminUserAction"("targetId", "createdAt");
CREATE INDEX "AdminUserAction_adminId_createdAt_idx" ON "AdminUserAction"("adminId", "createdAt");
ALTER TABLE "AdminUserAction" ADD CONSTRAINT "AdminUserAction_adminId_fkey" FOREIGN KEY ("adminId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "AdminUserAction" ADD CONSTRAINT "AdminUserAction_targetId_fkey" FOREIGN KEY ("targetId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
