// TagNava — Copyright (C) 2026 Matin Zahedi
// Licensed under the GNU General Public License v3.0; see LICENSE.
// موتور اصلاح تگ موزیک — پورت وفادارانه‌ی engine.py دسکتاپ (TagNava)
// به Dart خالص (بدون Flutter و بدون پکیج؛ فقط dart:io / dart:convert / dart:math).
//
// قانون اصلی: حدس ممنوع.
// - سرنخ از تگ موجود (اولویت اول) و اسم فایل (اولویت دوم) ساخته می‌شود.
// - جست‌وجو در iTunes و بعد MusicBrainz انجام می‌شود.
// - مدت آهنگ داور نهایی است.
// - فقط تطابقی «قطعی» است که همه‌ی نشانه‌ها با هم توافق داشته باشند؛
//   بقیه «نامطمئن» می‌مانند و بدون انتخاب کاربر اعمال نمی‌شوند.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

const String userAgent = 'TagNava/1.0 (https://github.com/iGhermezi/tagnava)';
const Map<String, String> headers = {'User-Agent': userAgent};

// ---------------------------------------------------------------------------
// مدل‌ها
// ---------------------------------------------------------------------------
class Candidate {
  String artist;
  String title;
  String album;
  String year;
  String genre;
  String track;
  String artworkUrl;
  String sourceUrl;
  String via;
  double duration;
  String tier;
  Map<String, double> scores;

  Candidate({
    this.artist = '',
    this.title = '',
    this.album = '',
    this.year = '',
    this.genre = '',
    this.track = '',
    this.artworkUrl = '',
    this.sourceUrl = '',
    this.via = '',
    this.duration = 0,
    this.tier = '',
    Map<String, double>? scores,
  }) : scores = scores ?? <String, double>{};

  Candidate copyWith({String? genre, String? year, String? album, String? title}) {
    return Candidate(
      artist: artist,
      title: title ?? this.title,
      album: album ?? this.album,
      year: year ?? this.year,
      genre: genre ?? this.genre,
      track: track,
      artworkUrl: artworkUrl,
      sourceUrl: sourceUrl,
      via: via,
      duration: duration,
      tier: tier,
      scores: Map<String, double>.of(scores),
    );
  }
}

class FileInfo {
  String file;
  String path;
  String ext;
  String format;
  double duration;
  String? artist;
  String? title;
  String? album;
  String? year;
  String? genre;
  String? track;
  bool hasCover;
  bool hasLyrics;
  bool misnamed;
  String error;

  FileInfo({
    this.file = '',
    this.path = '',
    this.ext = '',
    this.format = '',
    this.duration = 0,
    this.artist,
    this.title,
    this.album,
    this.year,
    this.genre,
    this.track,
    this.hasCover = false,
    this.hasLyrics = false,
    this.misnamed = false,
    this.error = '',
  });
}

class SongRow {
  String file;
  String path;
  String format;
  double duration;
  bool misnamed;
  bool selected;
  String oldArtist;
  String oldTitle;
  String oldAlbum;
  String clueArtist;
  String clueTitle;
  String status; // certain / uncertain / cleaned / unknown / mix-skip
  String note;
  Candidate? proposal;
  List<Candidate> candidates;

  SongRow({
    this.file = '',
    this.path = '',
    this.format = '',
    this.duration = 0,
    this.misnamed = false,
    this.selected = false,
    this.oldArtist = '',
    this.oldTitle = '',
    this.oldAlbum = '',
    this.clueArtist = '',
    this.clueTitle = '',
    this.status = 'unknown',
    this.note = '',
    this.proposal,
    List<Candidate>? candidates,
  }) : candidates = candidates ?? <Candidate>[];
}

// ---------------------------------------------------------------------------
// تمیزکردن واترمارک سایت‌های دانلود (برگرفته از اسکریپت اثبات‌شده‌ی قبلی)
// ---------------------------------------------------------------------------
const List<String> siteWords = [
  'listen2music', 'sevilmusic', 'gandommusic', 'appahang', 'takmusics',
  'takmusic', 'zardis', 'gahmusic', 'popmelo', 'behmelody', 'guitarmusics',
  'guitarmusic', 'melodya', 'ashenadesignh', 'radiojavan', 'upmusic',
  'musictaj', 'musicmarkazi', 'bibakmusic', 'cafehmusic', 'tabrizmusic',
  'aimusicall', 'sultanmusic', 'limusic', 'darvishmusic', 'roadmusic',
  'solahangs', 'shirazsong', 'cactusmusic', 'ahlemusic', 'mediahits',
  'resanejavan', 'musiclazem', 'musicviral', 'bartarmusics',
  'mokhtalefmusic', 'ahoramusic', 'my-ahangha', 'music-fa', 'musicdel',
  'nicmusic', 'pm30music', 'musictag', 'ir-music', 'artmusic',
  'musicbaran', 'nakaman', 'prymie', 'myteh-song', 'jenabmusic',
  'delsa music', 'mehrabnews', 'y2mate', 'cactus',
  'لیسن 2 موزیک', 'کافه موزیک', 'سایت مختلف موزیک', 'جناب موزیک', 'موزیکدل',
  'نیک موزیک', 'ناجی موزیک', 'اهورا موزیک', 'سایت ناکامان', 'موزیک لازم',
  'لیسـن', 'موزیک', 'بروزيک', 'بروزیک',
];

/// نام‌های پایتونی برای خواناییِ تطبیق با منبع.
const List<String> SITE_WORDS = siteWords;

final RegExp domainRe = RegExp(
  r'(https?://\S+|www\.\S+|t\.me/\S+|\S+\.(ir|com|net|in|org|biz|eu|me)\b)',
  caseSensitive: false,
);
final RegExp DOMAIN_RE = domainRe;

/// معادل str.strip(chars) پایتون: حذف هر کاراکترِ مجموعه از دو سر رشته.
String _stripChars(String s, String chars) {
  final set = chars.runes.toSet();
  final runes = s.runes.toList();
  var start = 0;
  var end = runes.length;
  while (start < end && set.contains(runes[start])) {
    start++;
  }
  while (end > start && set.contains(runes[end - 1])) {
    end--;
  }
  return String.fromCharCodes(runes.sublist(start, end));
}

String unwrap(String? v) {
  if (v == null || v.isEmpty) return '';
  var s = v.trim();
  final m = RegExp(r"^\['(.*)'\]$", dotAll: true).firstMatch(s) ??
      RegExp(r'^\["(.*)"\]$', dotAll: true).firstMatch(s);
  if (m != null) {
    s = m.group(1)!;
  }
  return s.trim();
}

bool isSiteish(String? s) {
  final str = s ?? '';
  final low = str.toLowerCase();
  return domainRe.hasMatch(str) ||
      siteWords.any((w) => low.contains(w)) ||
      str.contains('@');
}

String cleanText(String? s, [String kind = 'title']) {
  var str = unwrap(s);
  if (str.isEmpty) return '';
  str = str.replaceAll(RegExp(r"\\+'"), "'").replaceAll('_', ' ');

  str = str.replaceAllMapped(RegExp(r'[\[\(]([^\]\)]*)[\]\)]'), (m) {
    final inner = m.group(1)!;
    if (isSiteish(inner) ||
        const ['320', '128', 'single', 'flac']
            .contains(inner.trim().toLowerCase())) {
      return ' ';
    }
    return m.group(0)!;
  });
  str = str.replaceAll(RegExp(r'\{[^}]*\}'), ' ');
  for (final w in siteWords) {
    str = str.replaceAll(
        RegExp(RegExp.escape(w), caseSensitive: false), ' ');
  }
  str = str.replaceAll(domainRe, ' ');
  str = str.replaceAll(
      RegExp(r'\.(ir|com|net|in|org|biz|eu)\b', caseSensitive: false), ' ');
  for (final sep in ['~', '|', '.:.:', '•']) {
    if (str.contains(sep)) {
      final idx = str.indexOf(sep);
      final head = str.substring(0, idx);
      final tail = str.substring(idx + sep.length);
      if (isSiteish(tail) || tail.trim().isEmpty) {
        str = head;
      } else if (isSiteish(head)) {
        str = tail;
      }
    }
  }
  for (final w in siteWords) {
    str = str.replaceAll(
        RegExp(RegExp.escape(w), caseSensitive: false), ' ');
  }
  if (kind == 'artist' || kind == 'genre') {
    str = str.replaceAll(RegExp(r'\S*music\S*', caseSensitive: false), ' ');
  }
  str = str.replaceAll(RegExp(r'@\S+'), ' ');
  str = str.replaceAll(RegExp(r'\b(320|128)\b'), ' ');
  if (str.contains('?')) {
    str = str.replaceAll(RegExp(r'[\?\s]*\?[\?\s]*'), ' ');
  }
  str = _stripChars(str, ' -–—~|.:♫🎈[]');
  str = str.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (kind == 'title') {
    str = str.replaceAll(RegExp(r'^\d{1,3}[\.\- ]+'), '');
    str = str.replaceAll(RegExp(r'\s+-\s*$'), '');
  }
  if (kind == 'artist') {
    str = str.replaceAll(
        RegExp(r'^(telegram|rubika)\s*:?\s*', caseSensitive: false), '');
    if (const ['unknown artist', 'unknown', '[unknown artist]', 'remix', 'lyra']
        .contains(str.toLowerCase())) {
      str = '';
    }
  }
  return _stripChars(str, ' -–—~|.:♫[]');
}

String cleanAlbum(String? s, [String artist = '', String title = '']) {
  var a = cleanText(s, 'album');
  a = a.replaceAll(RegExp(r'\(\s*single\s*\)', caseSensitive: false), '');
  a = a.replaceAll(RegExp(r'\s+single$', caseSensitive: false), '');
  a = a.replaceAll(
      RegExp(r'\s*-\s*persian music$', caseSensitive: false), '');
  if (a.toLowerCase().contains('playlist')) {
    return '';
  }
  a = _stripChars(a, ' -–—~|.:');
  if (a.isEmpty ||
      const ['single', 'xxxxxxx', 'album'].contains(a.toLowerCase()) ||
      RegExp(r'^\d{4}$').hasMatch(a)) {
    return '';
  }
  if (artist.isNotEmpty && a.toLowerCase() == artist.toLowerCase()) {
    return '';
  }
  if (title.isNotEmpty && a.toLowerCase() == title.toLowerCase()) {
    return '';
  }
  if (isSiteish(a)) {
    return '';
  }
  return a;
}

