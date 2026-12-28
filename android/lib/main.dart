// TagNava — Copyright (C) 2026 Matin Zahedi
// Licensed under the GNU General Public License v3.0; see LICENSE.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine.dart';
import 'tags.dart';

/// پالت رنگ؛ تم تیره/روشن با تعویض همین یک نمونه عوض می‌شود.
class Pal {
  final Color bg, card, cream, muted, deep, gradientTop, border, borderStrong;
  final bool light;
  const Pal({required this.bg, required this.card, required this.cream,
      required this.muted, required this.deep, required this.gradientTop,
      required this.border, required this.borderStrong, required this.light});
  static const dark = Pal(
    bg: Color(0xFF1D1216), card: Color(0xFF2A1A20),
    cream: Color(0xFFF5EFE9), muted: Color(0xFFE6CFC4),
    deep: Color(0xFF5E1220), gradientTop: Color(0xFF4A1620),
    border: Color(0x33E6CFC4), borderStrong: Color(0x55E6CFC4),
    light: false);
  static const lightPal = Pal(
    bg: Color(0xFFF7EFE6), card: Color(0xFFFFFFFF),
    cream: Color(0xFF2B1A1E), muted: Color(0xFF7A5C58),
    deep: Color(0xFFF3D9DC), gradientTop: Color(0xFFF0DCC8),
    border: Color(0x337A1F2B), borderStrong: Color(0x557A1F2B),
    light: true);
}

Pal pal = Pal.dark;

// ایمیل پشتیبانی؛ برای عوض‌کردنش فقط همین خط را تغییر بده.
const SUPPORT_EMAIL = 'tagnava@muse.ai'; // ایمیل میوس پشتیبانی؛ وقتی آماده شد اینجا بگذار
const CARD_NUMBER = '6219861992194471';
const CARD_DISPLAY = '6219 8619 9219 4471';
const CARD_NAME = 'متین زاهدی';
const kRepoUrl = 'https://github.com/iGhermezi/tagnava';
const kBg = Color(0xFF1D1216);
const kBurgundy = Color(0xFF7A1F2B);
const kGold = Color(0xFFE8B34B);
const kCertain = Color(0xFF3ECF8E);
const kUncertain = Color(0xFFF0B35E);
const kCleaned = Color(0xFF6CB2F5);
const kUnknown = Color(0xFFFB7A93);
const kMix = Color(0xFFA39E98);
const kDone = Color(0xFF2DD4BF);

const statusLabel = {
  'certain': 'قطعی',
  'uncertain': 'نامطمئن',
  'cleaned': 'تمیزکردن تگ',
  'unknown': 'ناشناخته',
  'mix-skip': 'ریمیکس/میکس',
  'done': 'درست‌شده',
};
const statusColor = {
  'certain': kCertain,
  'uncertain': kUncertain,
  'cleaned': kCleaned,
  'unknown': kUnknown,
  'mix-skip': kMix,
  'done': kDone,
};

String faNum(Object n) =>
    n.toString().replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);


Map<String, dynamic> candidateToJson(Candidate c) => {
      'artist': c.artist, 'title': c.title, 'album': c.album,
      'year': c.year, 'genre': c.genre, 'track': c.track,
      'artworkUrl': c.artworkUrl, 'sourceUrl': c.sourceUrl, 'via': c.via,
      'duration': c.duration, 'tier': c.tier,
    };
Candidate candidateFromJson(Map<String, dynamic> j) => Candidate(
      artist: j['artist'] ?? '', title: j['title'] ?? '',
      album: j['album'] ?? '', year: j['year'] ?? '',
      genre: j['genre'] ?? '', track: j['track'] ?? '',
      artworkUrl: j['artworkUrl'] ?? '', sourceUrl: j['sourceUrl'] ?? '',
      via: j['via'] ?? '', duration: (j['duration'] ?? 0).toDouble(),
      tier: j['tier'] ?? '',
    );
Map<String, dynamic> rowToJson(SongRow r) => {
      'file': r.file, 'path': r.path, 'format': r.format,
      'duration': r.duration, 'misnamed': r.misnamed, 'selected': r.selected,
      'oldArtist': r.oldArtist, 'oldTitle': r.oldTitle,
      'oldAlbum': r.oldAlbum, 'status': r.status, 'note': r.note,
      'proposal': r.proposal == null ? null : candidateToJson(r.proposal!),
      'candidates': r.candidates.map(candidateToJson).toList(),
    };
SongRow rowFromJson(Map<String, dynamic> j) => SongRow(
      file: j['file'] ?? '', path: j['path'] ?? '', format: j['format'] ?? '',
      duration: (j['duration'] ?? 0).toDouble(),
      misnamed: j['misnamed'] ?? false, selected: j['selected'] ?? false,
      oldArtist: j['oldArtist'] ?? '', oldTitle: j['oldTitle'] ?? '',
      oldAlbum: j['oldAlbum'] ?? '', status: j['status'] ?? 'unknown',
      note: j['note'] ?? '',
      proposal: j['proposal'] == null
          ? null
          : candidateFromJson(j['proposal'] as Map<String, dynamic>),
      candidates: ((j['candidates'] ?? []) as List)
          .map((e) => candidateFromJson(e as Map<String, dynamic>))
          .toList(),
    );

void main() => runApp(const TagNavaApp());

String _faDigits(String s) => s.replaceAllMapped(RegExp(r'[0-9]'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]).replaceAll('.', '٫');

class TagNavaApp extends StatefulWidget {
  const TagNavaApp({super.key});
  @override
  State<TagNavaApp> createState() => _TagNavaAppState();
}

class _TagNavaAppState extends State<TagNavaApp> {
  bool light = false;

  File get _themeFile =>
      File('${Directory.systemTemp.path}/tagnava_theme.txt');

  @override
  void initState() {
    super.initState();
    _themeFile.readAsString().then((v) {
      if (mounted && v.trim() == 'light') setState(() => light = true);
    }).catchError((_) {});
  }

  void _setLight(bool v) {
    setState(() => light = v);
    _themeFile.writeAsString(v ? 'light' : 'dark').catchError((_) => _themeFile);
  }

  @override
  Widget build(BuildContext context) {
    pal = light ? Pal.lightPal : Pal.dark;
    return MaterialApp(
      title: 'TagNava',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: light ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: pal.bg,
        fontFamily: 'Vazirmatn',
        colorScheme: ColorScheme(
          brightness: light ? Brightness.light : Brightness.dark,
          primary: kGold,
          onPrimary: const Color(0xFF2A1A05),
          secondary: kGold,
          onSecondary: const Color(0xFF2A1A05),
          error: kUnknown,
          onError: pal.cream,
          surface: pal.card,
          onSurface: pal.cream,
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? kGold : Colors.transparent),
          checkColor: const WidgetStatePropertyAll(Color(0xFF2A1A05)),
          side: BorderSide(color: pal.muted, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: HomePage(light: light, onLightChanged: _setLight),
      ),
    );
  }
}

/// ورود نرم کارت‌ها؛ با خاموش بودن انیمیشن سیستم، بی‌حرکت.
class Entrance extends StatelessWidget {
  final int index;
  final Widget child;
  const Entrance({super.key, required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final delay = (index.clamp(0, 8)) * 45;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) {
        final v = ((t * (420 + delay) - delay) / 420).clamp(0.0, 1.0);
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c),
        );
      },
      child: child,
    );
  }
}

/// شمارنده‌ی متحرک عددها.
class AnimatedCount extends StatelessWidget {
  final int value;
  final TextStyle style;
  const AnimatedCount(this.value, {super.key, required this.style});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) {
      return Text(faNum(value), style: style);
    }
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(faNum(v), style: style),
    );
  }
}


bool isRootFolder(String path) =>
    path == '/storage/emulated/0' || path == '/storage/emulated/0/';

/// محافظ چندپوشه‌ای: فایل فقط وقتی دست می‌خورد که مستقیم داخل یکی از
/// پوشه‌های انتخاب‌شده باشد.
bool isInSelectedFolders(String path, List<String> folders) =>
    folders.contains(File(path).parent.path);

class TasteSong {
  final String artist, title, genre, year;
  const TasteSong({this.artist = '', this.title = '', this.genre = '',
      this.year = ''});
}

class TasteStats {
  final int total;
  final List<MapEntry<String, int>> artists, genres, decades, languages;
  const TasteStats(this.total, this.artists, this.genres, this.decades,
      this.languages);
  String get summary {
    if (total == 0) return '';
    final a = artists.isEmpty ? '' : artists.first.key;
    final g = genres.isEmpty ? '' : genres.first.key;
    final d = decades.isEmpty ? '' : decades.first.key;
    final parts = [
      if (a.isNotEmpty) 'بیشتر $a گوش می‌دهی',
      if (g.isNotEmpty) 'سبک اصلی‌ات $g است',
      if (d.isNotEmpty) 'و دلت با آهنگ‌های دهه‌ی $d است',
    ];
    return parts.isEmpty ? '' : '${parts.join('، ')}.';
  }
}

String _scriptOf(String text) {
  for (final r in text.runes) {
    if (r >= 0x0600 && r <= 0x06FF) return 'فارسی/عربی';
    if (r >= 0x0400 && r <= 0x04FF) return 'روسی';
    if (r >= 0x4E00 && r <= 0x9FFF) return 'چینی';
    if (r >= 0x3040 && r <= 0x30FF) return 'ژاپنی';
    if (r >= 0xAC00 && r <= 0xD7AF) return 'کره‌ای';
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
      return 'انگلیسی/لاتین';
    }
  }
  return '';
}

TasteStats computeTaste(List<TasteSong> songs) {
  Map<String, int> count(Iterable<String> values) {
    final m = <String, int>{};
    for (final v in values) {
      final t = v.trim();
      if (t.isNotEmpty) m[t] = (m[t] ?? 0) + 1;
    }
    return m;
  }
  List<MapEntry<String, int>> top(Map<String, int> m, [int n = 8]) =>
      (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(n).toList();
  String decade(String year) {
    final y = int.tryParse(RegExp(r'(19|20)\d\d').firstMatch(year)?.group(0) ?? '');
    return y == null ? '' : '${(y ~/ 10) * 10}';
  }
  return TasteStats(
    songs.length,
    top(count(songs.map((e) => e.artist))),
    top(count(songs.expand((e) => e.genre.split(RegExp(r'[,;/]'))))),
    top(count(songs.map((e) => decade(e.year)))),
    top(count(songs.map((e) => _scriptOf('${e.artist} ${e.title}')))),
  );
}


/// توضیح دسترسی قبل از رفتن به صفحه‌ی سیستم.
class PermissionIntroDialog extends StatelessWidget {
  const PermissionIntroDialog({super.key});
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: pal.card,
      icon: Icon(Icons.folder_open, color: kGold, size: 40),
      title: Text('دسترسی به فایل‌ها',
          style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: Text(
          'برای خواندن و درست‌کردن تگ آهنگ‌ها به دسترسی فایل‌ها نیاز داریم. فقط پوشه‌هایی که خودت انتخاب می‌کنی دست می‌خورند.\n\nبرای اسکن دقیق، همه‌ی پوشه‌های آهنگت را انتخاب کن تا تکراری‌ها و ناقص‌ها درست پیدا شوند.',
          style: TextStyle(fontFamily: 'Vazirmatn', color: pal.muted,
              height: 1.7)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('بعداً')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kGold),
            onPressed: () => Navigator.pop(context, true),
            child: Text('ادامه',
                style: TextStyle(color: Color(0xFF2A1A05),
                    fontWeight: FontWeight.w700))),
      ],
    );
  }
}

