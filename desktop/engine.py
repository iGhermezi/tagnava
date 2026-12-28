# TagNava — Copyright (C) 2026 Matin Zahedi
# Licensed under the GNU General Public License v3.0; see LICENSE.
# -*- coding: utf-8 -*-
"""موتور اصلاح تگ موزیک.

قانون اصلی: حدس ممنوع.
- سرنخ از تگ موجود (اولویت اول) و اسم فایل (اولویت دوم) ساخته می‌شود.
- جست‌وجو در iTunes و بعد MusicBrainz انجام می‌شود.
- مدت آهنگ داور نهایی است.
- فقط تطابقی «قطعی» است که همه‌ی نشانه‌ها با هم توافق داشته باشند؛
  بقیه «نامطمئن» می‌مانند و بدون انتخاب کاربر اعمال نمی‌شوند.
"""
import base64
import difflib
import hashlib
import json
import math
import os
import re
import shutil
import socket
import ssl
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

import mutagen
from mutagen.flac import FLAC, Picture
from mutagen.id3 import APIC, ID3, TALB, TCON, TDRC, TIT2, TPE1, TRCK, USLT
from mutagen.mp3 import MP3
from mutagen.mp4 import MP4, MP4Cover

HEADERS = {"User-Agent": "TagNava/1.0 (https://github.com/iGhermezi/tagnava)"}
AUDIO_EXTS = {".mp3", ".m4a", ".flac"}
BACKUP_DIRNAME = "_musicfixer_backup"
CHECKPOINT_DIRNAME = "_tunetag_checkpoint"
CHECKPOINT_EVERY = 30  # هر ۳۰ آهنگ یک چک‌پوینت روی دیسک


class NetworkError(ConnectionError):
    """قطع اینترنت/وی‌پی‌ان وسط گرفتن داده؛ از خطاهای دیگر جداست تا
    رابط همان لحظه گزینه‌ی ادامه از محل قطع‌شدن را نشان دهد."""


def is_network_error(exc):
    """فقط خطای انتقال شبکه (قطع اتصال، تایم‌اوت، DNS)؛ خطای HTTP
    مثل ۴۰۴ یعنی سرور جواب داده و اینترنت قطع نیست."""
    if isinstance(exc, urllib.error.HTTPError):
        return False
    return isinstance(exc, (NetworkError, urllib.error.URLError,
                            ConnectionError, TimeoutError,
                            socket.gaierror, ssl.SSLError))


def _raise_if_network(exc):
    if is_network_error(exc):
        raise NetworkError(str(exc) or "اینترنت قطع شد") from exc

# ---------------------------------------------------------------------------
# تمیزکردن واترمارک سایت‌های دانلود (برگرفته از اسکریپت اثبات‌شده‌ی قبلی)
# ---------------------------------------------------------------------------
SITE_WORDS = [
    "listen2music", "sevilmusic", "gandommusic", "appahang", "takmusics",
    "takmusic", "zardis", "gahmusic", "popmelo", "behmelody", "guitarmusics",
    "guitarmusic", "melodya", "ashenadesignh", "radiojavan", "upmusic",
    "musictaj", "musicmarkazi", "bibakmusic", "cafehmusic", "tabrizmusic",
    "aimusicall", "sultanmusic", "limusic", "darvishmusic", "roadmusic",
    "solahangs", "shirazsong", "cactusmusic", "ahlemusic", "mediahits",
    "resanejavan", "musiclazem", "musicviral", "bartarmusics",
    "mokhtalefmusic", "ahoramusic", "my-ahangha", "music-fa", "musicdel",
    "nicmusic", "pm30music", "musictag", "ir-music", "artmusic",
    "musicbaran", "nakaman", "prymie", "myteh-song", "jenabmusic",
    "delsa music", "mehrabnews", "y2mate", "cactus",
    "لیسن 2 موزیک", "کافه موزیک", "سایت مختلف موزیک", "جناب موزیک", "موزیکدل",
    "نیک موزیک", "ناجی موزیک", "اهورا موزیک", "سایت ناکامان", "موزیک لازم",
    "لیسـن", "موزیک", "بروزيک", "بروزیک",
]
DOMAIN_RE = re.compile(
    r"(https?://\S+|www\.\S+|t\.me/\S+|\S+\.(ir|com|net|in|org|biz|eu|me)\b)",
    re.I)


def unwrap(v):
    if not v:
        return ""
    v = str(v).strip()
    m = re.match(r"^\['(.*)'\]$", v, re.S) or re.match(r'^\["(.*)"\]$', v, re.S)
    if m:
        v = m.group(1)
    return v.strip()


def is_siteish(s):
    low = (s or "").lower()
    return bool(DOMAIN_RE.search(s or "")) or \
        any(w in low for w in SITE_WORDS) or "@" in (s or "")


def clean_text(s, kind="title"):
    s = unwrap(s)
    if not s:
        return ""
    s = re.sub(r"\\+'", "'", s).replace("_", " ")

    def bracket_sub(m):
        inner = m.group(1)
        if is_siteish(inner) or inner.strip().lower() in ("320", "128",
                                                           "single", "flac"):
            return " "
        return m.group(0)

    s = re.sub(r"[\[\(]([^\]\)]*)[\]\)]", bracket_sub, s)
    s = re.sub(r"\{[^}]*\}", " ", s)
    for w in SITE_WORDS:
        s = re.sub(re.escape(w), " ", s, flags=re.I)
    s = DOMAIN_RE.sub(" ", s)
    s = re.sub(r"\.(ir|com|net|in|org|biz|eu)\b", " ", s, flags=re.I)
    for sep in ["~", "|", ".:.:", "•"]:
        if sep in s:
            head, _, tail = s.partition(sep)
            if is_siteish(tail) or not tail.strip():
                s = head
            elif is_siteish(head):
                s = tail
    for w in SITE_WORDS:
        s = re.sub(re.escape(w), " ", s, flags=re.I)
    if kind in ("artist", "genre"):
        s = re.sub(r"\S*music\S*", " ", s, flags=re.I)
    s = re.sub(r"@\S+", " ", s)
    s = re.sub(r"\b(320|128)\b", " ", s)
    if "?" in s:
        s = re.sub(r"[\?\s]*\?[\?\s]*", " ", s)
    s = s.strip(" -–—~|.:♫🎈[]")
    s = re.sub(r"\s+", " ", s).strip()
    if kind == "title":
        s = re.sub(r"^\d{1,3}[\.\- ]+", "", s)
        s = re.sub(r"\s+-\s*$", "", s)
    if kind == "artist":
        s = re.sub(r"^(telegram|rubika)\s*:?\s*", "", s, flags=re.I)
        if s.lower() in ("unknown artist", "unknown", "[unknown artist]",
                         "remix", "lyra"):
            s = ""
    return s.strip(" -–—~|.:♫[]")


def clean_album(s, artist="", title=""):
    a = clean_text(s, "album")
    a = re.sub(r"\(\s*single\s*\)", "", a, flags=re.I)
    a = re.sub(r"\s+single$", "", a, flags=re.I)
    a = re.sub(r"\s*-\s*persian music$", "", a, flags=re.I)
    if "playlist" in a.lower():
        return ""
    a = a.strip(" -–—~|.:")
    if not a or a.lower() in ("single", "xxxxxxx", "album") or \
            re.fullmatch(r"\d{4}", a):
        return ""
    if artist and a.lower() == artist.lower():
        return ""
    if title and a.lower() == title.lower():
        return ""
    if is_siteish(a):
        return ""
    return a


def clean_genre(s):
    g = clean_text(s, "genre")
    if not g or is_siteish(g) or re.fullmatch(r"\d+", g) or \
            g in ("؟", "<unknown>"):
        return ""
    return g


def clean_year(s):
    m = re.search(r"(19[5-9]\d|20[0-2]\d)", unwrap(s))
    return m.group(1) if m else ""


def parse_filename(name):
    stem = re.sub(r"\.(mp3|flac|m4a)$", "", name, flags=re.I)
    stem = stem.replace("_", " ")
    stem = re.sub(r"^\d{1,3}[\.\- ]+", "", stem)
    stem = re.sub(r"[\[\(](320|128|flac)[\]\)]", "", stem, flags=re.I)
    stem = re.sub(r"\s+-\s*320$", "", stem)
    stem = clean_text(stem, "title")
    if " - " in stem:
        a, t = stem.split(" - ", 1)
        if re.fullmatch(r"[\d ]+", a):
            return "", clean_text(t)
        return clean_text(a, "artist"), clean_text(t)
    return "", stem


def identity(filename, tag):
    """سرنخ: تگ موجود اول، اسم فایل دوم."""
    artist = clean_text(tag.get("artist"), "artist")
    title = clean_text(tag.get("title"), "title")
    fa, ft = parse_filename(filename)
    if artist and title.lower().startswith(artist.lower() + " - "):
        title = title[len(artist) + 3:].strip()
    if not artist and " - " in title:
        a, t = title.split(" - ", 1)
        if len(a) <= 30:
            artist, title = clean_text(a, "artist"), clean_text(t)
    if artist and title and artist.lower() == title.lower():
        artist = ""
    if not artist:
        artist = fa
    if not title:
        title = ft
    if artist and title.lower().startswith(artist.lower() + " "):
        title = title[len(artist):].strip(" -")
    return artist, title


# ---------------------------------------------------------------------------
# شباهت اسم‌ها
# ---------------------------------------------------------------------------
def norm(s):
    s = (s or "").lower()
    s = re.sub(r"\(feat\.?[^)]*\)|\(ft\.?[^)]*\)|feat\..*$|ft\..*$", "", s)
    s = re.sub(r"[^\w\s]", " ", s, flags=re.U)
    return re.sub(r"\s+", " ", s).strip()


def sim(a, b):
    a, b = norm(a), norm(b)
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0
    r = difflib.SequenceMatcher(None, a, b).ratio()
    ta, tb = set(a.split()), set(b.split())
    if ta and tb:
        r = max(r, len(ta & tb) / max(len(ta), len(tb)))
        if ta <= tb or tb <= ta:
            r = max(r, 0.9)
    a2 = a.replace("ee", "i").replace("oo", "u").replace("gh", "q") \
          .replace("kh", "x")
    b2 = b.replace("ee", "i").replace("oo", "u").replace("gh", "q") \
          .replace("kh", "x")
    return max(r, difflib.SequenceMatcher(None, a2, b2).ratio())


# ---------------------------------------------------------------------------
# تشخیص ریمیکس / میکس / پادکست (دست‌نخورده می‌مانند)
# ---------------------------------------------------------------------------
MIX_RE = re.compile(
    r"(remix|mashup|podcast|1\s?hour|one hour|dj\s|dj-|non[\s-]?stop|"
    r"megamix|mixtape|ریمیکس|پادکست|میکس|مش‌آپ|مشاپ)",
    re.I)
# نسخه‌های افکتی همان آهنگ‌اند (کند/تند/ریورب): خواننده و اسم معلوم است،
# فقط مدت با نسخه‌ی اصلی فرق دارد. این‌ها ریمیکس نیستند و درست می‌شوند.
EFFECT_RE = re.compile(
    r"(slowed|reverb|sped[\s-]?up|bass[\s-]?boosted|nightcore)", re.I)


def split_effect(title):
    """«Song (Slowed + Reverb)» -> («Song», «Slowed + Reverb»)."""
    m = re.search(r"[\(\[]([^\(\)\[\]]*(?:slowed|reverb|sped[\s-]?up|"
                  r"bass[\s-]?boosted|nightcore)[^\(\)\[\]]*)[\)\]]\s*$",
                  title, re.I)
    if m:
        return title[:m.start()].strip(" -–—"), m.group(1).strip()
    m = re.search(r"\s[-–—]\s*([^-–—]*(?:slowed|reverb|sped[\s-]?up|"
                  r"bass[\s-]?boosted|nightcore)[^-–—]*)$", title, re.I)
    if m:
        return title[:m.start()].strip(), m.group(1).strip()
    return title, ""

VERSION_RE = re.compile(
    r"\b(live|remix|slowed|reverb|karaoke|cover|sped up|bass boosted|"
    r"instrumental|acoustic|piano version|radio edit|extended)\b", re.I)


def is_mix(filename, tag, duration):
    hay = " ".join([filename, unwrap(tag.get("title")),
                    unwrap(tag.get("artist")), unwrap(tag.get("album"))])
    if MIX_RE.search(hay):
        return True
    # فایل خیلی طولانی (کنسرت/دورهمی/میکس) آهنگ تکی نیست
    if duration and duration > 15 * 60:
        return True
    return False


# ---------------------------------------------------------------------------
# خواندن فایل: فرمت واقعی از روی محتوا، تگ‌ها، مدت
# ---------------------------------------------------------------------------
def sniff_format(path):
    try:
        with open(path, "rb") as fh:
            head = fh.read(16)
    except OSError:
        return None
    if head.startswith(b"fLaC"):
        return "flac"
    if len(head) >= 12 and head[4:8] == b"ftyp":
        return "m4a"
    if head.startswith(b"ID3") or \
            (len(head) >= 2 and head[0] == 0xFF and (head[1] & 0xE0) == 0xE0):
        return "mp3"
    return None


def _first(tags, keys):
    if not tags:
        return None
    for k in keys:
        try:
            v = tags.get(k)
        except Exception:
            v = None
        if v:
            if isinstance(v, (list, tuple)):
                v = v[0]
            s = str(getattr(v, "text", v)).strip()
            if s:
                return s
    return None


