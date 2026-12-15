CREATE TYPE "UserRole" AS ENUM ('MEMBER', 'ADMIN');

CREATE TABLE "User" (
    "id" TEXT NOT NULL,
    "publicId" VARCHAR(3),
    "username" TEXT NOT NULL,
    "displayName" TEXT NOT NULL,
    "passwordHash" TEXT NOT NULL,
    "securityQuestion" TEXT,
    "securityAnswerHash" TEXT,
    "role" "UserRole" NOT NULL DEFAULT 'MEMBER',
    "forcePasswordChange" BOOLEAN NOT NULL DEFAULT false,
    "isActive" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "User_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "User_publicId_key" ON "User"("publicId");
CREATE UNIQUE INDEX "User_username_key" ON "User"("username");
CREATE INDEX "User_role_isActive_idx" ON "User"("role", "isActive");