/// قوانین؛ متن کامل داخل «مشاهده قوانین».
const String kRulesText =
    'برای پیدا کردن تگ درست، اسم خواننده و اسم آهنگ به iTunes و MusicBrainz و Cover Art Archive و LRCLIB فرستاده می‌شود. مثل هر درخواست اینترنتی، آدرس IP دستگاهت را هم می‌بینند.\n\n'
    'حساب کاربری و آمار و ردیاب نداریم و فایل آهنگت جایی فرستاده نمی‌شود.\n\n'
    'جستجوی آنلاین را هر وقت خواستی از تنظیمات خاموش کن؛ آن‌وقت هیچ درخواستی بیرون نمی‌رود.';

class RulesTextDialog extends StatelessWidget {
  const RulesTextDialog({super.key});
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: pal.card,
      title: Text('قوانین',
          style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Text(kRulesText,
            style: TextStyle(fontFamily: 'Vazirmatn', color: pal.muted,
                height: 1.7)),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('بستن', style: TextStyle(fontFamily: 'Vazirmatn'))),
      ],
    );
  }
}

/// مودال ساده‌ی پذیرش قوانین قبل از اولین جستجوی آنلاین.
class RulesAcceptDialog extends StatelessWidget {
  const RulesAcceptDialog({super.key});
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: pal.card,
      icon: Icon(Icons.description_outlined, color: kGold, size: 40),
      title: Text('قوانین',
          style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: Text('برای ادامه، قوانین را بپذیر.',
          style: TextStyle(fontFamily: 'Vazirmatn', color: pal.muted,
              height: 1.7)),
      actions: [
        TextButton(
            onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const Directionality(
                    textDirection: TextDirection.rtl,
                    child: RulesTextDialog(),
                  ),
                ),
            child: Text('مشاهده قوانین',
                style: TextStyle(fontFamily: 'Vazirmatn'))),
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('انصراف',
                style: TextStyle(fontFamily: 'Vazirmatn'))),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kGold),
            onPressed: () => Navigator.pop(context, true),
            child: Text('قوانین را می‌پذیرم',
                style: TextStyle(fontFamily: 'Vazirmatn', color: Color(0xFF2A1A05),
                    fontWeight: FontWeight.w700))),
      ],
    );
  }
}

enum Phase { empty, scanning, results, applying, done }

