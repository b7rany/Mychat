import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const username = process.env.ADMIN_USERNAME ?? 'admin';
  const newPassword = process.env.ADMIN_RESET_PASSWORD;
  if (!newPassword || newPassword.length < 12) {
    throw new Error('Set ADMIN_RESET_PASSWORD to a new password of at least 12 characters.');
  }

  const admin = await prisma.user.findUnique({ where: { username } });
  if (!admin || admin.role !== 'ADMIN') {
    throw new Error('ADMIN_ACCOUNT_NOT_FOUND');
  }

  const passwordHash = await bcrypt.hash(newPassword, 12);
  await prisma.user.update({
    where: { id: admin.id },
    data: { passwordHash, forcePasswordChange: true, isActive: true }
  });
  console.log('Administrator password reset successfully. A password change is required at next sign-in.');
}

main()
  .catch((error) => {
    console.error(error instanceof Error ? error.message : 'ADMIN_PASSWORD_RESET_FAILED');
    process.exitCode = 1;
  })
  .finally(async () => { await prisma.$disconnect(); });
