# IBRIX

تطبيق Flutter يعرض موقع [IBRIX](https://ibrix-ibra7im.github.io/) داخل WebView، مع واجهة إعدادات عربية وإنجليزية، وضع فاتح وداكن، تنقل داخل الموقع، معالجة انقطاع الاتصال، وتنزيل الملفات إلى مجلد Downloads في Android.

## المتطلبات

- Flutter stable وDart المتوافقان مع `pubspec.yaml` (Dart 3.11 أو أحدث).
- Android SDK وأدوات البناء المتوافقة مع إصدار Flutter.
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
