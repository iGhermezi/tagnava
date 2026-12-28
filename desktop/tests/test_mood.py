# -*- coding: utf-8 -*-
"""تست حال‌وهوا: امتیاز خالص، کیفیت داده، Deezer با fixture
(بدون شبکه)، کش توصیه و زمان‌بندی."""
import json
import sys
import tempfile
import time
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import engine  # noqa: E402


def test_mood_scores_keywords():
    # انگلیسی: سبک + اسم + متن
    s = engine.mood_scores("Dance", "happy dance, smile tonight",
                           "Happy Song")
    assert s["happy"] > s["sad"] and s["happy"] >= 8, s
    s = engine.mood_scores("", "I cry lonely tears, goodbye", "Sad")
    assert s["sad"] == max(s.values()) and s["sad"] >= 6, s
    s = engine.mood_scores("Romantic", "love you forever, my heart",
                           "Love")
    assert s["love"] == max(s.values()), s
    # فارسی: متن + اسم
    s = engine.mood_scores("", "غمگینم، گریه و اشک و تنهایی", "جدایی")
    assert s["sad"] == max(s.values()) and s["sad"] >= 8, s
    s = engine.mood_scores("", "عاشقم، دوستت دارم دلبرم", "عشق")
    assert s["love"] == max(s.values()), s
    s = engine.mood_scores("", "شادی و خنده، برقص", "جشن")
    assert s["happy"] == max(s.values()), s
    # آرام/پرانرژی/تمرکز از سبک
    assert engine.mood_scores("Ambient", "", "")["calm"] > 0
    assert engine.mood_scores("Rock", "", "")["energy"] > 0
    assert engine.mood_scores("Instrumental", "", "")["focus"] > 0
    # خالی یعنی همه صفر؛ هر شش کلید همیشه هست
    s = engine.mood_scores("", "", "")
    assert set(s) == set(engine.MOODS) and not any(s.values()), s
    # سبک وزن بیشتری از یک برخورد متن دارد
    assert engine.mood_scores("Blues", "", "")["sad"] > \
        engine.mood_scores("", "sad", "")["sad"]
    # «love» داخل glove حساب نمی‌شود (مرز کلمه‌ی لاتین)
    assert engine.mood_scores("", "glove", "")["love"] == 0
    assert engine.mood_scores("Pop", "", "Khalegh")["happy"] == 0
    print("mood_scores FA+EN OK")


def test_junk_filtering():
    for junk in ("", "  ", "Unknown Artist", "unknown", "Track 03",
                 "03", "GahMusic.com", "دانلود آهنگ جدید", "Various "
                 "Artists", "نامشخص", "www.example.com"):
        assert engine.is_junk_tag(junk), junk
    for real in ("Googoosh", "داریوش", "The Beatles", "Track Nine"):
        assert not engine.is_junk_tag(real), real
    songs = [
        {"artist": "Googoosh", "title": "Love Song", "genre": "Pop",
         "status": "certain"},
        {"artist": "Unknown Artist", "title": "Love", "genre": "Pop",
         "status": "certain"},                      # تگ آشغال
        {"artist": "Ebi", "title": "Love", "genre": "Pop",
         "status": "uncertain"},                    # نامطمئن
        {"artist": "Dariush", "title": "Love", "genre": "Pop",
         "status": "mix-skip"},                     # میکس/ریمیکس
        {"artist": "Hayedeh", "title": "Love", "genre": "Pop",
         "status": "unknown"},                      # ناشناخته
        {"artist": "SiteMusic.com", "title": "Love", "genre": "Pop",
         "status": "done"},                         # اسم سایت
    ]
    kept = engine.mood_analysis_songs(songs)
    assert [s["artist"] for s in kept] == ["Googoosh"], kept
    ranked = engine.rank_mood_songs(songs, "love")
    assert [s["artist"] for s in ranked] == ["Googoosh"], ranked
    assert engine.top_mood_artists(songs, "love") == ["Googoosh"]
    # ردیف اسکن: فقط certain/cleaned/done با پیشنهاد سالم
    rows = [
        {"status": st, "path": "/x/a.mp3", "format": "mp3",
         "proposal": {"artist": "A", "title": "T", "genre": "Pop"}}
        for st in ("certain", "cleaned", "done", "uncertain",
                   "unknown", "mix-skip")]
    rows.append({"status": "certain", "path": "/x/b.mp3",
                 "format": "mp3",
                 "proposal": {"artist": "Unknown Artist",
                              "title": "T", "genre": "Pop"}})
    from_rows = engine.songs_from_scan_rows(rows)
    assert len(from_rows) == 3, from_rows
    assert all(s["status"] in engine.MOOD_TRUSTED_STATUSES
               for s in from_rows)
    print("junk/status filtering OK")


