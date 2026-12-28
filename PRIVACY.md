# حریم خصوصی

TagNava هیچ حساب کاربری ندارد، هیچ اطلاعاتی جمع‌آوری نمی‌کند و هیچ
ردیاب یا آماری نمی‌فرستد. فایل‌های آهنگ تو روی دستگاه خودت می‌مانند
و هیچ فایلی برای ما یا هیچ سروری فرستاده نمی‌شود.

## چه چیزی از دستگاه بیرون می‌رود؟

فقط برای پیدا کردن اطلاعات هر آهنگ، اسم خواننده و اسم آهنگ (و برای
متن آهنگ، اسم آلبوم و مدتش) به این سرویس‌ها فرستاده می‌شود:

- **iTunes Search API** (اپل) — برای اسم رسمی، آلبوم و کاور
- **MusicBrainz** (MetaBrainz) — برای اسم رسمی و کاور، وقتی iTunes
  جواب قطعی ندهد
- **Cover Art Archive** (Internet Archive) — برای دانلود کاور
- **LRCLIB** — برای متن آهنگ
- **Deezer** — برای پیشنهادهای «حال‌وهوا»: فقط اسم خواننده‌های برترت
  (و اسم آهنگ‌ها برای پیدا کردن مشابه‌ها) فرستاده می‌شود تا
  خواننده‌های مشابه و آهنگ‌های برترشان برگردد. حساب Deezer لازم
  نیست و هیچ فایل آهنگی فرستاده نمی‌شود.

قبل از اولین جستجوی آنلاین، برنامه همین را توضیح می‌دهد و رضایت
می‌گیرد. هر وقت خواستی، از تنظیمات «جستجوی آنلاین» را خاموش کن؛
آن‌وقت هیچ اسمی فرستاده نمی‌شود و فقط تگ فعلی آهنگ تمیز می‌شود.

مثل هر درخواست اینترنتی، این سرویس‌ها آدرس IP و مشخصات برنامه
(User-Agent) دستگاه تو را هم می‌بینند و طبق قوانین خودشان با آن
رفتار می‌کنند. نتیجه‌ی جست‌وجوها برای سرعت بیشتر روی دستگاه خودت کش
می‌شود (`search_cache.json` و برای پیشنهادهای حال‌وهوا
`mood_cache.json` با عمر یک هفته) و جایی فرستاده نمی‌شود. ما هیچ نسخه‌ای
از این داده‌ها نگه نمی‌داریم.

## بررسی به‌روزرسانی

دکمه‌ی «بررسی به‌روزرسانی» از GitHub آخرین نسخه را می‌پرسد؛ GitHub
در این درخواست IP و نسخه‌ی برنامه‌ات را می‌بیند. این بررسی خودکار
انجام نمی‌شود، فقط وقتی خودت دکمه را بزنی.

## پشتیبانی

اگر به `tagnava@muse.ai` ایمیل بزنی، متن ایمیلت برای جواب‌دادن
خوانده و نگه داشته می‌شود. هر وقت خواستی با یک ایمیل بگو تا
پاکش کنیم.

## دسترسی به فایل‌ها

برنامه فقط پوشه‌هایی را می‌خواند و تغییر می‌دهد که خودت انتخاب
می‌کنی. نسخه‌ی اندروید برای همین کار اجازه‌ی «دسترسی به همه‌ی
فایل‌ها» می‌خواهد. قبل از هر تغییری از تگ‌های قبلی در پوشه‌ی
`_musicfixer_backup` داخل همان پوشه بکاپ گرفته می‌شود تا بازگردانی
ممکن باشد.

## حقوق تو

چون داده‌ای از تو نگه نمی‌داریم، چیزی برای دیدن یا پاک‌کردن پیش ما
نیست؛ تنها استثنا ایمیل پشتیبانی است که با درخواستت پاک می‌شود.
برای داده‌هایی که سرویس‌های بالا در لاگ خودشان نگه می‌دارند، باید
به قوانین حریم خصوصی خودشان مراجعه کنی.

---

*Privacy summary: TagNava has no account, no analytics and no
telemetry, and never uploads your music files. To identify a song it
sends the artist and track name (plus album and duration for lyrics)
to the iTunes Search API (Apple), MusicBrainz (MetaBrainz), the Cover
Art Archive (Internet Archive) and LRCLIB. For «حال‌وهوا» (mood)
recommendations, only your top artist names (and track names to find
similar music) may be sent to Deezer, which returns similar artists
and their top tracks; no Deezer account is needed and no music files
are ever sent. These services also see your IP
address and User-Agent as with any web request. The app explains this
and asks for consent before the first online lookup, and online search
can be turned off in Settings (then only existing tags are cleaned
locally). Search results and mood recommendations are cached locally only
(`search_cache.json`, `mood_cache.json` for one week); we retain no
copy.
The update check queries GitHub only when you tap it, revealing your
IP and app version to GitHub. Support mail to tagnava@muse.ai is read
and kept to reply, and deleted on request. The app reads and modifies
only the folders you choose; the Android version requests all-files
access for that purpose, and backups of previous tags are kept in a
`_musicfixer_backup` folder inside each music folder.*
