# Third-party notices

TuneTag's own source code is licensed under the GNU General Public
License v3.0 (see [LICENSE](LICENSE)). It uses the third-party
components and services below, which remain under their own terms.

## Software components

| Component | Used in | License |
|---|---|---|
| [mutagen](https://github.com/quodlibet/mutagen) | Desktop tag reading/writing | GPL-2.0-or-later |
| [PySide6 / Qt](https://doc.qt.io/qtforpython-6/) | Desktop interface | LGPL-3.0 (or GPL / commercial) |
| [Flutter](https://flutter.dev/) | Android app | BSD-3-Clause |
| [cupertino_icons](https://pub.dev/packages/cupertino_icons) | Android icons | MIT |
| [Vazirmatn font](https://github.com/rastikerdar/vazirmatn) | Both apps | SIL OFL 1.1 (text in `desktop/fonts/OFL.txt` and `android/assets/fonts/OFL.txt`) |

When a built copy of TuneTag (for example `TuneTag.exe` or an APK) is
distributed, the license texts and notices of the bundled components
must accompany it, and the corresponding source code of TuneTag is
available in this repository.

## Data services

TuneTag is an independent project. It is not affiliated with, endorsed
by, or sponsored by Apple, the MetaBrainz Foundation, LRCLIB, or any
music service.

- **iTunes Search API** (Apple): used to look up song metadata and
  artwork. Apple, iTunes and Apple Music are trademarks of Apple Inc.
- **MusicBrainz** (MetaBrainz Foundation): core metadata is CC0.
  Requests identify TuneTag with a descriptive User-Agent and are
  rate-limited to about one per second.
- **Cover Art Archive**: album artwork remains the property of its
  respective rights holders.
- **LRCLIB**: lyrics are fetched at runtime for the user's own files.
  Lyrics remain the copyrighted work of their authors and publishers;
  TuneTag claims no rights over them and bundles no lyrics.

Cover artwork and lyrics fetched through these services are written
into the user's own music files at the user's request, for personal
use. TuneTag does not host, sell, or redistribute that content.
