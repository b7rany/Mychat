# استراحتي — خدمة الخادم الأولية

## المتطلبات
- Node.js 20 أو أحدث
- PostgreSQL 16
- npm

## التشغيل المحلي
1. انسخ `.env.example` إلى `.env` واضبط `DATABASE_URL` و`JWT_SECRET`.
2. شغّل قاعدة البيانات: `docker compose up -d postgres`.
3. من مجلد backend نفّذ: `npm install`.
4. نفّذ: `npm run db:generate`.
5. نفّذ: `npm run db:migrate`.
6. شغّل الخادم: `npm run dev`.

## إنشاء المدير الأول
- عيّن `ADMIN_USERNAME=admin` و`ADMIN_INITIAL_PASSWORD` في بيئة الخادم السرية.
- كلمة المرور المؤقتة المعتمدة للمشروع هي 1986؛ أدخلها في إعداد السر على الخادم فقط عند التهيئة.
- نفّذ `npm run admin:bootstrap` مرة واحدة.
- لا تضع كلمة المرور في Git أو تطبيق الهاتف أو ملفات السجل.
- عند أول تسجيل دخول، يجب أن يغيّر المدير كلمة المرور؛ الخادم يضع `forcePasswordChange=true`.

## المسارات الأولية
- `GET /health`
- `POST /api/auth/register`
- `POST /api/auth/login`
- `POST /api/auth/change-password`
- `GET /api/admin/overview` (للمدير فقط)

## حدود هذه المرحلة
هذه نواة أولية للحسابات وليست خادماً مكتملاً للدردشة. لم تُنفّذ بعد المحادثات الفورية أو المجموعات أو إدارة الجلسات المتقدمة أو استعادة الحساب بسؤال الأمان أو التحقق من البريد/وسيلة بديلة. يجب إكمال مراجعة الأمان والاختبارات قبل نشر الخدمة للعامة.
