# IBRIX — تطبيق أندرويد (Flutter)

## نبذة عن البرنامج

**IBRIX** هو تطبيق **Android** مبني باستخدام **Flutter** بواجهة **عربية بالكامل (RTL)** وتصميم فاتح عصري بخط **`Tajawal`** المضمّن محلياً (يعمل دون إنترنت).
يعرض التطبيق موقعك الإلكتروني داخل `WebView` بسرعة فتح عالية وشاشة ترحيب نظيفة بدون أيقونة مع شريط تحميل حي، ويضم نظام **تحديثات إجبارية** ونظام **إشعارات** مرتبطَين مباشرة بمستودع GitHub واحد.

تم تجميع **كل إعدادات الهوية والموقع والمستودع والألوان والخط ومفاتيح الميزات** داخل ملف واحد فقط:
[`lib/config/app_config.dart`](lib/config/app_config.dart) — لتتمكن من تحويل المشروع إلى أي تطبيق آخر بتعديل ملف واحد فقط.

---

## المميزات

- **نسخة Android فقط** خفيفة ومنظمة (تمت إزالة ملفات سطح المكتب `windows/` و`linux/` و`macos/`).
- **واجهة عربية (RTL)** بالوضع الفاتح وخط **`Tajawal`** بأوزان متعددة (`Regular`, `Medium`, `Bold`, `ExtraBold`).
- **سرعة إقلاع عالية:** فتح التطبيق فوراً وتأجيل الفحوصات الخلفية حتى يبدأ عرض الموقع مباشرة.
- **شاشة افتتاحية بشريط تحميل حي** بدون أيقونة مع نسبة تحميل البيانات.
- **شريط علوي مبسّط:** زر القائمة الجانبية على **اليمين** وزر الإشعارات مع عدّاد غير المقروء على **اليسار**.
- **قائمة جانبية يمنى أنيقة:** تعرض الصورة الشخصية وأسفلها شارة **`IBRIX`** مع الأيقونة، وزر **«واتساب»** للتواصل المباشر، وزر **«الإعدادات»**.
- **نظام إشعارات متكامل من GitHub** عبر [`notifications.json`](notifications.json):
  - شاشة إشعارات احترافية مع فلاتر (**الكل** / **غير المقروءة** / **التحديثات**) ونافذة تفاصيل.
  - زر **حذف إشعار مفرد** أو **حذف جميع الإشعارات** مع تأكيد وحفظ دائم (لا تعود بعد التحديث).
  - زر **«تفعيل الإشعارات»** داخل الإعدادات مع طلب إذن الإشعارات تلقائياً على Android.
  - إشعارات نظام أصلية على Android (بدون حزم إضافية) وحفظ محلي للعرض دون إنترنت.
- **نظام تحديثات إجباري من GitHub Releases:**
  - مفعّل عبر `AppConfig.forceAllUpdates = true` ليظهر مباشرة في الشاشة الرئيسية عند توفر أي إصدار أحدث (بدون زر إغلاق أو تأجيل).
  - يدعم التحديث عبر **`update.json`** أو بملف **APK فقط** (مع فحص SHA-256، تطابق `packageName`، تطابق شهادة التوقيع، وأن يكون `versionCode` أحدث).
  - دعم استئناف التنزيل الجزئي وحساب السرعة والوقت المتبقي.
- **تنزيل الملفات** (`.apk`, `.pdf`, `.zip`, ...) من داخل `WebView` إلى مجلد `Downloads` عبر Android `DownloadManager`.

---

## تحميل التطبيق (APK)

- **الإصدار الحالي:** `1.0.1+2`
- **الملف:** [`releases/ibrix-v1.0.1-android.apk`](releases/ibrix-v1.0.1-android.apk) (`48.83 MB`)
- **ملف التحقق:** [`releases/ibrix-v1.0.1-android.apk.sha256`](releases/ibrix-v1.0.1-android.apk.sha256)
- **SHA-256:** `d7e4c3d19cc2d89ba8a1df2e8add6b07939a4ed4f7126526244167afbb1bd97c`

> ملاحظة: هذه النسخة مبنية بوضع `release` وموقّعة بمفتاح التطوير المحلي إلى حين إضافة أسرار توقيع Release في GitHub Actions.

---

## هيكل المشروع