class HomePage extends StatefulWidget {
  final bool light;
  final ValueChanged<bool> onLightChanged;
  final List<String> initialFolders;
  const HomePage({super.key, this.light = false,
      this.onLightChanged = _noop, this.initialFolders = const []});
  static void _noop(bool _) {}
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Phase phase = Phase.empty;
  late List<String> folders = [...widget.initialFolders];
  String? get folder => folders.isEmpty ? null : folders.first;
  List<SongRow> rows = [];
  final Map<String, List<int>> embeddedCovers = {};
  String scanStatus = '';
  double scanProgress = 0;
  double _menuTurns = 0;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String appVersion = '—';
  bool onlineSearch = true;
  bool _disclosureAccepted = false;
  File get _prefsFile =>
      File('${Directory.systemTemp.path}/tagnava_prefs.json');
  Future<void> _loadPrefs() async {
    try {
      final m = jsonDecode(await _prefsFile.readAsString())
          as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        onlineSearch = m['onlineSearch'] != false;
        _disclosureAccepted = m['disclosureAccepted'] == true;
      });
    } catch (_) {}
  }
  void _savePrefs() {
    _prefsFile.writeAsString(jsonEncode({
      'onlineSearch': onlineSearch,
      'disclosureAccepted': _disclosureAccepted,
    })).catchError((_) => _prefsFile);
  }
  void _setOnlineSearch(bool v) {
    setState(() => onlineSearch = v);
    _savePrefs();
  }
  /// قبل از اولین جستجوی آنلاین پذیرش قوانین را بگیر.
  Future<bool> _ensureOnlineConsent() async {
    if (!onlineSearch || _disclosureAccepted) return true;
    if (!mounted) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => const Directionality(
        textDirection: TextDirection.rtl,
        child: RulesAcceptDialog(),
      ),
    );
    if (go != true) return false;
    _disclosureAccepted = true;
    _savePrefs();
    return true;
  }

  // apply state
  List<SongRow> queue = [];
  int applyDone = 0;
  SongRow? current;
  String currentStage = '';
  final Set<String> finishedPaths = {};
  final Set<String> appliedPaths = {};
  final Map<String, String> applyNotes = {};
  bool cancelRequested = false;
  int appliedCount = 0, coverCount = 0, lyricsCount = 0;
  List<String> applyErrors = [];
  bool applyFinished = false;
  bool showFinishBar = false;
  bool cancelled = false;
  bool deleteDuplicates = false;
  final Set<String> duplicatePaths = {};
  final Map<String, int> fileSizes = {};
  final Map<String, String> fileHashes = {};
  int deletedCount = 0;

  String _dupKey(SongRow r) {
    final artist = r.proposal?.artist.isNotEmpty == true
        ? r.proposal!.artist
        : r.clueArtist;
    final title = r.proposal?.title.isNotEmpty == true
        ? r.proposal!.title
        : r.clueTitle;
    return '${norm(artist)}|${norm(title)}';
  }

  Set<String> _versionSet(SongRow r) {
    final t = r.proposal?.title ?? r.clueTitle;
    return versionRe.allMatches(t).map((m) => m.group(1)!.toLowerCase()).toSet();
  }

  double _quality(SongRow r) {
    var q = switch (r.format) { 'flac' => 300.0, 'm4a' => 200.0, _ => 100.0 };
    final size = fileSizes[r.path] ?? 0;
    if (r.duration > 0 && size > 0) q += size / r.duration / 1000;
    if (embeddedCovers.containsKey(r.path)) q += 5;
    if (r.status == 'certain') q += 10;
    return q;
  }

  void _detectDuplicates() {
    duplicatePaths.clear();
    final groups = <String, List<SongRow>>{};
    for (final r in rows) {
      // نامطمئن/ناشناخته/ریمیکس با اسم حذف نمی‌شوند؛ فقط هش دقیق
      if (r.status != 'certain' && r.status != 'cleaned' &&
          r.status != 'done') continue;
      final key = _dupKey(r);
      if (key != '|') groups.putIfAbsent(key, () => []).add(r);
    }
    final clusters = <List<SongRow>>[];
    for (final g in groups.values) {
      if (g.length < 2) continue;
      final used = <SongRow>{};
      for (final r in g) {
        if (used.contains(r)) continue;
        final cluster = g.where((o) =>
            _versionSet(o).toString() == _versionSet(r).toString() &&
            (o.duration - r.duration).abs() <= 2).toList();
        if (cluster.length > 1) {
          clusters.add(cluster);
          used.addAll(cluster);
        }
      }
    }
    // identical hash = duplicate regardless of name
    final byHash = <String, List<SongRow>>{};
    for (final r in rows) {
      final h = fileHashes[r.path];
      if (h != null) byHash.putIfAbsent(h, () => []).add(r);
    }
    for (final g in byHash.values) {
      if (g.length > 1) clusters.add(g);
    }
    for (final cluster in clusters) {
      final sorted = [...cluster]
        ..sort((a, b) => _quality(b).compareTo(_quality(a)));
      for (final r in sorted.skip(1)) {
        duplicatePaths.add(r.path);
      }
    }
  }

  Future<void> _hashSameSizeFiles() async {
    final bySize = <int, List<SongRow>>{};
    for (final r in rows) {
      final size = fileSizes[r.path] ?? 0;
      if (size > 0) bySize.putIfAbsent(size, () => []).add(r);
    }
    for (final g in bySize.values) {
      if (g.length < 2) continue;
      for (final r in g) {
        try {
          var hash = 0xcbf29ce484222325;
          await for (final chunk in File(r.path).openRead()) {
            for (final b in chunk) {
              hash ^= b;
              hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
            }
          }
          fileHashes[r.path] = '${fileSizes[r.path]}:$hash';
        } catch (_) {}
      }
    }
  }
  DateTime? _lastOnlineCheck;
  bool _lastOnline = true;

  Future<bool> _online() async {
    final now = DateTime.now();
    if (_lastOnlineCheck != null &&
        now.difference(_lastOnlineCheck!) < const Duration(seconds: 10)) {
      return _lastOnline;
    }
    try {
      final socket = await Socket.connect('itunes.apple.com', 443,
          timeout: const Duration(seconds: 4));
      socket.destroy();
      _lastOnline = true;
    } catch (_) {
      _lastOnline = false;
    }
    _lastOnlineCheck = now;
    return _lastOnline;
  }

  /// وقتی اینترنت وسط کار قطع می‌شود: چک‌پوینت ذخیره و همان لحظه
  /// پیشنهاد ادامه از همان‌جا داده می‌شود. true یعنی ادامه بده.
  Future<bool> _networkGate(String type) async {
    while (!await _online()) {
      await _saveCheckpoint(type);
      if (!mounted) return false;
      final resume = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: pal.card,
            title: Text('اتصال اینترنت قطع شد',
                style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('لغو')),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: kGold),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('ادامه از همان‌جا',
                      style: TextStyle(color: Color(0xFF2A1A05)))),
            ],
          ),
        ),
      );
      if (resume != true) return false;
      _lastOnlineCheck = null; // دوباره چک کن؛ اگر هنوز قطع بود دیالوگ تکرار می‌شود
    }
    return true;
  }

  File get _checkpointFile =>
      File('${Directory.systemTemp.path}/tunetag_checkpoint.json');

  Future<void> _saveCheckpoint(String type) async {
    try {
      await _checkpointFile.writeAsString(jsonEncode({
        'type': type,
        'folder': folder,
        'folders': folders,
        'rows': rows.map(rowToJson).toList(),
        'queuePaths': queue.map((r) => r.path).toList(),
        'finishedPaths': finishedPaths.toList(),
        'appliedPaths': appliedPaths.toList(),
        'appliedCount': appliedCount,
        'coverCount': coverCount,
        'lyricsCount': lyricsCount,
        'applyErrors': applyErrors,
        'deleteDuplicates': deleteDuplicates,
        'duplicatePaths': duplicatePaths.toList(),
        'deletedCount': deletedCount,
      }));
    } catch (_) {}
  }

  Future<void> _clearCheckpoint() async {
    try {
      if (await _checkpointFile.exists()) await _checkpointFile.delete();
    } catch (_) {}
  }

  Future<void> _offerResume() async {
    if (demo.isNotEmpty) return;
    Map<String, dynamic>? cp;
    try {
      if (await _checkpointFile.exists()) {
        cp = jsonDecode(await _checkpointFile.readAsString())
            as Map<String, dynamic>;
      }
    } catch (_) {}
    if (cp == null || !mounted) return;
    final type = cp['type'] as String? ?? 'scan';
    final resume = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: pal.card,
          title: Text('ادامه‌ی کار قبلی؟',
              style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream)),
          content: Text(
              type == 'apply'
                  ? 'اعمال تغییرات نیمه‌کاره مانده است.'
                  : 'اسکن نیمه‌کاره مانده است.',
              style: TextStyle(
                  fontFamily: 'Vazirmatn', color: pal.muted)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('شروع از اول')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('ادامه',
                    style: TextStyle(color: Color(0xFF2A1A05)))),
          ],
        ),
      ),
    );
    if (resume != true) {
      await _clearCheckpoint();
      return;
    }
    folders = ((cp['folders'] ?? []) as List).cast<String>();
    if (folders.isEmpty && cp['folder'] != null) {
      folders = [cp['folder'] as String];
    }
    rows = ((cp['rows'] ?? []) as List)
        .map((e) => rowFromJson(e as Map<String, dynamic>))
        .toList();
    // محافظ: اگر آهنگ‌های چک‌پوینت مال پوشه‌ی دیگری‌اند، ادامه نده
    if (folders.isEmpty || folders.any(isRootFolder) ||
        rows.any((r) => !isInSelectedFolders(r.path, folders))) {
      await _clearCheckpoint();
      if (mounted) {
        setState(() => message =
            'کار قبلی با پوشه‌ی انتخاب‌شده نمی‌خواند؛ از اول اسکن کن');
      }
      return;
    }
    appliedPaths
      ..clear()
      ..addAll(((cp['appliedPaths'] ?? []) as List).cast<String>());
    if (type == 'apply') {
      final queuePaths = ((cp['queuePaths'] ?? []) as List).cast<String>();
      finishedPaths
        ..clear()
        ..addAll(((cp['finishedPaths'] ?? []) as List).cast<String>());
      appliedCount = cp['appliedCount'] ?? 0;
      coverCount = cp['coverCount'] ?? 0;
      lyricsCount = cp['lyricsCount'] ?? 0;
      applyErrors = ((cp['applyErrors'] ?? []) as List).cast<String>();
      deleteDuplicates = false; // از چک‌پوینت برنمی‌گردد؛ فقط تیک دستی
      duplicatePaths
        ..clear()
        ..addAll(((cp['duplicatePaths'] ?? []) as List).cast<String>());
      deletedCount = cp['deletedCount'] ?? 0;
      queue = rows.where((r) => queuePaths.contains(r.path)).toList();
      await _runApply(resume: true);
    } else {
      await scan(resume: true);
    }
  }
  String? message;

  static const demo = String.fromEnvironment('DEMO');

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _channel.invokeMethod<String>('getVersion').then((v) {
      if (mounted && v != null) setState(() => appVersion = v);
    }).catchError((_) {});
    if (demo.isNotEmpty) {
      _seedDemo();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _offerResume());
    }
  }

  void _seedDemo() {
    folders = ['/storage/emulated/0/Music', '/storage/emulated/0/Telegram'];
    Candidate c(String a, String t, String al, String art) => Candidate(
        artist: a, title: t, album: al, artworkUrl: art, via: 'iTunes', duration: 300);
    rows = [
      SongRow(file: '01 - Setarehaye Sorbi.mp3', path: '/x/1.mp3', format: 'mp3',
          duration: 305, status: 'certain', selected: true,
          oldArtist: 'Ebi GahMusic.com', oldTitle: 'Setarehaye Sorbi',
          proposal: c('Ebi', 'Setarehaye Sorbi', 'Setarehaye Sorbi', '')),
      SongRow(file: '07 Shekveh.mp3', path: '/x/2.mp3', format: 'mp3',
          duration: 280, status: 'uncertain',
          oldArtist: 'Leila Forouhar', oldTitle: 'Shekveh',
          candidates: [
            c('Leila Forouhar', 'Shekveh', 'Shance', ''),
            c('Leila Forouhar', 'Shekveh (Live)', 'Live', ''),
          ]),
      SongRow(file: 'Shohreh - [ Listen2Music.ir].mp3', path: '/x/3.mp3',
          format: 'mp3', duration: 260, status: 'cleaned',
          oldArtist: 'Shohreh [ Listen2Music.ir]', oldTitle: 'Kalaghe Dom Siyah',
          proposal: Candidate(artist: 'Shohreh', title: 'Kalaghe Dom Siyah',
              album: 'Panjereha', via: 'تگ فعلی تمیز‌شده')),
      SongRow(file: 'lori.editt.mp3', path: '/x/4.mp3', format: 'mp3',
          duration: 200, status: 'unknown'),
      SongRow(file: 'Radio-Alizo-Siavash-Ghomayshi Mix.mp3', path: '/x/5.mp3',
          format: 'mp3', duration: 900, status: 'mix-skip',
          oldArtist: 'Radio Alizo', oldTitle: 'Siavash Ghomayshi Mix'),
      SongRow(file: 'Hayedeh - Dashtestani.mp3', path: '/x/6.mp3', format: 'm4a',
          duration: 320, status: 'certain', selected: true, misnamed: true,
          oldArtist: 'Hayedeh', oldTitle: 'Dashtestani',
          proposal: c('Hayedeh', 'Dashtestani', 'Golden 2', '')),
    ];
    rows[1].proposal = rows[1].candidates.first;
    if (demo == 'applying') {
      queue = rows.where((r) => r.selected || r.status == 'cleaned').toList();
      queue[2].selected = true;
      applyDone = 2;
      finishedPaths.addAll([queue[0].path, queue[1].path]);
      applyNotes[queue[0].path] = 'تگ رسمی نوشته شد + کاور + متن آهنگ';
      applyNotes[queue[1].path] = 'تگ رسمی نوشته شد + متن آهنگ';
      current = queue[2];
      currentStage = 'تمیزکردن واترمارک و نوشتن تگ';
      phase = Phase.applying;
    } else if (demo == 'done') {
      appliedCount = 3; coverCount = 2; lyricsCount = 2;
      applyFinished = true;
      appliedPaths.addAll([rows[0].path, rows[5].path]);
      phase = Phase.done;
    } else {
      phase = Phase.results;
    }
  }

  // ---------------------------------------------------------------- folder
  static const _channel = MethodChannel('tunetag/storage');

  Future<void> _scanMedia(List<String> paths) async {
    try {
      await _channel.invokeMethod('scanMedia', {'paths': paths});
    } catch (_) {}
  }

  Future<void> _serviceStart(String title) async {
    try {
      await _channel.invokeMethod('startService',
          {'title': title, 'text': ''});
    } catch (_) {}
  }

  Future<void> _serviceUpdate(String title, String text, int percent) async {
    try {
      await _channel.invokeMethod('updateNotification',
          {'title': title, 'text': text, 'percent': percent});
    } catch (_) {}
  }

  Future<void> _openFolder() async {
    try {
      await _channel.invokeMethod('openFolder', {'path': folder});
    } catch (_) {}
  }

  Future<void> _openUrl(String url) async {
    try {
      await _channel.invokeMethod('openUrl', {'url': url});
    } catch (_) {}
  }

  Future<void> _openGitHub() => _openUrl(kRepoUrl);

  Future<void> _openSupport() async {
    if (SUPPORT_EMAIL.isEmpty) {
      await _openUrl('$kRepoUrl/issues');
      return;
    }
    // اول ایمیل دیده و کپی می‌شود؛ mailto اگر برنامه‌ی ایمیل نباشد
    // هیچ اتفاقی نمی‌افتد، پس فقط انتخاب دوم است.
    await Clipboard.setData(const ClipboardData(text: SUPPORT_EMAIL));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: pal.card,
          title: Text('پشتیبانی', style: TextStyle(color: pal.cream)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SelectableText(SUPPORT_EMAIL,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('کپی شد',
                  style: TextStyle(color: kCertain, fontSize: 13)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('بستن'),
            ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(
                    const ClipboardData(text: SUPPORT_EMAIL));
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('کپی شد')));
                }
              },
              child: const Text('کپی ایمیل'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kGold),
              onPressed: () {
                Navigator.pop(ctx);
                _openUrl('mailto:$SUPPORT_EMAIL?subject='
                    '${Uri.encodeComponent('پشتیبانی TagNava')}');
              },
              child: const Text('ارسال ایمیل'),
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _openDonate() async {
    var copied = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            backgroundColor: pal.card,
            title:
                Text('حمایت از سازنده', style: TextStyle(color: pal.cream)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SelectableText(CARD_DISPLAY,
                    textDirection: TextDirection.ltr,
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(CARD_NAME, style: TextStyle(color: pal.cream)),
                if (copied) ...[
                  const SizedBox(height: 8),
                  Text('کپی شد',
                      style: TextStyle(color: kCertain, fontSize: 13)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('بستن'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () async {
                  await Clipboard.setData(
                      const ClipboardData(text: CARD_NUMBER));
                  setState(() => copied = true);
                },
                child: const Text('کپی شماره کارت'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPrivacy() =>
      _openUrl('$kRepoUrl/blob/main/PRIVACY.md');

  Future<void> _shareApp() async {
    try {
      await _channel.invokeMethod('shareText', {
        'text': 'TagNava — تگ، کاور و متن آهنگ‌ها را مرتب کن\n$kRepoUrl/releases',
      });
    } catch (_) {}
  }

  List<int> _verParts(String v) => v
      .replaceFirst(RegExp(r'^v'), '')
      .split('.')
      .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();

  bool _isNewer(String latest, String current) {
    final a = _verParts(latest), b = _verParts(current);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  Future<void> _checkUpdate() async {
    String title, body;
    String? releaseUrl;
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      final req = await client.getUrl(Uri.parse(
          'https://api.github.com/repos/iGhermezi/tagnava/releases/latest'));
      req.headers.set('User-Agent', 'TagNava/$appVersion');
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      client.close();
      if (res.statusCode != 200) throw const HttpException('bad status');
      final j = jsonDecode(text) as Map<String, dynamic>;
      final tag = (j['tag_name'] ?? '').toString();
      releaseUrl = (j['html_url'] ?? '$kRepoUrl/releases').toString();
      if (tag.isNotEmpty && _isNewer(tag, appVersion)) {
        title = 'نسخه‌ی جدید هست';
        body = 'نسخه‌ی ${_faDigits(tag.replaceFirst(RegExp(r"^v"), ""))} منتشر شده.';
      } else {
        title = 'به‌روز هستی';
        body = 'همین نسخه‌ی ${_faDigits(appVersion)} آخرین نسخه است.';
        releaseUrl = null;
      }
    } catch (_) {
      title = 'بررسی نشد';
      body = 'اتصال اینترنت را چک کن و دوباره تلاش کن.';
      releaseUrl = null;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: pal.card,
          title: Text(title, style: TextStyle(color: pal.cream)),
          content: Text(body, style: TextStyle(color: pal.muted)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('بستن'),
            ),
            if (releaseUrl != null)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () {
                  Navigator.pop(ctx);
                  _openUrl(releaseUrl!);
                },
                child: const Text('دانلود'),
              ),
          ],
        ),
      ),
    );
  }

  void _openSettingsPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: SettingsPage(
            light: widget.light,
            onLightChanged: widget.onLightChanged,
            folders: folders,
            appVersion: appVersion,
            onRestore: folders.isEmpty ? null : restore,
            onlineSearch: onlineSearch,
            onOnlineSearchChanged: _setOnlineSearch,
          ),
        ),
      ),
    );
  }

  Future<void> _serviceStop({String? doneTitle, String? doneText}) async {
    try {
      await _channel.invokeMethod('stopService',
          {'doneTitle': doneTitle, 'doneText': doneText});
    } catch (_) {}
  }

  Future<bool> _ensureStorage() async {
    bool ok;
    try {
      ok = await _channel.invokeMethod<bool>('hasAllFiles') ?? false;
    } catch (_) {
      return true; // دسکتاپ/تست
    }
    if (ok) return true;
    if (!mounted) return false;
    // اول توضیح داخل برنامه؛ مستقیم صفحه‌ی سیستم باز نمی‌شود.
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => const Directionality(
        textDirection: TextDirection.rtl,
        child: PermissionIntroDialog(),
      ),
    );
    if (go != true) return false;
    try {
      await _channel.invokeMethod('requestAllFiles');
      return await _channel.invokeMethod<bool>('hasAllFiles') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> pickFolder() async {
    if (!await _ensureStorage()) return;
    if (!mounted) return;
    final dir = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const Directionality(
          textDirection: TextDirection.rtl,
          child: FolderBrowser(start: '/storage/emulated/0'),
        ),
      ),
    );
    if (dir == null) return;
    setState(() {
      if (isRootFolder(dir)) {
        message =
            'پوشه‌ی اصلی گوشی را نمی‌شود اسکن کرد؛ پوشه‌ی آهنگ‌ها را انتخاب کن';
      } else if (!folders.contains(dir)) {
        folders = [...folders, dir];
        message = null;
      }
    });
  }

  Future<void> scan({bool resume = false}) async {
    if (folders.isEmpty) return;
    if (!await _ensureOnlineConsent()) return;
    if (folders.any(isRootFolder)) {
      setState(() =>
          message = 'پوشه‌ی اصلی گوشی را نمی‌شود اسکن کرد؛ پوشه‌ی آهنگ‌ها را انتخاب کن');
      return;
    }
    final donePaths = resume ? rows.map((r) => r.path).toSet() : <String>{};
    setState(() {
      phase = Phase.scanning;
      if (!resume) {
        rows = [];
        deleteDuplicates = false; // هر اسکن تازه، حذف تکراری خاموش
        duplicatePaths.clear();
      }
      appliedPaths.clear();
      applyFinished = false;
      scanProgress = 0;
      scanStatus = '';
      message = null;
    });
    await _serviceStart('در حال اسکن و شناسایی');
    try {
      final files = <File>[
        for (final dirPath in folders)
          ...Directory(dirPath)
              .listSync()
              .whereType<File>()
              .where((f) => ['.mp3', '.m4a', '.flac'].contains(
                  f.path.toLowerCase().substring(f.path.lastIndexOf('.')))),
      ]..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      final searcher = Searcher(
          cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
          online: onlineSearch);
      final out = resume ? List<SongRow>.of(rows) : <SongRow>[];
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        final name = f.uri.pathSegments.last;
        if (mounted) {
          setState(() {
            scanProgress = files.isEmpty ? 1 : i / files.length;
            scanStatus = name;
            _serviceUpdate('در حال اسکن و شناسایی',
                '$name — ${faNum(files.length - i)} آهنگ مانده',
                (scanProgress * 100).round());
          });
        }
        final ext = name.toLowerCase().split('.').last;
        try {
          fileSizes[f.path] = await f.length();
        } catch (_) {}
        String format = ext;
        TagData tag = TagData();
        var error = '';
        try {
          final head = await f.openRead(0, 16).expand((e) => e).toList();
          format = sniffFormat(head) ?? ext;
          tag = await readTags(f.path, format);
          if (tag.coverBytes != null) embeddedCovers[f.path] = tag.coverBytes!;
        } catch (e) {
          error = '$e';
        }
        final info = FileInfo(
          file: name, path: f.path, ext: ext, format: format,
          duration: tag.duration, artist: tag.artist, title: tag.title,
          album: tag.album, year: tag.year, genre: tag.genre,
          track: tag.track, hasCover: tag.hasCover,
          hasLyrics: tag.hasLyrics, misnamed: format != ext, error: error,
        );
        if (donePaths.contains(f.path)) continue;
        if (onlineSearch && !await _networkGate('scan')) {
          await _serviceStop();
          rows = List.of(out);
          if (!mounted) return;
          setState(() {
            phase = out.isEmpty ? Phase.empty : Phase.results;
            scanStatus = 'اسکن نیمه‌کاره ماند.';
          });
          return;
        }
        final row = await matchRow(info, searcher);
        row.selected = row.status == 'certain';
        out.add(row);
        if (mounted) setState(() => rows = List.of(out));
        if (out.length % 30 == 0) {
          rows = List.of(out);
          await _saveCheckpoint('scan');
        }
      }
      searcher.saveCache();
      rows = out;
      await _hashSameSizeFiles();
      _detectDuplicates();
      await _clearCheckpoint();
      await _serviceStop(
          doneTitle: 'اسکن تمام شد',
          doneText: '${faNum(out.length)} فایل بررسی شد');
      if (!mounted) return;
      setState(() {
        rows = out;
        phase = Phase.results;
        scanStatus = 'تمام شد — ${faNum(out.length)} فایل بررسی شد.';
      });
    } catch (e) {
      await _serviceStop();
      await _saveCheckpoint('scan');
      if (!mounted) return;
      setState(() {
        phase = Phase.empty;
        message = 'خطا: $e';
      });
    }
  }

  // ---------------------------------------------------------------- apply
  // بکاپ هر پوشه داخل خودش: _musicfixer_backup همان پوشه.
  File _backupFileFor(String dir) =>
      File('$dir/_musicfixer_backup/tags_backup.json');

  Future<Map<String, dynamic>> _readBackup(String dir) async {
    try {
      final f = _backupFileFor(dir);
      if (await f.exists()) {
        return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {};
  }

  Future<void> startApply() async {
    if (!await _ensureOnlineConsent()) return;
    // محافظ: فقط آهنگ‌های داخل پوشه‌ی انتخاب‌شده دست می‌خورند
    if (rows.any((r) => !isInSelectedFolders(r.path, folders))) {
      setState(() => message =
          'بعضی آهنگ‌ها مال این پوشه نیستند؛ از اول اسکن کن');
      return;
    }
    queue = rows.where((r) => r.selected && r.proposal != null).toList();
    if (queue.isEmpty &&
        !(deleteDuplicates && duplicatePaths.isNotEmpty)) return;
    finishedPaths.clear();
    applyNotes.clear();
    applyErrors = [];
    appliedCount = coverCount = lyricsCount = 0;
    await _runApply();
  }

  Future<void> _runApply({bool resume = false}) async {
    await _serviceStart('در حال اعمال تغییرات');
    setState(() {
      phase = Phase.applying;
      applyDone = finishedPaths.length;
      cancelRequested = false;
      cancelled = false;
      current = null;
      currentStage = '';
      message = null;
    });
    final backups = <String, Map<String, dynamic>>{
      for (final d in folders) d: await _readBackup(d)
    };
    for (final row in queue) {
      if (finishedPaths.contains(row.path)) continue;
      if (cancelRequested) {
        cancelled = true;
        await _saveCheckpoint('apply');
        break;
      }
      if (onlineSearch && !await _networkGate('apply')) {
        cancelled = true;
        await _saveCheckpoint('apply');
        break;
      }
      setState(() => current = row);
      final meta = row.proposal!;
      final rowDir = File(row.path).parent.path;
      final backup = backups.putIfAbsent(rowDir, () => {});
      final backupFile = _backupFileFor(rowDir);
      try {
        final file = File(row.path);
        if (!await file.exists()) throw Exception('فایل پیدا نشد');
        setState(() => currentStage = 'گرفتن بکاپ از تگ فعلی');
        if (!backup.containsKey(row.file)) {
          final tag = await readTags(row.path, row.format);
          backup[row.file] = {
            'artist': tag.artist, 'title': tag.title, 'album': tag.album,
            'year': tag.year, 'genre': tag.genre, 'track': tag.track,
            'cover_b64':
                tag.coverBytes != null ? base64Encode(tag.coverBytes!) : null,
            'lyrics': tag.lyrics,
          };
          await backupFile.parent.create(recursive: true);
          final nomedia = File('${backupFile.parent.path}/.nomedia');
          if (!await nomedia.exists()) await nomedia.create();
          await backupFile.writeAsString(jsonEncode(backup));
        }
        final cleaned = meta.via == 'تگ فعلی تمیز‌شده';
        List<int>? cover;
        if (onlineSearch) {
          setState(() => currentStage = 'دانلود کاور آلبوم');
          // حتی برای تمیزکردن تگ هم کاور از iTunes گرفته می‌شود و اگر
          // لینک اصلی (مثلاً Cover Art Archive) کاور نداشت، جایگزین هست.
          final searcher = Searcher(
              cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
              online: onlineSearch);
          cover = await fetchCoverWithFallback(
              searcher, meta.artist, meta.title, meta.artworkUrl);
          searcher.saveCache();
        }
        setState(() => currentStage = 'پیدا کردن متن آهنگ');
        final (lyricTitle, lyricEffect) = splitEffect(meta.title);
        var lyrics = onlineSearch
            ? await fetchLyrics(meta.artist, lyricTitle,
                lyricEffect.isNotEmpty ? 0 : row.duration, meta.album)
            : null;
        if (lyrics == null) {
          final existing = (backup[row.file]?['lyrics'] ?? '') as String;
          if (existing.isNotEmpty && !isRealLyrics(existing)) {
            lyrics = ''; // واترمارک سایت پاک شود
          }
        }
        setState(() => currentStage =
            cleaned ? 'تمیزکردن واترمارک و نوشتن تگ' : 'نوشتن تگ روی فایل');
        await writeTags(
          row.path, row.format,
          {
            'artist': meta.artist, 'title': meta.title, 'album': meta.album,
            'year': meta.year, 'genre': meta.genre, 'track': meta.track,
          },
          cover: cover, lyrics: lyrics, clearMissing: cleaned,
        );
        if (cover != null) {
          // راستی‌آزمایی: کاور واقعاً داخل فایل نشست؟
          final check = await readTags(row.path, row.format);
          if (!check.hasCover) {
            cover = null;
            applyErrors.add('${row.file}: کاور نوشته نشد');
          }
        }
        // تغییر نام خودکار: Artist - Title (فقط نام لاتین)
        var renamed = false;
        final newName = planRename(row);
        if (newName != null && newName != row.file) {
          setState(() => currentStage = 'تغییر نام فایل');
          final dot = newName.lastIndexOf('.');
          final base = newName.substring(0, dot);
          final ext = newName.substring(dot);
          final dir = File(row.path).parent.path;
          var candidate = newName, n = 2;
          while (await File('$dir/$candidate').exists() &&
              candidate.toLowerCase() != row.file.toLowerCase()) {
            candidate = '$base ($n)$ext';
            n++;
          }
          await File(row.path).rename('$dir/$candidate');
          if (!await File('$dir/$candidate').exists()) {
            throw Exception('تغییر نام ناموفق بود');
          }
          if (backup.containsKey(row.file)) {
            backup[candidate] = backup.remove(row.file);
            await backupFile.writeAsString(jsonEncode(backup));
          }
          row.path = '${File(row.path).parent.path}/$candidate';
          row.file = candidate;
          renamed = true;
        }
        appliedCount++;
        if (cover != null) coverCount++;
        if (lyrics != null) lyricsCount++;
        appliedPaths.add(row.path);
        row.selected = false;
        applyNotes[row.path] = cleaned
            ? 'واترمارک تمیز شد'
            : 'تگ رسمی نوشته شد${cover != null ? ' + کاور' : ''}${lyrics != null ? ' + متن آهنگ' : ''}${renamed ? ' + تغییر نام' : ''}';
      } catch (e) {
        applyErrors.add('${row.file}: $e');
        applyNotes[row.path] = 'ناموفق';
      }
      finishedPaths.add(row.path);
      setState(() => applyDone++);
      _serviceUpdate(
          'در حال اعمال تغییرات',
          '${row.proposal?.artist} — ${row.proposal?.title} · ${faNum(queue.length - applyDone)} آهنگ مانده',
          queue.isEmpty ? 100 : applyDone * 100 ~/ queue.length);
      if (applyDone % 30 == 0) await _saveCheckpoint('apply');
    }
    if (!cancelled && deleteDuplicates && duplicatePaths.isNotEmpty) {
      _detectDuplicates();
      for (final path in duplicatePaths.where((p) => isInSelectedFolders(p, folders))) {
        final file = File(path);
        try {
          if (!await file.exists()) continue;
          setState(() {
            currentStage = 'حذف تکراری‌ها';
          });
          _serviceUpdate('در حال اعمال تغییرات', 'حذف تکراری‌ها', 100);
          final dupDir = Directory('${File(path).parent.path}/_musicfixer_backup/duplicates');
          await dupDir.create(recursive: true);
          var name = path.split('/').last;
          var dest = File('${dupDir.path}/$name');
          var n = 2;
          while (await dest.exists()) {
            final dot = name.lastIndexOf('.');
            dest = File(
                '${dupDir.path}/${name.substring(0, dot)} ($n)${name.substring(dot)}');
            n++;
          }
          // انتقال به بکاپ، نه حذف: فایل همیشه یک جا وجود دارد.
          await file.rename(dest.path);
          if (!await dest.exists()) {
            throw Exception('انتقال تکراری به بکاپ ناموفق بود');
          }
          deletedCount++;
          appliedPaths.add(path);
        } catch (e) {
          applyErrors.add('$path: $e');
        }
      }
    }
    await _scanMedia([
      ...appliedPaths,
      ...rows.map((r) => r.path),
    ]);
    if (!cancelled) await _clearCheckpoint();
    await _serviceStop(
        doneTitle: cancelled ? 'تغییرات نیمه‌کاره ماند' : 'تغییرات تمام شد',
        doneText:
            '${faNum(appliedCount)} آهنگ درست شد · ${faNum(coverCount)} کاور · ${faNum(lyricsCount)} متن آهنگ${deletedCount > 0 ? ' · ${faNum(deletedCount)} تکراری حذف شد' : ''}');
    if (!mounted) return;
    setState(() {
      current = null;
      applyFinished = true;
      showFinishBar = false;
      phase = Phase.done;
    });
  }

  Future<void> restore() async {
    await _clearCheckpoint();
    var restored = 0;
    final errors = <String>[];
    for (final dir in folders) {
    final backup = await _readBackup(dir);
    for (final entry in backup.entries) {
      final path = '$dir/${entry.key}';
      if (!await File(path).exists()) {
        errors.add('${entry.key}: فایل پیدا نشد');
        continue;
      }
      try {
        final e = entry.value as Map<String, dynamic>;
        final head =
            await File(path).openRead(0, 16).expand((x) => x).toList();
        final format = sniffFormat(head) ?? path.split('.').last;
        await writeTags(
          path, format,
          {
            'artist': (e['artist'] ?? '') as String,
            'title': (e['title'] ?? '') as String,
            'album': (e['album'] ?? '') as String,
            'year': (e['year'] ?? '') as String,
            'genre': (e['genre'] ?? '') as String,
            'track': (e['track'] ?? '') as String,
          },
          cover: e['cover_b64'] != null
              ? base64Decode(e['cover_b64'] as String)
              : <int>[],
          lyrics: (e['lyrics'] ?? '') as String,
          clearMissing: true,
        );
        restored++;
      } catch (err) {
        errors.add('${entry.key}: $err');
      }
    }
    try {
      final dupDir = Directory('$dir/_musicfixer_backup/duplicates');
      if (await dupDir.exists()) {
        await for (final f in dupDir.list()) {
          if (f is File) {
            final name = f.uri.pathSegments.last;
            final dest = File('$dir/$name');
            if (!await dest.exists()) await f.copy(dest.path);
          }
        }
      }
    } catch (_) {}
    }
    await _scanMedia([
      for (final dir in folders)
        ...Directory(dir).listSync().whereType<File>().map((f) => f.path),
    ]);
    if (!mounted) return;
    setState(() {
      appliedPaths.clear();
      deletedCount = 0;
      message = errors.isEmpty
          ? '${faNum(restored)} آهنگ به حالت قبل برگشت.'
          : errors.join('\n');
    });
  }

  Future<void> renameSelected() async {
    if (rows.any((r) => !isInSelectedFolders(r.path, folders))) {
      setState(() => message =
          'بعضی آهنگ‌ها مال این پوشه نیستند؛ از اول اسکن کن');
      return;
    }
    final selected = rows.where((r) => r.proposal != null).toList();
    final takenByDir = <String, Set<String>>{
      for (final d in folders)
        d: Directory(d)
            .listSync()
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last.toLowerCase())
            .toSet(),
    };
    final plan = <(SongRow, String)>[];
    for (final row in selected) {
      final taken = takenByDir[File(row.path).parent.path]!;
      var newName = planRename(row);
      if (newName == null || newName == row.file) continue;
      final dot = newName.lastIndexOf('.');
      final base = newName.substring(0, dot), ext = newName.substring(dot);
      var candidate = newName, n = 2;
      while (taken.contains(candidate.toLowerCase()) &&
          candidate.toLowerCase() != row.file.toLowerCase()) {
        candidate = '$base ($n)$ext';
        n++;
      }
      taken.add(candidate.toLowerCase());
      plan.add((row, candidate));
    }
    var renamed = 0;
    final errors = <String>[];
    final staged = <(File, String, SongRow)>[];
    for (final (row, to) in plan) {
      try {
        final dir = File(row.path).parent.path;
        final tmp = await File(row.path)
            .rename('$dir/.renaming_${row.path.hashCode.abs()}');
        staged.add((tmp, to, row));
      } catch (e) {
        errors.add('${row.file}: $e');
      }
    }
    for (final (tmp, to, row) in staged) {
      try {
        final dir = File(row.path).parent.path;
        await tmp.rename('$dir/$to');
        row.path = '$dir/$to';
        row.file = to;
        renamed++;
      } catch (e) {
        errors.add('${row.file}: $e');
        await tmp.rename(row.path);
      }
    }
    await _scanMedia(rows.map((r) => r.path).toList());
    if (!mounted) return;
    setState(() => message = errors.isEmpty
        ? '${faNum(renamed)} فایل تغییر نام داده شد.'
        : errors.join('\n'));
  }

  Future<void> finishWork() async {
    final deleteBackup = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: pal.card,
          title: Text('بکاپ پاک شود؟',
              style: TextStyle(fontFamily: 'Vazirmatn', color: pal.cream)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('نه')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('بله',
                    style: TextStyle(color: Color(0xFF2A1A05)))),
          ],
        ),
      ),
    );
    if (deleteBackup == null) return;
    await _clearCheckpoint();
    if (deleteBackup) {
      for (final dir in folders) {
      try {
        final d = Directory('$dir/_musicfixer_backup');
        // فقط پوشه‌ی بکاپ خود برنامه، با فایل بکاپ داخلش
        if (d.path.endsWith('/_musicfixer_backup') &&
            await File('${d.path}/tags_backup.json').exists()) {
          await d.delete(recursive: true);
        }
      } catch (_) {}
      }
    }
    if (!mounted) return;
    setState(() {
      phase = Phase.empty;
      // پوشه می‌ماند تا بازگردانی از بکاپ همیشه در دسترس باشد
      rows = [];
      queue = [];
      appliedPaths.clear();
      finishedPaths.clear();
      applyNotes.clear();
      applyErrors = [];
      applyFinished = false;
      showFinishBar = false;
      cancelled = false;
      appliedCount = coverCount = lyricsCount = applyDone = 0;
      current = null;
      message = null;
      scanStatus = '';
    });
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: _settingsDrawer(),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.9, -0.9),
            radius: 1.6,
            colors: [pal.gradientTop, pal.bg],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _header(),
              Expanded(child: _body()),
              if (phase == Phase.results) _resultsBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 16, 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/icon.png', width: 44, height: 44),
          ),
          SizedBox(width: 12),
          Text('تگ، کاور و متن آهنگ‌ها را مرتب کن',
              style: TextStyle(fontSize: 14, color: pal.muted)),
          const Spacer(),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: _openDrawer,
            icon: AnimatedRotation(
              turns: _menuTurns,
              duration: MediaQuery.of(context).disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              child: Icon(Icons.menu, color: pal.cream, size: 28),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openTaste() async {
    // قوانین/سوییچ آنلاین رعایت می‌شود؛ نپذیرفتن یعنی فقط تگ فعلی.
    final online = onlineSearch && await _ensureOnlineConsent();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: TastePage(
              folders: List.of(folders),
              ensureStorage: _ensureStorage,
              online: online),
        ),
      ),
    );
  }

  void _openDrawer() {
    setState(() => _menuTurns += 0.5);
    _scaffoldKey.currentState?.openEndDrawer();
  }

  Widget _drawerRow(IconData icon, String label, VoidCallback? onTap) {
    return ListTile(
      leading: Icon(icon, color: pal.cream, size: 26),
      title: Text(label,
          style: TextStyle(color: pal.cream, fontSize: 17)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
      onTap: onTap,
    );
  }

  Widget _settingsDrawer() {
    return Drawer(
      backgroundColor: pal.bg,
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const SizedBox(height: 20),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset('assets/icon.png', width: 96, height: 96),
              ),
            ),
            const SizedBox(height: 20),
            _drawerRow(Icons.favorite, 'سلیقه‌ی من', () {
              Navigator.pop(context);
              _openTaste();
            }),
            _drawerRow(Icons.restore, 'بازگردانی از بکاپ',
                folders.isEmpty
                    ? null
                    : () {
                        Navigator.pop(context);
                        restore();
                      }),
            SwitchListTile(
              secondary: Icon(
                  widget.light ? Icons.light_mode : Icons.dark_mode,
                  color: pal.cream, size: 26),
              title: Text('تم روشن',
                  style: TextStyle(color: pal.cream, fontSize: 17)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
              value: widget.light,
              activeColor: kGold,
              onChanged: widget.onLightChanged,
            ),
            _drawerRow(Icons.settings, 'تنظیمات', () {
              Navigator.pop(context);
              _openSettingsPage();
            }),
            Divider(color: pal.border, height: 32),
            _drawerRow(Icons.system_update, 'بررسی به‌روزرسانی', () {
              Navigator.pop(context);
              _checkUpdate();
            }),
            _drawerRow(Icons.support_agent, 'پشتیبانی', () {
              Navigator.pop(context);
              _openSupport();
            }),
            _drawerRow(Icons.share, 'اشتراک‌گذاری برنامه', () {
              Navigator.pop(context);
              _shareApp();
            }),
            _drawerRow(Icons.privacy_tip_outlined, 'حریم خصوصی', () {
              Navigator.pop(context);
              _openPrivacy();
            }),
            _drawerRow(Icons.favorite_border, 'حمایت از سازنده', () {
              Navigator.pop(context);
              _openDonate();
            }),
            _drawerRow(Icons.code, 'GitHub', () {
              Navigator.pop(context);
              _openGitHub();
            }),
            ListTile(
              leading: Icon(Icons.info_outline, color: pal.cream, size: 26),
              title: Text('نسخه ${_faDigits(appVersion)}',
                  style: TextStyle(color: pal.cream, fontSize: 17)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (phase) {
      case Phase.empty:
        return _emptyView();
      case Phase.scanning:
        return _scanningView();
      case Phase.results:
        return _resultsView();
      case Phase.applying:
        return _applyingView();
      case Phase.done:
        return _doneView();
    }
  }

  Widget _goldButton(String label, VoidCallback? onTap) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: kGold,
        foregroundColor: const Color(0xFF2A1A05),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(
            fontFamily: 'Vazirmatn', fontSize: 16, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }

  Widget _ghostButton(String label, VoidCallback? onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: pal.cream,
        side: BorderSide(color: pal.borderStrong),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15),
      ),
      child: Text(label),
    );
  }

  Widget _emptyView() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 168, height: 168,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                kBurgundy.withOpacity(0.55),
                kBurgundy.withOpacity(0.08),
              ]),
              border: Border.all(color: kGold.withOpacity(0.35)),
            ),
            child: Icon(Icons.album, size: 104,
                color: pal.light ? kBurgundy : kGold),
          ),
          SizedBox(height: 22),
          Text('هنوز اسکنی انجام نشده',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: pal.cream)),
          SizedBox(height: 8),
          Text('پوشه‌ی آهنگ‌ها را انتخاب کن تا شروع کنیم',
              style: TextStyle(fontSize: 14, color: pal.muted)),
          SizedBox(height: 26),
          for (final f in folders)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: pal.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.folder, color: kGold, size: 18),
                SizedBox(width: 8),
                Flexible(
                  child: Text(f,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.muted, fontSize: 13)),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: pal.muted, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => folders = [...folders]..remove(f)),
                ),
              ]),
            ),
          SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ghostButton(
                  folders.isEmpty ? 'انتخاب پوشه' : 'افزودن پوشه', pickFolder),
              SizedBox(width: 12),
              _goldButton(
                  'اسکن و شناسایی', folders.isEmpty ? null : scan),
            ],
          ),
          if (message != null) ...[
            SizedBox(height: 18),
            Text(message!, style: TextStyle(color: kUnknown)),
          ],
        ],
      ),
    );
  }

  Widget _scanningView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text('${faNum((scanProgress * 100).round())}٪',
              style: TextStyle(
                  fontSize: 44, fontWeight: FontWeight.w800, color: kGold)),
          SizedBox(height: 16),
          LinearProgressIndicator(
            value: scanProgress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: pal.card,
            valueColor: AlwaysStoppedAnimation(kGold),
          ),
          SizedBox(height: 16),
          Text(scanStatus,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: pal.muted)),
          SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length < 6 ? 6 : rows.length,
              itemBuilder: (context, i) {
                if (i >= rows.length) return _skeletonRow(i);
                final r = rows[rows.length - 1 - i];
                return ListTile(
                  dense: true,
                  leading: Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(
                        color: statusColor[r.status],
                        shape: BoxShape.circle),
                  ),
                  title: Text(r.file,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.cream, fontSize: 13)),
                  subtitle: Text(statusLabel[r.status] ?? r.status,
                      style: TextStyle(color: pal.muted, fontSize: 12)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeletonRow(int i) {
    final bar = Container(
      height: 12,
      decoration: BoxDecoration(
        color: pal.muted.withOpacity(0.25),
        borderRadius: BorderRadius.circular(6),
      ),
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: pal.muted.withOpacity(0.2),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FractionallySizedBox(widthFactor: 0.75, child: bar),
            SizedBox(height: 8),
            FractionallySizedBox(widthFactor: 0.45, child: bar),
          ],
        )),
      ]),
    );
    if (MediaQuery.of(context).disableAnimations) return row;
    return _Shimmer(delay: i * 120, child: row);
  }

  int _count(String status) => rows.where((r) => r.status == status).length;
  int _selectedCount(String status) =>
      rows.where((r) => r.status == status && r.selected).length;

  Widget _categoryChip(String status) {
    final total = _count(status);
    final sel = _selectedCount(status);
    final applicable =
        status != 'unknown' && status != 'mix-skip' && status != 'done';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9, height: 9,
            decoration: BoxDecoration(
                color: statusColor[status], shape: BoxShape.circle),
          ),
          SizedBox(width: 7),
          Text('${statusLabel[status]} ${faNum(sel)}/${faNum(total)}',
              style: TextStyle(fontSize: 13, color: pal.cream)),
          if (applicable)
            SizedBox(
              width: 34, height: 34,
              child: Checkbox(
                tristate: true,
                value: sel == 0 ? false : (sel == total ? true : null),
                onChanged: (v) => setState(() {
                  final target = sel != total;
                  for (final r in rows.where((r) => r.status == status)) {
                    r.selected = target;
                  }
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _resultsView() {
    final visible =
        rows.where((r) => !appliedPaths.contains(r.path)).toList();
    final selected = rows.where((r) => r.selected).length;
    final official = rows
        .where((r) => r.selected && r.status != 'cleaned')
        .length;
    final cleaned =
        rows.where((r) => r.selected && r.status == 'cleaned').length;
    final untouched = rows.length - selected;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(folders.join('  ·  '),
                  textDirection: TextDirection.ltr,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: pal.muted, fontSize: 12)),
              SizedBox(height: 8),
              Row(
                children: [
                  _ghostButton('انتخاب پوشه', pickFolder),
                  SizedBox(width: 8),
                  _goldButton('اسکن و شناسایی', scan),
                ],
              ),
            ],
          ),
        ),
        if (scanStatus.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(scanStatus,
                  style: TextStyle(color: pal.muted, fontSize: 12)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Wrap(
            spacing: 8, runSpacing: 8,
            children: [
              for (final s in ['certain', 'uncertain', 'cleaned', 'done', 'unknown', 'mix-skip'])
                if (_count(s) > 0) _categoryChip(s),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Row(
            children: [
              Text('حذف تکراری‌ها',
                  style: TextStyle(color: pal.cream, fontSize: 15)),
              if (deleteDuplicates && duplicatePaths.isNotEmpty)
                Text('  ${faNum(duplicatePaths.length)} تکراری',
                    style: TextStyle(color: kUnknown, fontSize: 13)),
              const Spacer(),
              Switch(
                value: deleteDuplicates,
                activeColor: kGold,
                onChanged: (v) => setState(() {
                  deleteDuplicates = v;
                  if (v) _detectDuplicates();
                }),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: pal.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('خلاصه‌ی تغییرات',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: pal.cream)),
                  const Spacer(),
                  Text('${faNum(selected)} آهنگ انتخاب شده',
                      style: TextStyle(color: kGold, fontSize: 18,
                          fontWeight: FontWeight.w800)),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _summaryItem('تگ رسمی + کاور + متن', official, kCertain)),
                  Expanded(child: _summaryItem('فقط تمیزکردن واترمارک', cleaned, kCleaned)),
                  Expanded(child: _summaryItem('دست‌نخورده می‌ماند', untouched, kMix)),
                ],
              ),
            ],
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(message!, style: TextStyle(color: kGold)),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: visible.length,
            itemBuilder: (_, i) => Entrance(index: i, child: _rowTile(visible[i])),
          ),
        ),
      ],
    );
  }

  Widget _summaryItem(String label, int n, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          AnimatedCount(n,
              style: TextStyle(
                  color: color, fontSize: 18, fontWeight: FontWeight.w800)),
          Text(label, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _coverTile(SongRow row, double size) {
    final art = row.proposal?.artworkUrl ?? '';
    final embedded = embeddedCovers[row.path];
    Widget child;
    if (art.isNotEmpty) {
      child = Image.network(
        art.replaceAll('600x600', '100x100'),
        width: size, height: size, fit: BoxFit.cover,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : _letterTile(row, size),
        errorBuilder: (_, __, ___) => _letterTile(row, size),
      );
    } else if (embedded != null) {
      child = Image.memory(Uint8List.fromList(embedded),
          width: size, height: size, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _letterTile(row, size));
    } else {
      child = _letterTile(row, size);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(10), child: child);
  }

  Widget _letterTile(SongRow row, double size) {
    final name = row.proposal?.artist.isNotEmpty == true
        ? row.proposal!.artist
        : row.file;
    final letter = name.isEmpty ? '♪' : name[0].toUpperCase();
    final hue = (name.hashCode.abs() % 360).toDouble();
    return Container(
      width: size, height: size,
      color: HSLColor.fromAHSL(1, hue, 0.45, 0.32).toColor(),
      alignment: Alignment.center,
      child: Text(letter,
          style: TextStyle(
              color: pal.cream, fontSize: size * 0.45,
              fontWeight: FontWeight.w700)),
    );
  }

  Widget _pill(String status) {
    final color = statusColor[status]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7, height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: 6),
          Text(statusLabel[status]!,
              style: TextStyle(color: color, fontSize: 12,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _rowTile(SongRow row) {
    final applicable = row.proposal != null &&
        row.status != 'unknown' &&
        row.status != 'mix-skip' &&
        row.status != 'done';
    final proposalText = row.proposal == null
        ? '—'
        : '${row.proposal!.artist} — ${row.proposal!.title}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _coverTile(row, 52),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.file,
                        textDirection: TextDirection.ltr,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: pal.cream, fontWeight: FontWeight.w500)),
                    if (row.misnamed)
                      Text('پسوند فایل اشتباه است',
                          style: TextStyle(color: kUnknown, fontSize: 11)),
                    SizedBox(height: 4),
                    Row(
                      children: [
                        _pill(row.status),
                        if (deleteDuplicates &&
                            duplicatePaths.contains(row.path)) ...[
                          SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: kUnknown.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: kUnknown.withOpacity(0.65)),
                            ),
                            child: Text('تکراری — حذف می‌شود',
                                style: TextStyle(
                                    color: kUnknown, fontSize: 12)),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (applicable)
                Checkbox(
                  value: row.selected,
                  onChanged: (v) => setState(() => row.selected = v ?? false),
                ),
            ],
          ),
          SizedBox(height: 10),
          Text('تگ فعلی: ${row.oldArtist} — ${row.oldTitle}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pal.muted, fontSize: 12)),
          SizedBox(height: 3),
          Text('پیشنهاد: $proposalText',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pal.cream, fontSize: 13)),
          if (row.status == 'uncertain' && row.candidates.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DropdownButton<Candidate>(
                value: row.proposal,
                isExpanded: true,
                dropdownColor: pal.card,
                underline: const SizedBox.shrink(),
                style: TextStyle(
                    fontFamily: 'Vazirmatn', color: pal.cream, fontSize: 13),
                items: row.candidates
                    .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text('${c.artist} — ${c.title}',
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (c) => setState(() => row.proposal = c),
              ),
            ),
        ],
      ),
    );
  }

  Widget _resultsBar() {
    if (showFinishBar) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Wrap(
          spacing: 10, runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            _goldButton('نمایش نتایج', _openFolder),
            _ghostButton('بازگردانی به حالت قبل', restore),
            _ghostButton('پایان کار', finishWork),
          ],
        ),
      );
    }
    final selected = rows.where((r) => r.selected).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Wrap(
        spacing: 10, runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        children: [
          if (applyFinished) _ghostButton('بازگردانی از بکاپ', restore),
          _ghostButton('تغییر نام انتخاب‌شده‌ها', renameSelected),
          _goldButton(
              'شروع تغییرات',
              (selected == 0 &&
                      !(deleteDuplicates && duplicatePaths.isNotEmpty))
                  ? null
                  : startApply),
        ],
      ),
    );
  }

  Widget _applyingView() {
    final total = queue.length;
    final percent = total == 0 ? 0 : (applyDone * 100 ~/ total);
    final remaining = total - applyDone;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Text('${faNum(percent)}٪',
                style: TextStyle(
                    fontSize: 52, fontWeight: FontWeight.w800, color: kGold)),
            SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('در حال اعمال تغییرات',
                    style: TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w700,
                        color: pal.cream)),
                Text(
                    '${faNum(applyDone)} از ${faNum(total)} آهنگ انجام شد — ${faNum(remaining)} آهنگ مانده',
                    style: TextStyle(color: pal.muted)),
              ],
            ),
          ],
        ),
        SizedBox(height: 16),
        LinearProgressIndicator(
          value: total == 0 ? 0 : applyDone / total,
          minHeight: 9,
          borderRadius: BorderRadius.circular(9),
          backgroundColor: pal.card,
          valueColor: AlwaysStoppedAnimation(kGold),
        ),
        if (current != null) ...[
          SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: pal.deep,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kGold.withOpacity(0.5)),
            ),
            child: Row(
              children: [
                _coverTile(current!, 64),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${current!.proposal?.artist} — ${current!.proposal?.title}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: pal.cream, fontSize: 16,
                              fontWeight: FontWeight.w700)),
                      Text(current!.file,
                          textDirection: TextDirection.ltr,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.muted, fontSize: 12)),
                      SizedBox(height: 6),
                      Text('الان: $currentStage…',
                          style: TextStyle(color: kGold)),
                    ],
                  ),
                ),
                _pill(current!.status),
              ],
            ),
          ),
        ],
        SizedBox(height: 18),
        for (final row in queue) _queueTile(row),
        SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _ghostButton('لغو ادامه‌ی تغییرات',
              () => setState(() => cancelRequested = true)),
        ),
      ],
    );
  }

  Widget _queueTile(SongRow row) {
    final done = finishedPaths.contains(row.path);
    final isCurrent = current?.path == row.path;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isCurrent ? pal.deep : pal.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: isCurrent
                ? kGold.withOpacity(0.6)
                : pal.border),
      ),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.check_circle
                : isCurrent
                    ? Icons.autorenew
                    : Icons.circle_outlined,
            color: done ? kCertain : (isCurrent ? kGold : kMix),
            size: 20,
          ),
          SizedBox(width: 10),
          _coverTile(row, 36),
          SizedBox(width: 10),
          Expanded(
            child: Text(
                '${row.proposal?.artist} — ${row.proposal?.title}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: done || isCurrent ? pal.cream : pal.muted)),
          ),
          Text(
            done
                ? (applyNotes[row.path] ?? '')
                : isCurrent
                    ? 'در حال انجام…'
                    : 'در صف',
            style: TextStyle(
                color: done ? kCertain : pal.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _doneView() {
    final hasErrors = applyErrors.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(hasErrors ? Icons.warning_amber : Icons.check_circle,
              size: 84, color: hasErrors ? kUncertain : kCertain),
          SizedBox(height: 18),
          Text(hasErrors ? 'تغییرات با چند خطا تمام شد' : 'تغییرات تمام شد',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: pal.cream)),
          SizedBox(height: 12),
          Text(
              '${faNum(appliedCount)} آهنگ درست شد · ${faNum(coverCount)} کاور · ${faNum(lyricsCount)} متن آهنگ${deletedCount > 0 ? ' · ${faNum(deletedCount)} تکراری حذف شد' : ''}'
              '${hasErrors ? ' · ${faNum(applyErrors.length)} ناموفق' : ''}',
              style: TextStyle(color: pal.muted)),
          if (hasErrors) ...[
            SizedBox(height: 12),
            for (final e in applyErrors)
              Text(e, style: TextStyle(color: kUnknown, fontSize: 12)),
          ],
          if (message != null) ...[
            SizedBox(height: 12),
            Text(message!, style: TextStyle(color: kGold)),
          ],
          SizedBox(height: 30),
          Wrap(
            spacing: 10, runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              _goldButton('نمایش نتایج', _openFolder),
              _ghostButton('بازگردانی به حالت قبل', restore),
              _ghostButton('پایان کار', finishWork),
              if (cancelled)
                _goldButton('ادامه‌ی تغییرات', () => _runApply(resume: true)),
            ],
          ),
        ],
        ),
    );
  }
}