def test_owned_filter_normalization():
    songs = [{"artist": "Ebi", "title": "Tolou Kon",
              "status": "uncertain"},  # داشته حتی اگر نامطمئن باشد
             {"artist": "گوگوش", "title": "طلوع", "status": "certain"},
             {"artist": "Andy", "title": "Shadi", "status": "certain"}]
    tracks = [
        {"artist": "EBI feat. Someone", "title": "Tolou Kon (Live)"},
        {"artist": "Ebi", "title": "Tolou Konn"},       # شباهت بالا
        {"artist": "گوگوش", "title": "طلوع"},           # دقیق
        {"artist": "Someone Else", "title": "Shadi"},   # اسم تنها
        {"artist": "X & Andy", "title": "Shadi - Remix"},
        {"artist": "Andy x Someone", "title": "Shadi ft. Someone"},
        {"artist": "Someone", "title": "Shadi (feat. Andy) "
                                      "[Remastered 2011]"},
        {"artist": "Someone", "title": "Shadi - Radio Edit"},
        {"artist": "Ebi", "title": "Gharibeh"},         # تازه
        {"artist": "Someone", "title": "Shadi Nights"},  # تازه
        {"artist": "", "title": "Junk"},                # آشغال
        {"artist": "Unknown Artist", "title": "Junk"},  # آشغال
    ]
    kept = engine.filter_unowned(tracks, songs)
    assert kept == [{"artist": "Ebi", "title": "Gharibeh"},
                    {"artist": "Someone", "title": "Shadi Nights"}], kept
    assert engine.normalize_track_key("A feat. B", "Song (Remix)") == \
        engine.normalize_track_key("a", "song")
    assert engine.normalize_track_key("A & B", "Song - Radio Edit") == \
        engine.normalize_track_key("a", "song")
    assert engine.normalize_track_key(
        "A x B", "Song featuring C - Acoustic Version") == \
        engine.normalize_track_key("a", "song")
    # «Live» اول اسم نسخه نیست و حذف نمی‌شود
    assert engine.normalize_track_key("A", "Live Forever")[1] == \
        "live forever"
    print("owned-filter normalization+similarity OK")


# --- fixture پاسخ‌های Deezer (بدون شبکه) ---
SEARCH = {"data": [{"id": 111, "name": "Googoosh",
                    "picture_medium":
                    "https://e-cdns.dzcdn.net/googoosh.jpg"},
                   {"id": 999, "name": "Unknown Artist"}]}
RELATED = {"data": [{"id": 222, "name": "Hayedeh",
                     "picture_medium":
                     "https://e-cdns.dzcdn.net/hayedeh.jpg"},
                    {"id": 333, "name": "Ebi"},          # در کتابخانه
                    {"id": 222, "name": "hayedeh"},      # تکراری
                    {"id": 444, "name": "Various Artists"}]}  # آشغال
