# استراحتي — تشغيل الخادم

## المتطلبات
- Node.js 20 أو أحدث وnpm، أو Docker Compose.
- PostgreSQL 16.
- عنوان HTTPS عام عند النشر.
- أسرار تشغيل قوية تحفظ في مدير أسرار الاستضافة، ولا تضاف إلى Git.

## التشغيل باستخدام Docker Compose
1. انسخ `.env.example` إلى `.env` داخل مجلد backend.
2. عيّن POSTGRES_PASSWORD وJWT_SECRET وADMIN_USERNAME وADMIN_INITIAL_PASSWORD.
3. شغّل: `docker compose up -d postgres backend`.
4. ينفذ الحاوي إنشاء Prisma Client وترحيلات قاعدة البيانات وبناء الخادم عند التشغيل.
5. أنشئ المدير الأول مرة واحدة عبر `docker compose exec backend npm run admin:bootstrap`.
6. غيّر كلمة مرور المدير المؤقتة عند أول دخول. لا توجد كلمة مرور افتراضية مضمّنة في المستودع.

## التشغيل المحلي
1. شغّل PostgreSQL واضبط DATABASE_URL وJWT_SECRET في ملف البيئة.
2. من هذا المجلد نفّذ `npm install`.
3. نفّذ `npm run db:generate` ثم `npm run db:migrate`.
4. نفّذ `npm run admin:bootstrap` بعد ضبط ADMIN_INITIAL_PASSWORD في البيئة.
5. شغّل `npm run dev`.

## إعداد TURN للمكالمات
- يتطلب الاتصال الموثوق عبر شبكات الهاتف TURN server حقيقياً.
- اضبط TURN_URL إلى عنوان coturn العام، مثل `turn:turn.example.com:3478?transport=udp`.
- اضبط TURN_SHARED_SECRET بسلسلة عشوائية قوية لا تقل عن 32 محرفاً، واجعلها مطابقة لخيار coturn `--static-auth-secret`.
- بيانات الدخول التي يصدرها الخادم صالحة لمدة ساعة. شغّل coturn اختيارياً بالأمر `docker compose --profile turn up -d coturn` بعد تعيين TURN_SHARED_SECRET نفسه في ملف البيئة والخادم. افتح منافذ 3478 ونطاق UDP من 49160 إلى 49200 في جدار الحماية.
- إعداد TURN في الملفات لا يعني أن الخدمة قد نُشرت؛ يجب اختبارها من شبكات خارجية متعددة.

## ربط التطبيق بعنوان الخادم
- أضف سر GitHub Actions باسم API_BASE_URL وضع فيه عنوان الخادم المنشور عبر HTTPS من دون شرطة مائلة في النهاية، مثل `https://chat.example.com`.
- لن يبدأ بناء APK إذا كان السر مفقوداً أو لا يستخدم HTTPS؛ يمنع ذلك إنشاء نسخة تبدو جاهزة لكنها تشير إلى عنوان المحاكي `http://10.0.2.2:8080` ولا تتصل بالخادم من الهاتف الحقيقي. أضف عنوان API المنشور أولاً، ثم شغّل سير عمل Build Esterahti APK يدوياً من تبويب Actions.

## إعداد Firebase Cloud Messaging
1. أنشئ مشروع Firebase وأضف تطبيق Android بمعرف التطبيق نفسه الذي يبنيه Flutter.
2. حوّل ملف google-services.json إلى Base64 وأضف الناتج في GitHub Actions Secrets باسم FIREBASE_ANDROID_JSON_BASE64.
3. ضع JSON لحساب خدمة Firebase Admin في FIREBASE_SERVICE_ACCOUNT_JSON على الخادم فقط.
4. أعد بناء APK؛ يضيف سير العمل إعداد Google Services عند وجود السر.
5. يرسل الخادم إشعارات للإعلانات العامة والإعلانات الصوتية وإشارات المجموعات، ويفتح التطبيق الإعلان أو المجموعة المقصودة عند الضغط.
6. دون هذين الإعدادين يظل التطبيق يعمل، لكن إشعارات الهاتف عند إغلاقه لا تُرسل. الإعلانات اللحظية داخل التطبيق تستمر عند اتصال المستخدم.

## النسخ الاحتياطي
- يحفظ الخادم النسخ في BACKUP_DIR. يربط Docker Compose مجلد النسخ بمجلد دائم منفصل.
- احتفظ بنسخة خارجية مشفرة من قاعدة البيانات والمرفقات، واختبر الاستعادة قبل الإنتاج.
- لا تعرض منفذ PostgreSQL للعامة؛ في Compose يكون مربوطاً بـ localhost فقط.

## ملاحظات النشر
- اضبط CORS_ORIGIN على النطاقات المسموح بها بدلاً من wildcard عند استخدام واجهات ويب.
- اضبط INVITE_BASE_URL على نطاق روابط الدعوة المنشور.
- احتفظ بملفات Firebase وJWT وPostgreSQL وTURN خارج المستودع.
- نجاح بناء APK وحده لا يثبت نشر الخادم أو عمل المكالمات أو إشعارات FCM في بيئة حقيقية.