/// برق ملایم اسکلتون‌ها.
class _Shimmer extends StatefulWidget {
  final int delay;
  final Widget child;
  const _Shimmer({required this.delay, required this.child});
  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 0.9).animate(
          CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}


/// صفحه‌ی تنظیمات: ظاهر، ایمنی و درباره.
class SettingsPage extends StatefulWidget {
  final bool light;
  final ValueChanged<bool> onLightChanged;
  final List<String> folders;
  final String appVersion;
  final VoidCallback? onRestore;
  final bool onlineSearch;
  final ValueChanged<bool> onOnlineSearchChanged;
  const SettingsPage({
    super.key,
    required this.light,
    required this.onLightChanged,
    required this.folders,
    required this.appVersion,
    required this.onRestore,
    this.onlineSearch = true,
    this.onOnlineSearchChanged = _noop,
  });
  static void _noop(bool _) {}
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _online = widget.onlineSearch;

  Widget _section(String t) => ListTile(
        title: Text(t,
            style: const TextStyle(color: kGold, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    // فقط بازگردانی از بکاپ و جستجوی آنلاین؛ بقیه در سایدبار هستند.
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.card,
        foregroundColor: pal.cream,
        title: const Text('تنظیمات',
            style: TextStyle(fontFamily: 'Vazirmatn')),
      ),
      body: SafeArea(
        child: ListView(
          children: [
            _section('ایمنی'),
            ListTile(
              leading: Icon(Icons.restore, color: pal.cream),
              title: Text('بازگردانی از بکاپ',
                  style: TextStyle(color: pal.cream)),
              subtitle: Text(
                  widget.folders.isEmpty
                      ? 'اول پوشه‌ی آهنگ‌ها را انتخاب کن'
                      : widget.folders.join('\n'),
                  style: TextStyle(color: pal.muted, fontSize: 12)),
              onTap: widget.onRestore,
            ),
            _section('حریم خصوصی'),
            SwitchListTile(
              secondary: Icon(Icons.cloud_outlined, color: pal.cream),
              title: Text('جستجوی آنلاین', style: TextStyle(color: pal.cream)),
              subtitle: Text(
                  _online
                      ? 'اسم خواننده و آهنگ برای شناسایی فرستاده می‌شود'
                      : 'فقط تگ فعلی تمیز می‌شود؛ چیزی فرستاده نمی‌شود',
                  style: TextStyle(color: pal.muted, fontSize: 12)),
              value: _online,
              activeColor: kGold,
              onChanged: (v) {
                setState(() => _online = v);
                widget.onOnlineSearchChanged(v);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// سلیقه از نسخه‌ی اصلاح‌شده‌ی آهنگ‌ها حساب می‌شود، فقط در حافظه:
/// هر آهنگ شناسایی می‌شود (آنلاین/کش) و اگر تطابق قطعی یا تمیزکردن
/// تگ فعلی بود همان داده می‌آید؛ وگرنه تگ فعلی/اسم فایل. هیچ فایلی
/// نوشته یا تغییر نام داده نمی‌شود.
Future<List<TasteSong>> loadTasteSongs(List<String> folders,
    {Searcher? searcher,
    void Function(int done, int total)? onProgress}) async {
  final files = <File>[
    for (final dir in folders)
      ...() {
        try {
          return Directory(dir).listSync().whereType<File>().where((f) =>
              ['.mp3', '.m4a', '.flac']
                  .any((e) => f.path.toLowerCase().endsWith(e)));
        } catch (_) {
          return <File>[];
        }
      }(),
  ];
  final songs = <TasteSong>[];
  for (var i = 0; i < files.length; i++) {
    final f = files[i];
    final name = f.uri.pathSegments.last;
    final ext = name.toLowerCase().split('.').last;
    var format = ext;
    var tag = TagData();
    var error = '';
    try {
      final head = await f.openRead(0, 16).expand((e) => e).toList();
      format = sniffFormat(head) ?? ext;
      tag = await readTags(f.path, format);
    } catch (e) {
      error = '$e';
    }
    final info = FileInfo(
      file: name, path: f.path, ext: ext, format: format,
      duration: tag.duration, artist: tag.artist, title: tag.title,
      album: tag.album, year: tag.year, genre: tag.genre,
      track: tag.track, hasCover: tag.hasCover,
      hasLyrics: tag.hasLyrics, misnamed: format != ext, error: error,
    );
    TasteSong? song;
    if (searcher != null) {
      try {
        final row = await matchRow(info, searcher);
        final p = row.proposal;
        if ((row.status == 'certain' ||
                row.status == 'cleaned' ||
                row.status == 'done') &&
            p != null) {
          song = TasteSong(
              artist: p.artist, title: p.title,
              genre: p.genre, year: p.year);
        }
      } catch (_) {}
    }
    if (song == null) {
      final (artist, title) = identity(name, info);
      song = TasteSong(
          artist: artist.isNotEmpty ? artist : (tag.artist ?? ''),
          title: title.isNotEmpty ? title : (tag.title ?? ''),
          genre: cleanGenre(tag.genre),
          year: cleanYear(tag.year));
    }
    songs.add(song);
    onProgress?.call(i + 1, files.length);
  }
  try {
    searcher?.saveCache();
  } catch (_) {}
  return songs;
}

class TastePage extends StatefulWidget {
  final List<String> folders;
  final Future<bool> Function() ensureStorage;
  final bool online;
  final List<TasteSong>? sample; // برای پیش‌نمایش/تست
  const TastePage({super.key, required this.folders,
      required this.ensureStorage, this.online = false, this.sample});
  @override
  State<TastePage> createState() => _TastePageState();
}

class _TastePageState extends State<TastePage>
    with WidgetsBindingObserver {
  TasteStats? stats;
  bool loading = true;
  int _done = 0;
  int _total = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final gen = ++_generation;
    if (widget.sample != null) {
      stats = computeTaste(widget.sample!);
      loading = false;
      return;
    }
    if (mounted) {
      setState(() {
        stats = null; // آمار قبلی نشان داده نمی‌شود
        loading = true;
        _done = 0;
        _total = 0;
      });
    }
    var songs = <TasteSong>[];
    if (widget.folders.isNotEmpty && await widget.ensureStorage()) {
      final searcher = Searcher(
          cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
          online: widget.online);
      songs = await loadTasteSongs(widget.folders,
          searcher: searcher, onProgress: (d, t) {
        if (mounted && gen == _generation) {
          setState(() {
            _done = d;
            _total = t;
          });
        }
      });
    }
    if (mounted && gen == _generation) {
      setState(() {
        stats = computeTaste(songs);
        loading = false;
      });
    }
  }

  Widget _section(String title, List<MapEntry<String, int>> items,
      {bool percent = false}) {
    if (items.isEmpty) return SizedBox.shrink();
    final max = items.first.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(title,
            style: TextStyle(color: kGold, fontWeight: FontWeight.w800,
                fontSize: 16)),
      ),
      for (final e in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(
              child: Text(e.key,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: pal.cream)),
            ),
            SizedBox(width: 10),
            SizedBox(
              width: 110,
              child: LinearProgressIndicator(
                value: max == 0 ? 0 : e.value / max,
                minHeight: 7,
                borderRadius: BorderRadius.circular(7),
                backgroundColor: pal.card,
                valueColor: AlwaysStoppedAnimation(kGold),
              ),
            ),
            SizedBox(width: 10),
            SizedBox(
              width: 52,
              child: Text(
                  percent && stats!.total > 0
                      ? '${faNum((e.value * 100 / stats!.total).round())}٪'
                      : faNum(e.value),
                  style: TextStyle(color: pal.muted)),
            ),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final st = stats;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.card,
        foregroundColor: pal.cream,
        title: Text('سلیقه‌ی من',
            style: TextStyle(fontFamily: 'Vazirmatn')),
      ),
      body: SafeArea(
        child: loading
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: kGold),
                    SizedBox(height: 16),
                    Text(
                        _total == 0
                            ? 'در حال شناسایی آهنگ‌ها…'
                            : 'در حال شناسایی آهنگ‌ها… '
                                '${faNum(_done)} از ${faNum(_total)}',
                        style: TextStyle(color: pal.cream)),
                  ],
                ),
              )
            : (st == null || st.total == 0)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.favorite_border, size: 72,
                              color: pal.muted),
                          SizedBox(height: 16),
                          Text(
                              widget.folders.isEmpty
                                  ? 'اول پوشه‌ی آهنگ‌ها را انتخاب کن'
                                  : 'تگی پیدا نشد',
                              style: TextStyle(color: pal.cream,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    children: [
                      Text('${faNum(st.total)} آهنگ',
                          style: TextStyle(color: pal.muted)),
                      if (st.summary.isNotEmpty) ...[
                        SizedBox(height: 10),
                        Text(st.summary,
                            style: TextStyle(color: pal.cream, fontSize: 17,
                                fontWeight: FontWeight.w700, height: 1.7)),
                      ],
                      _section('خواننده‌های محبوب', st.artists),
                      _section('سبک‌ها', st.genres, percent: true),
                      _section('دهه‌ها', st.decades),
                      _section('زبان‌ها', st.languages, percent: true),
                    ],
                  ),
      ),
    );
  }
}

