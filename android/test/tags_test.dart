// Plain-main tests for lib/tags.dart (no package:test).
// Run: dart test/tags_test.dart
// Generates fixtures with ffmpeg (3s sine) in a temp dir.

import 'dart:io';
import 'dart:typed_data';

import '../lib/tags.dart';

int _passed = 0;
int _failed = 0;

void check(String name, bool condition, [Object? detail]) {
  if (condition) {
    _passed++;
    print('PASS  $name');
  } else {
    _failed++;
    print('FAIL  $name${detail != null ? '  -> $detail' : ''}');
  }
}

void checkEq(String name, Object? actual, Object? expected) {
  check(name, actual == expected, 'expected <$expected>, got <$actual>');
}

bool bytesEqual(List<int>? a, List<int> b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool containsBytes(List<int> haystack, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

Future<bool> ffmpeg(List<String> args) async {
  final r = await Process.run('ffmpeg', ['-y', '-v', 'error', ...args]);
  if (r.exitCode != 0) print('ffmpeg failed: ${r.stderr}');
  return r.exitCode == 0;
}

Future<bool> decodes(String path) async {
  // Map audio only: the fake cover bytes are not a decodable image, and
  // ffmpeg would otherwise try to decode the attached-pic stream.
  final r = await Process.run(
      'ffmpeg', ['-v', 'error', '-i', path, '-map', '0:a', '-f', 'null', '-']);
  if (r.exitCode != 0) print('decode failed for $path: ${r.stderr}');
  return r.exitCode == 0;
}

final jpegCover = <int>[
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  0x00,
  0x10,
  ...'JFIF'.codeUnits,
  0x00,
  1,
  2,
  3,
  4,
  5,
  0xFF,
  0xD9,
];
final pngCover = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  9,
  8,
  7,
  6,
  5,
];

Future<void> testFormat(String label, String path, String format) async {
  print('--- $label ($format) ---');

  // Dirty tags first.
  await writeTags(
    path,
    format,
    {
      'artist': 'Dirty Artist',
      'title': 'Dirty Title',
      'album': 'Dirty Album',
      'year': '1999',
      'genre': 'OldGenre',
      'track': '9',
    },
    cover: jpegCover,
    lyrics: 'old lyrics',
  );
  var t = await readTags(path, format);
  checkEq('$label dirty artist', t.artist, 'Dirty Artist');
  checkEq('$label dirty title', t.title, 'Dirty Title');
  checkEq('$label dirty album', t.album, 'Dirty Album');
  checkEq('$label dirty year', t.year, '1999');
  checkEq('$label dirty genre', t.genre, 'OldGenre');
  checkEq('$label dirty track', t.track, '9');
  check('$label dirty cover', bytesEqual(t.coverBytes, jpegCover));
  checkEq('$label dirty lyrics', t.lyrics, 'old lyrics');
  check(
      '$label duration ~3s', t.duration > 2.5 && t.duration < 3.6, t.duration);

  // Empty meta without clearMissing leaves everything alone.
  await writeTags(path, format, {});
  t = await readTags(path, format);
  checkEq('$label leave-semantics title', t.title, 'Dirty Title');
  check('$label leave-semantics cover kept', t.hasCover);
  check('$label leave-semantics lyrics kept', t.hasLyrics);

  // New tags + PNG cover + Persian lyrics/artist (UTF-16 / UTF-8 paths).
  await writeTags(
    path,
    format,
    {
      'artist': 'گوگوش',
      'title': 'New Title پل',
      'album': 'New Album',
      'year': '2024',
      'genre': 'Pop',
      'track': '3',
    },
    cover: pngCover,
    lyrics: 'line one\nline two گوگوش',
  );
  t = await readTags(path, format);
  checkEq('$label new artist', t.artist, 'گوگوش');
  checkEq('$label new title', t.title, 'New Title پل');
  checkEq('$label new album', t.album, 'New Album');
  checkEq('$label new year', t.year, '2024');
  checkEq('$label new genre', t.genre, 'Pop');
  checkEq('$label new track', t.track, '3');
  check('$label new cover is png bytes', bytesEqual(t.coverBytes, pngCover));
  checkEq('$label new lyrics', t.lyrics, 'line one\nline two گوگوش');
  check('$label duration still ~3s', t.duration > 2.5 && t.duration < 3.6,
      t.duration);
  check('$label decodes after rewrite', await decodes(path));

  // clearMissing removes fields; cover [] and lyrics '' remove those too.
  await writeTags(path, format, {'title': 'Only Title'},
      cover: const [], lyrics: '', clearMissing: true);
  t = await readTags(path, format);
  checkEq('$label cleared title kept', t.title, 'Only Title');
  checkEq('$label cleared artist', t.artist, null);
  checkEq('$label cleared album', t.album, null);
  checkEq('$label cleared year', t.year, null);
  checkEq('$label cleared genre', t.genre, null);
  checkEq('$label cleared track', t.track, null);
  check('$label cover removed', !t.hasCover);
  check('$label lyrics removed', !t.hasLyrics);
  check('$label duration after clear ~3s', t.duration > 2.5 && t.duration < 3.6,
      t.duration);
  check('$label decodes after clear', await decodes(path));
}

/// Insert a COMM frame into an ID3v2.3 tag (before padding), fixing the
/// header size. Returns the new file bytes.
Uint8List insertCommFrame(Uint8List bytes, String comment) {
  final tagSize = ((bytes[6] & 0x7F) << 21) |
      ((bytes[7] & 0x7F) << 14) |
      ((bytes[8] & 0x7F) << 7) |
      (bytes[9] & 0x7F);
  var pos = 10;
  final end = 10 + tagSize;
  while (pos + 10 <= end) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final valid = id.codeUnits
        .every((c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39));
    if (!valid) break;
    final size = (bytes[pos + 4] << 24) |
        (bytes[pos + 5] << 16) |
        (bytes[pos + 6] << 8) |
        bytes[pos + 7];
    pos += 10 + size;
  }
  final payload = <int>[3, ...'eng'.codeUnits, 0, ...comment.codeUnits];
  final frame = <int>[
    ...'COMM'.codeUnits,
    (payload.length >> 24) & 0xFF,
    (payload.length >> 16) & 0xFF,
    (payload.length >> 8) & 0xFF,
    payload.length & 0xFF,
    0,
    0,
    ...payload,
  ];
  final out = BytesBuilder()
    ..add(bytes.sublist(0, pos))
    ..add(frame)
    ..add(bytes.sublist(pos));
  final result = out.toBytes();
  final newSize = tagSize + frame.length;
  result[6] = (newSize >> 21) & 0x7F;
  result[7] = (newSize >> 14) & 0x7F;
  result[8] = (newSize >> 7) & 0x7F;
  result[9] = newSize & 0x7F;
  return result;
}