TOP = {"data": [
    {"title": "Soghati", "artist": {"name": "Hayedeh",
     "picture_medium": "https://e-cdns.dzcdn.net/hayedeh.jpg"},
     "album": {"cover_medium": "https://e-cdns.dzcdn.net/x.jpg"},
     "link": "https://www.deezer.com/track/1"},
    {"title": "soghati", "artist": {"name": "HAYEDEH"},   # تکراری
     "album": {}, "link": "https://www.deezer.com/track/2"},
    {"title": "Owned Song", "artist": {"name": "Hayedeh"},
     "album": {}, "link": "https://www.deezer.com/track/3"},
    {"title": "", "artist": {"name": "Hayedeh"},          # آشغال
     "album": {}, "link": "https://www.deezer.com/track/4"},
    {"title": "Fake", "artist": {"name": "Hayedeh"},      # لینک جعلی
     "album": {}, "link": "https://evil.example/track/5"},
    {"title": "Love Me", "artist": {"name": "Hayedeh"},
     "album": {"cover_medium": "https://evil.example/c.jpg"},
     "link": "https://www.deezer.com/track/6"},
]}


def test_deezer_parsing():
    assert engine.parse_deezer_artist_search(SEARCH, "Googoosh") == {
        "id": 111, "name": "Googoosh",
        "picture": "https://e-cdns.dzcdn.net/googoosh.jpg"}
    # نتیجه‌ی نامرتبط با اسم جست‌وجو رد می‌شود
    assert engine.parse_deezer_artist_search(SEARCH, "Metallica") \
        is None
    assert engine.parse_deezer_artist_search({}, "x") is None
    assert engine.parse_deezer_related(RELATED) == [
        {"id": 222, "name": "Hayedeh",
         "picture": "https://e-cdns.dzcdn.net/hayedeh.jpg"},
        {"id": 333, "name": "Ebi", "picture": ""}]
    # عکس غیر Deezer پاک می‌شود
    assert engine._deezer_picture(
        {"picture_medium": "https://evil.example/x.jpg"}) == ""
    top = engine.parse_deezer_top(TOP)
    assert [t["title"] for t in top] == \
        ["Soghati", "Owned Song", "Love Me"], top
    assert top[0]["cover"].endswith("x.jpg")
    assert top[0]["artist_picture"].endswith("hayedeh.jpg")
    assert top[2]["cover"] == ""  # کاور غیر Deezer پاک شد
    assert engine.parse_deezer_top({"data": "junk"}) == []
    print("deezer parsing + junk dropping OK")


def make_fetcher(calls, delay=0.0):
    def fetcher(url):
        calls.append(url)
        if delay:
            time.sleep(delay)
        if "/search/artist" in url:
            return SEARCH
        if url.endswith("/related"):
            return RELATED
        if "/top?" in url:
            return TOP
        raise AssertionError(url)
    return fetcher


def test_discoveries_pipeline_and_cache_timing():
    songs = [{"artist": "Googoosh", "title": "Tolou", "genre": "Pop",
              "status": "certain"},
             {"artist": "Ebi", "title": "Gharibeh", "genre": "Pop",
              "status": "certain"},
             {"artist": "Dariush", "title": "Yavar", "genre": "Pop",
              "status": "done"}]
    with tempfile.TemporaryDirectory() as tmp:
        cache = Path(tmp) / "mood_cache.json"
        calls = []
        start = time.perf_counter()
        found = engine.fetch_mood_discoveries(
            ["Googoosh"], songs, "love", cache_file=cache,
            fetcher=make_fetcher(calls, delay=0.05))
        first_ms = (time.perf_counter() - start) * 1000
        # فقط اسم خواننده‌ی برتر فرستاده شد، نه کل کتابخانه
        searches = [u for u in calls if "/search/artist" in u]
        assert len(searches) == 1 and "Googoosh" in searches[0], calls
        assert not any("Ebi" in u or "Tolou" in u for u in searches)
        # مشابهِ داخل کتابخانه (Ebi) و آشغال حذف؛ داشته حذف؛ تکراری حذف
        assert found["related_artists"] == [{
            "name": "Hayedeh",
            "picture": "https://e-cdns.dzcdn.net/hayedeh.jpg",
            "id": 222,
            "link": "https://www.deezer.com/artist/222"}], found
        titles = [t["title"] for t in found["tracks"]]
        # قوی اول؛ بی‌نشانه‌ها لایه‌ی ضعیفِ آخر لیست‌اند، نه حذف
        assert titles == ["Love Me", "Soghati", "Owned Song"], titles
        assert [t["mood_tier"] for t in found["tracks"]] == \
            ["strong", "weak", "weak"], found
        assert any("/top?limit=25" in u for u in calls), calls
        cache_keys = json.loads(cache.read_text(encoding="utf-8"))
        assert any(k.startswith("rec:v5:") for k in cache_keys), \
            cache_keys
        # بار دوم: کش توصیه (حال‌وهوا+خواننده‌های برتر) فوری، بدون شبکه
        calls.clear()
        start = time.perf_counter()
        again = engine.fetch_mood_discoveries(
            ["Googoosh"], songs, "love", cache_file=cache,
            fetcher=make_fetcher(calls))
        cached_ms = (time.perf_counter() - start) * 1000
        assert again == found and not calls, (again, calls)
        assert cached_ms < 100, cached_ms
        print(f"discoveries OK; first={first_ms:.0f}ms "
              f"cached={cached_ms:.1f}ms (<100ms)")


