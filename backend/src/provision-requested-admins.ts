import 'dotenv/config';
import bcrypt from 'bcryptjs';
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

function required(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`Set ${name} in the server secret environment before provisioning administrators.`);
  return value;
}

function validatePassword(name: string, value: string): void {
  if (!/^\d{4,10}$/.test(value)) {
    throw new Error(`${name} must contain 4 to 10 digits.`);
  }
}

async function main() {
  const adminPassword = required('REQUESTED_ADMIN_PASSWORD');
  const adminAnswer = required('REQUESTED_ADMIN_SECURITY_ANSWER');
  const managerPassword = required('ARABIC_ADMIN_PASSWORD');
  const managerAnswer = required('ARABIC_ADMIN_SECURITY_ANSWER');
  validatePassword('REQUESTED_ADMIN_PASSWORD', adminPassword);
  validatePassword('ARABIC_ADMIN_PASSWORD', managerPassword);

  const adminPasswordHash = await bcrypt.hash(adminPassword, 12);
  const adminAnswerHash = await bcrypt.hash(adminAnswer.normalize('NFKC').toLocaleLowerCase(), 12);
  const managerPasswordHash = await bcrypt.hash(managerPassword, 12);
  const managerAnswerHash = await bcrypt.hash(managerAnswer.normalize('NFKC').toLocaleLowerCase(), 12);

  await prisma.user.upsert({
    where: { username: 'admin' },
    update: {
      passwordHash: adminPasswordHash,
      securityQuestion: 'ما إجابة السؤال السري؟',
      securityAnswerHash: adminAnswerHash,
      role: 'ADMIN',
      forcePasswordChange: false,
      isActive: true
    },
    create: {
      username: 'admin',
      displayName: 'مدير استراحتي',
      passwordHash: adminPasswordHash,
      securityQuestion: 'ما إجابة السؤال السري؟',
      securityAnswerHash: adminAnswerHash,
      role: 'ADMIN',
      forcePasswordChange: false,
      isActive: true
    }
  });

  await prisma.user.upsert({
    where: { username: 'مدير' },
    update: {
      displayName: 'مدير',
      passwordHash: managerPasswordHash,
      securityQuestion: 'اسم صديق',
      securityAnswerHash: managerAnswerHash,
      role: 'ADMIN',
      forcePasswordChange: false,
      isActive: true
    },
    create: {
      username: 'مدير',
      displayName: 'مدير',
      passwordHash: managerPasswordHash,
      securityQuestion: 'اسم صديق',
      securityAnswerHash: managerAnswerHash,
      role: 'ADMIN',
      forcePasswordChange: false,
      isActive: true
    }
  });

  console.log('Requested administrator accounts provisioned. Passwords and recovery answers are stored as bcrypt hashes.');
}

main()
  .catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(async () => { await prisma.$disconnect(); });
