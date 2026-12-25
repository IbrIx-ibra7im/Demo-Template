# IBRIX — قالب تطبيق Flutter للأندرويد (قابل للتخصيص الكامل)

تطبيق **Flutter** موجّه لنظام **Android** باللغة **العربية (RTL)** والوضع الفاتح، يعرض موقعك داخل `WebView` مع شاشة افتتاحية بشريط تحميل نظيف، وقائمة جانبية على اليمين، ونظام **إشعارات** و**تحديثات** مرتبط بالكامل بمستودع GitHub واحد.

تم عزل كل إعدادات الهوية والموقع والمستودع والألوان والخط داخل ملف واحد فقط: [`lib/config/app_config.dart`](lib/config/app_config.dart)، لتتمكن من تحويله إلى أي تطبيق آخر بسهولة.

---

## المميزات الرئيسية

- واجهة **عربية فقط (RTL)** بخط **`Tajawal`** مضمّن محلياً داخل التطبيق (يعمل دون إنترنت).
- **وضع فاتح نظيف** وشريط علوي مبسّط (زر القائمة على اليمين + زر الإشعارات على اليسار).
- **شاشة افتتاحية** بدون أيقونة مع شريط تحميل حي يظهر نسبة تحميل البيانات.
- **نظام إشعارات من GitHub** عبر ملف [`notifications.json`](notifications.json) مع شاشة إشعارات متكاملة (تصفية: الكل / غير المقروءة / التحديثات، نافذة تفاصيل، حفظ محلي، وإشعارات نظام على Android).
- **نظام تحديثات تلقائي ويدوي** من **GitHub Releases** مع فحص بصمة **SHA-256**، ودعم استئناف التنزيل، والتحقق من هوية الحزمة ورقم البناء والتوقيع على Android.
- **تنزيل الملفات** (`.apk`, `.pdf`, `.zip`, ...) إلى مجلد `Downloads` عبر Android `DownloadManager`.
- **لوحة إعدادات مركزية** (`AppConfig`) مع مفاتيح تفعيل/تعطيل الميزات (`enableUpdates`, `enableNotifications`, `enableExternalDownloads`).

---

## هيكل المستودع

```text
.
├── .github/workflows/
│   └── release-android.yml        # بناء ونشر إصدار Android و update.json تلقائياً
├── android/                       # مشروع Android الأصلي وقنوات Kotlin
├── assets/
│   ├── fonts/                     # خط Tajawal العربي ورخصة OFL
│   └── images/                    # صورة المصمّم/المطوّر
├── lib/
│   ├── config/
│   │   └── app_config.dart        # الإعدادات المركزية الكاملة للتطبيق (White-Label)
│   ├── screens/
│   │   ├── home_screen.dart       # الشاشة الرئيسية + WebView + القائمة اليمنى
│   │   ├── notifications_screen.dart  # شاشة الإشعارات والتصفية والتفاصيل
│   │   ├── settings_screen.dart   # شاشة الإعدادات
│   │   ├── update_screen.dart     # شاشة التحديث وسجل الإصدارات
│   │   └── information_screen.dart    # حول التطبيق وسياسة الخصوصية
│   ├── services/
│   │   ├── notification_service.dart  # جلب وحفظ وعرض إشعارات GitHub
│   │   ├── update_config.dart     # طبقة توافق تعيد التوجيه إلى AppConfig
│   │   ├── update_service.dart    # فحص وجلب وتحديث التطبيق
│   │   ├── update_file_store_io.dart  # تنزيل الملفات واستئنافها والتحقق منها
│   │   └── update_file_store_stub.dart
│   ├── widgets/
│   │   ├── brand_mark.dart        # الشعار النصي والرمزي
│   │   └── update_dialog.dart     # حوار تنزيل وتثبيت التحديث
│   ├── app.dart                   # الثيم والخط والنصوص العربية
│   └── main.dart                  # نقطة تشغيل التطبيق
├── releases/                      # ملف APK جاهز للتحميل المباشر مع بصمة SHA-256
├── test/
│   └── widget_test.dart           # اختبارات Dart/Flutter
├── tooling/
│   ├── update_manifest.py         # أداة توليد ودمج update.json
│   └── test_update_manifest.py    # اختبارات أداة التحديث
├── notifications.json             # ملف الإشعارات المقروء من GitHub
├── pubspec.yaml
└── README.md
```

> تم إزالة منصات سطح المكتب (`windows/`, `linux/`, `macos/`) ومسار `release-windows.yml` ليظل المستودع نظيفاً ومخصّصاً للأندرويد.

---

## تخصيص التطبيق (تحويله إلى تطبيق آخر)

عدّل ملف [`lib/config/app_config.dart`](lib/config/app_config.dart) فقط لتغيير:

