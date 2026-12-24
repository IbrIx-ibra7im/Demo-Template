# IBRIX

تطبيق Flutter يعرض موقع [IBRIX](https://ibrix-ibra7im.github.io/) داخل WebView، مع واجهة إعدادات عربية وإنجليزية، وضع فاتح وداكن، تنقل داخل الموقع، معالجة انقطاع الاتصال، وتنزيل الملفات إلى مجلد Downloads في Android.
تتضمن الشاشة الرئيسية قائمة جانبية تعرض معلومات الموقع واسم المصمم وصورته.

## التحديثات

يتحقق التطبيق من GitHub Releases تلقائياً (مع إمكانية إيقاف ذلك من الإعدادات)،
ويوفر فحصاً يدوياً وسجل الإصدارات. يتطلب التحديث ملف `update.json` كمرفق إصدار
ويتحقق التطبيق من صحة بياناته ورابط GitHub وبصمة SHA-256 قبل تثبيت الملف.
تُحفظ التنزيلات المؤقتة في مجلد النظام المؤقت تحت `updates` ويمكن استكمال
التنزيل الملغى لاحقاً. على Android يفحص التطبيق هوية الحزمة ورقم البناء وشهادة
التوقيع قبل فتح مثبت النظام؛ وعلى Windows يمكن تشغيل مثبت `.exe` بعد التحقق.

تُنشئ ملفات `.github/workflows/release-android.yml` و
`.github/workflows/release-windows.yml` ملفات الإصدارات وبيان التحديث عند دفع
وسم مثل `v1.2.3`. يدمج كل مسار بياناته مع `update.json` الموجود حتى تبقى روابط
Android وWindows معاً في الإصدار نفسه. يلزم إعداد أسرار GitHub التالية لمسار
Android: `ANDROID_KEYSTORE_BASE64` و`ANDROID_KEY_ALIAS` و
`ANDROID_KEY_PASSWORD` و`ANDROID_STORE_PASSWORD`. لا تضع ملف التوقيع أو كلمات
المرور في المستودع.
يُشتق `versionCode` من الوسم كالتالي: `major × 1,000,000 + minor × 1,000 + patch`؛
لذلك يجب أن يكون رقما minor وpatch أقل من 1000.

## المتطلبات

- Flutter stable وDart المتوافقان مع `pubspec.yaml` (Dart 3.11 أو أحدث).
- Android SDK وأدوات البناء المتوافقة مع إصدار Flutter.
- لبناء Windows محلياً: Visual Studio مع workload الخاص بتطوير سطح المكتب باستخدام C++.
- Android 7.0 (API 24) أو أحدث.

## التشغيل

```powershell
cd my_app
flutter pub get
flutter run
```

## بناء Android

```powershell
flutter build apk --release
flutter build appbundle --release
```

توجد الملفات الناتجة في `build\app\outputs\flutter-apk\` و`build\app\outputs\bundle\release\`. يستخدم إعداد Release الحالي مفتاح توقيع Debug للتجربة فقط؛ أنشئ إعداد توقيع Release خاصاً قبل نشر التطبيق.

## التنزيلات والأذونات

تُنزل الملفات إلى مجلد Downloads عبر Android DownloadManager، وتظهر إشعارات النظام عند تقدم التنزيل واكتماله. لا يطلب التطبيق إذن التخزين على Android 10 فأحدث؛ ويطلب `WRITE_EXTERNAL_STORAGE` فقط على Android 7–9. تنزيل APK لا يثبت التطبيق تلقائياً.

## ملاحظات

- `applicationId`: `com.ibrix.app`.
- نسخة التطبيق: `1.0.0+1`.
- زر «تقييم التطبيق» يفتح موقع IBRIX لأن صفحة المتجر غير محددة.
- صفحة سياسة الخصوصية داخل التطبيق تشرح معالجة البيانات بوضوح؛ تنطبق أيضاً سياسة الموقع ومزوّد الاستضافة.
