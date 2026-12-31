import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const username = process.env.ADMIN_USERNAME ?? 'admin';
  const existing = await prisma.user.findUnique({ where: { username } });
  if (existing) {
    console.log('Administrator already exists; no changes made.');
    return;
  }

  const initialPassword = process.env.ADMIN_INITIAL_PASSWORD;
  if (!initialPassword || !/^\\d{4,10}$/.test(initialPassword)) {
    throw new Error('Set ADMIN_INITIAL_PASSWORD to 4-10 digits in the server secret environment before bootstrapping.');
  }

  const passwordHash = await bcrypt.hash(initialPassword, 12);
  await prisma.user.create({
    data: {
      username,
      displayName: 'مدير استراحتي',
      passwordHash,
      role: 'ADMIN',
      forcePasswordChange: true,
      isActive: true
    }
  });
  console.log('Initial administrator created. Change the temporary password on first sign-in.');
}

main()
  .catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(async () => { await prisma.$disconnect(); });