/// Remove udta from moov of an m4a and fix stco by the size delta, to
/// exercise the "meta missing -> create udta/meta/ilst" write path.
Uint8List stripUdta(Uint8List bytes) {
  List<(String, int, int)> atoms(int start, int end) {
    final list = <(String, int, int)>[];
    var pos = start;
    while (pos + 8 <= end) {
      var size = (bytes[pos] << 24) |
          (bytes[pos + 1] << 16) |
          (bytes[pos + 2] << 8) |
          bytes[pos + 3];
      if (size == 0) size = end - pos;
      list.add(
          (String.fromCharCodes(bytes.sublist(pos + 4, pos + 8)), pos, size));
      pos += size;
    }
    return list;
  }

  final top = atoms(0, bytes.length);
  final moov = top.firstWhere((a) => a.$1 == 'moov');
  final children = atoms(moov.$2 + 8, moov.$2 + moov.$3);
  final kept = children.where((c) => c.$1 != 'udta').toList();
  final payloadLen = kept.fold<int>(0, (s, c) => s + c.$3);
  final newMoovSize = 8 + payloadLen;
  final delta = newMoovSize - moov.$3;

  final out = BytesBuilder();
  for (final a in top) {
    if (a.$1 != 'moov') {
      out.add(bytes.sublist(a.$2, a.$2 + a.$3));
    } else {
      out.add([
        (newMoovSize >> 24) & 0xFF,
        (newMoovSize >> 16) & 0xFF,
        (newMoovSize >> 8) & 0xFF,
        newMoovSize & 0xFF,
        ...'moov'.codeUnits,
      ]);
      for (final c in kept) {
        out.add(bytes.sublist(c.$2, c.$2 + c.$3));
      }
    }
  }
  final result = out.toBytes();
  // Patch stco entries that pointed past the old moov end.
  final oldMoovEnd = moov.$2 + moov.$3;
  for (var i = 0; i + 8 < result.length; i++) {
    if (String.fromCharCodes(result.sublist(i + 4, i + 8)) == 'stco') {
      final count = (result[i + 12] << 24) |
          (result[i + 13] << 16) |
          (result[i + 14] << 8) |
          result[i + 15];
      for (var e = 0; e < count; e++) {
        final off = i + 16 + e * 4;
        var entry = (result[off] << 24) |
            (result[off + 1] << 16) |
            (result[off + 2] << 8) |
            result[off + 3];
        if (entry >= oldMoovEnd) {
          entry += delta;
          result[off] = (entry >> 24) & 0xFF;
          result[off + 1] = (entry >> 16) & 0xFF;
          result[off + 2] = (entry >> 8) & 0xFF;
          result[off + 3] = entry & 0xFF;
        }
      }
    }
  }
  return result;
}