String cleanGenre(String? s) {
  final g = cleanText(s, 'genre');
  if (g.isEmpty ||
      isSiteish(g) ||
      RegExp(r'^\d+$').hasMatch(g) ||
      g == '؟' ||
      g == '<unknown>') {
    return '';
  }
  return g;
}

String cleanYear(String? s) {
  final m = RegExp(r'(19[5-9]\d|20[0-2]\d)').firstMatch(unwrap(s));
  return m?.group(1) ?? '';
}

(String, String) parseFilename(String name) {
  var stem =
      name.replaceAll(RegExp(r'\.(mp3|flac|m4a)$', caseSensitive: false), '');
  stem = stem.replaceAll('_', ' ');
  stem = stem.replaceAll(RegExp(r'^\d{1,3}[\.\- ]+'), '');
  stem = stem.replaceAll(
      RegExp(r'[\[\(](320|128|flac)[\]\)]', caseSensitive: false), '');
  stem = stem.replaceAll(RegExp(r'\s+-\s*320$'), '');
  stem = cleanText(stem, 'title');
  if (stem.contains(' - ')) {
    final idx = stem.indexOf(' - ');
    final a = stem.substring(0, idx);
    final t = stem.substring(idx + 3);
    if (RegExp(r'^[\d ]+$').hasMatch(a)) {
      return ('', cleanText(t));
    }
    return (cleanText(a, 'artist'), cleanText(t));
  }
  return ('', stem);
}

/// سرنخ: تگ موجود اول، اسم فایل دوم.
(String, String) identity(String filename, FileInfo tag) {
  var artist = cleanText(tag.artist, 'artist');
  var title = cleanText(tag.title, 'title');
  final (fa, ft) = parseFilename(filename);
  if (artist.isNotEmpty &&
      title.toLowerCase().startsWith('${artist.toLowerCase()} - ')) {
    title = title.substring(artist.length + 3).trim();
  }
  if (artist.isEmpty && title.contains(' - ')) {
    final idx = title.indexOf(' - ');
    final a = title.substring(0, idx);
    final t = title.substring(idx + 3);
    if (a.length <= 30) {
      artist = cleanText(a, 'artist');
      title = cleanText(t);
    }
  }
  if (artist.isNotEmpty &&
      title.isNotEmpty &&
      artist.toLowerCase() == title.toLowerCase()) {
    artist = '';
  }
  if (artist.isEmpty) {
    artist = fa;
  }
  if (title.isEmpty) {
    title = ft;
  }
  if (artist.isNotEmpty &&
      title.toLowerCase().startsWith('${artist.toLowerCase()} ')) {
    title = _stripChars(title.substring(artist.length), ' -');
  }
  return (artist, title);
}