def read_file_info(path):
    path = Path(path)
    info = {"file": path.name, "path": str(path),
            "ext": path.suffix.lower().lstrip("."),
            "format": sniff_format(path), "duration": 0.0,
            "bitrate": 0, "size": path.stat().st_size if path.exists() else 0,
            "artist": None, "title": None, "album": None, "year": None,
            "genre": None, "track": None,
            "has_cover": False, "has_lyrics": False, "error": ""}
    info["misnamed"] = bool(info["format"]) and info["format"] != info["ext"]
    try:
        audio = mutagen.File(path)
    except Exception as exc:
        info["error"] = str(exc)
        return info
    if audio is None:
        info["error"] = "فرمت شناخته نشد"
        return info
    if getattr(audio, "info", None):
        info["duration"] = round(getattr(audio.info, "length", 0) or 0, 1)
        info["bitrate"] = int(getattr(audio.info, "bitrate", 0) or 0)
    tags = getattr(audio, "tags", None)
    info["title"] = _first(tags, ["TIT2", "title", "\xa9nam"])
    info["artist"] = _first(tags, ["TPE1", "artist", "\xa9ART", "aART"])
    info["album"] = _first(tags, ["TALB", "album", "\xa9alb"])
    info["year"] = _first(tags, ["TDRC", "TYER", "date", "\xa9day"])
    info["genre"] = _first(tags, ["TCON", "genre", "\xa9gen"])
    info["track"] = _first(tags, ["TRCK", "tracknumber", "trkn"])
    if tags:
        try:
            keys = [str(k) for k in tags.keys()]
        except Exception:
            keys = []
        info["has_cover"] = any(k.startswith("APIC") or k == "covr"
                                for k in keys)
        info["has_lyrics"] = any(k.startswith("USLT") or
                                 k in ("lyrics", "\xa9lyr") for k in keys)
    if hasattr(audio, "pictures") and audio.pictures:
        info["has_cover"] = True
    return info


def scan_folder(folder):
    folder = Path(folder)
    rows = []
    for p in sorted(folder.iterdir(), key=lambda x: x.name.lower()):
        if p.is_file() and p.suffix.lower() in AUDIO_EXTS:
            rows.append(read_file_info(p))
    return rows


def _norm_path(p):
    return os.path.normcase(os.path.abspath(str(p)))


def is_in_selected_folders(path, folders):
    """محافظ چندپوشه‌ای: فایل فقط وقتی دست می‌خورد که مستقیم داخل یکی از
    پوشه‌های انتخاب‌شده باشد (نه زیرپوشه، نه بیرون)."""
    parent = _norm_path(Path(path).parent)
    return any(parent == _norm_path(f) for f in folders or [])


def scan_folders(folders):
    rows = []
    for folder in folders or []:
        rows.extend(scan_folder(folder))
    return rows


# ---------------------------------------------------------------------------
# سلیقه‌ی من: فقط تگ فایل‌های پوشه‌های انتخاب‌شده، روی خود دستگاه.
# آینه‌ی منطق اندروید (computeTaste در main.dart).
# ---------------------------------------------------------------------------
def _script_of(text):
    for ch in text or "":
        r = ord(ch)
        if 0x0600 <= r <= 0x06FF:
            return "فارسی/عربی"
        if 0x0400 <= r <= 0x04FF:
            return "روسی"
        if 0x4E00 <= r <= 0x9FFF:
            return "چینی"
        if 0x3040 <= r <= 0x30FF:
            return "ژاپنی"
        if 0xAC00 <= r <= 0xD7AF:
            return "کره‌ای"
        if (0x41 <= r <= 0x5A) or (0x61 <= r <= 0x7A):
            return "انگلیسی/لاتین"
    return ""


