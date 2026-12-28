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


if __name__ == "__main__":
    test_multi_folder_guard()
    test_taste()
    print("ALL PARITY TESTS PASSED")