/// Remove VORBIS_COMMENT and PICTURE blocks from a FLAC file.
Uint8List stripFlacComment(Uint8List bytes) {
  final blocks = <(int, Uint8List)>[];
  var pos = 4;
  while (true) {
    final header = bytes[pos];
    final type = header & 0x7F;
    final len = (bytes[pos + 1] << 16) | (bytes[pos + 2] << 8) | bytes[pos + 3];
    if (type != 4 && type != 6) {
      blocks.add((type, bytes.sublist(pos + 4, pos + 4 + len)));
    }
    pos += 4 + len;
    if ((header & 0x80) != 0) break;
  }
  final out = BytesBuilder()..add('fLaC'.codeUnits);
  for (var i = 0; i < blocks.length; i++) {
    final (type, data) = blocks[i];
    out
      ..addByte((i == blocks.length - 1 ? 0x80 : 0) | type)
      ..add([
        (data.length >> 16) & 0xFF,
        (data.length >> 8) & 0xFF,
        data.length & 0xFF
      ])
      ..add(data);
  }
  out.add(bytes.sublist(pos));
  return out.toBytes();
}

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('tunetag_test_');
  print('fixtures in ${dir.path}');
  try {
    final mp3 = '${dir.path}/sine.mp3';
    final flac = '${dir.path}/sine.flac';
    final m4aFast = '${dir.path}/sine_fast.m4a';
    final m4aPlain = '${dir.path}/sine_plain.m4a';

    check(
        'ffmpeg mp3 fixture',
        await ffmpeg([
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:duration=3',
          '-codec:a',
          'libmp3lame',
          '-b:a',
          '128k',
          mp3,
        ]));
    check(
        'ffmpeg flac fixture',
        await ffmpeg([
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:duration=3',
          '-codec:a',
          'flac',
          flac,
        ]));
    // +faststart puts moov before mdat: tag writes shift mdat, so this
    // exercises stco adjustment. Plain layout has mdat first.
    check(
        'ffmpeg m4a faststart fixture',
        await ffmpeg([
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:duration=3',
          '-codec:a',
          'aac',
          '-movflags',
          '+faststart',
          m4aFast,
        ]));
    check(
        'ffmpeg m4a plain fixture',
        await ffmpeg([
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=440:duration=3',
          '-codec:a',
          'aac',
          m4aPlain,
        ]));

    // sniffFormat, including a misnamed m4a-as-mp3.
    Future<String?> sniffFile(String p) async =>
        sniffFormat((await File(p).readAsBytes()).sublist(0, 16));
    checkEq('sniff mp3', await sniffFile(mp3), 'mp3');
    checkEq('sniff flac', await sniffFile(flac), 'flac');
    checkEq('sniff m4a', await sniffFile(m4aFast), 'm4a');
    final misnamed = '${dir.path}/misnamed.mp3';
    await File(misnamed).writeAsBytes(await File(m4aFast).readAsBytes());
    checkEq('sniff misnamed m4a-as-mp3', await sniffFile(misnamed), 'm4a');
    checkEq('sniff junk', sniffFormat([1, 2, 3, 4, 5]), null);
    checkEq('sniff raw mp3 frame sync', sniffFormat([0xFF, 0xFB, 0x90, 0x00]),
        'mp3');

    await testFormat('mp3', mp3, 'mp3');
    await testFormat('flac', flac, 'flac');
    await testFormat('m4a-faststart', m4aFast, 'm4a');
    await testFormat('m4a-plain', m4aPlain, 'm4a');

    // --- MP3: unknown COMM frame preservation ---
    print('--- mp3 unknown frame ---');
    final mp3b = '${dir.path}/comm.mp3';
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=3',
      '-codec:a',
      'libmp3lame',
      '-b:a',
      '128k',
      mp3b,
    ]);
    await writeTags(mp3b, 'mp3', {'artist': 'Keep Artist', 'title': 'Before'});
    var bytes = await File(mp3b).readAsBytes();
    await File(mp3b).writeAsBytes(insertCommFrame(bytes, 'keep-me-comment'));
    await writeTags(mp3b, 'mp3', {'title': 'After'});
    bytes = await File(mp3b).readAsBytes();
    check('COMM frame preserved',
        containsBytes(bytes, 'keep-me-comment'.codeUnits));
    var t = await readTags(mp3b, 'mp3');
    checkEq('title updated beside COMM', t.title, 'After');
    checkEq('artist left beside COMM', t.artist, 'Keep Artist');
    check('mp3 with COMM decodes', await decodes(mp3b));

    // --- MP3: no existing ID3 (prepend) + ID3v1 trailer duration ---
    print('--- mp3 no-id3 / id3v1 ---');
    final mp3c = '${dir.path}/notag.mp3';
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=3',
      '-codec:a',
      'libmp3lame',
      '-b:a',
      '128k',
      mp3c,
    ]);
    bytes = await File(mp3c).readAsBytes();
    if (bytes.length > 10 &&
        String.fromCharCodes(bytes.sublist(0, 3)) == 'ID3') {
      final size = ((bytes[6] & 0x7F) << 21) |
          ((bytes[7] & 0x7F) << 14) |
          ((bytes[8] & 0x7F) << 7) |
          (bytes[9] & 0x7F);
      bytes = bytes.sublist(10 + size);
    }
    // Append an ID3v1 trailer; duration estimate must skip it.
    final withV1 = BytesBuilder()
      ..add(bytes)
      ..add('TAG'.codeUnits)
      ..add(List.filled(125, 0));
    await File(mp3c).writeAsBytes(withV1.toBytes());
    t = await readTags(mp3c, 'mp3');
    checkEq('no-id3 title null', t.title, null);
    check('no-id3 duration ~3s', t.duration > 2.5 && t.duration < 3.6,
        t.duration);
    await writeTags(mp3c, 'mp3', {'title': 'Prepended', 'artist': 'Someone'});
    t = await readTags(mp3c, 'mp3');
    checkEq('prepended title', t.title, 'Prepended');
    checkEq('prepended artist', t.artist, 'Someone');
    check('prepended duration ~3s', t.duration > 2.5 && t.duration < 3.6,
        t.duration);
    check('prepended decodes', await decodes(mp3c));

    // --- MP3: ID3v2.4 input (synchsafe frame sizes) ---
    print('--- mp3 id3v2.4 input ---');
    final mp3d = '${dir.path}/v24.mp3';
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=3',
      '-codec:a',
      'libmp3lame',
      '-b:a',
      '128k',
      '-id3v2_version',
      '4',
      '-metadata',
      'title=V24 Title',
      '-metadata',
      'artist=V24 Artist',
      '-metadata',
      'date=2010-05-06',
      mp3d,
    ]);
    t = await readTags(mp3d, 'mp3');
    checkEq('v2.4 title', t.title, 'V24 Title');
    checkEq('v2.4 artist', t.artist, 'V24 Artist');
    check('v2.4 year present', t.year != null && t.year!.startsWith('2010'),
        t.year);
    await writeTags(mp3d, 'mp3', {'title': 'Now V23'});
    t = await readTags(mp3d, 'mp3');
    checkEq('v2.4->v2.3 title', t.title, 'Now V23');
    checkEq('v2.4->v2.3 artist kept', t.artist, 'V24 Artist');
    checkEq('v2.4->v2.3 year kept as TYER', t.year, '2010');
    check('v2.4->v2.3 decodes', await decodes(mp3d));

    // --- FLAC: no comment block ---
    print('--- flac no comment block ---');
    final flacB = '${dir.path}/nocomment.flac';
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=3',
      '-codec:a',
      'flac',
      flacB,
    ]);
    await File(flacB)
        .writeAsBytes(stripFlacComment(await File(flacB).readAsBytes()));
    t = await readTags(flacB, 'flac');
    checkEq('flac no-comment title null', t.title, null);
    check('flac no-comment duration ~3s', t.duration > 2.5 && t.duration < 3.6,
        t.duration);
    await writeTags(flacB, 'flac', {'title': 'Added', 'artist': 'Flac Artist'},
        cover: jpegCover, lyrics: 'flac lyrics');
    t = await readTags(flacB, 'flac');
    checkEq('flac added title', t.title, 'Added');
    checkEq('flac added artist', t.artist, 'Flac Artist');
    check('flac added cover', bytesEqual(t.coverBytes, jpegCover));
    checkEq('flac added lyrics', t.lyrics, 'flac lyrics');
    check('flac added decodes', await decodes(flacB));

    // --- M4A: no udta/meta at all (create path, faststart layout) ---
    print('--- m4a no meta ---');
    final m4aB = '${dir.path}/nometa.m4a';
    await ffmpeg([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=3',
      '-codec:a',
      'aac',
      '-movflags',
      '+faststart',
      m4aB,
    ]);
    await File(m4aB).writeAsBytes(stripUdta(await File(m4aB).readAsBytes()));
    check('m4a stripped decodes', await decodes(m4aB));
    t = await readTags(m4aB, 'm4a');
    checkEq('m4a no-meta title null', t.title, null);
    check('m4a no-meta duration ~3s', t.duration > 2.5 && t.duration < 3.6,
        t.duration);
    await writeTags(m4aB, 'm4a',
        {'title': 'Created Meta', 'artist': 'M4a Artist', 'track': '7'},
        cover: jpegCover, lyrics: 'm4a lyrics');
    t = await readTags(m4aB, 'm4a');
    checkEq('m4a created-meta title', t.title, 'Created Meta');
    checkEq('m4a created-meta artist', t.artist, 'M4a Artist');
    checkEq('m4a created-meta track', t.track, '7');
    check('m4a created-meta cover', bytesEqual(t.coverBytes, jpegCover));
    checkEq('m4a created-meta lyrics', t.lyrics, 'm4a lyrics');
    check('m4a created-meta decodes (stco shifted)', await decodes(m4aB));

    // --- M4A: big cover on faststart (large positive delta) ---
    print('--- m4a big cover delta ---');
    final bigCover = <int>[
      0xFF,
      0xD8,
      0xFF,
      0xE0,
      ...List.filled(200000, 0xAB),
      0xFF,
      0xD9,
    ];
    await writeTags(m4aB, 'm4a', {'title': 'Big Cover'}, cover: bigCover);
    t = await readTags(m4aB, 'm4a');
    checkEq('m4a big-cover title', t.title, 'Big Cover');
    check('m4a big cover bytes', bytesEqual(t.coverBytes, bigCover));
    check('m4a big-cover decodes', await decodes(m4aB));
    await writeTags(m4aB, 'm4a', {}, cover: const []);
    t = await readTags(m4aB, 'm4a');
    check('m4a big cover removed', !t.hasCover);
    check('m4a after big-cover removal decodes (negative delta)',
        await decodes(m4aB));
  } finally {
    print('');
    print('$_passed passed, $_failed failed');
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
  if (_failed > 0) exit(1);
}
