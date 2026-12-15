# تشغيل وبناء استراحتي — دليل موحد

هذا الدليل يجمع أوامر تشغيل الخادم وبناء تطبيق Android. نفّذ الأوامر بالترتيب. لا تضع كلمات المرور أو مفاتيح JWT في ملفات Git أو داخل التطبيق.

## 1) تنزيل المشروع

```bash
git clone https://github.com/b7rany/Mychat.git
cd Mychat
git checkout main
git pull origin main
```

## 2) إعداد الخادم وقاعدة البيانات

المتطلبات: Docker وDocker Compose على خادم Linux متصل بالإنترنت.

```bash
cd backend
cp .env.example .env
```

افتح `.env` وعدّل القيم التالية بنفسك:
- `POSTGRES_PASSWORD`: كلمة مرور قوية وفريدة لقاعدة البيانات.
- `JWT_SECRET`: قيمة عشوائية طويلة لا تقل عن 32 حرفاً.
- `CORS_ORIGIN`: نطاق التطبيق/الواجهة المسموح به؛ لا تترك `*` في الإنتاج.
- `ADMIN_USERNAME` و`ADMIN_INITIAL_PASSWORD`: بيانات المدير الأولية المعتمدة، تحفظ في الخادم فقط.

أضف أيضاً إلى `.env`:
```dotenv
POSTGRES_USER=esterahaati
POSTGRES_DB=esterahaati
POSTGRES_PASSWORD=ضع_كلمة_مرور_قوية_هنا
JWT_SECRET=ضع_قيمة_عشوائية_طويلة_هنا
CORS_ORIGIN=*
ADMIN_USERNAME=admin
ADMIN_INITIAL_PASSWORD=ضع_كلمة_المرور_المؤقتة_المعتمدة_هنا
```

شغّل الخدمات:
```bash
docker compose up -d
docker compose ps
docker compose logs -f backend
```

تحقق من صحة API:
```bash
curl http://127.0.0.1:8080/health
```
يجب أن يرجع JSON بحالة `ok`. قبل إتاحة الخادم للهواتف، اربطه بنطاق HTTPS واضبط جدار الحماية وCORS. لا تعرض منفذ قاعدة البيانات 5432 للإنترنت.

## 3) تهيئة حساب مدير التطبيق

نفّذ داخل مجلد `backend` بعد ضبط متغيرات البيئة في ملف `.env`:
```bash
docker compose exec backend npm run admin:bootstrap
```
استخدم بيانات المدير المؤقتة التي أدخلتها في بيئة الخادم، وغيّر كلمة المرور عند أول دخول إذا طلب التطبيق ذلك. لا ترسل كلمة المرور إلى GitHub ولا تضعها في أوامر محفوظة بسجل الطرفية.

## 4) بناء APK من GitHub Actions

سير العمل موجود في:
`.github/workflows/build-apk.yml`

أي تحديث إلى ملفات Flutter أو الاختبارات أو `pubspec.yaml` أو الخادم أو الوثائق على فرع `main` يشغّل البناء تلقائياً.

1. افتح المستودع: https://github.com/b7rany/Mychat
2. افتح تبويب Actions.
3. اختر Build Esterahti APK.
4. افتح أحدث تشغيل وانتظر حتى يصبح Completed / Success.
5. من صفحة التشغيل افتح Artifacts ونزّل `esterahaati-debug-apk`.
6. فك ضغط الملف وثبّت `app-debug.apk` على هاتف Android.

لا تعتبر APK جاهزاً إذا فشل التشغيل أو لم يظهر Artifact.

## 5) بناء محلي بدلاً من GitHub

المتطلبات: Flutter stable وAndroid SDK وJava 17.

```bash
flutter --version
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

مكان الملف الناتج:
`build/app/outputs/flutter-apk/app-debug.apk`

لربط التطبيق بخادم منشور عبر HTTPS:
```bash
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR_API_DOMAIN
```
استبدل `YOUR_API_DOMAIN` بنطاق API الحقيقي. لا تستخدم عنوان المحاكي `10.0.2.2` عند تثبيت التطبيق على هاتف حقيقي.

## 6) تحديث المشروع

```bash
git add .
git commit -m "Update Esterahti"
git push origin main
```
بعد الدفع، راجع GitHub Actions وتأكد من نجاح فحص Backend وبناء APK.

## تنبيهات قبل الإطلاق

- المستودع يحتوي حالياً على أساس الحسابات والمحادثات والمجموعات والاستطلاعات وتثبيت الرسائل والمرفقات والرسائل الصوتية المسجلة ومغادرة المجموعة؛ لا يعني ذلك أن جميع مواصفات المنتج اكتملت.
- الخادم يجب أن يكون منشوراً على استضافة دائمة مع HTTPS ونسخ احتياطية فعلية قبل استخدام التطبيق بين هواتف مختلفة.
- لا توجد في هذه المرحلة مصادقة إنتاجية مكتملة أو مراجعة أمنية نهائية لكل المسارات. يجب تقوية استعادة الحساب ومنع تعداد المعرفات، وفحص محتوى الملفات المرفوعة، واختبار الصلاحيات والاتصالات بين عدة أجهزة.
- ملف APK الذي ينتجه سير العمل الحالي هو Debug APK للاختبار، وليس إصدار متجر موقّعاً.
