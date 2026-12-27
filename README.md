# TuneTag 🎵

**تگ، کاور و متن آهنگ‌ها را مرتب کن.**

TuneTag کتابخانه‌ی موزیک تو را اسکن می‌کند، اسم رسمی خواننده و آهنگ و
آلبوم را پیدا می‌کند، کاور و متن آهنگ را می‌گذارد، واترمارک سایت‌های
دانلود را از تگ‌ها پاک می‌کند و در صورت خواستن فایل‌ها را به شکل
`Artist - Title` تغییر نام می‌دهد.

![TuneTag](docs/screenshot.png)

## دانلود

آخرین نسخه‌ی آماده‌ی ویندوز و اندروید در صفحه‌ی
[Releases](https://github.com/iGhermezi/tunetag/releases) است.

## قانون اصلی: کمترین خطا

- سرنخ از **تگ موجود** داخل فایل (اولویت اول) و **اسم فایل** (اولویت دوم) ساخته می‌شود.
- جست‌وجو در **iTunes** و بعد **MusicBrainz** انجام می‌شود و **مدت آهنگ داور نهایی است**؛ نتیجه‌ای که مدتش با فایل نخواند قبول نمی‌شود.
- فقط تطابقی «قطعی» است که همه‌ی نشانه‌ها توافق داشته باشند و فقط همان‌ها خودکار انتخاب می‌شوند. بقیه «نامطمئن» می‌مانند و بدون انتخاب تو اعمال نمی‌شوند.
- ریمیکس، میکس و پادکست دست‌نخورده می‌مانند.
- قبل از هر تغییری از تگ‌های قبلی بکاپ گرفته می‌شود و دکمه‌ی «بازگردانی» همه‌چیز را برمی‌گرداند.
- حذف تکراری‌ها اختیاری است؛ بهترین نسخه می‌ماند و بقیه به پوشه‌ی بکاپ منتقل می‌شوند، نه اینکه پاک شوند.

## نسخه‌ها

| پوشه | نسخه | وضعیت |
|---|---|---|
| [`desktop/`](desktop/) | ویندوز (Python + PySide6) | آماده و قابل استفاده |
| [`android/`](android/) | اندروید (Flutter) | در حال توسعه |

### اجرای نسخه‌ی ویندوز

```text
cd desktop
pip install -r requirements.txt
python gui.py
```

ساخت فایل اجرایی تکی (`TuneTag.exe`) و جزئیات کامل در
[`desktop/README.md`](desktop/README.md) آمده است.

### ساخت نسخه‌ی اندروید

```text
cd android
flutter build apk --release
```

جزئیات در [`android/README.md`](android/README.md) آمده است.

## منابع داده

شناسایی آهنگ از [iTunes Search API](https://performance-partners.apple.com/search-api)
و [MusicBrainz](https://musicbrainz.org/) و متن آهنگ از
[LRCLIB](https://lrclib.net/) گرفته می‌شود. TuneTag به هیچ‌کدام از این
سرویس‌ها وابسته یا متعلق نیست.

فونت وزیرمتن با لایسنس SIL OFL 1.1 استفاده شده است
(`desktop/fonts/OFL.txt`).

کاور و متن آهنگ مال صاحب‌های حقشان است؛ TuneTag فقط موقع اجرا و به
درخواست خودت آن‌ها را داخل فایل‌های خودت می‌گذارد و هیچ‌کدام را
میزبان یا پخش نمی‌کند. TuneTag پروژه‌ای مستقل است و به اپل،
MusicBrainz یا LRCLIB وابسته نیست. جزئیات در
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) و
[PRIVACY.md](PRIVACY.md).

## لایسنس

[GNU GPL v3.0](LICENSE) — استفاده، تغییر و حتی فروش آزاد است، ولی
نسخه‌ی تغییریافته‌ای که به بقیه داده شود باید با کد منبع و همین
لایسنس پخش شود.

---

*TuneTag fixes your music library's tags, cover art and lyrics with the
lowest possible error rate: only matches where every signal agrees —
including track duration — are applied automatically. Windows desktop
(Python/PySide6) in `desktop/`, Android (Flutter) in `android/`.*
