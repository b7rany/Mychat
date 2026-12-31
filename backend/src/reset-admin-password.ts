import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { randomBytes, randomInt } from 'node:crypto';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function createUnusedPublicId(): Promise<string> {
  for (let attempt = 0; attempt < 100; attempt++) {
    const candidate = String(randomInt(100, 1000));
    const existing = await prisma.user.findUnique({
      where: { publicId: candidate },
      select: { id: true }
    });
    if (!existing) return candidate;
  }
  throw new Error('NO_AVAILABLE_PUBLIC_ID');
}

async function main() {
  const username = process.env.ADMIN_USERNAME ?? 'admin';
  const admin = await prisma.user.findUnique({ where: { username } });
  if (!admin || admin.role !== 'ADMIN') {
    throw new Error('ADMIN_ACCOUNT_NOT_FOUND');
  }

  const publicId = admin.publicId ?? await createUnusedPublicId();
  const newPassword = String(randomInt(1_000_000_000, 10_000_000_000));
  const passwordHash = await bcrypt.hash(newPassword, 12);

  await prisma.user.update({
    where: { id: admin.id },
    data: {
      publicId,
      passwordHash,
      forcePasswordChange: true,
      isActive: true
    }
  });

  console.log('ADMIN_RECOVERY_SUCCESS');
  console.log(`ADMIN_USERNAME=${username}`);
  console.log(`ADMIN_PUBLIC_ID=${publicId}`);
  console.log(`ADMIN_TEMPORARY_PASSWORD=${newPassword}`);
  console.log('Change the temporary password immediately after signing in.');
}

main()
  .catch((error) => {
    console.error(error instanceof Error ? error.message : 'ADMIN_PASSWORD_RESET_FAILED');
    process.exitCode = 1;
  })
  .finally(async () => { await prisma.$disconnect(); });