def test_discoveries_differ_per_mood_same_pool():
    # همان استخر Deezer برای غمگین و شاد: قوی‌ها جدا و اول لیست،
    # مخالف روشن حذف، بی‌نشانه‌ها فقط پرکننده‌ی ضعیف آخر تا ۵ تا.
    pool = {"data": [
        {"title": t, "artist": {"name": "Moein"}, "album": {},
         "link": f"https://www.deezer.com/track/{i}"}
        for i, t in enumerate(
            ["Khalegh", "Delam Gerefteh", "Soghoot", "Majnoon",
             "Shadi", "Jashn", "Malakeh"], 1)]}

    def fetcher(url):
        if "/search/artist" in url:
            return SEARCH
        if url.endswith("/related"):
            return {"data": [{"id": 222, "name": "Moein"}]}
        if "/top?" in url:
            return pool
        raise AssertionError(url)

    songs = [{"artist": "Googoosh", "title": "Tolou", "genre": "Pop",
              "status": "certain"}]
    sad = [t["title"] for t in engine.fetch_mood_discoveries(
        ["Googoosh"], songs, "sad", fetcher=fetcher)["tracks"]]
    happy = [t["title"] for t in engine.fetch_mood_discoveries(
        ["Googoosh"], songs, "happy", fetcher=fetcher)["tracks"]]
    assert sad[:2] == ["Delam Gerefteh", "Soghoot"], sad
    assert happy[:2] == ["Shadi", "Jashn"], happy
    assert len(sad) == len(happy) == 5, (sad, happy)
    assert sad != happy
    assert not set(sad[:2]) & set(happy[:2])  # قوی‌ها جدا
    assert "Shadi" not in sad and "Soghoot" not in happy
    # محلی هم: آهنگ غمگینِ پاپ در لیست شاد نمی‌آید
    local = [{"artist": "Moein", "title": "Delam Gerefteh",
              "genre": "Pop", "lyrics": "گریه و اشک و تنهایی",
              "status": "certain"},
             {"artist": "Andy", "title": "Jashn", "genre": "Pop",
              "lyrics": "شادی و خنده و رقص", "status": "certain"}]
    assert [x["title"] for x in engine.rank_mood_songs(local, "sad")] == \
        ["Delam Gerefteh"]
    assert [x["title"] for x in engine.rank_mood_songs(local, "happy")] == \
        ["Jashn"]
    # «همه» + پنجره‌ی تازه‌سازی + سقف دو آهنگ از هر خواننده
    many = [{"artist": f"A{i}", "title": f"Song {i}", "genre": "Pop",
             "status": "certain"} for i in range(8)]
    first = [x["title"] for x in engine.rank_mood_songs(
        many, "all", limit=5)]
    nxt = [x["title"] for x in engine.rank_mood_songs(
        many, "all", limit=5, offset=5)]
    assert len(first) == 5 and first != nxt, (first, nxt)
    dup_pool = {"data": [
        {"title": t, "artist": {"name": a}, "album": {},
         "link": f"https://www.deezer.com/track/{i}"}
        for i, (a, t) in enumerate(
            [("Moein", "Shadi"), ("Moein", "Jashn"), ("Moein", "Bahar"),
             ("Andy", "Shadi")], 1)]}
    def fetcher2(url):
        if "/search/artist" in url:
            return SEARCH
        if url.endswith("/related"):
            return {"data": [{"id": 222, "name": "Moein"}]}
        return dup_pool
    got = engine.fetch_mood_discoveries(
        ["Googoosh"], songs, "happy", fetcher=fetcher2)["tracks"]
    # سقف دو آهنگ Moein در گذر اول؛ Bahar در گذر پرکردن می‌آید و
    # Shadi خواننده‌ی دیگر تکراریِ اسمی است
    assert [t["title"] for t in got] == ["Shadi", "Jashn", "Bahar"], got
    print("discoveries+local differ per mood OK")