| المجموعة | المتغيرات |
|---|---|
| هوية التطبيق | `appName`, `appTagline`, `aboutDescription`, `privacyDescription`, `loadingMessage` |
| الموقع والمستودع | `websiteUrl`, `rateUrl`, `repositoryUrl`, `githubBranch`, `updateManifestName`, `notificationsFileName`, `userAgent` |
| بيانات المطوّر | `designerName`, `designerRole`, `designerAvatarAsset` |
| الألوان والخط | `fontFamily`, `primaryColor`, `secondaryColor`, `secondaryDarkColor`, `headerGradientMidColor`, `surfaceColor`, `borderColor`, `unreadBadgeColor` |
| مفاتيح الميزات | `enableUpdates`, `enableNotifications`, `enableExternalDownloads` |

### عند إصدار تطبيق مستقل جديد على Android

عدّل بالإضافة إلى `AppConfig`:
1. `applicationId` و `namespace` في `android/app/build.gradle.kts`.
2. اسم التطبيق `android:label` في `android/app/src/main/AndroidManifest.xml`.
3. أيقونة التطبيق في `android/app/src/main/res/drawable/ic_launcher.xml` و `android/app/src/main/res/mipmap-*`.

---

## إرسال الإشعارات من GitHub

عدّل ملف [`notifications.json`](notifications.json) في فرع `main` وأضف عنصراً جديداً بمعرّف `id` مختلف:

```json
{
  "notifications": [
    {
      "id": "notice-2026-12-26",
      "title": "عنوان الإشعار",
      "body": "نص الإشعار الذي سيظهر للمستخدمين.",
      "type": "announcement",
      "url": "https://ibrix-ibra7im.github.io/",
      "createdAt": "2026-12-26T12:00:00Z"
    }
  ]
}
```

- القيم المدعومة لحقل `type`: `info` | `update` | `warning` | `announcement`.
- حقل `url` اختياري ويقبل روابط `https://` فقط.
- يمكنك تقييد ظهور الإشعار بإصدارات محددة عبر `minVersion` و `maxVersion` (اختياريان).

---

## نظام التحديثات عبر GitHub Releases

يعمل مسار [`.github/workflows/release-android.yml`](.github/workflows/release-android.yml) تلقائياً عند دفع وسم بصيغة `vX.Y.Z` (مثل `v1.0.2`)، ويقوم ببناء APK موقّع وتوليد `update.json` يحتوي على `apkUrl` و `sha256` و `versionCode` ورفعهما إلى الإصدار.

### الأسرار المطلوبة في GitHub

من **Settings → Secrets and variables → Actions → New repository secret**:

- `ANDROID_KEYSTORE_BASE64`: محتوى ملف `.jks` محوّل إلى Base64.
- `ANDROID_KEY_ALIAS`: اسم المفتاح (alias).
- `ANDROID_KEY_PASSWORD`: كلمة مرور المفتاح.
- `ANDROID_STORE_PASSWORD`: كلمة مرور الـ keystore.

> **تحذير أمني:** لا ترفع ملف `.jks` أو كلمات المرور إلى المستودع أبداً. تمت إضافتها إلى `.gitignore`.

صيغة حساب `versionCode`: `major × 1,000,000 + minor × 1,000 + patch`.

### نشر إصدار جديد

```powershell
git tag v1.0.2
git push origin v1.0.2
```

---

## المتطلبات والتشغيل المحلي

- **Flutter stable** (متوافق مع Dart `3.11` أو أحدث).
- **Android SDK** وأدوات البناء.
- **Android 7.0 (API 24)** أو أحدث.

```powershell
flutter pub get
flutter analyze
flutter test
python -m unittest discover -s tooling -p "test_*.py"
```

### تحميل ملف APK الجاهز

- **الملف:** [`releases/ibrix-v1.0.0-android.apk`](releases/ibrix-v1.0.0-android.apk) (`48.74 MB`)
- **ملف التحقق:** [`releases/ibrix-v1.0.0-android.apk.sha256`](releases/ibrix-v1.0.0-android.apk.sha256)
- **SHA-256:** `dd714b44ef425ad2d02106460b71e8a82587f23f063ac2a6c891ce80ec410613`

> ملاحظة: هذا الملف مبني بوضع `release` لكنه موقّع بمفتاح التطوير المحلي (debug keystore) حتى يتم إعداد أسرار توقيع Release في GitHub Actions.

### بناء ملف APK يدوياً

```powershell
flutter build apk --release
```

ينتج الملف في: `build/app/outputs/flutter-apk/app-release.apk`.

---

## بيانات التطبيق الحالية

- **الاسم:** `IBRIX`
- **المعرّف (`applicationId`):** `com.ibrix.app`
- **الإصدار الحالي:** `1.0.0+1`
- **المستودع:** `https://github.com/IbrIx-ibra7im/Demo-Template`
- **الموقع:** `https://ibrix-ibra7im.github.io/`