class FolderBrowser extends StatefulWidget {
  final String start;
  const FolderBrowser({super.key, required this.start});
  @override
  State<FolderBrowser> createState() => _FolderBrowserState();
}

class _FolderBrowserState extends State<FolderBrowser> {
  late String current = widget.start;

  List<Directory> _dirs() {
    try {
      final list = Directory(current)
          .listSync()
          .whereType<Directory>()
          .where((d) => !d.uri.pathSegments
              .where((e) => e.isNotEmpty)
              .last
              .startsWith('.'))
          .toList()
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      return list;
    } catch (_) {
      return [];
    }
  }

  List<File> _audioFiles() {
    try {
      return Directory(current)
          .listSync()
          .whereType<File>()
          .where((f) => ['.mp3', '.m4a', '.flac']
              .any((e) => f.path.toLowerCase().endsWith(e)))
          .toList()
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    } catch (_) {
      return [];
    }
  }


  @override
  Widget build(BuildContext context) {
    final dirs = _dirs();
    final audios = _audioFiles();
    final count = audios.length;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.card,
        foregroundColor: pal.cream,
        title: Text('انتخاب پوشه',
            style: TextStyle(fontFamily: 'Vazirmatn')),
      ),
      body: SafeArea(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(current,
                textDirection: TextDirection.ltr,
                style: TextStyle(color: pal.muted, fontSize: 13)),
          ),
          if (current != widget.start)
            ListTile(
              leading: Icon(Icons.arrow_upward, color: kGold),
              title: Text('..', style: TextStyle(color: pal.cream)),
              onTap: () =>
                  setState(() => current = Directory(current).parent.path),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: dirs.length + audios.length,
              itemBuilder: (_, i) {
                if (i < dirs.length) {
                  final d = dirs[i];
                  final name =
                      d.uri.pathSegments.where((e) => e.isNotEmpty).last;
                  return ListTile(
                    leading: Icon(Icons.folder, color: kGold),
                    title: Text(name,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: pal.cream)),
                    onTap: () => setState(() => current = d.path),
                  );
                }
                final f = audios[i - dirs.length];
                return ListTile(
                  dense: true,
                  leading:
                      Icon(Icons.music_note, color: pal.muted, size: 20),
                  title: Text(f.uri.pathSegments.last,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.muted, fontSize: 13)),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text('${faNum(count)} آهنگ در این پوشه',
                    style: TextStyle(color: pal.muted)),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: kGold,
                      foregroundColor: const Color(0xFF2A1A05),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14)),
                  onPressed: () => Navigator.pop(context, current),
                  child: Text('همین پوشه',
                      style: TextStyle(
                          fontFamily: 'Vazirmatn',
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }
}
