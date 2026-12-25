# Ashkanplayer (iOS 18+)

یک موزیک‌پلیر شخصی، بدون تبلیغ و بدون نیاز به اشتراک برای آیفون با ظاهر تاریک مشابه Spotify، موتور پخش دو-دک `MPVKit` (`libmpv`)، متن همگام‌سازی‌شده (`LRCLIB`) با ترجمه آفلاین iOS 18، ایمپورت خودکار از Spotify (`Exportify` CSV / JSON / URL عمومی) و مدیریت کامل حافظه و کش.

A personal, ad-free, subscription-free native iOS 18+ music player styled after Spotify, powered by pluggable serverless sources (`Piped`/`Invidious`, `Jamendo FLAC`, `Internet Archive`, optional `SoundCloud`), dual-deck `MPVKit` audio, `LRCLIB` synced lyrics with on-device iOS 18 translation, automated Spotify migration, and a GitHub Actions unsigned `.ipa` pipeline for `PlumeImpactor`.

---

## ساخت `.ipa` از ویندوز (GitHub Actions + PlumeImpactor)

1. این مخزن را روی GitHub Push کنید (شاخه `main`).
2. به تب **Actions** بروید؛ workflow به نام **Build Unsigned iOS IPA** به‌صورت خودکار:
   - تست‌های واحد `SwiftPM` (`swift test`) را اجرا می‌کند.
   - پروژه Xcode را با `XcodeGen` (`project.yml`) می‌سازد.
   - نسخه `Release` بدون امضا را کامپایل و فایل `Ashkanplayer-unsigned.ipa` را در `Artifacts` آپلود می‌کند.
3. فایل **`Ashkanplayer-unsigned-ipa`** را دانلود و unzip کنید تا `Ashkanplayer-unsigned.ipa` آماده باشد.
4. در ویندوز برنامه **PlumeImpactor** را باز کرده، آیفون را متصل کنید و `Ashkanplayer-unsigned.ipa` را با Apple ID خود امضا و نصب کنید (هر ۷ روز یک‌بار با Free Apple ID).

> **نکته سازگاری Free Apple ID:** در `project.yml` به‌صورت پیش‌فرض `ENABLE_CARPLAY = NO` و `ENABLE_LIVE_ACTIVITY = NO` قرار داده شده است تا نصب بدون خطای entitlement در `PlumeImpactor` انجام شود.

## تنظیم نمونه‌های `Piped` / `Invidious`

در اپ به **Home → Settings → Piped / Invidious Instances** بروید:
- می‌توانید آدرس نمونه‌های جدید اضافه یا نمونه‌های از کارافتاده را حذف کنید.
- با دکمه **Test Instance Health** وضعیت و تأخیر هر سرور را بررسی کنید.
- در بخش **Custom Plugin Resolver URL** می‌توانید یک اندپوینت سفارشی اختیاری (`/resolve?title=...&artist=...&quality=...`) ثبت کنید.

## انتقال پلی‌لیست‌ها و Liked Songs از Spotify

در بخش **Your Library → دکمه Import** یا **Settings → Import Spotify Library**:
- **Exportify CSV / JSON:** از داخل اپ (`WKWebView`) یا در صورت استفاده از ورود با **Google / Apple SSO** از طریق Safari و Share Sheet فایل `.csv` / `.json` را مستقیماً به Ashkanplayer بفرستید.
- **Public Playlist URL:** لینک عمومی پلی‌لیست را وارد کنید (سقف ۱۰۰ ترک بدون احراز هویت توسط Spotify؛ برای لیست‌های بزرگ‌تر از Exportify استفاده کنید).
- **Merge غیرمخرب:** در ایمپورت مجدد، آهنگ‌های تکراری رد می‌شوند و ترتیب قبلی حفظ می‌شود.

## اصول قانونی و شفافیت کیفیت

- Ashkanplayer هیچ مکانیزم DRM، محدودیت TOTP اسپاتیفای یا چالش‌های ضدربات YouTube را دور نمی‌زند.
- هیچ استریم Lossy به‌عنوان Lossless نمایش داده یا آپ‌سمپل نمی‌شود؛ بج داخل پخش‌کننده همیشه **کدک و بیت‌ریت واقعی** دریافتی را نمایش می‌دهد (`FLAC 16-bit/44.1kHz`, `OPUS 160kbps`, `AAC 256kbps`).

## ساختار ماژول‌ها

- `Packages/AshkanplayerCore/Sources/AshkanplayerCore`: مدل‌ها، `SwiftData`، `StorageCacheManager`.
- `Packages/AshkanplayerCore/Sources/PluginEngine`: پلاگین‌های `Piped/Invidious`، `Jamendo`، `Internet Archive`، `SoundCloud`، `LRCLIB`، `LRCParser`، `LyricsTranslationService`، `ListenBrainz`، `OnDeviceTasteEngine` و `SmartShuffleEngine`.
- `Packages/AshkanplayerCore/Sources/AudioEngine`: `PlaybackController` دو-دک، `DualDeckTransitionPlanner`، `EqualizerPresets`، `StreamResolverCache`، `AudioSessionCoordinator` و `NowPlayingBridge`.
- `Packages/AshkanplayerCore/Sources/SpotifyImporter`: پارسر RFC-4180 Exportify CSV، `YourLibrary.json`، `Playlist*.json`، URL عمومی، `PlaylistMergeService` و `TrackMatcher`.
- `App/AshkanplayerApp`: رابط کاربری SwiftUI با تم تاریک Spotify و `MPVDeck` متصل به `MPVKit` (`Libmpv`).
