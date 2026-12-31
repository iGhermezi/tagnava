// پیش‌نمایش‌های تصویری (golden) صفحات اندروید با ویجت‌های واقعی برنامه.
// پیش‌فرض خاموش است تا CI/تست معمولی به فایل‌های بیرون مخزن وابسته نشود.
// ساخت دوباره:
//   flutter test test/golden_preview_test.dart --update-goldens \
//     --dart-define=TAGNAVA_GOLDENS=true
// نتایج با بذر نمایشی خود برنامه:
//   flutter test test/golden_preview_test.dart --update-goldens \
//     --dart-define=TAGNAVA_GOLDENS=true --dart-define=DEMO=results \
//     --plain-name 'golden results'
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunetag/engine.dart';
import 'package:tunetag/main.dart' as app;

const _enabled = bool.fromEnvironment('TAGNAVA_GOLDENS');
const _demo = String.fromEnvironment('DEMO');
const _dir = '../../../your_files/tagnava-previews';

Future<void> _loadFonts() async {
  final loader = FontLoader('Vazirmatn');
  for (final f in [
    'Vazirmatn-Regular.ttf',
    'Vazirmatn-Medium.ttf',
    'Vazirmatn-Bold.ttf',
    'Vazirmatn-ExtraBold.ttf',
  ]) {
    loader.addFont(rootBundle.load('assets/fonts/$f'));
  }
  await loader.load();
  // آیکن‌های متریال در محیط تست فونت ندارند؛ از SDK فلاتر خوانده می‌شوند.
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (await icons.exists()) {
      final bytes = await icons.readAsBytes();
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await iconLoader.load();
    }
  }
}

Widget _wrap(Widget page, {bool light = false}) {
  app.pal = light ? app.Pal.lightPal : app.Pal.dark;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: app.tagNavaTheme(light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: Directionality(textDirection: TextDirection.rtl, child: page),
  );
}

const _songs = [
  app.TasteSong(
      artist: 'Googoosh',
      title: 'Tolou',
      genre: 'Pop',
      year: '1995',
      status: 'certain',
      lyrics: 'شادی و رقص و خنده'),
  app.TasteSong(
      artist: 'Googoosh',
      title: 'Man Amadeam',
      genre: 'Pop',
      year: '1998',
      status: 'certain',
      lyrics: 'عشق و دل و مهربانی'),
  app.TasteSong(
      artist: 'Ebi',
      title: 'Khalij',
      genre: 'Pop, Ballad',
      year: '1990',
      status: 'certain',
      lyrics: 'غم و اشک و جدایی'),
  app.TasteSong(
      artist: 'Hayedeh',
      title: 'Soghati',
      genre: 'سنتی',
      year: '1977',
      status: 'cleaned',
      lyrics: 'دلتنگی و خاطره'),
  app.TasteSong(
      artist: 'Dariush',
      title: 'Yavar Hamishe Momen',
      genre: 'Rock',
      year: '1978',
      status: 'done',
      lyrics: 'امید و زندگی'),
  app.TasteSong(
      artist: 'Ebi',
      title: 'Setarehaye Sorbi',
      genre: 'Pop',
      year: '1993',
      status: 'certain',
      lyrics: 'آرام و سکوت شب'),
];

const _discoveries = [
  DeezerTrack(title: 'Gole Sangam', artist: 'Mohsen Yeganeh', link: ''),
  DeezerTrack(title: 'Mordab', artist: 'Reza Sadeghi', link: ''),
  DeezerTrack(title: 'Shabe Eshgh', artist: 'Sirvan Khosravi', link: ''),
  DeezerTrack(title: 'Parandeh', artist: 'Hamid Hiraad', link: ''),
  DeezerTrack(title: 'Bahare Delneshin', artist: 'Behnam Bani', link: ''),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  Future<void> shot(WidgetTester tester, Widget page, String name,
      {bool light = false}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(page, light: light));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/icon.png'),
        tester.element(find.byType(MaterialApp))));
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('$_dir/$name'));
  }

  testWidgets('golden home', (tester) async {
    await shot(
        tester,
        const app.HomePage(initialFolders: ['/storage/emulated/0/Music']),
        '42-android-home.png');
  }, skip: !_enabled);

  testWidgets('golden home light', (tester) async {
    await shot(
        tester,
        const app.HomePage(
            light: true, initialFolders: ['/storage/emulated/0/Music']),
        '47-android-home-light.png',
        light: true);
  }, skip: !_enabled);

  testWidgets('golden results', (tester) async {
    // بذر نمایشی داخلی برنامه (DEMO=results) صفحه‌ی نتایج را پر می‌کند.
    await shot(tester, const app.HomePage(), '43-android-results.png');
    expect(find.text('خلاصه‌ی تغییرات'), findsOneWidget);
  }, skip: !_enabled || _demo.isEmpty);

  testWidgets('golden taste', (tester) async {
    await shot(
        tester,
        app.TastePage(
            folders: const ['/storage/emulated/0/Music'],
            ensureStorage: () async => true,
            sample: _songs),
        '44-android-taste.png');
  }, skip: !_enabled);

  testWidgets('golden mood', (tester) async {
    await shot(
        tester,
        app.MoodPage(
            folders: const ['/storage/emulated/0/Music'],
            ensureStorage: () async => true,
            online: true,
            sample: _songs,
            sampleDiscoveries: _discoveries),
        '45-android-mood.png');
  }, skip: !_enabled);

  testWidgets('golden drawer', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(
        const app.HomePage(initialFolders: ['/storage/emulated/0/Music'])));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/icon.png'),
        tester.element(find.byType(MaterialApp))));
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('$_dir/53-android-drawer-icons.png'));
  }, skip: !_enabled);

  testWidgets('golden settings', (tester) async {
    await shot(
        tester,
        app.SettingsPage(
            light: false,
            onLightChanged: (_) {},
            folders: const ['/storage/emulated/0/Music'],
            appVersion: '1.5.0',
            onRestore: () {}),
        '46-android-settings.png');
  }, skip: !_enabled);

  testWidgets('golden home eq', (tester) async {
    await shot(
        tester,
        const app.HomePage(initialFolders: ['/storage/emulated/0/Music']),
        '55-android-home-eq.png');
  }, skip: !_enabled);
}