```text
.
├── .github/workflows/
│   └── release-android.yml            # بناء ونشر إصدار Android و update.json
├── android/                           # مشروع Android وقنوات Kotlin
├── assets/
│   ├── fonts/                         # خط Tajawal العربي + رخصة OFL
│   └── images/                        # الأيقونة والصورة الشخصية
├── lib/
│   ├── config/
│   │   └── app_config.dart            # لوحة التحكم المركزية (White-Label)
│   ├── screens/
│   │   ├── home_screen.dart           # الشاشة الرئيسية + WebView + القائمة اليمنى
│   │   ├── notifications_screen.dart  # شاشة الإشعارات والتصفية والحذف والتفاصيل
│   │   ├── settings_screen.dart       # شاشة الإعدادات وتفعيل الإشعارات
│   │   ├── update_screen.dart         # شاشة التحديث وسجل الإصدارات
│   │   └── information_screen.dart    # حول التطبيق وسياسة الخصوصية
│   ├── services/
│   │   ├── notification_service.dart  # جلب وحفظ وحذف وعرض الإشعارات
│   │   ├── update_config.dart         # طبقة توافق تعيد التوجيه إلى AppConfig
│   │   ├── update_service.dart        # فحص وجلب وتحديث التطبيق الإجباري
│   │   ├── update_file_store_io.dart  # تنزيل الملفات واستئنافها والتحقق منها
│   │   └── update_file_store_stub.dart
│   ├── widgets/
│   │   ├── brand_mark.dart
│   │   └── update_dialog.dart         # نافذة التحديث الإجباري والتنزيل والتثبيت
│   ├── app.dart                       # الثيم والخط والنصوص العربية
│   └── main.dart                      # نقطة التشغيل السريع
├── releases/
│   ├── ibrix-v1.0.1-android.apk
│   └── ibrix-v1.0.1-android.apk.sha256
├── test/
│   └── widget_test.dart               # اختبارات Flutter/Dart
├── tooling/
│   ├── update_manifest.py             # توليد ودمج update.json
│   └── test_update_manifest.py
├── notifications.json                 # مصدر الإشعارات على GitHub
├── pubspec.yaml
└── README.md
```

---

## تخصيص التطبيق (تحويله إلى تطبيق آخر)

عدّل [`lib/config/app_config.dart`](lib/config/app_config.dart) فقط لتغيير:

| المجموعة | أبرز الإعدادات |
|---|---|
| الهوية والنصوص | `appName`, `appTagline`, `aboutDescription`, `privacyDescription`, `loadingMessage` |
| الروابط والمستودع | `websiteUrl`, `rateUrl`, `whatsappNumber`, `repositoryUrl`, `githubBranch`, `updateManifestName`, `notificationsFileName` |
| الصور والأيقونة | `brandIconAsset`, `designerAvatarAsset` |
| التصميم والألوان | `fontFamily`, `primaryColor`, `secondaryColor`, `secondaryDarkColor`, `headerGradientMidColor`, `surfaceColor`, `borderColor`, `unreadBadgeColor` |
| مفاتيح الميزات | `enableUpdates`, `forceAllUpdates`, `enableNotifications`, `enableExternalDownloads` |

عند إنشاء تطبيق مستقل جديد على Android عدّل أيضاً:
1. `applicationId` و`namespace` في `android/app/build.gradle.kts`.
2. `android:label` في `android/app/src/main/AndroidManifest.xml`.
3. أيقونة التطبيق في `android/app/src/main/res/`.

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

- أنواع الإشعارات المدعومة: `info` | `update` | `warning` | `announcement`.
- حقل `url` اختياري ويقبل روابط `https://` فقط.
- يدعم الاستهداف حسب الإصدار عبر `minVersion` و`maxVersion`.

---

## نشر تحديث جديد

1. أنشئ **Release** جديداً على GitHub بوسم بصيغة `vX.Y.Z` (أعلى من الإصدار المثبت).
2. ارفع ملف APK مبني بإصدار ورقم بناء أعلى وبنفس مفتاح التوقيع (مع أو بدون `update.json`).
3. لنشر التحديثات تلقائياً عبر [`.github/workflows/release-android.yml`](.github/workflows/release-android.yml)، أضف الأسرار الأربعة التالية في **Settings → Secrets and variables → Actions**:
   - `ANDROID_KEYSTORE_BASE64`
   - `ANDROID_KEY_ALIAS`
   - `ANDROID_KEY_PASSWORD`
   - `ANDROID_STORE_PASSWORD`

صيغة حساب `versionCode`: `major × 1,000,000 + minor × 1,000 + patch`.

---

## أوامر التشغيل والاختبار والبناء

```powershell
flutter pub get
flutter analyze
flutter test
python -m unittest discover -s tooling -p "test_*.py"
flutter build apk --release
```

## معلومات المشروع

- **المعرّف (`applicationId`):** `com.ibrix.app`
- **الإصدار الحالي:** `1.0.1+2`
- **المتطلبات:** Flutter stable (Dart `3.11+`) وAndroid 7.0 (`API 24+`)
- **المستودع:** `https://github.com/IbrIx-ibra7im/Demo-Template`
- **الموقع:** `https://ibrix-ibra7im.github.io`