def _pool_fetcher(pool, related_name="Fresh"):
    def fetcher(url):
        if "/search/artist" in url:
            return {"data": [{"id": 111, "name": "Seed"}]}
        if url.endswith("/related"):
            return {"data": [{"id": 222, "name": related_name}]}
        if "/top?" in url:
            return {"data": [
                {"title": title, "artist": {"name": artist},
                 "album": {}, "link": f"https://www.deezer.com/track/{i}",
                 **extra}
                for i, (artist, title, extra) in enumerate(pool, 1)]}
        raise AssertionError(url)
    return fetcher


def test_discoveries_owned_excluded_and_backfilled_to_five():
    # داشته‌ها (دقیق/اسم تنها/feat/نسخه) اول استخرند؛ نامزدهای
    # بعدی جایشان را پر می‌کنند تا کشف‌ها به ۵ برسد، حتی از یک
    # خواننده (سقف دوتایی گذر اول + گذر پرکردن).
    songs = [{"artist": "Seed", "title": "Seed Song", "genre": "Pop",
              "status": "certain"},
             {"artist": "A1", "title": "My Song", "status": "certain"},
             {"artist": "A2", "title": "Second Song",
              "status": "certain"},
             {"artist": "A3", "title": "Third Song",
              "status": "certain"},
             {"artist": "A4", "title": "Fourth Song",
              "status": "certain"}]
    pool = [("A1", "My Song", {}),
            ("Someone Else", "My Song", {}),
            ("Someone", "Second Song (Live)", {}),
            ("A3 feat. X", "Third Song ft. Y", {}),
            ("X & A4", "Fourth Song - Remastered 2020", {}),
            ("A1", "Brand New By Owned Artist", {})]
    pool += [("Fresh", title, {}) for title in
             ("Alpha", "Beta", "Gamma", "Delta", "Epsilon", "Zeta")]
    found = engine.fetch_mood_discoveries(
        ["Seed"], songs, "happy", fetcher=_pool_fetcher(pool))
    titles = [t["title"] for t in found["tracks"]]
    assert titles == ["Alpha", "Beta", "Gamma", "Delta",
                      "Epsilon"], titles
    assert [a["name"] for a in found["related_artists"]] == ["Fresh"], found
    print("owned excluded + backfilled to 5 OK")