def compute_taste(songs):
    """songs: دیکشنری‌های artist/title/genre/year. خروجی مثل اندروید."""
    from collections import Counter

    def top(values, n=8):
        counts = Counter(v.strip() for v in values if v and v.strip())
        return counts.most_common(n)

    def decade(year):
        m = re.search(r"(19|20)\d\d", year or "")
        return str(int(m.group(0)) // 10 * 10) if m else ""

    artists = top([s.get("artist") or "" for s in songs])
    genres = top([g for s in songs
                  for g in re.split(r"[,;/]", s.get("genre") or "")])
    decades = top([decade(s.get("year") or "") for s in songs])
    languages = top([_script_of(f"{s.get('artist') or ''} "
                                f"{s.get('title') or ''}")
                     for s in songs])
    parts = []
    if artists:
        parts.append(f"بیشتر {artists[0][0]} گوش می‌دهی")
    if genres:
        parts.append(f"سبک اصلی‌ات {genres[0][0]} است")
    if decades:
        parts.append(f"و دلت با آهنگ‌های دهه‌ی {decades[0][0]} است")
    return {"total": len(songs), "artists": artists, "genres": genres,
            "decades": decades, "languages": languages,
            "summary": ("، ".join(parts) + ".") if parts else ""}


def read_taste_songs(folders, searcher=None, progress=None):
    """سلیقه از نسخه‌ی اصلاح‌شده‌ی آهنگ‌ها حساب می‌شود، فقط در حافظه:
    هر آهنگ شناسایی می‌شود (آنلاین/کش) و اگر تطابق قطعی یا تمیزکردن
    تگ فعلی بود همان داده می‌آید؛ وگرنه تگ فعلی/اسم فایل. هیچ فایلی
    نوشته یا تغییر نام داده نمی‌شود."""
    infos = scan_folders(folders)
    songs = []
    for i, info in enumerate(infos):
        song = None
        status = "unknown"
        if searcher is not None:
            try:
                row = match_row(info, searcher)
            except Exception:
                row = None
            if row:
                status = row.get("status") or "unknown"
            if row and status in ("certain", "cleaned", "done") \
                    and row.get("proposal"):
                p = row["proposal"]
                song = {k: p.get(k) or ""
                        for k in ("artist", "title", "genre", "year")}
        if song is None:
            artist, title = identity(info["file"], info)
            song = {"artist": artist or unwrap(info.get("artist")) or "",
                    "title": title or unwrap(info.get("title")) or "",
                    "genre": clean_genre(info.get("genre")),
                    "year": clean_year(info.get("year"))}
        # مسیر/متن داخل فایل برای «حال‌وهوا» لازم است (پخش فایل، کاور
        # داخلی، امتیاز متن)؛ compute_taste این کلیدهای اضافه را نادیده
        # می‌گیرد. متن سقف دارد تا کتابخانه‌ی بزرگ حافظه را پر نکند.
        # وضعیت شناسایی برای حال‌وهوا: فقط certain/cleaned/done وارد
        # تحلیل می‌شوند؛ unknown/uncertain/mix-skip کنار می‌روند.
        song["status"] = status
        song["path"] = info.get("path") or ""
        song["format"] = info.get("format") or ""
        song["lyrics"] = ""
        if info.get("has_lyrics"):
            try:
                song["lyrics"] = (_extract_lyrics(
                    info["path"], info.get("format")) or "")[:4000]
            except Exception:
                song["lyrics"] = ""
        songs.append(song)
        if progress:
            progress(i + 1, len(infos))
    if searcher is not None:
        try:
            searcher.save_cache()
        except Exception:
            pass
    return songs


# ---------------------------------------------------------------------------
# حال‌وهوا: امتیاز آهنگ‌های خود کاربر + کشف تازه از Deezer.
# امتیازدهی تابع خالص است (بدون شبکه/فایل) تا تست‌پذیر بماند؛ کشف تازه
# فقط اسم خواننده‌های برتر را به Deezer می‌فرستد، نه فایل و نه حساب.
# ---------------------------------------------------------------------------
MOODS = ("happy", "sad", "love", "calm", "energy", "focus")
MOOD_CHIPS = ("all",) + MOODS
MOOD_LABELS = {"all": "همه", "happy": "شاد", "sad": "غمگین", "love": "عاشقانه",
               "calm": "آرام", "energy": "پرانرژی", "focus": "تمرکز"}

# کلیدواژه‌های سبک (genre) — وزن بیشتر از متن، چون سبک خلاصه‌ی حال است
_MOOD_GENRE_WORDS = {
    "happy": ["dance", "disco", "funk", "reggae", "ska",
              "شاد", "رقصی", "شش و هشت", "بندری"],
    "sad": ["blues", "ballad", "sad", "غمگین", "دلگیر"],
    "love": ["romantic", "r&b", "rnb", "soul", "love", "عاشقانه"],
    "calm": ["ambient", "acoustic", "chill", "lo-fi", "lofi", "jazz",
             "classical", "easy listening", "آرام", "بی‌کلام", "بیکلام"],
    "energy": ["rock", "metal", "punk", "edm", "electronic", "dance",
               "hip-hop", "hip hop", "rap", "techno", "house",
               "پرانرژی", "راک", "متال"],
    "focus": ["instrumental", "ambient", "classical", "lo-fi", "lofi",
              "study", "focus", "piano", "بی‌کلام", "بیکلام", "تمرکز"],
}
# کلیدواژه‌های متن/اسم آهنگ، فارسی + انگلیسی
_MOOD_LYRIC_WORDS = {
    "happy": ["happy", "joy", "dance", "dancing", "smile", "sunshine",
              "party", "celebrate", "laugh", "شاد", "شادی", "خنده",
              "رقص", "برقص", "خوشحال", "لبخند", "جشن", "بهار",
              # عنوان‌های فینگلیش (Deezer اسم فارسی را لاتین می‌نویسد)
              "shad", "shadi", "khandeh", "labkhand", "raqs", "raghs",
              "jashn", "khoshhal", "bahar", "aroosi"],
    "sad": ["sad", "cry", "crying", "tears", "lonely", "alone",
            "goodbye", "broken", "pain", "sorrow", "غم", "غمگین",
            "گریه", "اشک", "تنها", "تنهایی", "دلتنگ", "جدایی",
            "خداحافظ", "درد", "شکسته", "بی‌تو", "رفتی",
            "heartbreak", "gham", "ghamgin", "gerye", "ashk",
            "tanha", "tanhayi", "deltang", "jodayi", "dard",
            "hasrat", "khodahafez", "gerefteh", "soghoot",
            "khasteh", "bikas", "gharib"],
    "love": ["love", "heart", "kiss", "beloved", "darling", "forever",
             "عشق", "عاشق", "عاشقانه", "دلبر", "قلبم", "دوستت دارم",
             "بوسه", "یار", "معشوق", "نگار",
             "eshgh", "ashegh", "asheghaneh", "booseh", "aghoosh",
             "delbar", "mahboob", "negar", "majnoon"],
    "calm": ["calm", "peace", "quiet", "breeze", "moonlight", "dream",
             "آرام", "آرامش", "سکوت", "مهتاب", "نسیم", "خواب", "دریا",
             "aram", "aramesh", "sokoot", "khab", "nasim",
             "mahtab", "darya", "roya"],
    "energy": ["fire", "wild", "run", "running", "power", "energy",
               "tonight", "آتش", "انرژی", "بدو", "قدرت", "هیجان",
               "طوفان", "جنگ", "atash", "parvaz", "ghodrat",
               "hayajan", "zendeh"],
    "focus": ["focus", "study", "concentration", "تمرکز", "مطالعه",
              "tamarkoz"],
}


_MOOD_NORM_TABLE = str.maketrans({
    "ي": "ی", "ك": "ک", "ة": "ه", "ؤ": "و", "إ": "ا", "أ": "ا",
    "‌": " "})  # نیم‌فاصله هم فاصله می‌شود
_MOOD_DIACRITICS_RE = re.compile(r"[ً-ٰٟ]")


def _mood_norm(text):
    """یکدست‌سازی برای مقایسه: حروف عربی/فارسی، نیم‌فاصله، اعراب."""
    s = (text or "").lower().translate(_MOOD_NORM_TABLE)
    return _MOOD_DIACRITICS_RE.sub("", s) if not s.isascii() else s


def _norm_keywords(words):
    """(واژه‌ی یکدست، نوع) — نوع: ۰ توکن لاتین، ۱ عبارت لاتین،
    ۲ زیررشته‌ی فارسی. یک بار در بارگذاری ماژول ساخته می‌شود."""
    out = []
    for word in words:
        w = _mood_norm(word)
        if re.fullmatch(r"[a-z0-9&']+", w):
            out.append((w, 0))
        elif re.fullmatch(r"[a-z0-9&' -]+", w):
            out.append((w, 1))
        else:
            out.append((w, 2))
    return out


_MOOD_GENRE_NORM = {m: _norm_keywords(w)
                    for m, w in _MOOD_GENRE_WORDS.items()}
_MOOD_LYRIC_NORM = {m: _norm_keywords(w)
                    for m, w in _MOOD_LYRIC_WORDS.items()}


_JUNK_TAG_RE = re.compile(
    r"^(unknown( artist| album| title| track)?|various artists?|"
    r"no artist|n/?a|none|null|artist|title|track ?\d*|\d+|"
    r"untitled|new recording|audio|music|song|"
    r"نامشخص|بدون نام|خواننده‌ی نامشخص|نامعلوم)$", re.I)
# وضعیت‌هایی که داده‌ی اصلاح‌شده‌ی قابل اعتماد دارند
MOOD_TRUSTED_STATUSES = ("certain", "cleaned", "done")


def is_junk_tag(value):
    """تگ آشغال: خالی، Unknown Artist، شماره‌ی ترک، اسم سایت دانلود
    و مانند آن‌ها؛ چنین مقداری نه تحلیل می‌شود نه پیشنهاد."""
    text = unwrap(value)
    if not text or not any(ch.isalpha() for ch in text):
        return True
    if _JUNK_TAG_RE.fullmatch(text.strip()):
        return True
    if is_siteish(text):
        return True
    low = _mood_norm(text)
    return any(w in low for w in ("download", "دانلود آهنگ",
                                  "www.", "http", "t.me/"))


def is_usable_song(song):
    """خواننده و اسم واقعی و غیرآشغال دارد؟ (بدون توجه به وضعیت)"""
    return bool(song) and not is_junk_tag(song.get("artist")) \
        and not is_junk_tag(song.get("title")) \
        and norm(song.get("artist")) != norm(song.get("title"))


def mood_analysis_songs(songs):
    """فقط آهنگ‌های اصلاح‌شده‌ی قطعی/تمیز/درست‌شده با تگ سالم وارد
    تحلیل حال‌وهوا می‌شوند؛ unknown/uncertain/remix/mix و تگ آشغال
    حذف‌اند. آهنگ بدون کلید status (داده‌ی دستی/تست) با تگ سالم
    پذیرفته می‌شود؛ مسیرهای واقعی برنامه همیشه status دارند."""
    out = []
    for song in songs or []:
        status = song.get("status")
        if status is not None and status not in MOOD_TRUSTED_STATUSES:
            continue
        if is_usable_song(song):
            out.append(song)
    return out


def _hits_norm(text, norm_words, token_counts=None):
    """برخورد کلیدواژه‌های ازپیش‌یکدست‌شده: لاتین با مرز کلمه
    (love داخل glove حساب نمی‌شود)، فارسی زیررشته‌ای. برای متن
    بلند شمارش توکنی داده می‌شود تا هر واژه کل متن را نگردد."""
    hits = 0
    for w, kind in norm_words:
        if kind == 0 and token_counts is not None:
            hits += token_counts.get(w, 0)
        elif kind == 2:
            hits += text.count(w)
        else:
            hits += len(re.findall(
                r"(?<![a-z0-9])" + re.escape(w) + r"(?![a-z0-9])", text))
    return hits


def _keyword_hits(text, words, token_counts=None):
    return _hits_norm(text, _norm_keywords(words), token_counts)


def mood_scores(genre, lyrics, title):
    """امتیاز هر حال‌وهوا برای یک آهنگ: سبک ×۳، اسم ×۲، متن ×۱
    (هر کلیدواژه‌ی متن حداکثر ۳ بار حساب می‌شود تا تکرار ترجیع‌بند
    امتیاز را باد نکند). خروجی دیکشنری هر شش حال‌وهوا."""
    from collections import Counter
    genre_t = _mood_norm(genre)
    lyrics_t = _mood_norm(lyrics)
    title_t = _mood_norm(title)
    token_counts = Counter(re.findall(r"[a-z0-9&']+", lyrics_t)) \
        if lyrics_t else {}
    scores = {}
    for mood in MOODS:
        score = 3 * _hits_norm(genre_t, _MOOD_GENRE_NORM[mood])
        score += 2 * _hits_norm(title_t, _MOOD_LYRIC_NORM[mood])
        for norm_word in _MOOD_LYRIC_NORM[mood]:
            score += min(_hits_norm(lyrics_t, [norm_word],
                                    token_counts), 3)
        scores[mood] = score
    return scores


def _song_mood_scores(song):
    """امتیازهای آهنگ با کش روی خود دیکشنری؛ تعویض چیپ حال‌وهوا
    روی همان کتابخانه دوباره حساب نمی‌کند."""
    cached = song.get("_mood_scores")
    if cached is None:
        cached = mood_scores(song.get("genre"), song.get("lyrics"),
                             song.get("title"))
        song["_mood_scores"] = cached
    return cached


_MOOD_OPPOSITE = {"happy": "sad", "sad": "happy",
                  "calm": "energy", "energy": "calm"}


def mood_net_score(scores, mood):
    """امتیاز خالص یک حال‌وهوا: امتیاز خودش منهای حالِ مخالفش
    (شاد↔غمگین، آرام↔پرانرژی). آهنگی که نشانه‌ی غمگینش بیشتر از
    شادش است، در لیست شاد نمی‌آید؛ چندحالِ واقعی (عاشقانه+شاد)
    چون مخالف هم نیستند، هر دو می‌مانند."""
    return scores.get(mood, 0) - scores.get(
        _MOOD_OPPOSITE.get(mood, ""), 0)


def _window(items, limit, offset):
    """پنجره‌ی چرخشی لیست کوتاه؛ تازه‌سازی یعنی پنجره‌ی بعدی."""
    if not items:
        return []
    start = (offset or 0) % len(items)
    return [items[(start + i) % len(items)]
            for i in range(min(limit, len(items)))]


# جداکننده‌های همکاری خواننده‌ها: feat/ft/featuring قطعی است؛
# & و ویرگول و x هم در اسم‌های همکاری رایج‌اند.
_COLLAB_SPLIT_RE = re.compile(
    r"\s*(?:,|&)\s*|\s+(?:feat\.?|ft\.?|featuring)\s*|"
    r"\s+(?:with|vs\.?|x|and)\s+", re.I)
_FEAT_SPLIT_RE = re.compile(
    r"\b(?:feat\.?|ft\.?|featuring)\b", re.I)


def _artist_parts(artist):
    """بخش‌های اسم خواننده‌ی همکاری: «A feat. B» و «A & B» هر دو
    به [A, B] می‌شکنند؛ اسم تکی همان یک بخش است."""
    text = re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", artist or "")
    parts = [p.strip(" -–—") for p in _COLLAB_SPLIT_RE.split(text)]
    return [p for p in parts if p and not is_junk_tag(p)]


def _primary_artist_key(artist):
    parts = _artist_parts(artist)
    return _mood_norm(norm(parts[0])) if parts else \
        _mood_norm(norm(artist))


def _seed_search_terms(seed):
    """اسم‌هایی که برای یک خواننده‌ی برتر در Deezer جست‌وجو می‌شود:
    همکاری feat/ft/featuring به خواننده‌هایش می‌شکند (اسم کامل
    همکاری در Deezer معمولاً صفحه ندارد)؛ همکاری با &/ویرگول/x
    هم اسم کامل و هم بخش‌ها را می‌گیرد، چون ممکن است اسم یک گروه
    واقعی باشد (Earth, Wind & Fire)."""
    seed = (seed or "").strip()
    if not seed:
        return []
    parts = _artist_parts(seed)
    if len(parts) < 2:
        return [seed]
    terms = parts if _FEAT_SPLIT_RE.search(seed) else [seed] + parts
    out, seen = [], set()
    for term in terms[:4]:
        key = _mood_norm(norm(term))
        if key and key not in seen:
            seen.add(key)
            out.append(term)
    return out


def _genre_tokens(genre):
    return {_mood_norm(norm(tok)) for tok in
            re.split(r"[,/;|]", genre or "") if norm(tok)}


def rank_mood_songs(songs, mood, limit=20, offset=0):
    """آهنگ‌های خود کاربر برای یک حال‌وهوا، لایه‌ای تا limit پر
    می‌شود: اول قوی‌ها (امتیاز خالص مثبت)، بعد خنثی‌هایی که
    خواننده/سبکشان به قوی‌ها می‌خورد (نزدیکی)، بعد خنثی‌های دیگر
    (خالص صفر و بدون نشانه‌ی قویِ حال مخالف). آهنگ با خالص منفی
    هرگز نمی‌آید. «همه» یعنی همه‌ی آهنگ‌های سالم. تکراریِ
    خواننده+اسم یکی می‌شود؛ offset پنجره‌ی تازه‌سازی است."""
    entries, seen = [], set()
    for song in mood_analysis_songs(songs):
        key = normalize_track_key(song.get("artist"), song.get("title"))
        if key in seen:
            continue
        seen.add(key)
        scores = _song_mood_scores(song)
        entries.append((song, scores))
    if mood == "all":
        ranked = [{**song, "mood_score": sum(scores.values())}
                  for song, scores in entries]
        ranked.sort(key=lambda s: (-s["mood_score"],
                                   (s.get("artist") or "").lower(),
                                   (s.get("title") or "").lower()))
        return _window(ranked, limit, offset)
    opposite = _MOOD_OPPOSITE.get(mood, "")
    strong, neutral = [], []
    strong_artists, strong_genres = set(), set()
    artist_counts = {}
    for song, scores in entries:
        artist_key = _primary_artist_key(song.get("artist"))
        artist_counts[artist_key] = artist_counts.get(artist_key, 0) + 1
        net = mood_net_score(scores, mood)
        if net > 0:
            strong.append((song, scores, net))
            strong_artists.add(artist_key)
            strong_genres |= _genre_tokens(song.get("genre"))
        elif net == 0 and scores.get(opposite, 0) < 2:
            # خنثیِ قابل پرکردن؛ نشانه‌ی قوی مخالف (≥۲، یعنی دست‌کم
            # یک کلیدواژه‌ی اسم/سبک مخالف) حتی با خالص صفر حذف است
            neutral.append((song, scores, net))
    strong.sort(key=lambda e: (-e[2], -e[1].get(mood, 0),
                               (e[0].get("artist") or "").lower(),
                               (e[0].get("title") or "").lower()))

    def affinity(entry):
        song, scores, _net = entry
        score = 0
        if _primary_artist_key(song.get("artist")) in strong_artists:
            score += 3
        if _genre_tokens(song.get("genre")) & strong_genres:
            score += 2
        if scores.get(mood, 0) > 0:
            score += 1
        return score

    neutral.sort(key=lambda e: (
        -affinity(e),
        -artist_counts.get(_primary_artist_key(e[0].get("artist")), 0),
        (e[0].get("artist") or "").lower(),
        (e[0].get("title") or "").lower()))
    ranked = [{**song, "mood_score": net}
              for song, _scores, net in strong + neutral]
    return _window(ranked, limit, offset)


def top_mood_artists(songs, mood, limit=3):
    """خواننده‌های برتر این حال‌وهوا تا limit پر می‌شوند: اول
    آن‌هایی که آهنگ هم‌حال دارند (وزن امتیاز خالص)، بعد
    پرتکرارترین خواننده‌های باقی‌مانده. شکل‌های مختلف یک اسم
    (Ebi / EBI feat. X) یک خواننده حساب می‌شوند. فقط همین اسم‌ها
    برای کشف تازه به Deezer می‌روند."""
    groups = {}
    for index, song in enumerate(mood_analysis_songs(songs)):
        artist = (song.get("artist") or "").strip()
        if not artist:
            continue
        key = _primary_artist_key(artist)
        group = groups.setdefault(key, {
            "names": {}, "count": 0, "weighted": 0, "first": index})
        group["names"][artist] = group["names"].get(artist, 0) + 1
        group["count"] += 1
        if mood != "all":
            group["weighted"] += max(
                mood_net_score(_song_mood_scores(song), mood), 0)
    ordered = sorted(
        groups.values(),
        key=lambda g: (-(g["weighted"] if mood != "all"
                         else g["count"]),
                       -g["count"], g["first"]))
    # لایه‌ی اول هم‌حال‌ها، لایه‌ی دوم پرتکرارها؛ «همه» فقط فراوانی
    if mood == "all":
        chosen = ordered[:limit]
    else:
        chosen = ([g for g in ordered if g["weighted"] > 0]
                  + [g for g in ordered if g["weighted"] == 0])[:limit]
    return [max(g["names"].items(), key=lambda kv: kv[1])[0]
            for g in chosen]


# پسوندهای نسخه‌ی آهنگ؛ فقط در پرانتز/بعد از خط تیره/انتهای اسم
# حذف می‌شوند تا «Live Forever» اسمش را از دست ندهد.
_MOOD_VERSION_WORDS = (
    r"live|remix|remaster(?:ed)?|acoustic|instrumental|karaoke|"
    r"cover|radio edit|extended(?: mix)?|sped[ -]?up|slowed|reverb|"
    r"bass[ -]?boosted|nightcore|piano version|version|edit|mix|"
    r"single|album version|original(?: mix)?|demo|bonus track|"
    r"explicit|clean")
_MOOD_VERSION_RE = re.compile(
    r"\b(?:" + _MOOD_VERSION_WORDS + r")\b", re.I)
_MOOD_TITLE_SUFFIX_RE = re.compile(
    r"[\s\-–—]+(?:" + _MOOD_VERSION_WORDS + r")"
    r"(?:\s+\d{4})?\s*$", re.I)


def _normalized_title_key(title):
    """اسم یکدست آهنگ: feat/ft/featuring و پسوند نسخه (Live/Remix/
    Remaster/...) حذف، نشانه‌گذاری و حروف عربی-فارسی یکدست.
    پرانتزِ غیرنسخه‌ای (زیرعنوان واقعی) نگه داشته می‌شود."""
    text = split_effect(title or "")[0]
    text = re.sub(r"^\s*\d{1,3}\s*[\.\)\-]\s*", " ", text)

    def bracket_sub(inner):
        if _FEAT_SPLIT_RE.search(inner) or \
                _MOOD_VERSION_RE.search(inner) or \
                re.fullmatch(r"[\d\s]+", inner):
            return " "
        return f" {inner} "

    text = re.sub(r"\(([^)]*)\)|\[([^\]]*)\]",
                  lambda m: bracket_sub(m.group(1) or m.group(2) or ""),
                  text)
    # feat/ft/featuring تا انتهای اسم، با یا بدون خط تیره/نقطه
    text = re.sub(r"[\s\-–—]*\b(?:feat\.?|ft\.?|featuring)\b.*$",
                  " ", text, flags=re.I)
    # «Song - Live» / «Song - 2011 Remaster»: پسوند خط‌تیره‌ای نسخه
    for _ in range(3):
        head, sep, tail = text.rpartition(" - ")
        if not sep:
            head, sep, tail = text.rpartition(" – ")
        if sep and (_MOOD_VERSION_RE.search(tail)
                    or re.fullmatch(r"\d{4}", tail.strip())):
            text = head
            continue
        stripped = _MOOD_TITLE_SUFFIX_RE.sub("", text)
        if stripped == text or not norm(stripped):
            break
        text = stripped
    key = _mood_norm(norm(text))
    return key or _mood_norm(norm(title))


def normalize_track_key(artist, title):
    """کلید یکدست «خواننده‌ی اصلی + اسم» برای تشخیص آهنگ داشته:
    همکاری (feat/&/ویرگول/x)، پسوند نسخه، نشانه‌گذاری و حروف
    عربی-فارسی حذف می‌شوند."""
    return (_primary_artist_key(artist), _normalized_title_key(title))


def owned_track_keys(songs):
    return {normalize_track_key(s.get("artist"), s.get("title"))
            for s in songs or [] if is_usable_song(s)}


def _owned_index(songs):
    """نمایه‌ی آهنگ‌های داشته برای حذف سریع از کشف‌ها: کلید
    خواننده+اسم، اسم تنها، و فهرست برای شباهت املایی."""
    keys, titles, entries = set(), set(), []
    by_artist, by_title_token = {}, {}
    for song in songs or []:
        if not is_usable_song(song):
            continue
        key = normalize_track_key(song.get("artist"), song.get("title"))
        keys.add(key)
        if key[1]:
            titles.add(key[1])
        parts = {_mood_norm(norm(p))
                 for p in _artist_parts(song.get("artist"))}
        index = len(entries)
        entries.append((parts or {key[0]}, key[1]))
        for part in parts or {key[0]}:
            by_artist.setdefault(part, []).append(index)
        for token in set(key[1].split()):
            by_title_token.setdefault(token, []).append(index)
    return {"keys": keys, "titles": titles, "entries": entries,
            "by_artist": by_artist, "by_title_token": by_title_token}


def _is_owned(track, index, key=None):
    if key is None:
        key = normalize_track_key(track.get("artist"),
                                  track.get("title"))
    # داشته‌ی قطعی: همان خواننده+اسم، یا همان اسم با هر خواننده‌ای
    # (نسخه‌ی خواننده‌ی دیگر/همکاری همان آهنگ حساب می‌شود)
    if key in index["keys"] or (key[1] and key[1] in index["titles"]):
        return True
    parts = {_mood_norm(norm(p))
             for p in _artist_parts(track.get("artist"))} or {key[0]}
    # شباهت املایی فقط روی نامزدهای هم‌خواننده یا هم‌واژه‌ی اسم؛
    # استخر بزرگ کشف × کل کتابخانه نباید مقایسه‌ی دوبه‌دو شود
    candidate_indexes = set()
    for part in parts:
        candidate_indexes.update(index["by_artist"].get(part, ()))
    for token in set(key[1].split()):
        candidate_indexes.update(
            index["by_title_token"].get(token, ()))
    for entry_index in candidate_indexes:
        owned_parts, owned_title = index["entries"][entry_index]
        # هرس طول: شباهت ≥۰٫۹۲ با طول خیلی متفاوت ممکن نیست
        if min(len(key[1]), len(owned_title)) < \
                0.7 * max(len(key[1]), len(owned_title), 1):
            continue
        if sim(key[1], owned_title) >= 0.92 and any(
                sim(part, owned_part) >= 0.9
                for part in parts for owned_part in owned_parts):
            return True
    return False


def filter_unowned(tracks, songs):
    """آهنگ‌های Deezer که کاربر از قبل دارد حذف می‌شوند: کلید
    یکدست‌شده‌ی خواننده+اسم، همان اسم یکدست با هر خواننده‌ای
    (شامل شکل‌های feat/همکاری و پسوند نسخه)، یا شباهت بالا
    (خواننده ≥۰٫۹ و اسم ≥۰٫۹۲) برای تفاوت املایی جزئی. ورودی
    آشغال (خواننده/اسم خالی یا placeholder) هم دور ریخته می‌شود."""
    index = _owned_index(songs)
    return [track for track in tracks or []
            if is_usable_song(track) and not _is_owned(track, index)]


# --- Deezer (بدون کلید): پارس پاسخ‌ها تابع خالص، شبکه جدا و کش‌دار ---
DEEZER_API = "https://api.deezer.com"


def spotify_search_url(query):
    """لینک جستجوی اسپاتیفای؛ برنامه‌اش را باز می‌کند وگرنه مرورگر."""
    query = " ".join(str(query or "").split())
    return "https://open.spotify.com/search/" + urllib.parse.quote(query)
MOOD_CACHE_TTL = 7 * 24 * 3600  # کش کشف تازه: یک هفته


def _deezer_items(data):
    """لیست data پاسخ Deezer؛ هر شکل خراب دیگری یعنی خالی."""
    items = (data or {}).get("data") if isinstance(data, dict) else None
    return [i for i in items if isinstance(i, dict)] \
        if isinstance(items, list) else []


def _deezer_picture(item):
    """عکس پروفایل خواننده از فیلدهای picture* پاسخ Deezer؛ فقط
    لینک امن CDN خودش، وگرنه خالی (کاشی حرف اول می‌آید)."""
    if not isinstance(item, dict):
        return ""
    for key in ("picture_medium", "picture_big", "picture",
                "picture_xl", "picture_small"):
        url = item.get(key) or ""
        if isinstance(url, str) and url.startswith("https://") \
                and "dzcdn.net" in url:
            return url
    return ""


def parse_deezer_artist_search(data, query=""):
    """پاسخ /search/artist -> {'id','name','picture'} یا None. ورودی آشغال رد
    می‌شود و اگر اسم جست‌وجو معلوم باشد، نتیجه‌ی نامرتبط (شباهت
    کمتر از ۰٫۵۵) پذیرفته نمی‌شود تا خواننده‌ی اشتباه پیشنهاد ندهد."""
    best, best_sim = None, 0.0
    for item in _deezer_items(data):
        name = (item.get("name") or "").strip()
        if not item.get("id") or is_junk_tag(name):
            continue
        score = sim(name, query) if query else 1.0
        if score > best_sim:
            best, best_sim = {"id": item["id"], "name": name,
                          "picture": _deezer_picture(item)}, score
    if best is None or (query and best_sim < 0.55):
        return None
    return best


def parse_deezer_related(data):
    """پاسخ /artist/<id>/related -> [{'id','name','picture'}] بدون آشغال و
    بدون تکراری (یکدست‌شده)."""
    out, seen = [], set()
    for item in _deezer_items(data):
        name = (item.get("name") or "").strip()
        key = _mood_norm(norm(name))
        if not item.get("id") or is_junk_tag(name) or key in seen:
            continue
        seen.add(key)
        out.append({"id": item["id"], "name": name,
                    "picture": _deezer_picture(item)})
    return out


def parse_deezer_top(data):
    """پاسخ /artist/<id>/top -> [{'title','artist','cover','link',
    'rank','genre','artist_picture'}] rank محبوبیت Deezer است (برای لایه‌ی ضعیف
    کشف) و genre اگر در پاسخ باشد نگه داشته می‌شود. ورودی
    آشغال/placeholder و تکراری حذف می‌شود؛ لینک غیر Deezer یعنی
    ورودی جعلی و دور ریخته می‌شود، کاور مشکوک فقط پاک می‌شود."""
    out, seen = [], set()
    for item in _deezer_items(data):
        title = (item.get("title") or "").strip()
        artist = ((item.get("artist") if isinstance(
            item.get("artist"), dict) else {}).get("name")
                  or "").strip()
        if not is_usable_song({"artist": artist, "title": title}):
            continue
        link = item.get("link") or ""
        if link and not re.match(r"https?://(www\.)?deezer\.com/",
                                 link):
            continue
        key = normalize_track_key(artist, title)
        if key in seen:
            continue
        seen.add(key)
        cover = (item.get("album") if isinstance(
            item.get("album"), dict) else {}).get(
                "cover_medium") or ""
        if cover and "dzcdn.net" not in cover:
            cover = ""
        rank = item.get("rank")
        genre = item.get("genre")
        out.append({"title": title, "artist": artist,
                    "cover": cover, "link": link,
                    "artist_picture": _deezer_picture(
                        item.get("artist")),
                    "rank": int(rank) if isinstance(
                        rank, (int, float)) and rank > 0 else 0,
                    "genre": genre.strip() if isinstance(
                        genre, str) else ""})
    return out


def _load_mood_cache(cache_file):
    try:
        data = json.loads(Path(cache_file).read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_mood_cache(cache_file, cache):
    # نوشتن اتمیک: دو نخ هم‌زمان کش را نصفه خراب نمی‌کنند
    try:
        path = Path(cache_file)
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
        tmp.write_text(json.dumps(cache, ensure_ascii=False),
                       encoding="utf-8")
        os.replace(tmp, path)
    except Exception:
        pass  # کش نباید خود پیشنهاد را بشکند


def _deezer_fetch_one(url, fetcher):
    if fetcher is not None:
        return fetcher(url)
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=5) as resp:
        return json.loads(resp.read().decode("utf-8", "replace"))


def _deezer_get_many(urls, cache_file=None, online=True, now=None,
                     fetcher=None):
    """چند URL Deezer موازی (ThreadPool، تایم‌اوت ۵ ثانیه) با یک
    بار خواندن/نوشتن کش. کش تازه (TTL هفت‌روزه) شبکه را رد می‌کند؛
    خطای شبکه با کش کهنه همان کهنه را می‌دهد، بدون کش {}."""
    from concurrent.futures import ThreadPoolExecutor
    now = time.time() if now is None else now
    urls = list(dict.fromkeys(urls))  # حذف تکراری با حفظ ترتیب
    cache = _load_mood_cache(cache_file) if cache_file else {}
    out, misses = {}, []
    for url in urls:
        entry = cache.get(url) or {}
        if entry.get("data") is not None and \
                now - (entry.get("ts") or 0) < MOOD_CACHE_TTL:
            out[url] = entry["data"]
        elif not online and fetcher is None:
            out[url] = entry.get("data") or {}
        else:
            misses.append(url)
    if misses:
        def fetch(url):
            try:
                data = _deezer_fetch_one(url, fetcher)
            except Exception:
                data = None
            return url, data
        with ThreadPoolExecutor(max_workers=min(8, len(misses))) as pool:
            for url, data in pool.map(fetch, misses):
                if isinstance(data, dict) and "error" not in data:
                    out[url] = data
                    if cache_file:
                        cache[url] = {"ts": now, "data": data}
                else:  # خطا: کش کهنه اگر هست، وگرنه خالی
                    out[url] = (cache.get(url) or {}).get("data") or {}
        if cache_file:
            _save_mood_cache(cache_file, cache)
    return out


def deezer_get_json(url, cache_file=None, online=True, now=None,
                    fetcher=None):
    """یک JSON از Deezer با کش محلی و TTL هفت‌روزه. fetcher برای
    تست تزریق می‌شود (بدون شبکه)."""
    return _deezer_get_many([url], cache_file, online=online, now=now,
                            fetcher=fetcher).get(url) or {}


def _recommendation_cache_key(mood, seed_artists):
    seeds = "|".join(_mood_norm(norm(a)) for a in seed_artists or [])
    digest = hashlib.sha1(seeds.encode("utf-8")).hexdigest()[:16]
    # v5: related_artists لینک صفحه‌ی Deezer دارد؛ کش‌های قبلی
    # دیگر خوانده نمی‌شوند.
    return f"rec:v5:{mood}:{digest}"


def _library_artist_affinity(songs, mood):
    """نزدیکی هر خواننده‌ی کتابخانه به این حال‌وهوا از آهنگ‌های
    خودش: بهترین امتیاز خالص و بهترین امتیاز سبک. برای لایه‌ی
    متوسط کشف (سبک/نزدیکی خواننده‌ی بذر) استفاده می‌شود؛ هر بخش
    همکاری هم ورودی خودش را می‌گیرد."""
    affinity = {}
    for song in mood_analysis_songs(songs):
        scores = _song_mood_scores(song)
        genre_scores = mood_scores(song.get("genre"), "", "")
        if mood == "all":
            net = sum(scores.values())
            genre_net = max(genre_scores.values(), default=0)
        else:
            net = mood_net_score(scores, mood)
            genre_net = mood_net_score(genre_scores, mood)
        for part in _artist_parts(song.get("artist")):
            entry = affinity.setdefault(
                _mood_norm(norm(part)),
                {"net_max": 0, "net_sum": 0, "genre_net_max": 0,
                 "count": 0})
            entry["net_max"] = max(entry["net_max"], net)
            entry["net_sum"] += max(net, 0)
            entry["genre_net_max"] = max(entry["genre_net_max"],
                                         genre_net)
            entry["count"] += 1
    return affinity


def _affinity_for(names, affinity):
    """بهترین نزدیکی میان اسم‌ها/بخش‌های همکاری آن‌ها."""
    best = {"net_max": 0, "net_sum": 0, "genre_net_max": 0}
    for name in names or []:
        for part in _artist_parts(name):
            entry = affinity.get(_mood_norm(norm(part)))
            if entry:
                best["net_max"] = max(best["net_max"],
                                      entry["net_max"])
                best["net_sum"] = max(best["net_sum"],
                                      entry["net_sum"])
                best["genre_net_max"] = max(best["genre_net_max"],
                                            entry["genre_net_max"])
    return best


def _discovery_signal(track, mood):
    """نشانه‌ی اسم و سبک یک کشف: (خالص اسم، خالص سبک). اسم با
    کلیدواژه‌های متن (×۲) و سبک با کلیدواژه‌های سبک (×۳)؛
    «همه» بهترین حال‌وهوا را می‌گیرد."""
    if mood == "all":
        title_scores = mood_scores("", "", track.get("title"))
        genre_scores = mood_scores(track.get("genre"), "", "")
        return (max((mood_net_score(title_scores, m) for m in MOODS),
                    default=0),
                max((mood_net_score(genre_scores, m) for m in MOODS),
                    default=0))
    opposite = _MOOD_OPPOSITE.get(mood, "")
    title_t = _mood_norm(track.get("title"))
    genre_t = _mood_norm(track.get("genre"))
    title_net = 2 * (_hits_norm(title_t, _MOOD_LYRIC_NORM[mood])
                     - (_hits_norm(title_t, _MOOD_LYRIC_NORM[opposite])
                        if opposite else 0))
    genre_net = 3 * (_hits_norm(genre_t, _MOOD_GENRE_NORM[mood])
                     - (_hits_norm(genre_t, _MOOD_GENRE_NORM[opposite])
                        if opposite else 0))
    return title_net, genre_net


def _score_discovery(track, mood, related, position, affinity):
    """لایه و امتیاز یک کشف، یا None برای مخالفِ روشن:
    قوی = کلیدواژه‌ی اسم هم‌حال؛ متوسط = سبک هم‌حال یا نزدیکی
    سبک/حال خواننده‌ی بذر یا خود خواننده؛ ضعیف = آهنگ برتر
    خواننده‌ی مشابه بدون نشانه‌ی مخالف (محبوبیت/رتبه/نزدیکی بذر
    مرتبش می‌کند). ضعیف فقط پرکننده‌ی آخر لیست است."""
    title_net, genre_net = _discovery_signal(track, mood)
    if mood != "all" and (title_net <= -2
                          or (title_net <= 0 and genre_net <= -3)):
        return None  # مخالف روشن: اسم غمگین در لیست شاد نمی‌آید
    seed_aff = related.get("_seed_affinity") or _affinity_for(
        related.get("seed_names"), affinity)
    artist_aff = _affinity_for([track.get("artist")], affinity)
    rank = track.get("rank") or 0
    position_score = max(0.0, 1.0 - position / 25.0)
    popularity = (0.65 * min(1.0, math.log10(rank + 1) / 6.0)
                  + 0.35 * position_score) if rank else position_score
    related_bonus = (0.5 * related.get("seed_count", 1)
                     + 1.0 / (1.0 + 0.25 * related.get("best_rank", 0)))
    affinity_bonus = (0.3 * min(seed_aff["net_max"], 6)
                      + 0.3 * min(artist_aff["net_max"], 6))
    if title_net >= 2:
        return "strong", (100 + 5 * title_net + genre_net
                          + affinity_bonus + 3 * popularity
                          + related_bonus)
    if genre_net > 0 or seed_aff["genre_net_max"] > 0 \
            or artist_aff["genre_net_max"] > 0 \
            or seed_aff["net_max"] >= 2 or seed_aff["net_sum"] >= 3 \
            or artist_aff["net_max"] >= 2 \
            or artist_aff["net_sum"] >= 3:
        return "medium", (50 + 3 * genre_net + title_net
                          + min(seed_aff["net_max"], 9)
                          + min(artist_aff["net_max"], 9)
                          + seed_aff["genre_net_max"]
                          + artist_aff["genre_net_max"]
                          + 3 * popularity + related_bonus)
    return "weak", (6 * popularity + related_bonus
                    + 0.2 * min(seed_aff["net_max"], 2))


def fetch_mood_discoveries(seed_artists, songs, mood, cache_file=None,
                           online=True, limit=5, fetcher=None, now=None,
                           offset=0, bypass_cache=False, artist_offset=0):
    """کشف تازه: فقط اسم خواننده‌های برتر (حداکثر ۵، همکاری‌ها
    برای جست‌وجو شکسته می‌شوند) به Deezer می‌رود، نه کل
    کتابخانه. از هر بذر تا ۸ خواننده‌ی مشابه‌ی تازه (بدون
    تکراری، سقف ۴۰) و از هرکدام ۲۵ آهنگ برتر موازی گرفته
    می‌شود. داشته‌ها سخت حذف می‌شوند (خواننده+اسم، اسم تنها با
    هر خواننده، شکل‌های feat/همکاری/نسخه) و نامزد بعدی جایشان را
    پر می‌کند. امتیاز لایه‌ای است (قوی/متوسط/ضعیف، مخالف روشن
    حذف) تا لیست وقتی استخر اجازه می‌دهد به limit برسد.
    نتیجه با کلید حال‌وهوا+خواننده‌های برتر کش می‌شود. خروجی:
    {'tracks': [...], 'related_artists': [{'name','picture'}]}"""
    seeds, seen_seeds = [], set()
    for seed in seed_artists or []:
        seed = (seed or "").strip()
        key = _mood_norm(norm(seed))
        if seed and key not in seen_seeds and not is_junk_tag(seed):
            seen_seeds.add(key)
            seeds.append(seed)
        if len(seeds) >= 5:
            break
    now = time.time() if now is None else now
    rec_key = _recommendation_cache_key(mood, seeds) \
        + f":{limit}:{offset}:{artist_offset}"
    if cache_file and not bypass_cache:
        entry = _load_mood_cache(cache_file).get(rec_key) or {}
        if entry.get("data") is not None and \
                now - (entry.get("ts") or 0) < MOOD_CACHE_TTL:
            return entry["data"]
    # خواننده‌های کتابخانه (اسم کامل + بخش‌های همکاری) و خود بذرها
    # «تازه» نیستند و در مشابه‌ها نمی‌آیند
    library_artists = set()
    for song in songs or []:
        if is_usable_song(song):
            library_artists.add(_mood_norm(norm(song.get("artist"))))
            library_artists |= {_mood_norm(norm(p)) for p in
                                _artist_parts(song.get("artist"))}
    for seed in seeds:
        library_artists.add(_mood_norm(norm(seed)))
        library_artists |= {_mood_norm(norm(p))
                            for p in _artist_parts(seed)}
    # مرحله ۱: پیدا کردن خواننده‌های برتر در Deezer (موازی)؛
    # همکاری‌ها به بخش‌هایشان شکسته می‌شوند
    terms = {}  # کلید یکدست -> (اسم جست‌وجو، اسم بذرها)
    for seed in seeds:
        for term in _seed_search_terms(seed):
            entry = terms.setdefault(_mood_norm(norm(term)),
                                     (term, set()))
            entry[1].add(seed)
    search_urls = [f"{DEEZER_API}/search/artist?q="
                   + urllib.parse.quote(term)
                   for term, _seeds in terms.values()]
    found_by_url = _deezer_get_many(search_urls, cache_file,
                                    online=online, now=now,
                                    fetcher=fetcher)
    found = {}
    for (term, term_seeds), url in zip(terms.values(), search_urls):
        artist = parse_deezer_artist_search(found_by_url.get(url), term)
        if artist:
            entry = found.setdefault(
                _mood_norm(norm(artist["name"])),
                {**artist, "seed_names": set()})
            entry["seed_names"] |= term_seeds
    found = list(found.values())
    # مرحله ۲: خواننده‌های مشابه هرکدام (موازی)؛ از هر بذر تا ۸
    # تازه، بدون تکراری و با سقف کلی ۴۰
    related_urls = [f"{DEEZER_API}/artist/{f['id']}/related"
                    for f in found]
    related_by_url = _deezer_get_many(related_urls, cache_file,
                                      online=online, now=now,
                                      fetcher=fetcher)
    merged = {}
    for artist, url in zip(found, related_urls):
        fresh_count = 0
        for position, rel in enumerate(
                parse_deezer_related(related_by_url.get(url))):
            key = _mood_norm(norm(rel["name"]))
            if key in library_artists:
                continue
            if key not in merged:
                if fresh_count >= 8:
                    continue
                fresh_count += 1
                merged[key] = {**rel, "seed_names": set(),
                               "best_rank": position,
                               "order": len(merged)}
            entry = merged[key]
            entry["seed_names"] |= artist["seed_names"]
            entry["best_rank"] = min(entry["best_rank"], position)
    related = sorted(
        merged.values(),
        key=lambda r: (-len(r["seed_names"]), r["best_rank"],
                       r["order"]))[:40]
    for rel in related:
        rel["seed_count"] = len(rel["seed_names"])
    related_artists = [{"name": rel["name"],
                        "picture": rel.get("picture") or "",
                        "id": rel.get("id"),
                        "link": f"https://www.deezer.com/artist/{rel['id']}"
                        if rel.get("id") else ""}
                       for rel in related]
    # مرحله ۳: آهنگ‌های برتر خواننده‌های مشابه (موازی، ۲۵ تا)
    top_urls = [f"{DEEZER_API}/artist/{r['id']}/top?limit=25"
                for r in related]
    top_by_url = _deezer_get_many(top_urls, cache_file, online=online,
                                  now=now, fetcher=fetcher)
    owned = _owned_index(songs)
    affinity = _library_artist_affinity(songs, mood)
    for rel in related:
        rel["_seed_affinity"] = _affinity_for(rel["seed_names"],
                                              affinity)
    candidates, owned_cache = [], {}
    for rel, url in zip(related, top_urls):
        for position, track in enumerate(
                parse_deezer_top(top_by_url.get(url))):
            key = normalize_track_key(track["artist"], track["title"])
            if key not in owned_cache:
                owned_cache[key] = _is_owned(track, owned, key)
            if owned_cache[key]:
                continue  # داشته حذف؛ نامزد بعدی جایش را پر می‌کند
            if {_mood_norm(norm(part)) for part in
                    _artist_parts(track["artist"])} & library_artists:
                continue  # خواننده‌ی خود کاربر (شامل همکاری) تازه نیست
            scored = _score_discovery(track, mood, rel, position,
                                      affinity)
            if scored is None:
                continue
            tier, score = scored
            candidates.append({**track, "mood_score": round(score, 2),
                               "mood_tier": tier,
                               "_artist_key": key[0],
                               "_title_key": key[1]})
    candidates.sort(key=lambda t: -t["mood_score"])
    # تکراری سخت‌گیرانه: همان اسم با خواننده‌ی دیگر هم یکی است؛
    # بهترین نسخه‌ی رتبه‌بندی‌شده می‌ماند
    deduped, seen_titles = [], set()
    for track in candidates:
        if track["_title_key"] in seen_titles:
            continue
        seen_titles.add(track["_title_key"])
        deduped.append(track)
    # سقف دو آهنگ از هر خواننده در گذر اول؛ باقی‌مانده‌ها در گذر
    # پرکردن بعدشان می‌آیند تا لیست به limit برسد
    first_pass, deferred, per_artist = [], [], {}
    for track in deduped:
        if per_artist.get(track["_artist_key"], 0) < 2:
            per_artist[track["_artist_key"]] = \
                per_artist.get(track["_artist_key"], 0) + 1
            first_pass.append(track)
        else:
            deferred.append(track)
    tracks = [{k: v for k, v in track.items()
               if not k.startswith("_")}
              for track in first_pass + deferred]
    result = {"tracks": _window(tracks, limit, offset),
              "related_artists": _window(related_artists, 5, artist_offset)}
    if cache_file and result["tracks"]:
        cache = _load_mood_cache(cache_file)
        cache[rec_key] = {"ts": now, "data": result}
        _save_mood_cache(cache_file, cache)
    return result


def songs_from_scan_rows(rows):
    """آهنگ‌های حال‌وهوا از نتیجه‌ی اسکن موجود، بدون اسکن دوباره:
    فقط ردیف‌های certain/cleaned/done با پیشنهاد اصلاح‌شده و تگ
    سالم؛ unknown/uncertain/remix/mix و تگ آشغال اصلاً وارد
    نمی‌شوند. کلید lyrics عمداً نیست؛ متن داخلی را
    fill_song_lyrics یک بار در نخ پس‌زمینه پر می‌کند."""
    songs = []
    for row in rows or []:
        proposal = row.get("proposal") or {}
        if row.get("status") not in MOOD_TRUSTED_STATUSES \
                or not proposal:
            continue
        song = {k: proposal.get(k) or ""
                for k in ("artist", "title", "genre", "year")}
        song["status"] = row["status"]
        song["path"] = row.get("path") or ""
        song["format"] = row.get("format") or ""
        if is_usable_song(song):
            songs.append(song)
    return songs


def fill_song_lyrics(songs):
    """متن داخلی فایل‌ها را برای آهنگ‌هایی که هنوز lyrics ندارند
    می‌خواند (فقط دیسک محلی، بدون شبکه و بدون شناسایی دوباره)."""
    for song in songs or []:
        if "lyrics" not in song:
            try:
                song["lyrics"] = (_extract_lyrics(
                    song.get("path"), song.get("format")) or "")[:4000]
            except Exception:
                song["lyrics"] = ""
    return songs


# ---------------------------------------------------------------------------
# جست‌وجو: iTunes بعد MusicBrainz (با کش و رعایت نرخ درخواست)
# ---------------------------------------------------------------------------
class Searcher:
    def __init__(self, cache_file=None, online=True):
        self.online = online
        self.cache_file = Path(cache_file) if cache_file else None
        self.cache = {}
        if self.cache_file and self.cache_file.exists():
            try:
                self.cache = json.loads(
                    self.cache_file.read_text(encoding="utf-8"))
            except Exception:
                self.cache = {}
        self._last_mb = 0.0

    def save_cache(self):
        if self.cache_file:
            self.cache_file.parent.mkdir(parents=True, exist_ok=True)
            self.cache_file.write_text(
                json.dumps(self.cache, ensure_ascii=False), encoding="utf-8")

    def _http_json(self, url, timeout=20):
        if url in self.cache:
            return self.cache[url], True
        if not self.online:
            return {"_error": "offline"}, False
        req = urllib.request.Request(url, headers=HEADERS)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                data = json.loads(r.read().decode("utf-8", "replace"))
        except urllib.error.HTTPError as e:
            data = {"_http_error": e.code}
        except Exception as e:
            _raise_if_network(e)  # قطع نت نباید «پیدا نشد» جا زده شود
            data = {"_error": str(e)}
        # خطاهای موقت کش نمی‌شوند تا دفعه‌ی بعد دوباره تلاش شود
        if "_http_error" not in data and "_error" not in data:
            self.cache[url] = data
        return data, False

    def itunes_candidates(self, artist, title):
        q = f"{artist} {title}".strip()
        if not q:
            return []
        url = ("https://itunes.apple.com/search?entity=song&limit=10&term="
               + urllib.parse.quote(q))
        data, cached = self._http_json(url)
        if not cached:
            time.sleep(0.35)
        out = []
        for x in data.get("results", []):
            art = re.sub(r"/\d+x\d+bb\.", "/600x600bb.",
                         x.get("artworkUrl100", ""))
            out.append({
                "artist": x.get("artistName", ""),
                "title": x.get("trackName", ""),
                "album": x.get("collectionName", ""),
                "year": (x.get("releaseDate") or "")[:4],
                "genre": x.get("primaryGenreName", ""),
                "track": x.get("trackNumber", ""),
                "artwork_url": art,
                "source_url": x.get("trackViewUrl", ""),
                "duration": (x.get("trackTimeMillis") or 0) / 1000,
                "via": "iTunes",
            })
        return out

    def musicbrainz_candidates(self, artist, title):
        if not artist or not title:
            return []
        query = f'artist:"{artist}" AND recording:"{title}"'
        url = ("https://musicbrainz.org/ws/2/recording/?fmt=json&limit=5"
               "&query=" + urllib.parse.quote(query))
        if url not in self.cache:
            wait = 1.1 - (time.time() - self._last_mb)
            if wait > 0:
                time.sleep(wait)
        data, cached = self._http_json(url)
        if not cached:
            self._last_mb = time.time()
        out = []
        for x in data.get("recordings", []):
            if x.get("score", 0) < 85:
                continue
            rel = (x.get("releases") or [{}])[0]
            art = ""
            if rel.get("id"):
                art = (f"https://coverartarchive.org/release/{rel['id']}"
                       "/front-500")
            cand_artist = " ".join(c.get("name", "")
                                   for c in x.get("artist-credit", []))
            out.append({
                "artist": cand_artist,
                "title": x.get("title", ""),
                "album": rel.get("title", ""),
                "year": (rel.get("date") or "")[:4],
                "genre": "", "track": "",
                "artwork_url": art,
                "source_url":
                    f"https://musicbrainz.org/recording/{x['id']}",
                "duration": (x.get("length") or 0) / 1000,
                "via": "MusicBrainz",
            })
        return out


# ---------------------------------------------------------------------------
# داوری تطابق: سطح اطمینان
# ---------------------------------------------------------------------------
def judge(artist, title, duration, cand, effect=False):
    """برمی‌گرداند: ('certain'|'uncertain'|None, امتیازها)"""
    if not duration or not cand.get("duration"):
        return None, {}
    dur_diff = abs(cand["duration"] - duration)
    ts = sim(title, cand["title"])
    ars = sim(artist, cand["artist"]) if artist else 0.0
    scores = {"title_sim": round(ts, 3), "artist_sim": round(ars, 3),
              "dur_diff": round(dur_diff, 1)}
    if effect:
        # نسخه‌ی افکتی: مدت عمداً با اصلی فرق دارد (کندتر/تندتر)،
        # پس به‌جای اختلاف ثانیه‌ای، نسبت مدت داور است.
        ratio = duration / cand["duration"]
        if artist and ts >= 0.90 and ars >= 0.85 and 0.6 <= ratio <= 1.7:
            return "certain", scores
        if ts >= 0.75 and (not artist or ars >= 0.60) \
                and 0.55 <= ratio <= 1.9:
            return "uncertain", scores
        return None, scores
    # نسخه‌ی متفاوت (لایو/ریمیکس/کاور...) با آهنگ اصلی یکی نیست
    cand_ver = set(m.group(1).lower()
                   for m in VERSION_RE.finditer(cand["title"]))
    clue_ver = set(m.group(1).lower() for m in VERSION_RE.finditer(title))
    if cand_ver != clue_ver and (cand_ver or clue_ver):
        # فقط وقتی هر دو دقیقاً یک نسخه را بگویند قطعی می‌شود
        if dur_diff <= 6 and ts >= 0.75 and (not artist or ars >= 0.6):
            return "uncertain", scores
        return None, scores
    if artist:
        if ts >= 0.90 and ars >= 0.85 and dur_diff <= 2:
            return "certain", scores
        if ts >= 0.75 and ars >= 0.60 and dur_diff <= 6:
            return "uncertain", scores
        return None, scores
    # بدون سرنخ خواننده: فقط تطابق کامل اسم و مدتِ تقریباً دقیق
    if ts >= 0.98 and dur_diff <= 1.5:
        return "certain", scores
    if ts >= 0.85 and dur_diff <= 4:
        return "uncertain", scores
    return None, scores


def _field_eq(existing, proposal):
    return not proposal or norm(existing) == norm(proposal)


def _track_eq(existing, proposal):
    if not proposal:
        return True
    def lead(s):
        m = re.search(r"(\d+)", str(s or ""))  # m4a: "(1, 0)"
        return int(m.group(1)) if m else None
    return lead(existing) == lead(proposal)


def tags_match_proposal(info, cand):
    """تگ فعلی فایل همین پیشنهاد است؟"""
    return (norm(info.get("artist")) == norm(cand.get("artist"))
            and norm(info.get("title")) == norm(cand.get("title"))
            and _field_eq(info.get("album"), cand.get("album"))
            and _field_eq(info.get("genre"), cand.get("genre"))
            and (not cand.get("year")
                 or clean_year(info.get("year")) == clean_year(cand["year"]))
            and _track_eq(info.get("track"), cand.get("track")))


def is_already_done(info, cand):
    """«درست‌شده»: تگ‌ها همان پیشنهادند و کاور هست (یا منبعی نیست).
    کاورِ غایب با منبع موجود یعنی هنوز کار دارد تا کاور بیاید."""
    return tags_match_proposal(info, cand) and \
        (info.get("has_cover") or not cand.get("artwork_url"))


def match_row(info, searcher):
    """برای یک فایل نتیجه می‌سازد: وضعیت + پیشنهاد + گزینه‌ها."""
    artist, title = identity(info["file"], info)
    duration = info.get("duration") or 0
    base = {"file": info["file"], "path": info["path"],
            "duration": duration, "bitrate": info.get("bitrate", 0),
            "size": info.get("size", 0),
            "misnamed": info.get("misnamed", False),
            "format": info.get("format") or info.get("ext"),
            "old": {"artist": unwrap(info.get("artist")),
                    "title": unwrap(info.get("title")),
                    "album": unwrap(info.get("album"))},
            "clue": {"artist": artist, "title": title},
            "status": "unknown", "proposal": None, "candidates": [],
            "note": ""}
    if info.get("error"):
        base["note"] = info["error"]
        return base
    if is_mix(info["file"], info, duration):
        base["status"] = "mix-skip"
        base["note"] = "ریمیکس/میکس/پادکست؛ دست‌نخورده می‌ماند"
        return base
    if not title or not duration:
        base["note"] = "سرنخ کافی نیست"
        return base

    base_title, effect = split_effect(title)
    if not effect and EFFECT_RE.search(info["file"]):
        _, effect = split_effect(
            Path(info["file"]).stem.split(" - ", 1)[-1])
    judged = []  # (tier, cand, scores)
    for cand in searcher.itunes_candidates(artist, base_title):
        tier, scores = judge(artist, base_title, duration, cand,
                             effect=bool(effect))
        if tier:
            judged.append((tier, cand, scores))
    if not any(t == "certain" for t, _, _ in judged):
        for cand in searcher.musicbrainz_candidates(artist, base_title):
            tier, scores = judge(artist, base_title, duration, cand,
                                 effect=bool(effect))
            if tier:
                judged.append((tier, cand, scores))

    # حذف گزینه‌های تکراری (همان خواننده+اسم+مدت)
    seen, uniq = set(), []
    for tier, cand, scores in judged:
        key = (norm(cand["artist"]), norm(cand["title"]),
               round(cand["duration"]))
        if key in seen:
            continue
        seen.add(key)
        uniq.append((tier, cand, scores))
    uniq.sort(key=lambda x: (0 if x[0] == "certain" else 1,
                             x[2]["dur_diff"],
                             -(x[2]["title_sim"] + x[2]["artist_sim"])))

    certain = [u for u in uniq if u[0] == "certain"]
    # اگر دو «قطعی» متفاوت وجود داشته باشد، هیچ‌کدام قطعی نیست
    if len(certain) > 1:
        identities = {(norm(c["artist"]), norm(c["title"]))
                      for _, c, _ in certain}
        if len(identities) > 1:
            uniq = [("uncertain", c, s) for _, c, s in uniq]
            certain = []

    base["candidates"] = [
        {**cand, "tier": tier, "scores": scores}
        for tier, cand, scores in uniq[:5]]

    if certain:
        cand = dict(certain[0][1])
        if effect and not EFFECT_RE.search(cand["title"]):
            cand["title"] = f"{cand['title']} ({effect})"
        if not cand.get("genre"):
            cand["genre"] = clean_genre(info.get("genre"))
        if not cand.get("year"):
            cand["year"] = clean_year(info.get("year"))
        cand["album"] = clean_album(cand.get("album"), cand["artist"],
                                    cand["title"]) or cand.get("album", "")
        base["proposal"] = cand
        if is_already_done(info, cand):
            base["status"] = "done"
            base["note"] = "از قبل درست است؛ تغییری لازم نیست"
        else:
            base["status"] = "certain"
            base["note"] = f"تطابق قطعی از {cand['via']} (اسم و مدت توافق دارند)"
        return base
    if uniq:
        applied = next((c for _, c, _ in uniq
                        if is_already_done(info, c)), None)
        if applied is not None:
            base["status"] = "done"
            base["proposal"] = dict(applied)
            base["note"] = "از قبل درست است؛ تغییری لازم نیست"
            return base
        base["status"] = "uncertain"
        base["proposal"] = dict(uniq[0][1])
        if effect and not EFFECT_RE.search(base["proposal"]["title"]):
            base["proposal"]["title"] += f" ({effect})"
        base["note"] = "گزینه پیدا شد ولی یک نشانه نمی‌خواند؛ خودت انتخاب کن"
        return base
    # منبع رسمی پیدا نشد: پیشنهاد تمیزکردن تگ فعلی (نامطمئن، انتخاب با کاربر)
    if artist and title:
        base["status"] = "cleaned"
        base["proposal"] = {
            "artist": artist, "title": title,
            "album": clean_album(info.get("album"), artist, title),
            "year": clean_year(info.get("year")),
            "genre": clean_genre(info.get("genre")),
            "track": "", "artwork_url": "", "source_url": "",
            "duration": duration, "via": "تگ فعلی تمیز‌شده"}
        if tags_match_proposal(info, base["proposal"]) and not any(
                is_siteish(info.get(k)) for k in ("artist", "title", "album")):
            base["status"] = "done"
            base["note"] = "از قبل درست است؛ تغییری لازم نیست"
        else:
            base["note"] = "منبع رسمی پیدا نشد؛ فقط واترمارک تگ فعلی پاک می‌شود"
        return base
    base["note"] = "شناسایی نشد"
    return base


# ---------------------------------------------------------------------------
# متن آهنگ از LRCLIB (فقط با توافق اسم و مدت)
# ---------------------------------------------------------------------------

_SITE_RE = re.compile(
    r"(https?://|www\.|\.(com|net|org|ir|info|me|co|site|online|xyz|"
    r"music|mp3|dl)\b|دانلود|download)", re.IGNORECASE)


def is_real_lyrics(text):
    """متن واقعی یا واترمارک سایت؟ بعضی فایل‌ها و بعضی نتایج LRCLIB
    به‌جای متن، فقط اسم/آدرس سایت دانلود را دارند. متن واقعی چند خط
    و چند ده کلمه است و نشانی سایت ندارد."""
    if not text:
        return False
    lines = [ln.strip() for ln in str(text).splitlines() if ln.strip()]
    words = str(text).split()
    if len(lines) < 4 or len(words) < 25:
        return False
    site_lines = sum(1 for ln in lines if _SITE_RE.search(ln))
    return site_lines <= max(1, len(lines) // 10)

def fetch_lyrics(artist, title, duration, album="", online=True):
    if not online or not artist or not title:
        return None
    params = {"artist_name": artist, "track_name": title}
    if album:
        params["album_name"] = album
    if duration:
        params["duration"] = int(round(duration))
    url = "https://lrclib.net/api/get?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            data = json.loads(r.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError:
        return None  # سرور جواب داده؛ متن پیدا نشد
    except Exception as e:
        _raise_if_network(e)
        return None
    if not data.get("plainLyrics"):
        return None
    # داوری: اسم و مدت نتیجه باید با آهنگ بخواند
    if sim(artist, data.get("artistName", "")) < 0.8:
        return None
    if sim(title, data.get("trackName", "")) < 0.85:
        return None
    if duration and data.get("duration") and \
            abs(data["duration"] - duration) > 2:
        return None
    lyrics = data["plainLyrics"]
    return lyrics if is_real_lyrics(lyrics) else None


def fetch_cover_with_fallback(searcher, artist, title, primary_url,
                              online=True):
    """کاور با جایگزین iTunes اگر لینک اصلی کاور نداشت."""
    cover = fetch_cover(primary_url, online=online)
    if cover or not online or searcher is None:
        return cover
    for cand in searcher.itunes_candidates(artist, title):
        url = cand.get("artwork_url") or ""
        if not url or url == primary_url:
            continue
        if sim(artist, cand.get("artist")) >= 0.85 and \
                sim(title, cand.get("title")) >= 0.90:
            cover = fetch_cover(url, online=online)
            if cover:
                return cover
    return None


def fetch_cover(url, online=True):
    if not online or not url:
        return None
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            data = r.read()
        if data[:3] == b"\xff\xd8\xff" or data[:8] == b"\x89PNG\r\n\x1a\n":
            return data
    except urllib.error.HTTPError:
        pass  # سرور جواب داده؛ کاور نیست
    except Exception as e:
        _raise_if_network(e)
    return None


# ---------------------------------------------------------------------------
# آهنگ‌های تکراری: فقط وقتی کاربر تیک «حذف تکراری‌ها» را زده باشد.
# دو راه امن، هیچ حدسی در کار نیست:
#  ۱) همان آهنگ شناسایی‌شده (خواننده+اسم+نسخه یکسان) و مدت نزدیک (≤۲ ثانیه)
#     — فقط وضعیت قطعی/تمیزکردن تگ؛ نامطمئن هرگز با این راه حذف نمی‌شود.
#  ۲) محتوای فایل دقیقاً یکسان (هش) — برای ناشناخته/ریمیکس هم فقط همین راه.
# نسخه‌های متفاوت (لایو/ریمیکس/کاور/پیانو...) تکراری نیستند.
# از هر گروه بهترین نسخه می‌ماند: بیت‌ریت بالاتر، بعد حجم بیشتر، بعد قطعی.
# ---------------------------------------------------------------------------
_VERSION_PHRASES = ("piano version", "bass boosted", "radio edit",
                    "sped up", "instrumental", "acoustic", "extended",
                    "karaoke", "slowed", "reverb", "remix", "cover",
                    "live")


def _row_size(row):
    size = row.get("size") or 0
    if not size:
        try:
            size = Path(row["path"]).stat().st_size
        except (OSError, KeyError):
            size = 0
    return size


def file_hash(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def _identity_key(row):
    """کلید هویت آهنگ یا None اگر برای حذف امن کافی نیست."""
    if row.get("status") not in ("certain", "cleaned", "done"):
        return None
    proposal = row.get("proposal") or {}
    artist, title = proposal.get("artist", ""), proposal.get("title", "")
    if not artist or not title or not row.get("duration"):
        return None
    # نسخه از اسم رسمی؛ در تمیزکردن تگ از اسم فعلی/فایل هم (ممکن است
    # «Live» فقط در اسم فایل باشد و در تگ نیامده باشد)
    version_src = title
    if row["status"] == "cleaned":
        version_src += " " + (row.get("old", {}).get("title") or "") \
            + " " + row.get("file", "")
    versions = tuple(sorted({m.group(1).lower()
                             for m in VERSION_RE.finditer(version_src)}))
    base_title = norm(title)
    for phrase in _VERSION_PHRASES:
        base_title = re.sub(rf"\b{re.escape(phrase)}\b", " ", base_title)
    base_title = re.sub(r"\s+", " ", base_title).strip()
    if not norm(artist) or not base_title:
        return None
    return norm(artist), base_title, versions


def detect_duplicates(rows):
    """ردیف‌ها را با duplicate نشانه می‌زند؛ خلاصه‌ی گروه‌ها را برمی‌گرداند.

    row["duplicate"] = {"group", "keep", "delete", "reason"} فقط برای
    اعضای گروه‌های تکراری؛ بقیه این کلید را ندارند.
    """
    for row in rows:
        row.pop("duplicate", None)
    parent = list(range(len(rows)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    reasons = {}  # ریشه‌ی گروه -> {"identity"|"hash"}

    def union(i, j, reason):
        ri, rj = find(i), find(j)
        merged = reasons.pop(ri, set()) | reasons.pop(rj, set()) | {reason}
        if ri != rj:
            parent[rj] = ri
        reasons[find(i)] = merged

    # راه ۱: هویت یکسان + مدت نزدیک (خوشه‌بندی با لنگر، بدون زنجیره)
    by_key = {}
    for i, row in enumerate(rows):
        key = _identity_key(row)
        if key:
            by_key.setdefault(key, []).append(i)
    for idxs in by_key.values():
        idxs.sort(key=lambda i: rows[i]["duration"])
        cluster = [idxs[0]]
        for i in idxs[1:]:
            if rows[i]["duration"] - rows[cluster[0]]["duration"] <= 2:
                cluster.append(i)
            else:
                for j in cluster[1:]:
                    union(cluster[0], j, "identity")
                cluster = [i]
        for j in cluster[1:]:
            union(cluster[0], j, "identity")

    # راه ۲: هش دقیق؛ فقط فایل‌های هم‌حجم هش می‌شوند (سریع و امن)
    by_size = {}
    for i, row in enumerate(rows):
        size = _row_size(row)
        if size:
            by_size.setdefault(size, []).append(i)
    for idxs in by_size.values():
        if len(idxs) < 2:
            continue
        by_hash = {}
        for i in idxs:
            try:
                digest = file_hash(rows[i]["path"])
            except (OSError, KeyError):
                continue
            by_hash.setdefault(digest, []).append(i)
        for same in by_hash.values():
            for j in same[1:]:
                union(same[0], j, "hash")

    groups = {}
    for i in range(len(rows)):
        groups.setdefault(find(i), []).append(i)
    status_rank = {"certain": 3, "done": 3, "cleaned": 2, "uncertain": 1}
    summary = {"groups": 0, "delete_count": 0}
    for root, idxs in groups.items():
        if len(idxs) < 2:
            continue
        summary["groups"] += 1
        keep = sorted(
            idxs,
            key=lambda i: (-(rows[i].get("bitrate") or 0),
                           -_row_size(rows[i]),
                           -status_rank.get(rows[i].get("status"), 0),
                           rows[i]["file"].lower()))[0]
        reason = "+".join(sorted(reasons.get(root, {"identity"})))
        for i in idxs:
            delete = i != keep
            rows[i]["duplicate"] = {
                "group": summary["groups"],
                "keep": rows[keep]["file"],
                "keep_path": rows[keep].get("path", ""),
                "delete": delete,
                "reason": reason,
            }
            summary["delete_count"] += delete
    return summary


def clear_duplicate_marks(rows):
    for row in rows:
        row.pop("duplicate", None)


def _duplicates_paths(folder):
    d = Path(folder) / BACKUP_DIRNAME
    return d / "duplicates", d / "duplicates.json"


def _read_duplicates_manifest(folder):
    _, f = _duplicates_paths(folder)
    if f.exists():
        try:
            data = json.loads(f.read_text(encoding="utf-8"))
            return data if isinstance(data, list) else []
        except Exception:
            return []
    return []


def has_backup(folder):
    """بکاپ تگ یا فایل تکراریِ حذف‌شده روی دیسک هست؟"""
    d, f = _backup_paths(folder)
    dup_dir, manifest = _duplicates_paths(folder)
    return f.is_file() or manifest.is_file() or \
        (dup_dir.is_dir() and any(dup_dir.iterdir()))


def delete_duplicate(folder, row, stage=None):
    """فایل تکراری را به بکاپ منتقل می‌کند (حذف واقعی نیست) تا
    «بازگردانی به حالت قبل» برش گرداند. نسخه‌ی نگه‌داشته هرگز حذف نمی‌شود."""
    folder = Path(folder)
    if stage:
        stage("حذف فایل تکراری", row)
    dup = row.get("duplicate") or {}
    if not dup.get("delete"):
        raise ValueError("این فایل برای حذف نشانه نخورده است")
    if row.get("path") and not is_in_selected_folders(row["path"],
                                                      [folder]):
        raise ValueError("فایل مال این پوشه نیست")
    src = folder / row["file"]
    keep = Path(dup["keep_path"]) if dup.get("keep_path") \
        else folder / dup.get("keep", "")
    if _norm_path(keep) == _norm_path(src) or not keep.exists():
        raise FileNotFoundError("نسخه‌ی نگه‌داشته‌شده پیدا نشد")
    dup_dir, manifest_file = _duplicates_paths(folder)
    manifest = _read_duplicates_manifest(folder)
    if not src.exists():
        # قطع وسط کار: قبلاً به بکاپ رفته؛ انجام‌شده حساب می‌شود
        if any(m.get("file") == row["file"] for m in manifest):
            return {"deleted": 1, "already": True}
        raise FileNotFoundError("فایل پیدا نشد")
    dup_dir.mkdir(parents=True, exist_ok=True)
    dest = dup_dir / src.name
    n = 2
    while dest.exists():
        dest = dup_dir / f"{src.stem} ({n}){src.suffix}"
        n += 1
    shutil.move(str(src), str(dest))
    manifest.append({"file": row["file"], "backup_name": dest.name,
                     "keep": dup.get("keep", "")})
    manifest_file.write_text(json.dumps(manifest, ensure_ascii=False,
                                        indent=1), encoding="utf-8")
    return {"deleted": 1, "already": False}


def _restore_duplicates(folder):
    """فایل‌های تکراریِ منتقل‌شده به بکاپ را سر جایشان برمی‌گرداند."""
    folder = Path(folder)
    dup_dir, manifest_file = _duplicates_paths(folder)
    restored, errors = 0, []
    remaining = []
    for entry in _read_duplicates_manifest(folder):
        src = dup_dir / entry.get("backup_name", "")
        dest = folder / entry.get("file", "")
        if dest.exists():
            errors.append(f"{entry.get('file')}: فایل از قبل هست")
            remaining.append(entry)
        elif not src.exists():
            errors.append(f"{entry.get('file')}: در بکاپ پیدا نشد")
            remaining.append(entry)
        else:
            shutil.move(str(src), str(dest))
            restored += 1
    if manifest_file.exists():
        if remaining:
            manifest_file.write_text(
                json.dumps(remaining, ensure_ascii=False, indent=1),
                encoding="utf-8")
        else:
            manifest_file.unlink()
            try:
                dup_dir.rmdir()
            except OSError:
                pass
    return restored, errors


# ---------------------------------------------------------------------------
# چک‌پوینت: هر ۳۰ آهنگ در شناسایی و اعمال، تا قطع نت/وی‌پی‌ان کار را
# از اول شروع نکند. فایل JSON داخل پوشه‌ی مخفی کنار آهنگ‌ها؛ نوشتن اتمیک
# (tmp + replace) تا قطع برق وسط نوشتن فایل را خراب نکند.
# ---------------------------------------------------------------------------
def checkpoint_file(folder):
    return Path(folder) / CHECKPOINT_DIRNAME / "checkpoint.json"


def save_checkpoint(folder, data):
    f = checkpoint_file(folder)
    f.parent.mkdir(exist_ok=True)
    payload = {"version": 1, "folder": str(folder), **data}
    tmp = f.with_suffix(".tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False),
                   encoding="utf-8")
    tmp.replace(f)
    return f


def load_checkpoint(folder):
    f = checkpoint_file(folder)
    if not f.is_file():
        return None
    try:
        data = json.loads(f.read_text(encoding="utf-8"))
    except Exception:
        return None
    if not isinstance(data, dict) or data.get("phase") not in (
            "scan", "scanned", "apply"):
        return None
    return data


def clear_checkpoint(folder):
    f = checkpoint_file(folder)
    try:
        f.unlink(missing_ok=True)
        f.parent.rmdir()  # فقط اگر خالی شد
    except OSError:
        pass


# ---------------------------------------------------------------------------
# بکاپ، اعمال، بازگردانی
# ---------------------------------------------------------------------------
def _backup_paths(folder):
    d = Path(folder) / BACKUP_DIRNAME
    return d, d / "tags_backup.json"


def _read_backup(folder):
    _, f = _backup_paths(folder)
    if f.exists():
        try:
            return json.loads(f.read_text(encoding="utf-8"))
        except Exception:
            return {}
    return {}


def _write_backup(folder, backup):
    d, f = _backup_paths(folder)
    d.mkdir(exist_ok=True)
    f.write_text(json.dumps(backup, ensure_ascii=False, indent=1),
                 encoding="utf-8")


def _current_fields(path):
    info = read_file_info(path)
    fields = {k: (unwrap(info.get(k)) or None)
              for k in ("artist", "title", "album", "year", "genre",
                        "track")}
    fields["has_cover"] = info["has_cover"]
    fields["has_lyrics"] = info["has_lyrics"]
    return fields


def _extract_cover(path, fmt):
    try:
        if fmt == "mp3":
            audio = MP3(path)
            if audio.tags:
                for k in audio.tags.keys():
                    if str(k).startswith("APIC"):
                        return audio.tags[k].data
        elif fmt == "flac":
            audio = FLAC(path)
            if audio.pictures:
                return audio.pictures[0].data
        elif fmt == "m4a":
            audio = MP4(path)
            if audio.tags and audio.tags.get("covr"):
                return bytes(audio.tags["covr"][0])
    except Exception:
        pass
    return None


def _extract_lyrics(path, fmt):
    try:
        if fmt == "mp3":
            audio = MP3(path)
            if audio.tags:
                for k in audio.tags.keys():
                    if str(k).startswith("USLT"):
                        return str(audio.tags[k].text)
        elif fmt == "flac":
            audio = FLAC(path)
            if audio.get("lyrics"):
                return audio["lyrics"][0]
        elif fmt == "m4a":
            audio = MP4(path)
            if audio.tags and audio.tags.get("\xa9lyr"):
                return str(audio.tags["\xa9lyr"][0])
    except Exception:
        pass
    return None


def _write_tags(path, fmt, meta, cover, lyrics, clear_missing):
    """meta: artist/title/album/year/genre/track (خالی یعنی پاک شود اگر
    clear_missing باشد). cover/lyrics: bytes/str یا None یعنی دست نزن؛
    رشته‌ی خالی یعنی پاک کن."""
    if fmt == "mp3":
        audio = MP3(path)
        if audio.tags is None:
            audio.add_tags()
        t = audio.tags
        for frame, cls, field in (("TIT2", TIT2, "title"),
                                  ("TPE1", TPE1, "artist"),
                                  ("TALB", TALB, "album"),
                                  ("TDRC", TDRC, "year"),
                                  ("TCON", TCON, "genre"),
                                  ("TRCK", TRCK, "track")):
            if meta.get(field):
                t.delall(frame)
                t.add(cls(encoding=3, text=str(meta[field])))
            elif clear_missing:
                t.delall(frame)
        if cover:
            t.delall("APIC")
            mime = "image/png" if cover[:8] == b"\x89PNG\r\n\x1a\n" \
                else "image/jpeg"
            t.add(APIC(encoding=3, mime=mime, type=3, desc="Cover",
                       data=cover))
        elif cover == b"":
            t.delall("APIC")
        if lyrics:
            t.delall("USLT")
            t.add(USLT(encoding=3, lang="eng", desc="", text=lyrics))
        elif lyrics == "":
            t.delall("USLT")
        audio.save(v2_version=3)
    elif fmt == "flac":
        audio = FLAC(path)
        for key, field in (("title", "title"), ("artist", "artist"),
                           ("album", "album"), ("date", "year"),
                           ("genre", "genre"), ("tracknumber", "track")):
            if meta.get(field):
                audio[key] = str(meta[field])
            elif clear_missing and key in audio:
                del audio[key]
        if lyrics:
            audio["lyrics"] = lyrics
        elif lyrics == "" and "lyrics" in audio:
            del audio["lyrics"]
        if cover:
            pic = Picture()
            pic.type = 3
            pic.mime = "image/png" if cover[:8] == b"\x89PNG\r\n\x1a\n" \
                else "image/jpeg"
            pic.data = cover
            audio.clear_pictures()
            audio.add_picture(pic)
        elif cover == b"":
            audio.clear_pictures()
        audio.save()
    elif fmt == "m4a":
        audio = MP4(path)
        if audio.tags is None:
            audio.add_tags()
        for key, field in (("\xa9nam", "title"), ("\xa9ART", "artist"),
                           ("\xa9alb", "album"), ("\xa9day", "year"),
                           ("\xa9gen", "genre")):
            if meta.get(field):
                audio[key] = [str(meta[field])]
            elif clear_missing and key in audio:
                del audio[key]
        if meta.get("track"):
            try:
                audio["trkn"] = [(int(meta["track"]), 0)]
            except (ValueError, TypeError):
                pass
        elif clear_missing and "trkn" in audio:
            del audio["trkn"]
        if lyrics:
            audio["\xa9lyr"] = [lyrics]
        elif lyrics == "" and "\xa9lyr" in audio:
            del audio["\xa9lyr"]
        if cover:
            fmt_cover = MP4Cover.FORMAT_PNG \
                if cover[:8] == b"\x89PNG\r\n\x1a\n" \
                else MP4Cover.FORMAT_JPEG
            audio["covr"] = [MP4Cover(cover, imageformat=fmt_cover)]
        elif cover == b"" and "covr" in audio:
            del audio["covr"]
        audio.save()
    else:
        raise ValueError(f"فرمت پشتیبانی نمی‌شود: {fmt}")


def apply_rows(folder, rows, progress=None, stage=None, online=True):
    """rows: لیست دیکشنری با path و proposal (انتخاب‌شده توسط کاربر).

    progress(i, total) بعد از هر آهنگ و stage(متن مرحله, row) قبل از هر
    مرحله‌ی همان آهنگ صدا زده می‌شود (برای نمایش زنده در رابط)؛
    نبودنشان هیچ تغییری در رفتار اعمال نمی‌دهد.
    """
    folder = Path(folder)
    backup = _read_backup(folder)
    result = {"applied": 0, "with_lyrics": 0, "with_cover": 0,
              "renamed": 0, "errors": []}
    for i, row in enumerate(rows, 1):
        path = Path(row["path"])
        meta = row["proposal"]
        try:
            if not is_in_selected_folders(path, [folder]):
                raise ValueError("فایل مال این پوشه نیست")
            if not path.exists():
                raise FileNotFoundError("فایل پیدا نشد")
            fmt = sniff_format(path) or path.suffix.lower().lstrip(".")
            if stage:
                stage("گرفتن بکاپ از تگ فعلی", row)
            # بکاپ فقط بار اول: اجرای دوباره تگ اصلی را از دست نمی‌دهد
            if path.name not in backup:
                entry = _current_fields(path)
                cover = _extract_cover(path, fmt)
                entry["cover_b64"] = base64.b64encode(cover).decode() \
                    if cover else None
                entry["lyrics"] = _extract_lyrics(path, fmt)
                backup[path.name] = entry
                _write_backup(folder, backup)
            cleaned = meta.get("via") == "تگ فعلی تمیز‌شده"
            cover = None
            if online:
                if stage:
                    stage("دانلود کاور آلبوم", row)
                cover = fetch_cover_with_fallback(
                    Searcher(online=online), meta.get("artist", ""),
                    meta.get("title", ""), meta.get("artwork_url", ""),
                    online=online)
            if stage:
                stage("پیدا کردن متن آهنگ", row)
            lyric_title, lyric_effect = split_effect(
                meta.get("title", ""))
            lyrics = fetch_lyrics(meta.get("artist", ""),
                                  lyric_title,
                                  0 if lyric_effect else
                                  (row.get("duration") or 0),
                                  meta.get("album", ""), online=online)
            if lyrics is None:
                existing = _extract_lyrics(path, fmt)
                if existing and not is_real_lyrics(existing):
                    lyrics = ""  # واترمارک سایت پاک شود، متن جعلی نماند
            if stage:
                stage("تمیزکردن واترمارک و نوشتن تگ" if cleaned
                      else "نوشتن تگ روی فایل", row)
            _write_tags(path, fmt, meta, cover, lyrics,
                        clear_missing=cleaned)
            if cover and not _extract_cover(path, fmt):
                cover = None
                result["errors"].append(f"{path.name}: کاور نوشته نشد")
            # تغییر نام خودکار: Artist - Title (فقط نام لاتین)
            new_name = plan_rename(row)
            if new_name and new_name != path.name:
                if stage:
                    stage("تغییر نام فایل", row)
                base, ext = os.path.splitext(new_name)
                candidate, n = new_name, 2
                while (folder / candidate).exists() and \
                        candidate.lower() != path.name.lower():
                    candidate = f"{base} ({n}){ext}"
                    n += 1
                path.rename(folder / candidate)
                if path.name in backup:
                    backup[candidate] = backup.pop(path.name)
                    _write_backup(folder, backup)
                row["file"] = candidate
                row["path"] = str(folder / candidate)
                result["renamed"] += 1
            result["applied"] += 1
            if lyrics:
                result["with_lyrics"] += 1
            if cover:
                result["with_cover"] += 1
        except NetworkError:
            raise  # قطع نت: اعمال متوقف می‌شود تا از همان‌جا ادامه یابد
        except Exception as exc:
            result["errors"].append(f"{path.name}: {exc}")
        if progress:
            progress(i, len(rows))
    return result


def restore_backup(folder):
    folder = Path(folder)
    backup = _read_backup(folder)
    result = {"restored": 0, "duplicates_restored": 0, "errors": []}
    # اول فایل‌های تکراریِ حذف‌شده برگردند، بعد تگ‌ها
    dup_restored, dup_errors = _restore_duplicates(folder)
    result["duplicates_restored"] = dup_restored
    result["restored"] += dup_restored
    result["errors"].extend(dup_errors)
    for name, entry in backup.items():
        path = folder / name
        if not path.exists():
            result["errors"].append(f"{name}: فایل پیدا نشد")
            continue
        try:
            fmt = sniff_format(path) or path.suffix.lower().lstrip(".")
            meta = {k: entry.get(k) for k in
                    ("artist", "title", "album", "year", "genre", "track")}
            cover = base64.b64decode(entry["cover_b64"]) \
                if entry.get("cover_b64") else b""
            lyrics = entry.get("lyrics") or ""
            _write_tags(path, fmt, meta, cover, lyrics, clear_missing=True)
            result["restored"] += 1
        except Exception as exc:
            result["errors"].append(f"{name}: {exc}")
    clear_checkpoint(folder)
    return result


# ---------------------------------------------------------------------------
# تغییر نام: Artist - Title لاتین + پسوند نسخه داخل پرانتز
# ---------------------------------------------------------------------------
def _is_latin(s):
    return bool(s) and all(ord(c) < 0x250 or c in "’‘“”–—" for c in s)


def _sanitize(name):
    name = re.sub(r'[\\/:*?"<>|]', "", name)
    return re.sub(r"\s+", " ", name).strip(" .")


def version_suffix(old_title, filename, new_title):
    for src in (old_title or "", filename or ""):
        for m in re.finditer(r"[\(\[]([^\)\]]+)[\)\]]", src):
            inner = m.group(1).strip()
            if VERSION_RE.search(inner) and \
                    inner.lower() not in (new_title or "").lower():
                return f" ({inner.title()})"
    return ""


def plan_rename(row):
    """اسم جدید را برمی‌گرداند یا None اگر لاتین نیست/پیشنهاد ندارد."""
    meta = row.get("proposal") or {}
    artist, title = meta.get("artist", ""), meta.get("title", "")
    if not artist or not title:
        return None
    if not (_is_latin(artist) and _is_latin(title)):
        return None
    suffix = version_suffix(row.get("old", {}).get("title"),
                            row.get("file"), title)
    fmt = row.get("format") or Path(row["file"]).suffix.lstrip(".")
    return _sanitize(f"{artist} - {title}{suffix}") + f".{fmt}"


def rename_rows(folder, rows):
    folder = Path(folder)
    plan = []
    taken = {p.name.lower() for p in folder.iterdir() if p.is_file()}
    for row in rows:
        if row.get("path") and not is_in_selected_folders(row["path"],
                                                          [folder]):
            continue
        new_name = plan_rename(row)
        if not new_name or new_name == row["file"]:
            continue
        base, ext = os.path.splitext(new_name)
        candidate, n = new_name, 2
        while candidate.lower() in taken and \
                candidate.lower() != row["file"].lower():
            candidate = f"{base} ({n}){ext}"
            n += 1
        if candidate == row["file"]:
            continue
        taken.add(candidate.lower())
        plan.append({"from": row["file"], "to": candidate})
    # دو مرحله‌ای تا اسم‌های جابه‌جا شونده تداخل نکنند
    stage, errors = [], []
    for item in plan:
        src = folder / item["from"]
        if not src.exists():
            errors.append(f"{item['from']}: پیدا نشد")
            continue
        tmp = folder / f".renaming_{uuid.uuid4().hex[:12]}{src.suffix}"
        src.rename(tmp)
        stage.append((tmp, folder / item["to"], item))
    done = []
    for tmp, dst, item in stage:
        try:
            if dst.exists():
                raise FileExistsError("مقصد از قبل هست")
            tmp.rename(dst)
            done.append(item)
        except Exception as exc:
            errors.append(f"{item['from']}: {exc}")
            tmp.rename(folder / item["from"])
    if done:
        d, _ = _backup_paths(folder)
        d.mkdir(exist_ok=True)
        log_file = d / "rename_log.json"
        old = []
        if log_file.exists():
            try:
                old = json.loads(log_file.read_text(encoding="utf-8"))
            except Exception:
                old = []
        log_file.write_text(json.dumps(old + done, ensure_ascii=False,
                                       indent=1), encoding="utf-8")
    return {"renamed": len(done), "errors": errors, "plan": done}
