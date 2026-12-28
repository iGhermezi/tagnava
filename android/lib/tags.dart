// TagNava — Copyright (C) 2026 Matin Zahedi
// Licensed under the GNU General Public License v3.0; see LICENSE.
// Pure-Dart audio tag IO for TagNava Android.
//
// No Flutter, no pub packages: only dart:io / dart:convert / dart:typed_data.
// Mirrors the desktop reference (music-fixer/engine.py, mutagen behaviour):
//   sniff_format / read_file_info / _extract_cover / _extract_lyrics /
//   _write_tags semantics.
//
// Write semantics (same as desktop _write_tags):
//   meta keys: artist/title/album/year/genre/track.
//   Non-empty value  -> set field.
//   Empty / missing  -> leave field, unless clearMissing=true -> remove it.
//   cover:  null = leave, empty list = remove, bytes = replace.
//   lyrics: null = leave, '' = remove, text = replace.
//
// Files are read fully into memory (fine for songs) and written back
// atomically-ish: temp file in the same directory, then rename over.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Real format from magic bytes, same rules as engine.py sniff_format.
/// [head] should be at least the first 16 bytes (shorter is tolerated).
String? sniffFormat(List<int> head) {
  bool startsWith(List<int> magic) {
    if (head.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (head[i] != magic[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0x66, 0x4C, 0x61, 0x43])) return 'flac'; // fLaC
  if (head.length >= 12 &&
      head[4] == 0x66 && // f
      head[5] == 0x74 && // t
      head[6] == 0x79 && // y
      head[7] == 0x70) {
    // p
    return 'm4a';
  }
  if (startsWith(const [0x49, 0x44, 0x33])) return 'mp3'; // ID3
  if (head.length >= 2 && head[0] == 0xFF && (head[1] & 0xE0) == 0xE0) {
    return 'mp3';
  }
  return null;
}

class TagData {
  String? artist;
  String? title;
  String? album;
  String? year;
  String? genre;
  String? track;
  String? lyrics;
  List<int>? coverBytes;
  // حضور فریم/بلاک کاور، حتی اگر بایت‌هایش قابل استخراج نباشد؛
  // مثل دسکتاپ که وجود APIC/covr/picture را کافی می‌داند.
  bool coverPresent = false;
  double duration = 0; // seconds

  TagData({
    this.artist,
    this.title,
    this.album,
    this.year,
    this.genre,
    this.track,
    this.lyrics,
    this.coverBytes,
    this.duration = 0,
  });

  bool get hasCover =>
      coverPresent || (coverBytes != null && coverBytes!.isNotEmpty);
  bool get hasLyrics => lyrics != null && lyrics!.trim().isNotEmpty;
}

Future<TagData> readTags(String path, String format) async {
  final bytes = await File(path).readAsBytes();
  switch (format) {
    case 'mp3':
      return _readMp3(bytes);
    case 'flac':
      return _readFlac(bytes);
    case 'm4a':
      return _readM4a(bytes);
    default:
      throw ArgumentError('unsupported format: $format');
  }
}

Future<void> writeTags(
  String path,
  String format,
  Map<String, String> meta, {
  List<int>? cover,
  String? lyrics,
  bool clearMissing = false,
}) async {
  final bytes = await File(path).readAsBytes();
  final Uint8List out;
  switch (format) {
    case 'mp3':
      out = _writeMp3(bytes, meta, cover, lyrics, clearMissing);
      break;
    case 'flac':
      out = _writeFlac(bytes, meta, cover, lyrics, clearMissing);
      break;
    case 'm4a':
      out = _writeM4a(bytes, meta, cover, lyrics, clearMissing);
      break;
    default:
      throw ArgumentError('unsupported format: $format');
  }
  await _atomicWrite(path, out);
}

Future<void> _atomicWrite(String path, Uint8List bytes) async {
  final tmp =
      File('$path.tunetag-tmp-$pid-${DateTime.now().microsecondsSinceEpoch}');
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    if (await tmp.length() != bytes.length) {
      throw const FileSystemException('نوشتن فایل ناقص ماند');
    }
    try {
      await tmp.rename(path);
    } on FileSystemException {
      // هرگز فایل اصلی را اول پاک نکن؛ روی همان فایل کپی کن.
      await tmp.copy(path);
      await tmp.delete();
    }
    if (!await File(path).exists() || await File(path).length() == 0) {
      throw const FileSystemException('فایل بعد از نوشتن پیدا نشد');
    }
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    rethrow;
  }
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

enum _Action { leave, set, remove }

class _FieldOp {
  final _Action action;
  final String? value;
  const _FieldOp(this.action, [this.value]);
}

_FieldOp _metaOp(Map<String, String> meta, String field, bool clearMissing) {
  final v = meta[field];
  if (v != null && v.isNotEmpty) return _FieldOp(_Action.set, v);
  return _FieldOp(clearMissing ? _Action.remove : _Action.leave);
}

int _u16be(List<int> b, int o) => (b[o] << 8) | b[o + 1];
int _u24be(List<int> b, int o) => (b[o] << 16) | (b[o + 1] << 8) | b[o + 2];
int _u32be(List<int> b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
int _u32le(List<int> b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

List<int> _be16(int v) => [(v >> 8) & 0xFF, v & 0xFF];
List<int> _be24(int v) => [(v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
List<int> _be32(int v) =>
    [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
List<int> _le32(int v) =>
    [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];

String _latin1(List<int> b, [int start = 0, int? end]) =>
    String.fromCharCodes(b.sublist(start, end));

String _utf8(List<int> b, [int start = 0, int? end]) =>
    utf8.decode(b.sublist(start, end), allowMalformed: true);

bool _isPng(List<int> b) =>
    b.length >= 8 &&
    b[0] == 0x89 &&
    b[1] == 0x50 &&
    b[2] == 0x4E &&
    b[3] == 0x47 &&
    b[4] == 0x0D &&
    b[5] == 0x0A &&
    b[6] == 0x1A &&
    b[7] == 0x0A;

String? _clean(String? s) {
  if (s == null) return null;
  final t = s.replaceAll('\u0000', '').trim();
  return t.isEmpty ? null : t;
}

/// Decode an ID3 text payload body (without the encoding byte).
/// Returns the first NUL-separated value.
String _decodeId3Text(List<int> body, int encoding) {
  String s;
  switch (encoding) {
    case 0:
      s = _latin1(body);
      break;
    case 3:
      s = _utf8(body);
      break;
    case 2:
      s = _decodeUtf16(body, bigEndian: true);
      break;
    case 1:
    default:
      if (body.length >= 2 && body[0] == 0xFE && body[1] == 0xFF) {
        s = _decodeUtf16(body.sublist(2), bigEndian: true);
      } else if (body.length >= 2 && body[0] == 0xFF && body[1] == 0xFE) {
        s = _decodeUtf16(body.sublist(2), bigEndian: false);
      } else {
        s = _decodeUtf16(body, bigEndian: false);
      }
      break;
  }
  // Multiple values are NUL-separated (v2.4) or slash-separated (v2.3);
  // desktop effectively surfaces the first.
  final parts = s.split('\u0000').where((p) => p.trim().isNotEmpty);
  return parts.isEmpty ? '' : parts.first;
}

String _decodeUtf16(List<int> b, {required bool bigEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < b.length; i += 2) {
    units.add(bigEndian ? (b[i] << 8) | b[i + 1] : b[i] | (b[i + 1] << 8));
  }
  return String.fromCharCodes(units);
}

/// UTF-16LE with BOM (ID3 encoding 1), like mutagen writing v2.3.
List<int> _encodeUtf16Bom(String s) {
  final out = <int>[0xFF, 0xFE];
  for (final unit in s.codeUnits) {
    out.add(unit & 0xFF);
    out.add((unit >> 8) & 0xFF);
  }
  return out;
}

/// Index just past a string terminator inside an ID3 frame body, starting
/// the search at [start]. Encoding 1/2 use a double-NUL terminator aligned
/// to [start]; 0/3 use a single NUL. Returns body.length if none found.
int _id3TerminatorEnd(List<int> body, int start, int encoding) {
  if (encoding == 1 || encoding == 2) {
    for (var i = start; i + 1 < body.length; i += 2) {
      if (body[i] == 0 && body[i + 1] == 0) return i + 2;
    }
    return body.length;
  }
  for (var i = start; i < body.length; i++) {
    if (body[i] == 0) return i + 1;
  }
  return body.length;
}

// ---------------------------------------------------------------------------
// MP3 / ID3v2.3 + ID3v2.4 (read), ID3v2.3 UTF-16 (write, like mutagen
// save(v2_version=3))
// ---------------------------------------------------------------------------

class _Id3Frame {
  final String id;
  final int flags;
  final Uint8List payload;
  _Id3Frame(this.id, this.flags, this.payload);
}

class _Id3Tag {
  final int version; // major: 3 or 4 (0 = no tag)
  final List<_Id3Frame> frames;
  final int audioStart; // offset of first byte after the tag
  _Id3Tag(this.version, this.frames, this.audioStart);
}

int _synchsafe(List<int> b, int o) =>
    ((b[o] & 0x7F) << 21) |
    ((b[o + 1] & 0x7F) << 14) |
    ((b[o + 2] & 0x7F) << 7) |
    (b[o + 3] & 0x7F);

List<int> _synchsafeBytes(int v) => [
      (v >> 21) & 0x7F,
      (v >> 14) & 0x7F,
      (v >> 7) & 0x7F,
      v & 0x7F,
    ];

_Id3Tag _parseId3(Uint8List bytes) {
  if (bytes.length < 10 ||
      bytes[0] != 0x49 || // I
      bytes[1] != 0x44 || // D
      bytes[2] != 0x33) {
    // 3
    return _Id3Tag(0, const [], 0);
  }
  final major = bytes[3];
  final headerFlags = bytes[5];
  final tagSize = _synchsafe(bytes, 6);
  var audioStart = 10 + tagSize;
  if (major == 4 && (headerFlags & 0x10) != 0) audioStart += 10; // footer
  if (audioStart > bytes.length) audioStart = bytes.length;
  if (major != 3 && major != 4) {
    // ID3v2.2 and others: tag is skipped (audio preserved on write) but
    // frames are not parsed; writing replaces it with a v2.3 tag.
    return _Id3Tag(major, const [], audioStart);
  }

  var body = bytes.sublist(
      10, 10 + tagSize > bytes.length ? bytes.length : 10 + tagSize);
  if ((headerFlags & 0x80) != 0) {
    // Whole-tag unsynchronisation (v2.3 style): FF 00 -> FF.
    final out = <int>[];
    for (var i = 0; i < body.length; i++) {
      out.add(body[i]);
      if (body[i] == 0xFF && i + 1 < body.length && body[i + 1] == 0x00) {
        i++; // drop stuffed zero
      }
    }
    body = Uint8List.fromList(out);
  }

  var pos = 0;
  if ((headerFlags & 0x40) != 0 && body.length >= 4) {
    // Extended header.
    if (major == 4) {
      pos = _synchsafe(body, 0); // size includes itself
    } else {
      pos = 4 + _u32be(body, 0); // size excludes the size field
    }
  }

  final frames = <_Id3Frame>[];
  while (pos + 10 <= body.length) {
    final idBytes = body.sublist(pos, pos + 4);
    if (idBytes.every((c) => c == 0)) break; // padding
    final validId = idBytes
        .every((c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39));
    if (!validId) break;
    final id = _latin1(idBytes);
    final size = major == 4 ? _synchsafe(body, pos + 4) : _u32be(body, pos + 4);
    final flags = _u16be(body, pos + 8);
    if (size < 0 || pos + 10 + size > body.length) break;
    frames.add(_Id3Frame(id, flags,
        Uint8List.fromList(body.sublist(pos + 10, pos + 10 + size))));
    pos += 10 + size;
  }
  return _Id3Tag(major, frames, audioStart);
}

String? _id3TextFrame(_Id3Tag tag, List<String> ids) {
  for (final id in ids) {
    for (final f in tag.frames) {
      if (f.id == id && f.payload.isNotEmpty) {
        final s = _clean(_decodeId3Text(f.payload.sublist(1), f.payload[0]));
        if (s != null) return s;
      }
    }
  }
  return null;
}

String? _cleanGenre(String? g) {
  if (g == null) return null;
  // "(17)Rock" -> "Rock", "(RX)" -> "Remix", "(CR)" -> "Cover".
  // A bare numeric code like "(17)" is returned as-is (no genre table).
  final m = RegExp(r'^\((\d+|RX|CR)\)(.*)$').firstMatch(g);
  if (m != null) {
    final rest = m.group(2)!.trim();
    if (rest.isNotEmpty) return rest;
    if (m.group(1) == 'RX') return 'Remix';
    if (m.group(1) == 'CR') return 'Cover';
  }
  return g;
}

TagData _readMp3(Uint8List bytes) {
  final tag = _parseId3(bytes);
  final data = TagData();
  data.title = _id3TextFrame(tag, ['TIT2']);
  data.artist = _id3TextFrame(tag, ['TPE1']);
  data.album = _id3TextFrame(tag, ['TALB']);
  data.year = _id3TextFrame(tag, ['TDRC', 'TYER']);
  data.genre = _cleanGenre(_id3TextFrame(tag, ['TCON']));
  data.track = _id3TextFrame(tag, ['TRCK']);

  for (final f in tag.frames) {
    if (f.id == 'APIC' && f.payload.isNotEmpty) {
      data.coverPresent = true;
    }
    if (f.id == 'APIC' && data.coverBytes == null && f.payload.length > 4) {
      final enc = f.payload[0];
      var p = _id3TerminatorEnd(f.payload, 1, 0); // MIME, latin1, NUL-term
      if (p < f.payload.length) {
        p += 1; // picture type
        p = _id3TerminatorEnd(f.payload, p, enc); // description
        if (p < f.payload.length) {
          data.coverBytes = f.payload.sublist(p);
        }
      }
    } else if (f.id == 'USLT' && data.lyrics == null && f.payload.length > 4) {
      final enc = f.payload[0];
      final p = _id3TerminatorEnd(f.payload, 4, enc); // lang(3) + desc
      if (p <= f.payload.length) {
        final text = _decodeId3Text(f.payload.sublist(p), enc);
        // Lyrics keep their line breaks; only trailing NULs go. Note the
        // multi-value split in _decodeId3Text: lyrics contain no NULs in
        // practice, so this is the full text.
        if (text.trim().isNotEmpty) data.lyrics = text;
      }
    }
  }
  data.duration = _mp3Duration(bytes, tag.audioStart);
  return data;
}

Uint8List _writeMp3(Uint8List bytes, Map<String, String> meta, List<int>? cover,
    String? lyrics, bool clearMissing) {
  final tag = _parseId3(bytes);
  final audio = bytes.sublist(tag.audioStart);

  const managed = {
    'TIT2',
    'TPE1',
    'TALB',
    'TDRC',
    'TYER',
    'TCON',
    'TRCK',
    'APIC',
    'USLT'
  };

  _Id3Frame textFrame(String id, String value) =>
      _Id3Frame(id, 0, Uint8List.fromList([1, ..._encodeUtf16Bom(value)]));

  final out = <_Id3Frame>[];

  // Text fields, in desktop _write_tags order. Year is written as TYER:
  // mutagen converts TDRC -> TYER when saving v2.3.
  final fields = <(String, String)>[
    ('title', 'TIT2'),
    ('artist', 'TPE1'),
    ('album', 'TALB'),
    ('year', 'TYER'),
    ('genre', 'TCON'),
    ('track', 'TRCK'),
  ];
  for (final (field, frameId) in fields) {
    final op = _metaOp(meta, field, clearMissing);
    switch (op.action) {
      case _Action.set:
        var value = op.value!;
        if (field == 'year' && value.length > 4) {
          // TYER holds a 4-digit year; keep the year part of a full date.
          final m = RegExp(r'^\d{4}').firstMatch(value);
          if (m != null) value = m.group(0)!;
        }
        out.add(textFrame(frameId, value));
        break;
      case _Action.remove:
        break;
      case _Action.leave:
        if (field == 'year') {
          // Keep TYER if present, else convert TDRC -> TYER (year part).
          final tyer = tag.frames.where((f) => f.id == 'TYER');
          if (tyer.isNotEmpty) {
            out.addAll(tyer);
          } else {
            final tdrc = _id3TextFrame(tag, ['TDRC']);
            if (tdrc != null) {
              final m = RegExp(r'^\d{4}').firstMatch(tdrc);
              out.add(textFrame('TYER', m?.group(0) ?? tdrc));
            }
          }
        } else {
          out.addAll(tag.frames.where((f) => f.id == frameId));
        }
        break;
    }
  }

  // Cover.
  if (cover == null) {
    out.addAll(tag.frames.where((f) => f.id == 'APIC'));
  } else if (cover.isNotEmpty) {
    final mime = _isPng(cover) ? 'image/png' : 'image/jpeg';
    final payload = BytesBuilder()
      ..addByte(1) // UTF-16
      ..add(mime.codeUnits)
      ..addByte(0)
      ..addByte(3) // front cover
      ..add(_encodeUtf16Bom('Cover'))
      ..add([0, 0]) // description terminator
      ..add(cover);
    out.add(_Id3Frame('APIC', 0, payload.toBytes()));
  } // empty list -> drop all APIC

  // Lyrics.
  if (lyrics == null) {
    out.addAll(tag.frames.where((f) => f.id == 'USLT'));
  } else if (lyrics.isNotEmpty) {
    final payload = BytesBuilder()
      ..addByte(1)
      ..add('eng'.codeUnits)
      ..add(_encodeUtf16Bom(''))
      ..add([0, 0])
      ..add(_encodeUtf16Bom(lyrics));
    out.add(_Id3Frame('USLT', 0, payload.toBytes()));
  } // '' -> drop all USLT

  // Unknown frames preserved byte-exact (payload + flags); only the frame
  // size field is re-encoded as plain v2.3 uint32 instead of v2.4 synchsafe.
  // TDOR (v2.4 original release date) becomes TORY, as mutagen does.
  for (final f in tag.frames) {
    if (managed.contains(f.id)) continue;
    if (f.id == 'TDOR' && tag.version == 4) {
      final text = f.payload.isEmpty
          ? null
          : _clean(_decodeId3Text(f.payload.sublist(1), f.payload[0]));
      if (text != null) {
        final m = RegExp(r'^\d{4}').firstMatch(text);
        out.add(textFrame('TORY', m?.group(0) ?? text));
        continue;
      }
    }
    out.add(f);
  }

  final body = BytesBuilder();
  for (final f in out) {
    body
      ..add(f.id.codeUnits)
      ..add(_be32(f.payload.length))
      ..add(_be16(f.flags))
      ..add(f.payload);
  }
  final bodyBytes = body.toBytes();
  final result = BytesBuilder()
    ..add('ID3'.codeUnits)
    ..add([3, 0, 0]) // v2.3.0, no flags
    ..add(_synchsafeBytes(bodyBytes.length))
    ..add(bodyBytes)
    ..add(audio);
  return result.toBytes();
}

// --- MP3 duration -----------------------------------------------------------

const _bitratesV1 = [
  // Layer I, II, III (kbps), index 1..14
  [32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
  [32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
  [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
];
const _bitratesV2 = [
  [32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
  [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
];
const _sampleRates = {
  3: [44100, 48000, 32000], // MPEG-1
  2: [22050, 24000, 16000], // MPEG-2
  0: [11025, 12000, 8000], // MPEG-2.5
};

class _MpegFrame {
  final int offset;
  final int version; // 3=MPEG1, 2=MPEG2, 0=MPEG2.5
  final int layer; // 1,2,3
  final int bitrate; // bps
  final int sampleRate;
  final int padding;
  final bool mono;
  final int frameLength;
  _MpegFrame(this.offset, this.version, this.layer, this.bitrate,
      this.sampleRate, this.padding, this.mono, this.frameLength);
  int get samplesPerFrame =>
      layer == 1 ? 384 : (layer == 2 || version == 3 ? 1152 : 576);
}

_MpegFrame? _parseMpegHeader(Uint8List b, int o) {
  if (o + 4 > b.length) return null;
  final h = _u32be(b, o);
  if ((h >> 21) & 0x7FF != 0x7FF) return null; // sync
  final version = (h >> 19) & 3;
  if (version == 1) return null; // reserved
  final layerBits = (h >> 17) & 3;
  if (layerBits == 0) return null; // reserved
  final layer = 4 - layerBits; // 3->I, 2->II, 1->III
  final brIndex = (h >> 12) & 0xF;
  if (brIndex == 0 || brIndex == 15) return null; // free/bad
  final srIndex = (h >> 10) & 3;
  if (srIndex == 3) return null;
  final padding = (h >> 9) & 1;
  final channelMode = (h >> 6) & 3;
  final kbps =
      (version == 3 ? _bitratesV1 : _bitratesV2)[layer - 1][brIndex - 1];
  final bitrate = kbps * 1000;
  final sampleRate = _sampleRates[version]![srIndex];
  int frameLength;
  if (layer == 1) {
    frameLength = ((12 * bitrate ~/ sampleRate) + padding) * 4;
  } else if (layer == 3 && version != 3) {
    frameLength = 72 * bitrate ~/ sampleRate + padding;
  } else {
    frameLength = 144 * bitrate ~/ sampleRate + padding;
  }
  if (frameLength < 4) return null;
  return _MpegFrame(o, version, layer, bitrate, sampleRate, padding,
      channelMode == 3, frameLength);
}

/// End of the audio stream: strip ID3v1 (128B "TAG") and APEv2 tags.
int _mp3AudioEnd(Uint8List b, int audioStart) {
  var end = b.length;
  if (end - audioStart >= 128 &&
      b[end - 128] == 0x54 && // T
      b[end - 127] == 0x41 && // A
      b[end - 126] == 0x47) {
    // G
    end -= 128;
  }
  // APEv2 footer: "APETAGEX" + version + size + count + flags + reserved.
  if (end - audioStart >= 32 && _latin1(b, end - 32, end - 24) == 'APETAGEX') {
    final tagSize = _u32le(b, end - 32 + 12); // incl. footer, excl. header
    final flags = _u32le(b, end - 32 + 20);
    final hasHeader = (flags & (1 << 31)) != 0;
    final total = tagSize + (hasHeader ? 32 : 0);
    if (total > 0 && end - total >= audioStart) end -= total;
  }
  return end;
}

double _mp3Duration(Uint8List bytes, int audioStart) {
  final end = _mp3AudioEnd(bytes, audioStart);
  // Find the first valid MPEG frame (validate the following frame sync
  // when possible, to avoid false syncs in junk before the stream).
  _MpegFrame? first;
  for (var o = audioStart; o + 4 <= end; o++) {
    if (bytes[o] != 0xFF || (bytes[o + 1] & 0xE0) != 0xE0) continue;
    final f = _parseMpegHeader(bytes, o);
    if (f == null) continue;
    final next = o + f.frameLength;
    if (next + 4 <= end && _parseMpegHeader(bytes, next) == null) {
      // Xing/Info frames can have odd lengths in some encoders; accept the
      // frame anyway if it carries a Xing/Info header.
      if (!_hasXing(bytes, f)) continue;
    }
    first = f;
    break;
  }
  if (first == null) return 0;

  // Xing / Info header: frame count gives an exact duration.
  final xingOff = first.offset +
      4 +
      (first.version == 3 ? (first.mono ? 17 : 32) : (first.mono ? 9 : 17));
  if (xingOff + 8 <= end) {
    final magic = _latin1(bytes, xingOff, xingOff + 4);
    if (magic == 'Xing' || magic == 'Info') {
      final flags = _u32be(bytes, xingOff + 4);
      if ((flags & 1) != 0 && xingOff + 12 <= end) {
        final frames = _u32be(bytes, xingOff + 8);
        if (frames > 0) {
          return frames * first.samplesPerFrame / first.sampleRate;
        }
      }
    }
  }
  // VBRI header (Fraunhofer), fixed offset 36 from frame start.
  final vbriOff = first.offset + 36;
  if (vbriOff + 18 <= end && _latin1(bytes, vbriOff, vbriOff + 4) == 'VBRI') {
    final frames = _u32be(bytes, vbriOff + 14);
    if (frames > 0) {
      return frames * first.samplesPerFrame / first.sampleRate;
    }
  }
  // Estimate from first-frame bitrate and audio byte length. Exact for CBR;
  // approximate for VBR without a Xing header.
  final audioBytes = end - first.offset;
  return audioBytes * 8 / first.bitrate;
}

bool _hasXing(Uint8List b, _MpegFrame f) {
  final off =
      f.offset + 4 + (f.version == 3 ? (f.mono ? 17 : 32) : (f.mono ? 9 : 17));
  if (off + 4 > b.length) return false;
  final magic = _latin1(b, off, off + 4);
  return magic == 'Xing' || magic == 'Info';
}

// ---------------------------------------------------------------------------
// FLAC: STREAMINFO / VORBIS_COMMENT / PICTURE metadata blocks
// ---------------------------------------------------------------------------

class _FlacBlock {
  final int type;
  final Uint8List data;
  _FlacBlock(this.type, this.data);
}

class _FlacFile {
  final List<_FlacBlock> blocks;
  final int audioStart;
  _FlacFile(this.blocks, this.audioStart);
}

_FlacFile _parseFlac(Uint8List bytes) {
  if (bytes.length < 4 || _latin1(bytes, 0, 4) != 'fLaC') {
    throw const FormatException('not a FLAC file (missing fLaC marker)');
  }
  final blocks = <_FlacBlock>[];
  var pos = 4;
  while (true) {
    if (pos + 4 > bytes.length) {
      throw const FormatException('truncated FLAC metadata');
    }
    final header = bytes[pos];
    final isLast = (header & 0x80) != 0;
    final type = header & 0x7F;
    final length = _u24be(bytes, pos + 1);
    if (pos + 4 + length > bytes.length) {
      throw const FormatException('truncated FLAC metadata block');
    }
    blocks.add(_FlacBlock(
        type, Uint8List.fromList(bytes.sublist(pos + 4, pos + 4 + length))));
    pos += 4 + length;
    if (isLast) break;
  }
  if (blocks.isEmpty || blocks.first.type != 0) {
    throw const FormatException('FLAC file without STREAMINFO first');
  }
  return _FlacFile(blocks, pos);
}

/// (vendor, entries) from a VORBIS_COMMENT block body.
(String, List<(String, String)>) _parseVorbisComment(Uint8List d) {
  var pos = 0;
  int readLen() {
    if (pos + 4 > d.length) throw const FormatException('bad vorbis comment');
    final v = _u32le(d, pos);
    pos += 4;
    return v;
  }

  final vendorLen = readLen();
  if (pos + vendorLen > d.length) {
    throw const FormatException('bad vorbis comment vendor');
  }
  final vendor = _utf8(d, pos, pos + vendorLen);
  pos += vendorLen;
  final count = readLen();
  final entries = <(String, String)>[];
  for (var i = 0; i < count; i++) {
    final len = readLen();
    if (pos + len > d.length) {
      throw const FormatException('bad vorbis comment entry');
    }
    final s = _utf8(d, pos, pos + len);
    pos += len;
    final eq = s.indexOf('=');
    if (eq > 0) entries.add((s.substring(0, eq), s.substring(eq + 1)));
  }
  return (vendor, entries);
}

Uint8List _buildVorbisComment(String vendor, List<(String, String)> entries) {
  final b = BytesBuilder();
  final vendorBytes = utf8.encode(vendor);
  b
    ..add(_le32(vendorBytes.length))
    ..add(vendorBytes)
    ..add(_le32(entries.length));
  for (final (key, value) in entries) {
    final entry = utf8.encode('$key=$value');
    b
      ..add(_le32(entry.length))
      ..add(entry);
  }
  return b.toBytes();
}

Uint8List? _flacPictureData(Uint8List d) {
  // type(4) mimeLen(4) mime descLen(4) desc w/h/depth/colors(16)
  // dataLen(4) data
  var pos = 0;
  int read32() {
    if (pos + 4 > d.length) throw const FormatException('bad picture block');
    final v = _u32be(d, pos);
    pos += 4;
    return v;
  }

  read32(); // picture type
  final mimeLen = read32();
  pos += mimeLen;
  final descLen = read32();
  pos += descLen;
  pos += 16;
  final dataLen = read32();
  if (pos + dataLen > d.length) {
    throw const FormatException('bad picture block data');
  }
  return Uint8List.fromList(d.sublist(pos, pos + dataLen));
}

int _flacPictureType(Uint8List d) => d.length >= 4 ? _u32be(d, 0) : -1;

Uint8List _buildFlacPicture(List<int> cover) {
  final mime = _isPng(cover) ? 'image/png' : 'image/jpeg';
  final b = BytesBuilder()
    ..add(_be32(3)) // front cover
    ..add(_be32(mime.length))
    ..add(mime.codeUnits)
    ..add(_be32(0)) // description
    ..add(_be32(0)) // width
    ..add(_be32(0)) // height
    ..add(_be32(0)) // depth
    ..add(_be32(0)) // colors
    ..add(_be32(cover.length))
    ..add(cover);
  return b.toBytes();
}

TagData _readFlac(Uint8List bytes) {
  final flac = _parseFlac(bytes);
  final data = TagData();

  final si = flac.blocks.first.data;
  if (si.length >= 18) {
    final sampleRate = (si[10] << 12) | (si[11] << 4) | (si[12] >> 4);
    final totalSamples = ((si[13] & 0x0F) << 32) | _u32be(si, 14);
    if (sampleRate > 0 && totalSamples > 0) {
      data.duration = totalSamples / sampleRate;
    }
  }

  final comments = <String, String>{};
  Uint8List? cover;
  Uint8List? anyCover;
  for (final block in flac.blocks) {
    if (block.type == 4) {
      final (_, entries) = _parseVorbisComment(block.data);
      for (final (key, value) in entries) {
        comments.putIfAbsent(key.toLowerCase(), () => value);
      }
    } else if (block.type == 6) {
      data.coverPresent = true;
      try {
        final pic = _flacPictureData(block.data);
        anyCover ??= pic;
        if (_flacPictureType(block.data) == 3) cover ??= pic;
      } on FormatException {
        // بلاک کاور هست ولی خراب است؛ خواندن بقیه‌ی تگ‌ها ادامه یابد.
      }
    }
  }
  data.title = _clean(comments['title']);
  data.artist = _clean(comments['artist']);
  data.album = _clean(comments['album']);
  data.year = _clean(comments['date'] ?? comments['year']);
  data.genre = _clean(comments['genre']);
  data.track = _clean(comments['tracknumber'] ?? comments['track']);
  final lyrics = comments['lyrics'] ?? comments['unsyncedlyrics'];
  if (lyrics != null && lyrics.trim().isNotEmpty) data.lyrics = lyrics;
  data.coverBytes = cover ?? anyCover;
  return data;
}

Uint8List _writeFlac(Uint8List bytes, Map<String, String> meta,
    List<int>? cover, String? lyrics, bool clearMissing) {
  final flac = _parseFlac(bytes);
  final audio = bytes.sublist(flac.audioStart);

  // field -> vorbis keys that represent it (first is canonical on write;
  // aliases are removed when the field is set or cleared so a stale alias
  // cannot resurrect the old value on read).
  const fieldKeys = <String, List<String>>{
    'title': ['title'],
    'artist': ['artist'],
    'album': ['album'],
    'year': ['date', 'year'],
    'genre': ['genre'],
    'track': ['tracknumber', 'track'],
  };

  // Existing comment entries (unknown keys preserved, order preserved).
  var vendor = 'TagNava';
  var entries = <(String, String)>[];
  var hadComment = false;
  for (final block in flac.blocks) {
    if (block.type == 4 && !hadComment) {
      final parsed = _parseVorbisComment(block.data);
      vendor = parsed.$1;
      entries = List.of(parsed.$2);
      hadComment = true;
    }
  }

  void applyField(List<String> keys, _FieldOp op) {
    if (op.action == _Action.leave) return;
    entries.removeWhere((e) => keys.contains(e.$1.toLowerCase()));
    if (op.action == _Action.set) entries.add((keys.first, op.value!));
  }

  fieldKeys.forEach((field, keys) {
    applyField(keys, _metaOp(meta, field, clearMissing));
  });
  if (lyrics != null) {
    applyField(
        ['lyrics', 'unsyncedlyrics'],
        lyrics.isEmpty
            ? const _FieldOp(_Action.remove)
            : _FieldOp(_Action.set, lyrics));
  }

  // Rebuild blocks: STREAMINFO first, PADDING dropped, unknown blocks
  // preserved byte-exact, comment replaced in place (or inserted after
  // STREAMINFO), picture blocks per cover action.
  final outBlocks = <_FlacBlock>[];
  var commentPlaced = false;
  var picturePlaced = false;
  for (final block in flac.blocks) {
    switch (block.type) {
      case 1: // PADDING: dropped
        break;
      case 4: // VORBIS_COMMENT
        if (!commentPlaced) {
          outBlocks.add(_FlacBlock(4, _buildVorbisComment(vendor, entries)));
          commentPlaced = true;
        }
        // Extra comment blocks (non-standard) are dropped; their entries
        // were not merged (only the first block is read, like mutagen).
        break;
      case 6: // PICTURE
        if (cover == null) {
          outBlocks.add(block);
        } else if (cover.isNotEmpty && !picturePlaced) {
          outBlocks.add(_FlacBlock(6, _buildFlacPicture(cover)));
          picturePlaced = true;
        } // empty cover -> drop all pictures
        break;
      default:
        outBlocks.add(block);
    }
  }
  if (!commentPlaced) {
    outBlocks.insert(1, _FlacBlock(4, _buildVorbisComment(vendor, entries)));
  }
  if (cover != null && cover.isNotEmpty && !picturePlaced) {
    outBlocks.add(_FlacBlock(6, _buildFlacPicture(cover)));
  }

  final result = BytesBuilder()..add('fLaC'.codeUnits);
  for (var i = 0; i < outBlocks.length; i++) {
    final block = outBlocks[i];
    final isLast = i == outBlocks.length - 1;
    result
      ..addByte((isLast ? 0x80 : 0) | (block.type & 0x7F))
      ..add(_be24(block.data.length))
      ..add(block.data);
  }
  result.add(audio);
  return result.toBytes();
}

// ---------------------------------------------------------------------------
// M4A / MP4 atoms: moov/udta/meta/ilst
// ---------------------------------------------------------------------------

class _Atom {
  final String type;
  final int start;
  final int size; // total, including header
  final int headerSize;
  _Atom(this.type, this.start, this.size, this.headerSize);
  int get end => start + size;
  int get payloadStart => start + headerSize;
  int get payloadLength => size - headerSize;
}

List<_Atom> _parseAtoms(Uint8List b, int start, int end) {
  final atoms = <_Atom>[];
  var pos = start;
  while (pos < end) {
    if (pos + 8 > end) {
      throw const FormatException('truncated MP4 atom header');
    }
    var size = _u32be(b, pos);
    final type = _latin1(b, pos + 4, pos + 8);
    var headerSize = 8;
    if (size == 1) {
      // 64-bit largesize
      if (pos + 16 > end) {
        throw const FormatException('truncated MP4 largesize atom');
      }
      final hi = _u32be(b, pos + 8);
      final lo = _u32be(b, pos + 12);
      if (hi != 0) throw const FormatException('MP4 atom too large');
      size = lo;
      headerSize = 16;
    } else if (size == 0) {
      size = end - pos; // extends to end of enclosing scope
    }
    if (size < headerSize || pos + size > end) {
      throw FormatException('invalid MP4 atom size for $type');
    }
    atoms.add(_Atom(type, pos, size, headerSize));
    pos += size;
  }
  return atoms;
}

Uint8List _atomBytes(String type, List<int> payload) {
  final b = BytesBuilder()
    ..add(_be32(8 + payload.length))
    ..add(type.codeUnits.map((c) => c & 0xFF).toList())
    ..add(payload);
  return b.toBytes();
}

Uint8List _dataAtom(int dataType, List<int> payload) {
  final b = BytesBuilder()
    ..add(_be32(dataType)) // type flags: 1=utf8, 13=jpeg, 14=png, 0=implicit
    ..add(_be32(0)) // locale
    ..add(payload);
  return _atomBytes('data', b.toBytes());
}

Uint8List _textItem(String type, String value) =>
    _atomBytes(type, _dataAtom(1, utf8.encode(value)));

/// Locate (metaAtom, ilstAtom) under moov, via udta or directly.
/// Returns (null, null) if there is no meta atom.
(_Atom?, _Atom?) _findMetaIlst(Uint8List bytes, _Atom moov) {
  final moovChildren = _parseAtoms(bytes, moov.payloadStart, moov.end);
  _Atom? meta;
  for (final child in moovChildren) {
    if (child.type == 'udta') {
      try {
        for (final c in _parseAtoms(bytes, child.payloadStart, child.end)) {
          if (c.type == 'meta') meta = c;
        }
      } on FormatException {
        // Opaque udta; keep looking for a direct meta.
      }
    } else if (child.type == 'meta') {
      meta ??= child;
    }
  }
  if (meta == null) return (null, null);
  _Atom? ilst;
  // meta payload starts with 4 bytes version/flags.
  for (final c in _parseAtoms(bytes, meta.payloadStart + 4, meta.end)) {
    if (c.type == 'ilst') ilst = c;
  }
  return (meta, ilst);
}

/// Payload of the first 'data' child of an ilst item:
/// (dataType, payloadBytes) or null.
(int, Uint8List)? _ilstData(Uint8List bytes, _Atom item) {
  try {
    for (final c in _parseAtoms(bytes, item.payloadStart, item.end)) {
      if (c.type == 'data' && c.payloadLength >= 8) {
        final dataType = _u32be(bytes, c.payloadStart);
        return (
          dataType,
          Uint8List.fromList(bytes.sublist(c.payloadStart + 8, c.end))
        );
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

TagData _readM4a(Uint8List bytes) {
  final top = _parseAtoms(bytes, 0, bytes.length);
  _Atom? moov;
  for (final a in top) {
    if (a.type == 'moov') moov = a;
  }
  if (moov == null) throw const FormatException('MP4 file without moov');
  final data = TagData();

  for (final child in _parseAtoms(bytes, moov.payloadStart, moov.end)) {
    if (child.type == 'mvhd' && child.payloadLength >= 20) {
      final p = child.payloadStart;
      final version = bytes[p];
      int timescale;
      int duration;
      if (version == 1 && child.payloadLength >= 32) {
        timescale = _u32be(bytes, p + 4 + 16);
        final hi = _u32be(bytes, p + 4 + 20);
        final lo = _u32be(bytes, p + 4 + 24);
        duration = (hi << 32) | lo;
      } else {
        timescale = _u32be(bytes, p + 4 + 8);
        duration = _u32be(bytes, p + 4 + 12);
      }
      if (timescale > 0) data.duration = duration / timescale;
    }
  }

  final (_, ilst) = _findMetaIlst(bytes, moov);
  if (ilst == null) return data;

  String? textOf(String type) {
    for (final item in _parseAtoms(bytes, ilst.payloadStart, ilst.end)) {
      if (item.type != type) continue;
      final d = _ilstData(bytes, item);
      if (d != null) {
        final s = _clean(_utf8(d.$2));
        if (s != null) return s;
      }
    }
    return null;
  }

  data.title = textOf('\u00A9nam');
  data.artist = textOf('\u00A9ART') ?? textOf('aART');
  data.album = textOf('\u00A9alb');
  data.year = textOf('\u00A9day');
  data.genre = textOf('\u00A9gen');
  data.lyrics = textOf('\u00A9lyr');

  for (final item in _parseAtoms(bytes, ilst.payloadStart, ilst.end)) {
    if (item.type == 'covr') data.coverPresent = true;
    final d = _ilstData(bytes, item);
    if (d == null) continue;
    if (item.type == 'trkn' && d.$2.length >= 6) {
      final n = _u16be(d.$2, 2);
      final total = _u16be(d.$2, 4);
      if (n > 0) data.track = total > 0 ? '$n/$total' : '$n';
    } else if (item.type == 'covr') {
      data.coverPresent = true;
      if (data.coverBytes == null && d.$2.isNotEmpty) {
        data.coverBytes = d.$2;
      }
    }
  }
  return data;
}

/// Rebuild an ilst atom. Unknown items and managed items whose action is
/// "leave" are preserved byte-exact; set/remove drop the old item.
Uint8List _rebuildIlst(Uint8List bytes, _Atom? ilst, Map<String, String> meta,
    List<int>? cover, String? lyrics, bool clearMissing) {
  // field -> (item types it owns, canonical type to write)
  const fieldTypes = <String, (List<String>, String)>{
    'title': (['\u00A9nam'], '\u00A9nam'),
    'artist': (['\u00A9ART', 'aART'], '\u00A9ART'),
    'album': (['\u00A9alb'], '\u00A9alb'),
    'year': (['\u00A9day'], '\u00A9day'),
    'genre': (['\u00A9gen', 'gnre'], '\u00A9gen'),
    'track': (['trkn'], 'trkn'),
  };

  final ops = <String, _FieldOp>{};
  fieldTypes.forEach((field, _) {
    ops[field] = _metaOp(meta, field, clearMissing);
  });
  // Desktop: an unparseable track number is silently ignored (left alone).
  final trackOp = ops['track']!;
  if (trackOp.action == _Action.set &&
      int.tryParse(trackOp.value!.split('/').first.trim()) == null) {
    ops['track'] = const _FieldOp(_Action.leave);
  }

  final dropTypes = <String>{};
  fieldTypes.forEach((field, types) {
    if (ops[field]!.action != _Action.leave) dropTypes.addAll(types.$1);
  });
  if (cover != null) dropTypes.add('covr');
  if (lyrics != null) dropTypes.add('\u00A9lyr');

  final items = BytesBuilder();
  if (ilst != null) {
    for (final item in _parseAtoms(bytes, ilst.payloadStart, ilst.end)) {
      if (dropTypes.contains(item.type)) continue;
      items.add(bytes.sublist(item.start, item.end));
    }
  }

  fieldTypes.forEach((field, types) {
    final op = ops[field]!;
    if (op.action != _Action.set) return;
    if (field == 'track') {
      final parts = op.value!.split('/');
      final n = int.parse(parts.first.trim());
      final total = parts.length > 1 ? (int.tryParse(parts[1].trim()) ?? 0) : 0;
      final payload = <int>[
        0,
        0,
        ..._be16(n & 0xFFFF),
        ..._be16(total & 0xFFFF),
        0,
        0
      ];
      items.add(_atomBytes('trkn', _dataAtom(0, payload)));
    } else {
      items.add(_textItem(types.$2, op.value!));
    }
  });

  if (cover != null && cover.isNotEmpty) {
    items.add(_atomBytes('covr', _dataAtom(_isPng(cover) ? 14 : 13, cover)));
  }
  if (lyrics != null && lyrics.isNotEmpty) {
    items.add(_textItem('\u00A9lyr', lyrics));
  }
  return _atomBytes('ilst', items.toBytes());
}

/// hdlr atom for a freshly created meta (handler 'mdir', as iTunes/mutagen).
Uint8List _metaHdlr() {
  final payload = BytesBuilder()
    ..add(_be32(0)) // version/flags
    ..add(_be32(0)) // pre_defined
    ..add('mdir'.codeUnits)
    ..add(List.filled(12, 0)); // reserved
  return _atomBytes('hdlr', payload.toBytes());
}

/// Rebuild a meta atom around a new ilst, preserving other meta children
/// (hdlr etc.) byte-exact and the 4-byte version/flags.
Uint8List _rebuildMeta(Uint8List bytes, _Atom meta, Uint8List newIlst) {
  final payload = BytesBuilder()
    ..add(bytes.sublist(meta.payloadStart, meta.payloadStart + 4));
  var placed = false;
  for (final c in _parseAtoms(bytes, meta.payloadStart + 4, meta.end)) {
    if (c.type == 'ilst') {
      if (!placed) {
        payload.add(newIlst);
        placed = true;
      }
    } else {
      payload.add(bytes.sublist(c.start, c.end));
    }
  }
  if (!placed) payload.add(newIlst);
  return _atomBytes('meta', payload.toBytes());
}

Uint8List _newMeta(Uint8List ilst) {
  final payload = BytesBuilder()
    ..add(_be32(0)) // version/flags
    ..add(_metaHdlr())
    ..add(ilst);
  return _atomBytes('meta', payload.toBytes());
}

/// Adjust stco/co64 chunk offsets inside [moovBytes] (a freshly built moov
/// atom, patched in place). Any chunk offset that pointed at or beyond the
/// old moov end shifts by [delta]; offsets into data before moov (mdat
/// first, the common non-faststart layout) are untouched.
void _patchChunkOffsets(Uint8List moovBytes, int delta, int oldMoovEnd) {
  if (delta == 0) return;
  const containers = {
    'moov',
    'trak',
    'mdia',
    'minf',
    'stbl',
    'edts',
    'mvex',
    'moof',
    'traf',
    'udta',
    'meta',
  };

  void writeBe32(int offset, int value) {
    moovBytes[offset] = (value >> 24) & 0xFF;
    moovBytes[offset + 1] = (value >> 16) & 0xFF;
    moovBytes[offset + 2] = (value >> 8) & 0xFF;
    moovBytes[offset + 3] = value & 0xFF;
  }

  void walk(int start, int end) {
    List<_Atom> atoms;
    try {
      atoms = _parseAtoms(moovBytes, start, end);
    } on FormatException {
      return; // opaque region; nothing safe to patch
    }
    for (final atom in atoms) {
      if (atom.type == 'stco' && atom.payloadLength >= 8) {
        final count = _u32be(moovBytes, atom.payloadStart + 4);
        for (var i = 0; i < count; i++) {
          final off = atom.payloadStart + 8 + i * 4;
          if (off + 4 > atom.end) break;
          final entry = _u32be(moovBytes, off);
          if (entry >= oldMoovEnd) writeBe32(off, entry + delta);
        }
      } else if (atom.type == 'co64' && atom.payloadLength >= 8) {
        final count = _u32be(moovBytes, atom.payloadStart + 4);
        for (var i = 0; i < count; i++) {
          final off = atom.payloadStart + 8 + i * 8;
          if (off + 8 > atom.end) break;
          final hi = _u32be(moovBytes, off);
          final lo = _u32be(moovBytes, off + 4);
          final entry = (hi << 32) | lo;
          if (entry >= oldMoovEnd) {
            final shifted = entry + delta;
            writeBe32(off, (shifted >> 32) & 0xFFFFFFFF);
            writeBe32(off + 4, shifted & 0xFFFFFFFF);
          }
        }
      } else if (containers.contains(atom.type)) {
        final childStart =
            atom.type == 'meta' ? atom.payloadStart + 4 : atom.payloadStart;
        if (childStart < atom.end) walk(childStart, atom.end);
      }
    }
  }

  // moovBytes is the whole moov atom; start at its payload.
  final headerSize = _u32be(moovBytes, 0) == 1 ? 16 : 8;
  walk(headerSize, moovBytes.length);
}

Uint8List _writeM4a(Uint8List bytes, Map<String, String> meta, List<int>? cover,
    String? lyrics, bool clearMissing) {
  final top = _parseAtoms(bytes, 0, bytes.length);
  _Atom? moov;
  for (final a in top) {
    if (a.type == 'moov') moov = a;
  }
  if (moov == null) throw const FormatException('MP4 file without moov');
  final oldMoovEnd = moov.end;

  final (_, existingIlst) = _findMetaIlst(bytes, moov);
  final newIlst =
      _rebuildIlst(bytes, existingIlst, meta, cover, lyrics, clearMissing);

  // Decide where the new meta goes, then rebuild moov from its children,
  // preserving every non-meta child byte-exact.
  final moovChildren = _parseAtoms(bytes, moov.payloadStart, moov.end);
  _Atom? udta;
  _Atom? directMeta;
  for (final c in moovChildren) {
    if (c.type == 'udta') udta ??= c;
    if (c.type == 'meta') directMeta ??= c;
  }

  // Case A: udta exists and parses as atoms.
  List<_Atom>? udtaChildren;
  if (udta != null) {
    try {
      udtaChildren = _parseAtoms(bytes, udta.payloadStart, udta.end);
    } on FormatException {
      udtaChildren = null; // opaque udta: fall through to direct/new meta
    }
  }

  Uint8List? newUdta;
  Uint8List? newDirectMeta;
  if (udtaChildren != null) {
    final payload = BytesBuilder();
    var placed = false;
    for (final c in udtaChildren) {
      if (c.type == 'meta') {
        if (!placed) {
          payload.add(_rebuildMeta(bytes, c, newIlst));
          placed = true;
        }
      } else {
        payload.add(bytes.sublist(c.start, c.end));
      }
    }
    if (!placed) payload.add(_newMeta(newIlst));
    newUdta = _atomBytes('udta', payload.toBytes());
  } else if (directMeta != null) {
    newDirectMeta = _rebuildMeta(bytes, directMeta, newIlst);
  }
  // else: create udta/meta/ilst appended to moov below.

  final moovPayload = BytesBuilder();
  var udtaPlaced = false;
  var metaPlaced = false;
  for (final c in moovChildren) {
    if (c.type == 'udta' && newUdta != null && !udtaPlaced) {
      moovPayload.add(newUdta);
      udtaPlaced = true;
    } else if (c.type == 'meta' && newDirectMeta != null && !metaPlaced) {
      moovPayload.add(newDirectMeta);
      metaPlaced = true;
    } else {
      moovPayload.add(bytes.sublist(c.start, c.end));
    }
  }
  if (newUdta == null && newDirectMeta == null) {
    moovPayload.add(_atomBytes('udta', _newMeta(newIlst)));
  }
  final newMoov = _atomBytes('moov', moovPayload.toBytes());

  // If moov changed size, chunk offsets into data after moov (typically
  // mdat in faststart files) must shift by the same delta.
  final delta = newMoov.length - moov.size;
  _patchChunkOffsets(newMoov, delta, oldMoovEnd);

  final result = BytesBuilder();
  for (final a in top) {
    if (a.type == 'moov') {
      result.add(newMoov);
    } else {
      result.add(bytes.sublist(a.start, a.end));
    }
  }
  return result.toBytes();
}