// ---------------------------------------------------------------------------
// شباهت اسم‌ها
// ---------------------------------------------------------------------------
String norm(String? s) {
  var str = (s ?? '').toLowerCase();
  str = str.replaceAll(
      RegExp(r'\(feat\.?[^)]*\)|\(ft\.?[^)]*\)|feat\..*$|ft\..*$'), '');
  // معادل [^\w\s] یونیکدی پایتون (Dart به‌صورت پیش‌فرض \w را فقط ASCII می‌داند).
  str = str.replaceAll(RegExp(r'[^\p{L}\p{N}_\s]', unicode: true), ' ');
  return str.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// نسبت شباهت Gestalt معادل difflib.SequenceMatcher(None, a, b).ratio()
/// پایتون، شامل autojunk برای رشته‌های بلند (طول b >= 200).
double _gestaltRatio(String a, String b) {
  final ar = a.runes.toList();
  final br = b.runes.toList();
  final total = ar.length + br.length;
  if (total == 0) return 1.0;
  final matches = _matchingBlocksTotal(ar, br);
  return 2.0 * matches / total;
}

int _matchingBlocksTotal(List<int> a, List<int> b) {
  // b2j: هر کاراکتر b -> اندیس‌هایش (با حذف popularها در حالت autojunk).
  final b2j = <int, List<int>>{};
  for (var i = 0; i < b.length; i++) {
    (b2j[b[i]] ??= <int>[]).add(i);
  }
  if (b.length >= 200) {
    final test = b.length / 100 + 1;
    b2j.removeWhere((_, idxs) => idxs.length > test);
  }

  var total = 0;
  // صف بازه‌های (alo, ahi, blo, bhi) مثل get_matching_blocks پایتون.
  final queue = <(int, int, int, int)>[(0, a.length, 0, b.length)];
  while (queue.isNotEmpty) {
    final (alo, ahi, blo, bhi) = queue.removeLast();
    final (i, j, k) = _findLongestMatch(a, b, b2j, alo, ahi, blo, bhi);
    if (k > 0) {
      total += k;
      if (alo < i && blo < j) {
        queue.add((alo, i, blo, j));
      }
      if (i + k < ahi && j + k < bhi) {
        queue.add((i + k, ahi, j + k, bhi));
      }
    }
  }
  return total;
}

(int, int, int) _findLongestMatch(List<int> a, List<int> b,
    Map<int, List<int>> b2j, int alo, int ahi, int blo, int bhi) {
  var besti = alo;
  var bestj = blo;
  var bestsize = 0;
  var j2len = <int, int>{};
  for (var i = alo; i < ahi; i++) {
    final newj2len = <int, int>{};
    for (final j in b2j[a[i]] ?? const <int>[]) {
      if (j < blo) continue;
      if (j >= bhi) break;
      final k = (j2len[j - 1] ?? 0) + 1;
      newj2len[j] = k;
      if (k > bestsize) {
        besti = i - k + 1;
        bestj = j - k + 1;
        bestsize = k;
      }
    }
    j2len = newj2len;
  }
  // گسترش بلوک با کاراکترهای برابرِ همسایه (در پایتون اول non-junk بعد junk؛
  // این‌جا isjunk نداریم، پس فقط برابری ساده — popularهای autojunk هم شامل می‌شوند).
  while (besti > alo && bestj > blo && a[besti - 1] == b[bestj - 1]) {
    besti--;
    bestj--;
    bestsize++;
  }
  while (besti + bestsize < ahi &&
      bestj + bestsize < bhi &&
      a[besti + bestsize] == b[bestj + bestsize]) {
    bestsize++;
  }
  return (besti, bestj, bestsize);
}

double sim(String? a, String? b) {
  final na = norm(a);
  final nb = norm(b);
  if (na.isEmpty || nb.isEmpty) return 0.0;
  if (na == nb) return 1.0;
  var r = _gestaltRatio(na, nb);
  final ta = na.split(' ').toSet();
  final tb = nb.split(' ').toSet();
  if (ta.isNotEmpty && tb.isNotEmpty) {
    r = math.max(
        r, ta.intersection(tb).length / math.max(ta.length, tb.length));
    if (ta.every(tb.contains) || tb.every(ta.contains)) {
      r = math.max(r, 0.9);
    }
  }
  String fold(String s) => s
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('gh', 'q')
      .replaceAll('kh', 'x');
  return math.max(r, _gestaltRatio(fold(na), fold(nb)));
}

// ---------------------------------------------------------------------------
// تشخیص ریمیکس / میکس / پادکست (دست‌نخورده می‌مانند)
// ---------------------------------------------------------------------------
final RegExp mixRe = RegExp(
  '(remix|mashup|podcast|1\\s?hour|one hour|dj\\s|dj-|non[\\s-]?stop|'
  'megamix|mixtape|ریمیکس|پادکست|میکس|مش\u200Cآپ|مشاپ)',
  caseSensitive: false,
);
final RegExp MIX_RE = mixRe;

// نسخه‌های افکتی همان آهنگ‌اند (کند/تند/ریورب)، ریمیکس نیستند.
final RegExp effectRe = RegExp(
  r'(slowed|reverb|sped[\s-]?up|bass[\s-]?boosted|nightcore)',
  caseSensitive: false,
);

/// «Song (Slowed + Reverb)» -> («Song», «Slowed + Reverb»).
(String, String) splitEffect(String title) {
  var m = RegExp(
          r'[\(\[]([^\(\)\[\]]*(?:slowed|reverb|sped[\s-]?up|bass[\s-]?boosted|nightcore)[^\(\)\[\]]*)[\)\]]\s*$',
          caseSensitive: false)
      .firstMatch(title);
  if (m != null) {
    return (
      title.substring(0, m.start).replaceAll(RegExp(r'[\s\-–—]+$'), ''),
      m.group(1)!.trim()
    );
  }
  m = RegExp(
          r'\s[-–—]\s*([^-–—]*(?:slowed|reverb|sped[\s-]?up|bass[\s-]?boosted|nightcore)[^-–—]*)$',
          caseSensitive: false)
      .firstMatch(title);
  if (m != null) {
    return (title.substring(0, m.start).trim(), m.group(1)!.trim());
  }
  return (title, '');
}

final RegExp versionRe = RegExp(
  r'\b(live|remix|slowed|reverb|karaoke|cover|sped up|bass boosted|'
  r'instrumental|acoustic|piano version|radio edit|extended)\b',
  caseSensitive: false,
);
final RegExp VERSION_RE = versionRe;

bool isMix(String filename, FileInfo tag, double duration) {
  final hay =
      [filename, unwrap(tag.title), unwrap(tag.artist), unwrap(tag.album)]
          .join(' ');
  if (mixRe.hasMatch(hay)) {
    return true;
  }
  // فایل خیلی طولانی (کنسرت/دورهمی/میکس) آهنگ تکی نیست
  if (duration > 15 * 60) {
    return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// جست‌وجو: iTunes بعد MusicBrainz (با کش و رعایت نرخ درخواست)
// ---------------------------------------------------------------------------

/// معادل urllib.parse.quote پایتون (safe پیش‌فرض '/').
String _pyQuote(String s) {
  final sb = StringBuffer();
  for (final byte in utf8.encode(s)) {
    final ch = String.fromCharCode(byte);
    final safe = (byte >= 0x41 && byte <= 0x5A) || // A-Z
        (byte >= 0x61 && byte <= 0x7A) || // a-z
        (byte >= 0x30 && byte <= 0x39) || // 0-9
        ch == '_' ||
        ch == '.' ||
        ch == '-' ||
        ch == '~' ||
        ch == '/';
    if (safe) {
      sb.write(ch);
    } else {
      sb.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return sb.toString();
}

/// معادل urllib.parse.urlencode پایتون (quote_plus: فاصله -> '+').
String _pyUrlEncode(Map<String, String> params) {
  String enc(String s) {
    final sb = StringBuffer();
    for (final byte in utf8.encode(s)) {
      final ch = String.fromCharCode(byte);
      final safe = (byte >= 0x41 && byte <= 0x5A) ||
          (byte >= 0x61 && byte <= 0x7A) ||
          (byte >= 0x30 && byte <= 0x39) ||
          ch == '_' ||
          ch == '.' ||
          ch == '-' ||
          ch == '~';
      if (ch == ' ') {
        sb.write('+');
      } else if (safe) {
        sb.write(ch);
      } else {
        sb.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
      }
    }
    return sb.toString();
  }

  return params.entries.map((e) => '${enc(e.key)}=${enc(e.value)}').join('&');
}

/// گردکردن بانکی پایتون (round half to even) برای عدد صحیح.
int _pyRound(double x) {
  final floor = x.floor();
  final frac = x - floor;
  if (frac < 0.5) return floor;
  if (frac > 0.5) return floor + 1;
  return floor.isEven ? floor : floor + 1;
}

double _roundTo(double x, int digits) {
  final f = math.pow(10, digits).toDouble();
  return _pyRound(x * f) / f;
}

String _str(Object? v) {
  if (v == null) return '';
  if (v is double && v == v.truncateToDouble()) return v.toInt().toString();
  return v.toString();
}

double _millisToSec(Object? v) => v is num ? v / 1000 : 0;

String _year4(Object? v) {
  final s = _str(v);
  return s.length <= 4 ? s : s.substring(0, 4);
}

Map<String, dynamic> _asMap(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

List<dynamic> _asList(Object? v) => v is List ? v : const [];

/// GET خام با همان هدرها؛ خطای HTTP (>=400) مثل urllib استثنا می‌شود.
Future<List<int>> _httpGetBytes(String url, {int timeoutSec = 20}) async {
  final client = HttpClient();
  try {
    final req = await client
        .getUrl(Uri.parse(url))
        .timeout(Duration(seconds: timeoutSec));
    req.headers.set(HttpHeaders.userAgentHeader, userAgent);
    final resp = await req.close().timeout(Duration(seconds: timeoutSec));
    final bytes = await resp
        .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk))
        .timeout(Duration(seconds: timeoutSec));
    if (resp.statusCode >= 400) {
      throw HttpException('HTTP ${resp.statusCode}', uri: Uri.parse(url));
    }
    return bytes;
  } finally {
    client.close();
  }
}

class Searcher {
  bool online;
  String? cacheFile;
  Map<String, dynamic> cache = {};
  DateTime? _lastMb;

  Searcher({this.cacheFile, this.online = true}) {
    final f = cacheFile;
    if (f != null) {
      final file = File(f);
      if (file.existsSync()) {
        try {
          final data = jsonDecode(file.readAsStringSync());
          if (data is Map) {
            cache = data.cast<String, dynamic>();
          }
        } catch (_) {
          cache = {};
        }
      }
    }
  }

  void saveCache() {
    final f = cacheFile;
    if (f != null) {
      final file = File(f);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(cache));
    }
  }

  Future<(Map<String, dynamic>, bool)> _httpJson(String url,
      {int timeoutSec = 20}) async {
    if (cache.containsKey(url)) {
      return (_asMap(cache[url]), true);
    }
    if (!online) return ({'_error': 'offline'}, false);
    Map<String, dynamic> data;
    try {
      final bytes = await _httpGetBytes(url, timeoutSec: timeoutSec);
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      data = _asMap(decoded);
    } on HttpException catch (e) {
      // معادل HTTPError پایتون: کد وضعیت در پیام ماست.
      final m = RegExp(r'HTTP (\d+)').firstMatch(e.message);
      data = {'_http_error': m != null ? int.parse(m.group(1)!) : 0};
    } catch (e) {
      data = {'_error': e.toString()};
    }
    // خطاهای موقت کش نمی‌شوند تا دفعه‌ی بعد دوباره تلاش شود
    if (!data.containsKey('_http_error') && !data.containsKey('_error')) {
      cache[url] = data;
    }
    return (data, false);
  }

  Future<List<Candidate>> itunesCandidates(String artist, String title) async {
    final q = '$artist $title'.trim();
    if (q.isEmpty) return [];
    final url =
        'https://itunes.apple.com/search?entity=song&limit=10&term=${_pyQuote(q)}';
    final (data, cached) = await _httpJson(url);
    if (!cached) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    final out = <Candidate>[];
    for (final x in _asList(data['results'])) {
      final item = _asMap(x);
      final art = _str(item['artworkUrl100'])
          .replaceAll(RegExp(r'/\d+x\d+bb\.'), '/600x600bb.');
      out.add(Candidate(
        artist: _str(item['artistName']),
        title: _str(item['trackName']),
        album: _str(item['collectionName']),
        year: _year4(item['releaseDate']),
        genre: _str(item['primaryGenreName']),
        track: _str(item['trackNumber']),
        artworkUrl: art,
        sourceUrl: _str(item['trackViewUrl']),
        duration: _millisToSec(item['trackTimeMillis']),
        via: 'iTunes',
      ));
    }
    return out;
  }

  Future<List<Candidate>> musicbrainzCandidates(
      String artist, String title) async {
    if (artist.isEmpty || title.isEmpty) return [];
    final query = 'artist:"$artist" AND recording:"$title"';
    final url = 'https://musicbrainz.org/ws/2/recording/?fmt=json&limit=5'
        '&query=${_pyQuote(query)}';
    if (!cache.containsKey(url)) {
      final last = _lastMb;
      final elapsed = last == null
          ? double.infinity
          : DateTime.now().difference(last).inMicroseconds / 1e6;
      final wait = 1.1 - elapsed;
      if (wait > 0) {
        await Future<void>.delayed(
            Duration(microseconds: (wait * 1e6).round()));
      }
    }
    final (data, cached) = await _httpJson(url);
    if (!cached) {
      _lastMb = DateTime.now();
    }
    final out = <Candidate>[];
    for (final x in _asList(data['recordings'])) {
      final item = _asMap(x);
      final score = item['score'];
      if ((score is num ? score : 0) < 85) {
        continue;
      }
      final releases = _asList(item['releases']);
      final rel = releases.isEmpty ? <String, dynamic>{} : _asMap(releases[0]);
      var art = '';
      if (_str(rel['id']).isNotEmpty) {
        art = 'https://coverartarchive.org/release/${_str(rel['id'])}/front-500';
      }
      final candArtist = _asList(item['artist-credit'])
          .map((c) => _str(_asMap(c)['name']))
          .join(' ');
      out.add(Candidate(
        artist: candArtist,
        title: _str(item['title']),
        album: _str(rel['title']),
        year: _year4(rel['date']),
        genre: '',
        track: '',
        artworkUrl: art,
        sourceUrl: 'https://musicbrainz.org/recording/${_str(item['id'])}',
        duration: _millisToSec(item['length']),
        via: 'MusicBrainz',
      ));
    }
    return out;
  }
}

// ---------------------------------------------------------------------------
// داوری تطابق: سطح اطمینان
// ---------------------------------------------------------------------------

/// برمی‌گرداند: ('certain'|'uncertain'|null, امتیازها)
(String?, Map<String, double>) judge(String artist, String title,
    double duration, Candidate cand,
    {bool effect = false}) {
  if (duration == 0 || cand.duration == 0) {
    return (null, <String, double>{});
  }
  final durDiff = (cand.duration - duration).abs();
  final ts = sim(title, cand.title);
  final ars = artist.isNotEmpty ? sim(artist, cand.artist) : 0.0;
  final scores = <String, double>{
    'title_sim': _roundTo(ts, 3),
    'artist_sim': _roundTo(ars, 3),
    'dur_diff': _roundTo(durDiff, 1),
  };
  if (effect) {
    final ratio = duration / cand.duration;
    if (artist.isNotEmpty && ts >= 0.90 && ars >= 0.85 &&
        ratio >= 0.6 && ratio <= 1.7) {
      return ('certain', scores);
    }
    if (ts >= 0.75 && (artist.isEmpty || ars >= 0.60) &&
        ratio >= 0.55 && ratio <= 1.9) {
      return ('uncertain', scores);
    }
    return (null, scores);
  }
  // نسخه‌ی متفاوت (لایو/ریمیکس/کاور...) با آهنگ اصلی یکی نیست
  final candVer = versionRe
      .allMatches(cand.title)
      .map((m) => m.group(1)!.toLowerCase())
      .toSet();
  final clueVer =
      versionRe.allMatches(title).map((m) => m.group(1)!.toLowerCase()).toSet();
  final sameVer =
      candVer.length == clueVer.length && candVer.containsAll(clueVer);
  if (!sameVer && (candVer.isNotEmpty || clueVer.isNotEmpty)) {
    // فقط وقتی هر دو دقیقاً یک نسخه را بگویند قطعی می‌شود
    if (durDiff <= 6 && ts >= 0.75 && (artist.isEmpty || ars >= 0.6)) {
      return ('uncertain', scores);
    }
    return (null, scores);
  }
  if (artist.isNotEmpty) {
    if (ts >= 0.90 && ars >= 0.85 && durDiff <= 2) {
      return ('certain', scores);
    }
    if (ts >= 0.75 && ars >= 0.60 && durDiff <= 6) {
      return ('uncertain', scores);
    }
    return (null, scores);
  }
  // بدون سرنخ خواننده: فقط تطابق کامل اسم و مدتِ تقریباً دقیق
  if (ts >= 0.98 && durDiff <= 1.5) {
    return ('certain', scores);
  }
  if (ts >= 0.85 && durDiff <= 4) {
    return ('uncertain', scores);
  }
  return (null, scores);
}

Candidate _copyCandidate(Candidate c) => Candidate(
      artist: c.artist,
      title: c.title,
      album: c.album,
      year: c.year,
      genre: c.genre,
      track: c.track,
      artworkUrl: c.artworkUrl,
      sourceUrl: c.sourceUrl,
      via: c.via,
      duration: c.duration,
      tier: c.tier,
      scores: Map<String, double>.of(c.scores),
    );

bool _fieldEq(String? existing, String proposal) =>
    proposal.isEmpty || norm(existing) == norm(proposal);

bool _yearEq(String? existing, String proposal) =>
    proposal.isEmpty || cleanYear(existing) == cleanYear(proposal);

bool _trackEq(String? existing, String proposal) {
  if (proposal.isEmpty) return true;
  int? lead(String? s) =>
      int.tryParse(RegExp(r'(\d+)').firstMatch(s ?? '')?.group(1) ?? '');
  return lead(existing) == lead(proposal);
}

/// تگ فعلی فایل همین پیشنهاد است؟ (بعد از اعمال، اسکن دوباره نباید
/// همان آهنگ را قطعی/نامطمئن/تمیزکردن نشان دهد.)
bool tagsMatchProposal(FileInfo info, Candidate c) =>
    norm(info.artist) == norm(c.artist) &&
    norm(info.title) == norm(c.title) &&
    _fieldEq(info.album, c.album) &&
    _fieldEq(info.genre, c.genre) &&
    _yearEq(info.year, c.year) &&
    _trackEq(info.track, c.track);

/// «درست‌شده»: تگ‌ها همان پیشنهادند و کاور هم هست (یا منبعی برای
/// کاور نیست). اگر کاور نیست ولی منبعش هست، درست‌شده نیست تا اعمال
/// بعدی کاور را بیاورد.
bool isAlreadyDone(FileInfo info, Candidate c) =>
    tagsMatchProposal(info, c) && (info.hasCover || c.artworkUrl.isEmpty);

/// برای یک فایل نتیجه می‌سازد: وضعیت + پیشنهاد + گزینه‌ها.
Future<SongRow> matchRow(FileInfo info, Searcher searcher) async {
  final (artist, title) = identity(info.file, info);
  final duration = info.duration;
  final row = SongRow(
    file: info.file,
    path: info.path,
    duration: duration,
    misnamed: info.misnamed,
    format: info.format.isNotEmpty ? info.format : info.ext,
    oldArtist: unwrap(info.artist),
    oldTitle: unwrap(info.title),
    oldAlbum: unwrap(info.album),
    clueArtist: artist,
    clueTitle: title,
    status: 'unknown',
    proposal: null,
    candidates: [],
    note: '',
  );
  if (info.error.isNotEmpty) {
    row.note = info.error;
    return row;
  }
  if (isMix(info.file, info, duration)) {
    row.status = 'mix-skip';
    row.note = 'ریمیکس/میکس/پادکست؛ دست\u200Cنخورده می\u200Cماند';
    return row;
  }
  if (title.isEmpty || duration == 0) {
    row.note = 'سرنخ کافی نیست';
    return row;
  }

  var (baseTitle, effect) = splitEffect(title);
  if (effect.isEmpty && effectRe.hasMatch(info.file)) {
    final stem = info.file.replaceAll(RegExp(r'\.[^.]+$'), '');
    effect = splitEffect(stem.split(' - ').last).$2;
  }
  final judged = <Candidate>[]; // tier و scores روی خود گزینه ست می‌شود
  for (final cand in await searcher.itunesCandidates(artist, baseTitle)) {
    final (tier, scores) =
        judge(artist, baseTitle, duration, cand, effect: effect.isNotEmpty);
    if (tier != null) {
      judged.add(_copyCandidate(cand)
        ..tier = tier
        ..scores = scores);
    }
  }
  if (!judged.any((c) => c.tier == 'certain')) {
    for (final cand
        in await searcher.musicbrainzCandidates(artist, baseTitle)) {
      final (tier, scores) = judge(artist, baseTitle, duration, cand,
          effect: effect.isNotEmpty);
      if (tier != null) {
        judged.add(_copyCandidate(cand)
          ..tier = tier
          ..scores = scores);
      }
    }
  }

  // حذف گزینه‌های تکراری (همان خواننده+اسم+مدت)
  final seen = <String>{};
  final uniq = <Candidate>[];
  for (final cand in judged) {
    final key =
        '${norm(cand.artist)}\u0000${norm(cand.title)}\u0000${_pyRound(cand.duration)}';
    if (seen.contains(key)) continue;
    seen.add(key);
    uniq.add(cand);
  }
  // مرتب‌سازی پایدار مثل پایتون: قطعی اول، اختلاف مدت کمتر، شباهت بیشتر.
  final order = List<int>.generate(uniq.length, (i) => i);
  order.sort((ia, ib) {
    final a = uniq[ia];
    final b = uniq[ib];
    final ta = a.tier == 'certain' ? 0 : 1;
    final tb = b.tier == 'certain' ? 0 : 1;
    if (ta != tb) return ta - tb;
    final dd = a.scores['dur_diff']!.compareTo(b.scores['dur_diff']!);
    if (dd != 0) return dd;
    final sa = -(a.scores['title_sim']! + a.scores['artist_sim']!);
    final sb = -(b.scores['title_sim']! + b.scores['artist_sim']!);
    final ss = sa.compareTo(sb);
    if (ss != 0) return ss;
    return ia - ib;
  });
  final sorted = [for (final i in order) uniq[i]];

  var certain = sorted.where((c) => c.tier == 'certain').toList();
  // اگر دو «قطعی» متفاوت وجود داشته باشد، هیچ‌کدام قطعی نیست
  if (certain.length > 1) {
    final identities =
        certain.map((c) => '${norm(c.artist)}\u0000${norm(c.title)}').toSet();
    if (identities.length > 1) {
      for (final c in sorted) {
        c.tier = 'uncertain';
      }
      certain = [];
    }
  }

  row.candidates = sorted.take(5).toList();

  if (certain.isNotEmpty) {
    final best = certain[0];
    final cleanedAlbum = cleanAlbum(best.album, best.artist, best.title);
    final cand = best.copyWith(
      title: effect.isNotEmpty && !effectRe.hasMatch(best.title)
          ? '${best.title} ($effect)'
          : null,
      genre: best.genre.isEmpty ? cleanGenre(info.genre) : null,
      year: best.year.isEmpty ? cleanYear(info.year) : null,
      album: cleanedAlbum.isNotEmpty ? cleanedAlbum : best.album,
    );
    row.proposal = cand;
    if (isAlreadyDone(info, cand)) {
      row.status = 'done';
      row.note = 'از قبل درست است؛ تغییری لازم نیست';
    } else {
      row.status = 'certain';
      row.note = 'تطابق قطعی از ${cand.via} (اسم و مدت توافق دارند)';
    }
    return row;
  }
  if (sorted.isNotEmpty) {
    // اگر کاربر قبلاً یکی از گزینه‌ها را اعمال کرده، تگ فعلی همان است.
    final applied = sorted.where((c) => isAlreadyDone(info, c)).firstOrNull;
    if (applied != null) {
      row.status = 'done';
      row.proposal = _copyCandidate(applied);
      row.note = 'از قبل درست است؛ تغییری لازم نیست';
      return row;
    }
    row.status = 'uncertain';
    row.proposal = _copyCandidate(sorted[0]);
    if (effect.isNotEmpty && !effectRe.hasMatch(row.proposal!.title)) {
      row.proposal =
          row.proposal!.copyWith(title: '${row.proposal!.title} ($effect)');
    }
    row.note = 'گزینه پیدا شد ولی یک نشانه نمی\u200Cخواند؛ خودت انتخاب کن';
    return row;
  }
  // منبع رسمی پیدا نشد: پیشنهاد تمیزکردن تگ فعلی (نامطمئن، انتخاب با کاربر)
  if (artist.isNotEmpty && title.isNotEmpty) {
    row.status = 'cleaned';
    row.proposal = Candidate(
      artist: artist,
      title: title,
      album: cleanAlbum(info.album, artist, title),
      year: cleanYear(info.year),
      genre: cleanGenre(info.genre),
      track: '',
      artworkUrl: '',
      sourceUrl: '',
      duration: duration,
      via: 'تگ فعلی تمیز\u200Cشده',
    );
    if (tagsMatchProposal(info, row.proposal!) &&
        !isSiteish(info.artist) &&
        !isSiteish(info.title) &&
        !isSiteish(info.album)) {
      row.status = 'done';
      row.note = 'از قبل درست است؛ تغییری لازم نیست';
    } else {
      row.note = 'منبع رسمی پیدا نشد؛ فقط واترمارک تگ فعلی پاک می\u200Cشود';
    }
    return row;
  }
  row.note = 'شناسایی نشد';
  return row;
}

// ---------------------------------------------------------------------------
// متن آهنگ از LRCLIB (فقط با توافق اسم و مدت)
// ---------------------------------------------------------------------------

final _siteRe = RegExp(
    r'(https?://|www\.|\.(com|net|org|ir|info|me|co|site|online|xyz|'
    r'music|mp3|dl)\b|دانلود|download)',
    caseSensitive: false);

/// متن واقعی یا واترمارک سایت؟ متن واقعی چند خط و چند ده کلمه است.
bool isRealLyrics(String? text) {
  if (text == null || text.isEmpty) return false;
  final lines =
      text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  if (lines.length < 4 || words < 25) return false;
  final siteLines = lines.where((l) => _siteRe.hasMatch(l)).length;
  return siteLines <= (lines.length ~/ 10 < 1 ? 1 : lines.length ~/ 10);
}

Future<String?> fetchLyrics(String artist, String title, double duration,
    [String album = '']) async {
  if (artist.isEmpty || title.isEmpty) return null;
  final params = <String, String>{
    'artist_name': artist,
    'track_name': title,
  };
  if (album.isNotEmpty) {
    params['album_name'] = album;
  }
  if (duration != 0) {
    params['duration'] = _pyRound(duration).toString();
  }
  final url = 'https://lrclib.net/api/get?${_pyUrlEncode(params)}';
  Map<String, dynamic> data;
  try {
    final bytes = await _httpGetBytes(url, timeoutSec: 15);
    data = _asMap(jsonDecode(utf8.decode(bytes, allowMalformed: true)));
  } catch (_) {
    return null;
  }
  final lyrics = data['plainLyrics'];
  if (lyrics is! String || lyrics.isEmpty) return null;
  // داوری: اسم و مدت نتیجه باید با آهنگ بخواند
  if (sim(artist, _str(data['artistName'])) < 0.8) return null;
  if (sim(title, _str(data['trackName'])) < 0.85) return null;
  final dataDuration = data['duration'];
  if (duration != 0 &&
      dataDuration is num &&
      dataDuration != 0 &&
      (dataDuration - duration).abs() > 2) {
    return null;
  }
  return isRealLyrics(lyrics) ? lyrics : null;
}

/// کاور با جایگزین: اول لینک اصلی، اگر نشد (مثلاً Cover Art Archive
/// کاور ندارد) از iTunes با همان خواننده+اسم، فقط با شباهت بالا.
Future<List<int>?> fetchCoverWithFallback(
    Searcher searcher, String artist, String title, String primaryUrl) async {
  final primary = await fetchCover(primaryUrl);
  if (primary != null) return primary;
  if (!searcher.online) return null;
  for (final c in await searcher.itunesCandidates(artist, title)) {
    if (c.artworkUrl.isEmpty || c.artworkUrl == primaryUrl) continue;
    if (sim(artist, c.artist) >= 0.85 && sim(title, c.title) >= 0.90) {
      final cover = await fetchCover(c.artworkUrl);
      if (cover != null) return cover;
    }
  }
  return null;
}

Future<List<int>?> fetchCover(String url) async {
  if (url.isEmpty) return null;
  try {
    final data = await _httpGetBytes(url, timeoutSec: 20);
    final isJpeg =
        data.length >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF;
    const pngMagic = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    var isPng = data.length >= pngMagic.length;
    if (isPng) {
      for (var i = 0; i < pngMagic.length; i++) {
        if (data[i] != pngMagic[i]) {
          isPng = false;
          break;
        }
      }
    }
    if (isJpeg || isPng) return data;
  } catch (_) {
    // مثل پایتون: هر خطایی یعنی کاور نداریم
  }
  return null;
}

// ---------------------------------------------------------------------------
// تغییر نام: Artist - Title لاتین + پسوند نسخه داخل پرانتز
// ---------------------------------------------------------------------------
bool isLatin(String s) {
  if (s.isEmpty) return false;
  final allowed = '’‘“”–—'.runes.toSet();
  return s.runes.every((r) => r < 0x250 || allowed.contains(r));
}

String sanitize(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
  return _stripChars(cleaned.replaceAll(RegExp(r'\s+'), ' '), ' .');
}

final RegExp _letterRe = RegExp(r'\p{L}', unicode: true);

/// معادل str.title() پایتون برای پسوند نسخه («piano version» -> «Piano Version»).
String _pyTitle(String s) {
  final sb = StringBuffer();
  var prevCased = false;
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final isLetter = _letterRe.hasMatch(ch);
    if (isLetter && !prevCased) {
      sb.write(ch.toUpperCase());
    } else {
      sb.write(ch.toLowerCase());
    }
    prevCased = isLetter;
  }
  return sb.toString();
}

String versionSuffix(String? oldTitle, String? filename, String? newTitle) {
  for (final src in [oldTitle ?? '', filename ?? '']) {
    for (final m in RegExp(r'[\(\[]([^\)\]]+)[\)\]]').allMatches(src)) {
      final inner = m.group(1)!.trim();
      if (versionRe.hasMatch(inner) &&
          !(newTitle ?? '').toLowerCase().contains(inner.toLowerCase())) {
        return ' (${_pyTitle(inner)})';
      }
    }
  }
  return '';
}

/// اسم جدید را برمی‌گرداند یا null اگر لاتین نیست/پیشنهاد ندارد.
String? planRename(SongRow row) {
  final meta = row.proposal;
  final artist = meta?.artist ?? '';
  final title = meta?.title ?? '';
  if (artist.isEmpty || title.isEmpty) return null;
  if (!(isLatin(artist) && isLatin(title))) return null;
  final suffix = versionSuffix(row.oldTitle, row.file, title);
  var fmt = row.format;
  if (fmt.isEmpty) {
    final dot = row.file.lastIndexOf('.');
    fmt = dot >= 0 ? row.file.substring(dot + 1) : '';
  }
  return '${sanitize('$artist - $title$suffix')}.$fmt';
}

// ---------------------------------------------------------------------------
// حال‌وهوا: امتیاز آهنگ‌های خود کاربر + کشف تازه از Deezer
// امتیازدهی تابع خالص است (بدون فایل/شبکه) تا تست‌پذیر باشد.
// ---------------------------------------------------------------------------

/// شناسه‌ی حال‌وهواها به ترتیب نمایش در UI.
const List<String> moodIds = [
  'happy', 'sad', 'romantic', 'calm', 'energetic', 'focus',
];

/// چیپ‌های صفحه: «همه» اول، بعد شش حال‌وهوا.
const List<String> moodChipIds = ['all', ...moodIds];

/// کلیدواژه‌های سبک (genre) برای هر حال‌وهوا؛ فارسی و انگلیسی.
const Map<String, List<String>> moodGenreKeywords = {
  'happy': [
    'dance', 'disco', 'funk', 'happy', 'party',
    'شاد', 'رقص', 'بندری', 'شش و هشت',
  ],
  'sad': [
    'blues', 'sad', 'melancholy', 'soul',
    'غمگین', 'دلگیر', 'بلوز',
  ],
  'romantic': [
    'romantic', 'love', 'ballad', 'r&b',
    'عاشقانه', 'رمانتیک', 'بالاد',
  ],
  'calm': [
    'ambient', 'chill', 'lofi', 'lo-fi', 'acoustic', 'piano',
    'instrumental', 'classical', 'jazz', 'easy listening',
    'آرام', 'بی‌کلام', 'سنتی', 'کلاسیک', 'پیانو',
  ],
  'energetic': [
    'rock', 'metal', 'punk', 'edm', 'electronic', 'techno', 'house',
    'hip hop', 'hip-hop', 'rap', 'trap', 'dance',
    'راک', 'متال', 'رپ', 'هیپ‌هاپ', 'الکترونیک', 'پرانرژی',
  ],
  'focus': [
    'instrumental', 'ambient', 'classical', 'lofi', 'lo-fi', 'study',
    'soundtrack', 'piano', 'focus',
    'بی‌کلام', 'کلاسیک', 'تمرکز', 'موسیقی متن',
  ],
};

/// کلیدواژه‌های متن و اسم آهنگ برای هر حال‌وهوا؛ فارسی و انگلیسی.
const Map<String, List<String>> moodLyricKeywords = {
  'happy': [
    'شاد', 'شادی', 'خنده', 'لبخند', 'رقص', 'جشن', 'خوشحال', 'خوشی',
    'happy', 'smile', 'dance', 'joy', 'sunshine', 'party', 'laugh',
    'celebrate',
    // عنوان‌های فینگلیش (Deezer اسم فارسی را لاتین می‌نویسد)
    'shad', 'shadi', 'khandeh', 'labkhand', 'raqs', 'raghs', 'jashn',
    'khoshhal', 'bahar', 'aroosi',
  ],
  'sad': [
    'غم', 'گریه', 'اشک', 'دلتنگ', 'تنهایی', 'جدایی', 'درد', 'حسرت',
    'sad', 'cry', 'tears', 'lonely', 'goodbye', 'pain', 'heartbreak',
    'blue', 'sorrow',
    'gham', 'ghamgin', 'gerye', 'ashk', 'tanha', 'tanhayi', 'deltang',
    'jodayi', 'dard', 'hasrat', 'khodahafez', 'gerefteh', 'soghoot',
    'khasteh', 'bikas', 'gharib',
  ],
  'romantic': [
    'عشق', 'عاشق', 'دوستت دارم', 'بوسه', 'آغوش', 'دلبر', 'محبوب',
    'love', 'kiss', 'darling', 'forever', 'baby', 'heart',
    'eshgh', 'ashegh', 'asheghaneh', 'booseh', 'aghoosh', 'delbar',
    'mahboob', 'negar', 'majnoon',
  ],
  'calm': [
    'آرام', 'سکوت', 'خواب', 'نسیم', 'مهتاب', 'دریا', 'رویا',
    'calm', 'quiet', 'dream', 'sleep', 'gentle', 'breeze', 'moonlight',
    'peace',
    'aram', 'aramesh', 'sokoot', 'khab', 'nasim', 'mahtab', 'darya',
    'roya',
  ],
  'energetic': [
    'آتش', 'پرواز', 'بدو', 'قدرت', 'هیجان', 'زنده',
    'fire', 'run', 'power', 'alive', 'wild', 'energy', 'tonight',
    'atash', 'parvaz', 'ghodrat', 'hayajan', 'zendeh',
  ],
  'focus': [
    'تمرکز', 'مطالعه',
    'focus', 'study', 'concentrate', 'tamarkoz',
  ],
};

/// نرمال‌سازی برای جست‌وجوی کلیدواژه: حروف کوچک، ي/ك عربی به ی/ک،
/// نیم‌فاصله به فاصله.
String _moodNorm(String? s) => (s ?? '')
    .toLowerCase()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200C', ' ');

final RegExp _latinKeywordRe = RegExp(r'^[a-z0-9 &\-]+$');
final Map<String, RegExp> _keywordReCache = {};

/// شمارش رخداد کلیدواژه در متن نرمال‌شده؛ انگلیسی با مرز کلمه،
/// فارسی زیررشته‌ای (پسوندها هم گرفته می‌شوند). سقف ۳ رخداد.
int _keywordHits(String text, String keyword) {
  final kw = _moodNorm(keyword);
  if (kw.isEmpty || text.isEmpty) return 0;
  var hits = 0;
  if (_latinKeywordRe.hasMatch(kw)) {
    hits = (_keywordReCache[kw] ??=
            RegExp('\\b${RegExp.escape(kw)}\\b'))
        .allMatches(text)
        .length;
  } else {
    var from = 0;
    while (true) {
      final idx = text.indexOf(kw, from);
      if (idx < 0) break;
      hits++;
      from = idx + kw.length;
    }
  }
  return hits > 3 ? 3 : hits;
}

/// امتیاز هر حال‌وهوا برای یک آهنگ: سبک وزن ۳، اسم آهنگ وزن ۲،
/// متن آهنگ هر رخداد وزن ۱ (با سقف). خروجی برای هر شش حال‌وهوا.
Map<String, double> moodScores(String? genre, String? lyrics, String? title) {
  final g = _moodNorm(genre);
  final l = _moodNorm(lyrics);
  final t = _moodNorm(title);
  final out = <String, double>{};
  for (final mood in moodIds) {
    var score = 0.0;
    for (final kw in moodGenreKeywords[mood]!) {
      if (_keywordHits(g, kw) > 0) score += 3;
    }
    for (final kw in moodLyricKeywords[mood]!) {
      if (_keywordHits(t, kw) > 0) score += 2;
      score += _keywordHits(l, kw);
    }
    out[mood] = score;
  }
  return out;
}

const Map<String, String> moodOpposite = {
  'happy': 'sad',
  'sad': 'happy',
  'calm': 'energetic',
  'energetic': 'calm',
};

/// امتیاز خالص یک حال‌وهوا: خودش منهای حالِ مخالفش (شاد↔غمگین،
/// آرام↔پرانرژی) تا یک آهنگ در هر دو لیست مخالف نیاید.
double moodNetScore(Map<String, double> scores, String mood) =>
    (scores[mood] ?? 0) - (scores[moodOpposite[mood]] ?? 0);

/// فقط آهنگ‌های اصلاح‌شده‌ی قطعی/تمیز/درست‌شده وارد تحلیل حال‌وهوا
/// می‌شوند؛ نامطمئن/ناشناخته/ریمیکس/میکس کنار گذاشته می‌شوند.
const Set<String> moodEligibleStatuses = {'certain', 'cleaned', 'done'};

const Set<String> _junkNames = {
  'unknown artist', 'unknown', 'various artists', 'va', 'artist',
  'singer', 'untitled', 'track', 'audio', 'song', 'test', 'demo',
  'sample', 'placeholder', 'xxx', 'lorem ipsum',
  'خواننده', 'ناشناس', 'نامشخص', 'بدون عنوان', 'آهنگ',
};

/// تگ آشغال: خالی، Unknown Artist، فقط شماره‌ی ترک، اسم سایت دانلود،
/// یا بدون هیچ حرفی. چنین آهنگی نه پیشنهاد محلی می‌شود نه مبنای کشف.
bool isJunkArtistTitle(String artist, String title) {
  final a = artist.trim();
  final t = title.trim();
  if (a.isEmpty || t.isEmpty) return true;
  if (_junkNames.contains(norm(a)) || _junkNames.contains(norm(t))) {
    return true;
  }
  if (RegExp(r'^(track\s*)?\d+$', caseSensitive: false).hasMatch(t)) {
    return true;
  }
  if (isSiteish(a) || isSiteish(t)) return true;
  final letter = RegExp(r'\p{L}', unicode: true);
  // خواننده‌ی عددی واقعی هم هست (مثل 311)؛ اسم آهنگ باید حرف داشته باشد.
  if (!letter.hasMatch(a) && !RegExp(r'\d').hasMatch(a)) return true;
  if (!letter.hasMatch(t)) return true;
  return false;
}

/// اسم خواننده‌ی آشغال (برای خواننده‌های مرتبط Deezer).
bool isJunkArtistName(String name) {
  final n = name.trim();
  if (n.isEmpty || _junkNames.contains(norm(n)) || isSiteish(n)) return true;
  return !RegExp(r'[\p{L}\d]', unicode: true).hasMatch(n);
}

// --- Deezer (بدون کلید): خواننده‌های مرتبط با خواننده‌های محبوب کاربر ---

/// لینک جستجوی اسپاتیفای؛ برنامه‌اش را باز می‌کند وگرنه مرورگر.
String spotifySearchUrl(String query) =>
    'https://open.spotify.com/search/${Uri.encodeComponent(query.trim().replaceAll(RegExp(r'\s+'), ' '))}';

class DeezerArtist {
  final int id;
  final String name;
  final String pictureUrl;
  const DeezerArtist(this.id, this.name, {this.pictureUrl = ''});
}

/// عکس پروفایل خواننده از فیلدهای picture* پاسخ Deezer؛ فقط لینک
/// امن CDN خودش، وگرنه خالی (کاشی حرف اول می‌آید).
String deezerPictureUrl(Map<String, dynamic> item) {
  for (final key in const [
    'picture_medium', 'picture_big', 'picture', 'picture_xl',
    'picture_small',
  ]) {
    final url = _str(item[key]);
    if (url.startsWith('https://') && url.contains('dzcdn.net')) {
      return url;
    }
  }
  return '';
}

class DeezerTrack {
  final String title;
  final String artist;
  final String coverUrl;
  final String link;
  // سبک اگر پاسخ Deezer داشته باشد (در /top معمولاً نیست) و رتبه‌ی
  // محبوبیت Deezer (rank؛ بزرگ‌تر = محبوب‌تر) برای مرتب‌سازی لایه‌ی ضعیف.
  final String genre;
  final int rank;
  final String artistPictureUrl;
  final int artistId;
  String get artistLink =>
      artistId > 0 ? 'https://www.deezer.com/artist/$artistId' : '';
  const DeezerTrack(
      {this.title = '',
      this.artist = '',
      this.coverUrl = '',
      this.link = '',
      this.genre = '',
      this.rank = 0,
      this.artistPictureUrl = '',
      this.artistId = 0});
}

/// شناسه‌ی خواننده از پاسخ /search/artist؛ تطابق دقیقِ نرمال‌شده اول،
/// وگرنه اولین نتیجه.
int? parseDeezerArtistId(Map<String, dynamic> data, String name) {
  final items = _asList(data['data']);
  int? first;
  for (final x in items) {
    final item = _asMap(x);
    final id = item['id'];
    if (id is! num) continue;
    first ??= id.toInt();
    if (norm(_str(item['name'])) == norm(name)) return id.toInt();
  }
  return first;
}

/// خواننده‌های مرتبط از پاسخ /artist/<id>/related.
List<DeezerArtist> parseDeezerRelated(Map<String, dynamic> data) {
  final out = <DeezerArtist>[];
  for (final x in _asList(data['data'])) {
    final item = _asMap(x);
    final id = item['id'];
    final name = _str(item['name']);
    if (id is num && !isJunkArtistName(name)) {
      out.add(DeezerArtist(id.toInt(), name,
          pictureUrl: deezerPictureUrl(item)));
    }
  }
  return out;
}

/// آهنگ‌های برتر از پاسخ /artist/<id>/top.
List<DeezerTrack> parseDeezerTracks(Map<String, dynamic> data) {
  final out = <DeezerTrack>[];
  for (final x in _asList(data['data'])) {
    final item = _asMap(x);
    final title = _str(item['title']);
    final artist = _str(_asMap(item['artist'])['name']);
    final link = _str(item['link']);
    // ورودی آشغال Deezer دور ریخته می‌شود: خواننده/اسم واقعی و لینک لازم است.
    if (isJunkArtistTitle(artist, title)) continue;
    if (!link.startsWith('https://')) continue;
    // genre در پاسخ /top معمولاً نیست؛ اگر بود (رشته، لیست، یا
    // genres.data[].name) برداشته می‌شود تا لایه‌ی متوسط امتیازدهی
    // از آن استفاده کند. rank محبوبیت Deezer است.
    var genre = _str(item['genre']);
    if (genre.isEmpty) {
      final genres = item['genres'];
      if (genres is List) {
        genre = genres.map(_str).where((g) => g.isNotEmpty).join(', ');
      } else if (genres is Map) {
        genre = _asList(_asMap(genres)['data'])
            .map((g) => _str(_asMap(g)['name']))
            .where((g) => g.isNotEmpty)
            .join(', ');
      }
    }
    if (genre.isEmpty) genre = _str(_asMap(item['album'])['genre']);
    final rank = item['rank'];
    out.add(DeezerTrack(
      title: title,
      artist: artist,
      coverUrl: _str(_asMap(item['album'])['cover_medium']),
      link: link,
      genre: genre,
      rank: rank is num ? rank.toInt() : 0,
      artistPictureUrl: deezerPictureUrl(_asMap(item['artist'])),
      artistId: _asMap(item['artist'])['id'] is num
          ? (_asMap(item['artist'])['id'] as num).toInt()
          : 0,
    ));
  }
  return out;
}

// --- نرمال‌سازی نسخه‌ها: feat/collaboration/version همان آهنگ‌اند ---

final RegExp _featRe = RegExp(r'\b(?:feat\.|ft\.|featuring|feat|ft)(?=[\s\)\]]|$)',
    caseSensitive: false);
final RegExp _versionWordRe = RegExp(
    r'\b(live|remix|acoustic|instrumental|karaoke|cover|radio edit|'
    r'extended|slowed|reverb|sped up|bass boosted|nightcore|'
    r'remaster(ed)?|version|edit|mix|demo|single|album)\b',
    caseSensitive: false);

/// اسم آهنگ بدون پسوند نسخه/feat: «Song (Live)»، «Song - Remix» و
/// «Song (feat. X)» همه «song» می‌شوند تا کشف، نسخه‌ی دیگری از آهنگ
/// خود کاربر را پیشنهاد ندهد. عنوان اصلی («Live Forever») دست نمی‌خورد.
String canonicalTrackTitle(String title) {
  var t = title.trim();
  // بخش‌های داخل پرانتز/کروشه که feat یا نسخه‌اند حذف می‌شوند.
  t = t.replaceAllMapped(RegExp(r'[\(\[]([^\(\)\[\]]*)[\)\]]'), (m) {
    final inner = m.group(1)!;
    return (_featRe.hasMatch(inner) || _versionWordRe.hasMatch(inner))
        ? ' '
        : m.group(0)!;
  });
  // «Song feat. X» بدون پرانتز: از feat به بعد مال خواننده‌ی مهمان است.
  t = t.replaceAll(
      RegExp(r'\b(?:feat\.|ft\.|featuring|feat|ft)(?=\s|$).*$',
          caseSensitive: false),
      ' ');
  // پسوند خط‌تیره‌ای نسخه: «Song - Live» / «Song - Radio Edit».
  t = t.replaceAll(
      RegExp(
          r'\s[-–—]\s*[^-–—]*\b(live|remix|acoustic|instrumental|'
          r'karaoke|cover|radio edit|extended|slowed|reverb|sped up|'
          r'bass boosted|nightcore|remaster(ed)?|version|edit|mix|'
          r'demo)\b.*$',
          caseSensitive: false),
      ' ');
  return norm(t);
}

/// خواننده‌های یک اسم مشترک: «A & B»، «A feat. B»، «A x B» به
/// [A, B] شکسته می‌شوند (برای بذر Deezer و فیلتر مالکیت). کاما/and
/// شکسته نمی‌شوند تا اسم گروه‌ها و «Simon and Garfunkel» سالم بمانند.
List<String> splitArtistNames(String artist) {
  var a = artist.trim();
  a = a.replaceAllMapped(RegExp(r'[\(\[]([^\(\)\[\]]*)[\)\]]'), (m) {
    final inner = m.group(1)!;
    // «A (feat. B)»: مهمان هم یک خواننده است، پس بیرون پرانتز می‌آید.
    if (_featRe.hasMatch(inner)) {
      return ' & ${inner.replaceAll(_featRe, ' ').trim()} ';
    }
    return m.group(0)!;
  });
  final parts = a
      .split(RegExp(
          r'\s*(?:&|\b(?:feat\.|ft\.|featuring|feat|ft)(?=\s|$)'
          r'|\bvs\.?\b|\bx\b)\s*',
          caseSensitive: false))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty && norm(e).isNotEmpty)
      .toList();
  return parts.isEmpty ? [artist.trim()] : parts;
}

/// خواننده‌ی اصلی نرمال‌شده (اولین نفر همکاری).
String canonicalArtistName(String artist) =>
    norm(splitArtistNames(artist).firstOrNull ?? artist);

/// کلید نرمال‌شده‌ی یک آهنگ برای فیلتر «از قبل دارمش»؛ نسخه‌های
/// feat/همکاری/لایو/ریمیکس همان کلید آهنگ اصلی را می‌گیرند.
String ownedTrackKey(String artist, String title) =>
    '${canonicalArtistName(artist)}|${canonicalTrackTitle(title)}';

/// کشف‌ها: آهنگ خود کاربر سخت‌گیرانه حذف می‌شود — همان خواننده+اسم،
/// همان اسم با هر خواننده‌ای (title-only)، نسخه‌های feat/همکاری و
/// پسوند نسخه — و خواننده‌های کتابخانه هم نمی‌آیند. فیلتر روی کل
/// استخر اجرا می‌شود و برش (take) بعد از آن است، پس حذف‌شده‌ها با
/// نامزدهای بعدی پر می‌شوند (backfill) و لیست کوتاه نمی‌ماند.
List<DeezerTrack> filterDiscoveries(List<DeezerTrack> tracks,
    Set<String> ownedKeys, Set<String> libraryArtists,
    {List<(String, String)> ownedSongs = const []}) {
  // اسم‌های خودی: از ownedSongs و از بخش اسمِ ownedKeys (تا بدون
  // ownedSongs هم title-only کار کند).
  final ownedTitles = <String>{
    for (final (_, title) in ownedSongs) canonicalTrackTitle(title),
    for (final key in ownedKeys)
      if (key.contains('|')) key.substring(key.indexOf('|') + 1),
  }..remove('');
  // کلیدهای گسترش‌یافته: هر نفرِ همکاری با همان اسم.
  final expandedKeys = <String>{
    ...ownedKeys,
    for (final (artist, title) in ownedSongs)
      for (final part in splitArtistNames(artist))
        '${norm(part)}|${canonicalTrackTitle(title)}',
  };
  // برای چک شباهت مالکیت (غلط املایی)، آهنگ‌های خودی بر اساس توکن
  // اول هر خواننده‌ی همکاری گروه می‌شوند تا چک ارزان بماند.
  final ownedByToken = <String, List<(List<String>, String)>>{};
  for (final (artist, title) in ownedSongs) {
    final parts = [for (final p in splitArtistNames(artist)) norm(p)];
    final entry = (parts, canonicalTrackTitle(title));
    for (final part in parts) {
      final token = part.split(' ').firstOrNull ?? '';
      if (token.isNotEmpty) {
        ownedByToken.putIfAbsent(token, () => []).add(entry);
      }
    }
  }
  bool ownedSimilar(DeezerTrack t, String canonTitle) {
    final checked = <(List<String>, String)>{};
    for (final part in splitArtistNames(t.artist)) {
      final token = norm(part).split(' ').firstOrNull ?? '';
      for (final entry
          in ownedByToken[token] ?? const <(List<String>, String)>[]) {
        if (!checked.add(entry)) continue;
        final (parts, ownedTitle) = entry;
        if (sim(canonTitle, ownedTitle) >= 0.90 &&
            parts.any((p) => sim(part, p) >= 0.85)) {
          return true;
        }
      }
    }
    return false;
  }

  // خواننده‌های کتابخانه با همه‌ی نفرهای همکاری‌شان.
  final libraryParts = <String>{
    for (final a in libraryArtists)
      for (final part in splitArtistNames(a)) norm(part),
  }..remove('');
  bool isLibraryArtist(String artist) {
    for (final part in splitArtistNames(artist)) {
      final n = norm(part);
      if (libraryParts.contains(n)) return true;
      // غلط املایی نزدیک؛ فقط هم‌حرف‌اول و هم‌اندازه تا ارزان بماند.
      for (final lib in libraryParts) {
        if (lib.isNotEmpty &&
            n.isNotEmpty &&
            lib[0] == n[0] &&
            (lib.length - n.length).abs() <= 2 &&
            sim(n, lib) >= 0.92) {
          return true;
        }
      }
    }
    return false;
  }

  final seenTitles = <String>{};
  final perArtist = <String, int>{};
  final seen = <String>{};
  final out = <DeezerTrack>[];
  for (final t in tracks) {
    if (isJunkArtistTitle(t.artist, t.title)) continue;
    final canonTitle = canonicalTrackTitle(t.title);
    if (canonTitle.isEmpty) continue;
    // title-only: همان اسمِ آهنگ خودی با هر خواننده/نسخه‌ای حذف است.
    if (ownedTitles.contains(canonTitle)) continue;
    final key = ownedTrackKey(t.artist, t.title);
    if (expandedKeys.contains(key) || ownedSimilar(t, canonTitle)) {
      continue;
    }
    if (isLibraryArtist(t.artist)) continue;
    // تکراری سخت‌گیرانه: همان اسم با خواننده‌ی دیگر هم یکی است و
    // از هر خواننده حداکثر دو آهنگ می‌آید. چک‌ها قبل از ثبت‌اند تا
    // نامزد ردشده جای نامزد بعدی (backfill) را نگیرد.
    final artistKey = canonicalArtistName(t.artist);
    if (seen.contains(key) || seenTitles.contains(canonTitle)) continue;
    if ((perArtist[artistKey] ?? 0) >= 2) continue;
    if (out.any((o) =>
        sim(t.artist, o.artist) >= 0.92 &&
        sim(canonTitle, canonicalTrackTitle(o.title)) >= 0.92)) {
      continue;
    }
    seen.add(key);
    seenTitles.add(canonTitle);
    perArtist[artistKey] = (perArtist[artistKey] ?? 0) + 1;
    out.add(t);
  }
  return out;
}

/// کش Deezer هفت روز معتبر است.
bool deezerCacheFresh(int timestampMs, int nowMs) =>
    nowMs - timestampMs < const Duration(days: 7).inMilliseconds;

/// کلاینت Deezer با کش فایلی (همان الگوی Searcher: فایل JSON در کش برنامه،
/// این‌جا با مهر زمان و اعتبار هفت‌روزه). فقط اسم خواننده‌های محبوب
/// کاربر فرستاده می‌شود.
class DeezerClient {
  final String? cacheFile;
  final bool online;
  Map<String, dynamic> _cache = {};

  DeezerClient({this.cacheFile, this.online = true}) {
    final f = cacheFile;
    if (f != null && File(f).existsSync()) {
      try {
        final data = jsonDecode(File(f).readAsStringSync());
        if (data is Map) _cache = data.cast<String, dynamic>();
      } catch (_) {
        _cache = {};
      }
    }
  }

  void saveCache() {
    final f = cacheFile;
    if (f == null) return;
    try {
      final file = File(f);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(_cache));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final hit = _asMap(_cache[url]);
    final ts = hit['ts'];
    if (ts is num &&
        deezerCacheFresh(
            ts.toInt(), DateTime.now().millisecondsSinceEpoch)) {
      return _asMap(hit['data']);
    }
    if (!online) return {};
    try {
      final bytes = await _httpGetBytes(url, timeoutSec: 5);
      final data = _asMap(jsonDecode(utf8.decode(bytes, allowMalformed: true)));
      if (data.isNotEmpty && !data.containsKey('error')) {
        _cache[url] = {
          'ts': DateTime.now().millisecondsSinceEpoch,
          'data': data,
        };
      }
      return data;
    } catch (_) {
      return {};
    }
  }

  /// کشف تازه: فقط اسم چند خواننده‌ی برتر فرستاده می‌شود (نه کل
  /// کتابخانه)؛ درخواست‌های هر مرحله موازی‌اند (Future.wait) و
  /// پاسخ‌های کش‌شده اصلاً شبکه نمی‌خواهند.
  ///
  /// استخر بزرگ است تا بعد از حذف آهنگ‌های خودی و فیلتر حال‌وهوا
  /// هنوز نامزد برای پرکردن لیست (backfill) بماند: حداکثر ۵ بذر
  /// (همکاری‌ها شکسته می‌شوند)، از هر بذر ~۸ خواننده‌ی مرتبط،
  /// سقف ~۴۰ خواننده‌ی مرتبط، از هرکدام ۲۵ آهنگ برتر.
  Future<List<DeezerTrack>> discover(List<String> topArtists,
      Set<String> ownedKeys, Set<String> libraryArtists,
      {int maxTracks = 60, int offset = 0,
      List<(String, String)> ownedSongs = const []}) async {
    final seedNames = <String>[];
    final seenSeeds = <String>{};
    for (final name in topArtists) {
      for (final part in splitArtistNames(name)) {
        if (part.trim().isNotEmpty && seenSeeds.add(norm(part))) {
          seedNames.add(part);
        }
      }
      if (seedNames.length >= 5) break;
    }
    final seeds = seedNames.take(5).toList();
    final ids = await Future.wait(seeds.map((name) async {
      final search = await _getJson(
          'https://api.deezer.com/search/artist?q=${Uri.encodeQueryComponent(name)}');
      return parseDeezerArtistId(search, name);
    }));
    final relatedLists = await Future.wait(ids.whereType<int>().map(
        (id) async => parseDeezerRelated(
                await _getJson('https://api.deezer.com/artist/$id/related'))
            .where((a) => !splitArtistNames(a.name)
                .any((part) => libraryArtists.contains(norm(part))))
            .take(8)
            .toList()));
    final relatedById = <int, DeezerArtist>{};
    for (final list in relatedLists) {
      for (final a in list) {
        relatedById[a.id] = a;
      }
    }
    final relatedIds = relatedById.keys.toList();
    final rotated = relatedIds.isEmpty
        ? relatedIds
        : [
            for (var i = 0; i < relatedIds.length; i++)
              relatedIds[(i + offset) % relatedIds.length],
          ];
    final topLists = await Future.wait(rotated.take(40).map((id) async {
      final tracks = parseDeezerTracks(await _getJson(
          'https://api.deezer.com/artist/$id/top?limit=25'));
      // عکس پروفایل خواننده‌ی مرتبط روی آهنگ‌هایش می‌نشیند تا لیست
      // خواننده‌ها عکس داشته باشد، حتی اگر /top عکس نداده باشد.
      final picture = relatedById[id]?.pictureUrl ?? '';
      return [
        for (final t in tracks)
          DeezerTrack(
              title: t.title, artist: t.artist,
              coverUrl: t.coverUrl, link: t.link, genre: t.genre,
              rank: t.rank,
              artistPictureUrl:
                  t.artistPictureUrl.isNotEmpty ? t.artistPictureUrl : picture,
              artistId: t.artistId > 0 ? t.artistId : id),
      ];
    }));
    saveCache();
    // درهم‌چینی نوبتی لیست‌ها: اول آهنگ برتر هر خواننده، بعد دومی‌ها؛
    // وگرنه اولین خواننده‌ی مرتبط کل سقف را می‌گرفت و تنوع/backfill
    // از بین می‌رفت.
    final pool = <DeezerTrack>[];
    final longest =
        topLists.fold(0, (m, l) => l.length > m ? l.length : m);
    for (var i = 0; i < longest; i++) {
      for (final list in topLists) {
        if (i < list.length) pool.add(list[i]);
      }
    }
    return filterDiscoveries(pool, ownedKeys, libraryArtists,
            ownedSongs: ownedSongs)
        .take(maxTracks)
        .toList();
  }
}

/// کلید کش پیشنهادها: حال‌وهوا + نمونه‌ی خواننده‌های برتر (حداکثر ۲۰).
String recoCacheKey(String mood, List<String> topArtists,
        {int offset = 0}) =>
    'v6|$mood|$offset|${topArtists.take(20).map(norm).join(',')}';

Map<String, dynamic> recoCacheEntry(List<DeezerTrack> tracks, int nowMs) => {
      'ts': nowMs,
      'tracks': [
        for (final t in tracks)
          {
            'title': t.title,
            'artist': t.artist,
            'coverUrl': t.coverUrl,
            'link': t.link,
            'genre': t.genre,
            'rank': t.rank,
            'artistPictureUrl': t.artistPictureUrl,
            'artistId': t.artistId,
          },
      ],
    };

/// پیشنهادهای کش‌شده اگر تازه باشند (هفت روز)، وگرنه null.
List<DeezerTrack>? parseRecoCacheEntry(Object? entry, int nowMs) {
  final map = _asMap(entry);
  final ts = map['ts'];
  if (ts is! num || !deezerCacheFresh(ts.toInt(), nowMs)) return null;
  return [
    for (final x in _asList(map['tracks']))
      DeezerTrack(
        title: _str(_asMap(x)['title']),
        artist: _str(_asMap(x)['artist']),
        coverUrl: _str(_asMap(x)['coverUrl']),
        link: _str(_asMap(x)['link']),
        genre: _str(_asMap(x)['genre']),
        rank: _asMap(x)['rank'] is num
            ? (_asMap(x)['rank'] as num).toInt()
            : 0,
        artistPictureUrl: _str(_asMap(x)['artistPictureUrl']),
        artistId: _asMap(x)['artistId'] is num
            ? (_asMap(x)['artistId'] as num).toInt()
            : 0,
      ),
  ];
}

/// مرتب‌سازی لایه‌ای کشف‌ها برای یک حال‌وهوا (رتبه‌بندی + حذف
/// تکراری؛ برش پنج‌تایی با UI است تا backfill ممکن بماند):
/// ۱) قوی: کلیدواژه‌ی حال در اسم آهنگ؛
/// ۲) متوسط: سبک آهنگ/سبک خواننده یا سبک‌های محبوب کاربر در همین
///    حال، یا خواننده‌ای که بقیه‌ی آهنگ‌هایش در استخر همین حال را
///    دارند (وابستگی خواننده)؛
/// ۳) ضعیف: آهنگ برتر خواننده‌ی مرتبط بدون نشانه‌ی حال — برای
///    پرکردن لیست می‌آید، با رتبه‌ی محبوبیت Deezer مرتب می‌شود.
/// آهنگِ آشکارا مخالف (کلیدواژه‌ی حال مخالف در اسم/سبک و هیچ
/// نشانه‌ای از این حال) حذف می‌شود؛ پس لیست شاد و غمگین از یک
/// استخر یکی نمی‌شوند، ولی هیچ‌کدام هم با یک آهنگ خالی نمی‌مانند.
List<DeezerTrack> sortDiscoveriesForMood(List<DeezerTrack> tracks, String mood,
    {Map<String, String> artistGenres = const {},
    Set<String> preferredGenres = const {}}) {
  final opposite = moodOpposite[mood];
  final preferred = preferredGenres.map(norm).where((g) => g.isNotEmpty).toSet();
  final normalizedArtistGenres = {
    for (final e in artistGenres.entries) norm(e.key): e.value,
  };

  bool genreMatches(String genre) {
    if (genre.trim().isEmpty) return false;
    if (mood != 'all' &&
        moodNetScore(moodScores(genre, '', ''), mood) > 0) {
      return true;
    }
    final g = norm(genre);
    if (g.isEmpty) return false;
    return preferred.any((p) => g.contains(p) || p.contains(g));
  }

  // وابستگی خواننده به حال، از اسم بقیه‌ی آهنگ‌هایش در همین استخر.
  final artistAffinity = <String, double>{};
  if (mood != 'all') {
    for (final t in tracks) {
      final net = moodNetScore(moodScores('', '', t.title), mood);
      if (net != 0) {
        final key = canonicalArtistName(t.artist);
        artistAffinity[key] = (artistAffinity[key] ?? 0) + net;
      }
    }
  }

  // (آهنگ، لایه، امتیاز درون لایه، رتبه‌ی Deezer، ترتیب اصلی)
  final scored = <(DeezerTrack, int, double, int, int)>[];
  for (var i = 0; i < tracks.length; i++) {
    final t = tracks[i];
    if (isJunkArtistTitle(t.artist, t.title)) continue;
    if (mood == 'all') {
      final scores = moodScores(t.genre, '', t.title);
      final best = moodIds
          .map((m) => moodNetScore(scores, m))
          .reduce((a, b) => a > b ? a : b);
      scored.add((t, best > 0 ? 2 : 1, best, t.rank, i));
      continue;
    }
    final titleNet = moodNetScore(moodScores('', '', t.title), mood);
    final genreNet = moodNetScore(moodScores(t.genre, '', ''), mood);
    final artistGenre = normalizedArtistGenres[norm(t.artist)];
    final affinity = artistAffinity[canonicalArtistName(t.artist)] ?? 0;
    // آشکارا مخالف: نشانه‌ی مخالف هست و از این حال هیچ نشانه‌ای نیست.
    if (opposite != null && titleNet < 0 && genreNet <= 0) continue;
    if (opposite != null && genreNet < 0 && titleNet <= 0) continue;
    final int tier;
    final double score;
    if (titleNet >= 2) {
      tier = 3;
      score = titleNet;
    } else if (genreNet > 0 ||
        genreMatches(t.genre) ||
        (artistGenre != null && genreMatches(artistGenre)) ||
        affinity > 0) {
      tier = 2;
      score = genreNet + (affinity > 0 ? affinity / 10 : 0);
    } else {
      tier = 1;
      score = affinity < 0 ? affinity / 10 : 0;
    }
    scored.add((t, tier, score, t.rank, i));
  }
  scored.sort((a, b) {
    if (a.$2 != b.$2) return b.$2 - a.$2;
    final byScore = b.$3.compareTo(a.$3);
    if (byScore != 0) return byScore;
    if (a.$4 != b.$4) return b.$4 - a.$4;
    return a.$5 - b.$5;
  });
  // تکراری‌ها بعد از رتبه‌بندی حذف می‌شوند تا نسخه‌ی بهتر بماند و
  // نامزد بعدی جایش را پر کند: همان اسم یکی، از هر خواننده حداکثر دو.
  final seenTitles = <String>{};
  final perArtist = <String, int>{};
  final out = <DeezerTrack>[];
  for (final e in scored) {
    final t = e.$1;
    final canonTitle = canonicalTrackTitle(t.title);
    if (canonTitle.isEmpty || seenTitles.contains(canonTitle)) continue;
    final artistKey = canonicalArtistName(t.artist);
    if ((perArtist[artistKey] ?? 0) >= 2) continue;
    seenTitles.add(canonTitle);
    perArtist[artistKey] = (perArtist[artistKey] ?? 0) + 1;
    out.add(t);
  }
  return out;
}