def test_discovery_tiers_medium_and_opposite():
    # متوسط: نزدیکی سبک بذر (Dance) یا سبک خود آهنگ؛ مخالف روشن
    # (اسم غمگین) در لیست شاد نمی‌آید؛ قوی اول است.
    songs = [{"artist": "Seed", "title": "Seed Song",
              "genre": "Dance", "status": "certain"}]
    pool = [("Fresh", "Sad Tears", {}),
            ("Fresh", "Plain One", {}),
            ("Fresh", "Happy Day", {})]
    tracks = engine.fetch_mood_discoveries(
        ["Seed"], songs, "happy", fetcher=_pool_fetcher(pool))["tracks"]
    assert [t["title"] for t in tracks] == \
        ["Happy Day", "Plain One"], tracks
    assert [t["mood_tier"] for t in tracks] == ["strong", "medium"]
    songs = [{"artist": "Seed", "title": "Seed Song", "genre": "Pop",
              "status": "certain"}]
    pool = [("Fresh", "Plain Weak", {}),
            ("Other", "Plain Genre", {"genre": "Dance"})]
    tracks = engine.fetch_mood_discoveries(
        ["Seed"], songs, "happy", fetcher=_pool_fetcher(pool))["tracks"]
    assert [t["title"] for t in tracks] == \
        ["Plain Genre", "Plain Weak"], tracks
    assert [t["mood_tier"] for t in tracks] == ["medium", "weak"]
    print("discovery tiers medium/weak + opposite exclusion OK")


def test_candidate_pool_size_and_related_five():
    # ۵ بذر (یکی همکاری feat که می‌شکند) -> ۶ جست‌وجو، از هرکدام
    # ۸ مشابه تازه، سقف کلی ۴۰ و top با limit=25؛ مشابه‌ها ۵ تازه.
    calls = []
    ids = {}

    def fetcher(url):
        calls.append(url)
        if "/search/artist" in url:
            query = urllib.parse.parse_qs(
                urllib.parse.urlparse(url).query)["q"][0]
            ids.setdefault(query, len(ids) + 1)
            return {"data": [{"id": ids[query], "name": query}]}
        if url.endswith("/related"):
            seed_id = int(url.rsplit("/", 2)[-2])
            data = [{"id": 9000 + seed_id, "name": "LibraryArtist"}]
            data += [{"id": seed_id * 100 + i,
                      "name": f"Rel{seed_id}-{i}"} for i in range(10)]
            return {"data": data}
        if "/top?" in url:
            artist_id = int(url.rsplit("/", 2)[-2].split("?")[0])
            return {"data": [{
                "title": f"Neutral {artist_id}",
                "artist": {"name": f"Fresh{artist_id}"}, "album": {},
                "link": "https://www.deezer.com/track/1"}]}
        raise AssertionError(url)

    songs = [{"artist": name, "title": f"Song {name}",
              "genre": "Pop", "status": "certain"}
             for name in ("Seed1", "Seed2", "Seed3", "Seed4",
                          "Seed5 feat. Partner", "LibraryArtist")]
    found = engine.fetch_mood_discoveries(
        ["Seed1", "Seed2", "Seed3", "Seed4", "Seed5 feat. Partner",
         "Seed6"], songs, "happy", fetcher=fetcher)
    searches = [u for u in calls if "/search/artist" in u]
    assert len(searches) == 6, searches  # Seed6 از سقف ۵ بذر بیرون
    assert any("Partner" in u for u in searches)
    assert not any("feat" in u for u in searches), searches
    tops = [u for u in calls if "/top?" in u]
    assert len(tops) == 40 and all("limit=25" in u for u in tops), tops
    assert len(found["related_artists"]) == 5, found
    assert "LibraryArtist" not in [a["name"] for a in found["related_artists"]]
    assert len(found["tracks"]) == 5, found
    print("candidate pool seeds/related/top + related 5 OK")


