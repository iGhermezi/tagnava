# حریم خصوصی

TuneTag هیچ حساب کاربری ندارد، هیچ اطلاعاتی جمع‌آوری نمی‌کند و هیچ
ردیاب یا آماری نمی‌فرستد. فایل‌های آهنگ تو روی دستگاه خودت می‌مانند
و هیچ فایلی برای ما یا هیچ سروری فرستاده نمی‌شود.

## چه چیزی از دستگاه بیرون می‌رود؟

فقط برای پیدا کردن اطلاعات هر آهنگ، اسم خواننده و اسم آهنگ (و برای
متن آهنگ، اسم آلبوم و مدتش) به این سرویس‌ها فرستاده می‌شود:

- **iTunes Search API** (اپل) — برای اسم رسمی، آلبوم و کاور
- **MusicBrainz** — برای اسم رسمی و کاور، وقتی iTunes جواب قطعی ندهد
- **Cover Art Archive** — برای دانلود کاور
- **LRCLIB** — برای متن آهنگ

مثل هر درخواست اینترنتی، این سرویس‌ها آدرس IP دستگاه تو را هم
می‌بینند و طبق قوانین خودشان با آن رفتار می‌کنند. نتیجه‌ی جست‌وجوها
برای سرعت بیشتر روی دستگاه خودت کش می‌شود (`search_cache.json`) و
جایی فرستاده نمی‌شود.

## دسترسی به فایل‌ها

برنامه فقط پوشه‌ای را می‌خواند و تغییر می‌دهد که خودت انتخاب
می‌کنی. نسخه‌ی اندروید برای همین کار اجازه‌ی «دسترسی به همه‌ی
فایل‌ها» می‌خواهد. قبل از هر تغییری از تگ‌های قبلی در پوشه‌ی
`_musicfixer_backup` داخل همان پوشه بکاپ گرفته می‌شود تا بازگردانی
ممکن باشد.

---

*Privacy summary: TuneTag has no account, no analytics and no
telemetry, and never uploads your music files. To identify a song it
sends the artist and track name (plus album and duration for lyrics)
to the iTunes Search API, MusicBrainz, the Cover Art Archive and
LRCLIB, which also see your IP address as with any web request.
Search results are cached locally only. The app reads and modifies
only the folder you choose; the Android version requests all-files
access for that purpose, and backups of previous tags are kept in a
`_musicfixer_backup` folder inside your music folder.*
