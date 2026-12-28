# -*- coding: utf-8 -*-
"""تست هم‌سطحی ویندوز با اندروید 1.2.0: چند پوشه + سلیقه‌ی من."""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import engine  # noqa: E402


def test_multi_folder_guard():
    with tempfile.TemporaryDirectory() as a, \
            tempfile.TemporaryDirectory() as b:
        folders = [a, b]
        assert engine.is_in_selected_folders(f"{a}/x.mp3", folders)
        assert engine.is_in_selected_folders(f"{b}/x.mp3", folders)
        assert not engine.is_in_selected_folders(f"{a}/sub/x.mp3", folders)
        assert not engine.is_in_selected_folders("/elsewhere/x.mp3", folders)
        # اعمال روی فایل بیرون پوشه رد می‌شود، فایل دست نمی‌خورد
        outside = Path(a).parent / "outside.mp3"
        result = engine.apply_rows(a, [{
            "file": "outside.mp3", "path": str(outside),
            "proposal": {"artist": "A", "title": "T"}}])
        assert result["applied"] == 0 and result["errors"]
    print("multi-folder guard OK")


def test_taste():
    songs = [
        {"artist": "Googoosh", "title": "A", "genre": "Pop",
         "year": "1975"},
        {"artist": "Googoosh", "title": "B", "genre": "Pop, Rock",
         "year": "1978"},
        {"artist": "داریوش", "title": "ج", "genre": "Pop", "year": "2001"},
    ]
    stats = engine.compute_taste(songs)
    assert stats["total"] == 3
    assert stats["artists"][0] == ("Googoosh", 2)
    assert stats["genres"][0] == ("Pop", 3)
    assert stats["decades"][0] == ("1970", 2)
    assert dict(stats["languages"])["انگلیسی/لاتین"] == 2
    assert "Googoosh" in stats["summary"]
    assert engine.compute_taste([])["summary"] == ""
    print("taste OK")



def test_taste_rereads_after_tag_change():
    # سلیقه کش ندارد: بعد از تغییر تگ، خواندن دوباره آمار جدید می‌دهد.
    from mutagen.id3 import ID3, TPE1, TIT2, TCON
    with tempfile.TemporaryDirectory() as d:
        import subprocess
        f = Path(d) / "song.mp3"
        subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i",
                        "sine=frequency=440:duration=1",
                        "-codec:a", "libmp3lame", str(f)],
                       check=True, capture_output=True)
        tags = ID3()
        tags.add(TPE1(encoding=3, text="Googosh"))
        tags.add(TIT2(encoding=3, text="Tolou"))
        tags.add(TCON(encoding=3, text="Rock"))
        tags.save(f)
        before = engine.compute_taste(engine.read_taste_songs([d]))
        assert before["artists"][0][0] == "Googosh"
        tags = ID3(f)
        tags["TPE1"] = TPE1(encoding=3, text="New Artist")
        tags["TCON"] = TCON(encoding=3, text="Pop")
        tags.save(f)
        after = engine.compute_taste(engine.read_taste_songs([d]))
        assert after["artists"][0][0] == "New Artist", after
        assert after["genres"][0][0] == "Pop", after
    print("taste reread OK")


def test_taste_uses_corrected_data_without_touching_file():
    # سلیقه با داده‌ی اصلاح‌شده حساب می‌شود ولی فایل دست نمی‌خورد.
    import hashlib
    from mutagen.id3 import ID3, TPE1, TIT2
    class FakeSearcher:
        def itunes_candidates(self, artist, title):
            return [{"artist": "Googoosh", "title": "Tolou",
                     "album": "", "year": "1995", "genre": "Pop",
                     "track": "", "artwork_url": "", "source_url": "",
                     "duration": 1.0, "via": "iTunes"}]
        def musicbrainz_candidates(self, artist, title):
            return []
        def save_cache(self):
            pass
    with tempfile.TemporaryDirectory() as d:
        import subprocess
        f = Path(d) / "Googosh - Tolou.mp3"
        subprocess.run(["ffmpeg", "-y", "-f", "lavfi", "-i",
                        "sine=frequency=440:duration=1",
                        "-codec:a", "libmp3lame", str(f)],
                       check=True, capture_output=True)
        tags = ID3()
        tags.add(TPE1(encoding=3, text="Googosh"))
        tags.add(TIT2(encoding=3, text="Tolou"))
        tags.save(f)
        before = hashlib.sha256(f.read_bytes()).hexdigest()
        songs = engine.read_taste_songs([d], searcher=FakeSearcher())
        stats = engine.compute_taste(songs)
        assert stats["artists"][0][0] == "Googoosh", stats
        assert stats["genres"][0][0] == "Pop", stats
        assert stats["decades"][0][0] == "1990", stats
        assert hashlib.sha256(f.read_bytes()).hexdigest() == before
        assert f.exists()  # تغییر نام هم نشده
    print("taste corrected-data OK")


if __name__ == "__main__":
    test_multi_folder_guard()
    test_taste()
    test_taste_rereads_after_tag_change()
    test_taste_uses_corrected_data_without_touching_file()
    print("ALL PARITY TESTS PASSED")