def test_local_tiered_fill_and_artists_fill():
    songs = [
        {"artist": "Andy", "title": "Jashn", "genre": "Pop",
         "lyrics": "شادی و خنده و رقص", "status": "certain"},
        {"artist": "Andy", "title": "Neutral Andy", "genre": "Rock",
         "status": "certain"},          # نزدیکی خواننده
        {"artist": "Sara", "title": "Neutral Sara", "genre": "Pop",
         "status": "certain"},          # نزدیکی سبک
        {"artist": "Mina", "title": "Plain Mina", "genre": "Classical",
         "status": "certain"},          # خنثی
        {"artist": "Nima", "title": "Plain Nima", "genre": "Jazz",
         "status": "certain"},          # خنثی
        {"artist": "Reza", "title": "Plain Reza", "genre": "Jazz",
         "status": "certain"},          # خنثی
        {"artist": "Omid", "title": "Sad Song", "genre": "Pop",
         "lyrics": "گریه و اشک و تنهایی", "status": "certain"},
    ]
    ranked = engine.rank_mood_songs(songs, "happy", limit=5)
    assert [s["title"] for s in ranked] == [
        "Jashn", "Neutral Andy", "Neutral Sara",
        "Plain Mina", "Plain Nima"], ranked
    full = engine.rank_mood_songs(songs, "happy", limit=10)
    assert "Sad Song" not in [s["title"] for s in full], full
    # خواننده‌ها: هم‌حال اول، بعد پرتکرارها تا ۵ پر می‌شود
    many = [{"artist": "Andy", "title": "Jashn", "genre": "Pop",
             "lyrics": "شادی و خنده", "status": "certain"}]
    for artist, count in (("Reza", 3), ("Sara", 2), ("Mina", 1),
                          ("Omid", 1)):
        many += [{"artist": artist, "title": f"Plain {artist} {i}",
                  "genre": "Pop", "status": "certain"}
                 for i in range(count)]
    assert engine.top_mood_artists(many, "happy", limit=5) == \
        ["Andy", "Reza", "Sara", "Mina", "Omid"]
    print("local tiered fill + artists fill OK")


def test_parallel_fetch_timing():
    # ۶ درخواست ۵۰ms موازی باید خیلی کمتر از ۳۰۰ms ترتیبی باشد
    urls = [f"https://api.deezer.com/artist/{i}/top?limit=5"
            for i in range(6)]
    calls = []
    start = time.perf_counter()
    out = engine._deezer_get_many(
        urls, fetcher=make_fetcher(calls, delay=0.05))
    elapsed_ms = (time.perf_counter() - start) * 1000
    assert len(out) == 6 and len(calls) == 6
    assert elapsed_ms < 200, elapsed_ms
    print(f"parallel fetch OK; 6x50ms in {elapsed_ms:.0f}ms")


def test_rank_timing():
    songs = [{"artist": f"Artist {i % 40}", "title": f"Love Song {i}",
              "genre": "Pop", "lyrics": "love happy dance " * 20,
              "status": "certain"} for i in range(500)]
    start = time.perf_counter()
    ranked = engine.rank_mood_songs(songs, "love")
    elapsed_ms = (time.perf_counter() - start) * 1000
    assert len(ranked) == 20
    start = time.perf_counter()
    engine.rank_mood_songs(songs, "happy")  # امتیازها کش شده‌اند
    cached_ms = (time.perf_counter() - start) * 1000
    assert cached_ms < 50, cached_ms
    print(f"rank 500 songs OK; first={elapsed_ms:.0f}ms "
          f"cached-scores={cached_ms:.1f}ms")


if __name__ == "__main__":
    test_mood_scores_keywords()
    test_junk_filtering()
    test_owned_filter_normalization()
    test_deezer_parsing()
    test_discoveries_pipeline_and_cache_timing()
    test_discoveries_differ_per_mood_same_pool()
    test_discoveries_owned_excluded_and_backfilled_to_five()
    test_discovery_tiers_medium_and_opposite()
    test_candidate_pool_size_and_related_five()
    test_local_tiered_fill_and_artists_fill()
    test_parallel_fetch_timing()
    test_rank_timing()
    assert engine.spotify_search_url("Moein Delam Gerefteh") == \
        "https://open.spotify.com/search/Moein%20Delam%20Gerefteh"
    assert engine.spotify_search_url("  Andy  ") == \
        "https://open.spotify.com/search/Andy"
    print("spotify url OK")
    print("ALL MOOD TESTS PASSED")
