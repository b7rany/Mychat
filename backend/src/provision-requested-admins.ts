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
  if (process.env.RUN_REQUESTED_ADMIN_PROVISIONING !== 'true') {
    console.log('Requested administrator provisioning skipped.');
    return;
  }
  const adminPassword = required('REQUESTED_ADMIN_PASSWORD');
  const adminAnswer = required('REQUESTED_ADMIN_SECURITY_ANSWER');
  const userPassword = required('USER_ADMIN_PASSWORD');
  const userAnswer = required('USER_ADMIN_SECURITY_ANSWER');
  validatePassword('REQUESTED_ADMIN_PASSWORD', adminPassword);
  validatePassword('USER_ADMIN_PASSWORD', userPassword);

  const [adminPasswordHash, adminAnswerHash, userPasswordHash, userAnswerHash] = await Promise.all([
    bcrypt.hash(adminPassword, 12),
    bcrypt.hash(adminAnswer.normalize('NFKC').trim().toLocaleLowerCase(), 12),
    bcrypt.hash(userPassword, 12),
    bcrypt.hash(userAnswer.normalize('NFKC').trim().toLocaleLowerCase(), 12)
  ]);

  await prisma.$transaction(async (tx) => {
    // Never take an identifier away from an unrelated account.
    const conflictingAccount = await tx.user.findFirst({
      where: {
        publicId: { in: ['000', '999'] },
        username: { notIn: ['admin', 'user'] }
      },
      select: { publicId: true, username: true }
    });
    if (conflictingAccount) {
      throw new Error(`Cannot provision requested accounts: public ID ${conflictingAccount.publicId} is already assigned to another username.`);
    }

    await tx.user.upsert({
      where: { username: 'admin' },
      update: {
        publicId: '000',
        passwordHash: adminPasswordHash,
        securityQuestion: 'اسم افضل صديق',
        securityAnswerHash: adminAnswerHash,
        role: 'ADMIN',
        forcePasswordChange: false,
        isActive: true
      },
      create: {
        publicId: '000',
        username: 'admin',
        displayName: 'مدير',
        passwordHash: adminPasswordHash,
        securityQuestion: 'اسم افضل صديق',
        securityAnswerHash: adminAnswerHash,
        role: 'ADMIN',
        forcePasswordChange: false,
        isActive: true
      }
    });

    await tx.user.upsert({
      where: { username: 'user' },
      update: {
        publicId: '999',
        displayName: 'user',
        passwordHash: userPasswordHash,
        securityQuestion: 'اسم افضل صديق',
        securityAnswerHash: userAnswerHash,
        role: 'ADMIN',
        forcePasswordChange: false,
        isActive: true
      },
      create: {
        publicId: '999',
        username: 'user',
        displayName: 'user',
        passwordHash: userPasswordHash,
        securityQuestion: 'اسم افضل صديق',
        securityAnswerHash: userAnswerHash,
        role: 'ADMIN',
        forcePasswordChange: false,
        isActive: true
      }
    });
  });

  console.log('Administrator accounts 000 and 999 provisioned as ADMIN with bcrypt-hashed credentials and recovery answers.');
}

main()
  .catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(async () => { await prisma.$disconnect(); });
