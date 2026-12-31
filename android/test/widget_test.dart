// TagNava smoke test: the app opens and shows its hero title.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunetag/engine.dart';
import 'package:tunetag/tags.dart';

import 'package:tunetag/main.dart';
import 'package:tunetag/main.dart' as app;

void main() {
  testWidgets('App opens with hero title', (WidgetTester tester) async {
    await tester.pumpWidget(const TagNavaApp());
    await tester.pump();

    expect(find.text('تگ، کاور و متن آهنگ‌ها را مرتب کن'), findsOneWidget);
  });
  guardTests();
  redesignTests();
}

/// تست‌های بازطراحی: اکولایزر، چیپ قرصی و هر دو تم روی صفحات اصلی.
void redesignTests() {
  Widget wrap(Widget page, {bool light = false}) {
    app.pal = light ? app.Pal.lightPal : app.Pal.dark;
    return MaterialApp(
      theme: app.tagNavaTheme(light),
      home: Directionality(textDirection: TextDirection.rtl, child: page),
    );
  }

  testWidgets('home shows equalizer accent and hero', (tester) async {
    await tester.pumpWidget(wrap(
        const app.HomePage(initialFolders: ['/storage/emulated/0/Music'])));
    await tester.pump();
    expect(find.byType(app.EqualizerBars), findsWidgets);
    expect(find.text('هنوز اسکنی انجام نشده'), findsOneWidget);
    expect(find.text('اسکن و شناسایی'), findsOneWidget);
  });

  testWidgets('home light theme renders', (tester) async {
    await tester.pumpWidget(wrap(
        const app.HomePage(
            light: true, initialFolders: ['/storage/emulated/0/Music']),
        light: true));
    await tester.pump();
    expect(find.text('هنوز اسکنی انجام نشده'), findsOneWidget);
    expect(app.pal.light, isTrue);
    app.pal = app.Pal.dark;
  });

  testWidgets('mood chips are pills with gold selection', (tester) async {
    await tester.pumpWidget(wrap(app.MoodPage(
      folders: const [],
      ensureStorage: () async => true,
      sample: const [
        app.TasteSong(
            artist: 'Ebi', title: 'X', genre: 'Pop', status: 'certain'),
      ],
      sampleDiscoveries: const [],
    )));
    await tester.pump();
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    expect(chips, isNotEmpty);
    for (final chip in chips) {
      final shape = chip.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(app.kRadiusPill));
      expect(chip.selectedColor, app.kGold);
    }
    expect(find.byType(app.EqualizerBars), findsWidgets);
  });

  testWidgets('taste and settings render with redesign', (tester) async {
    await tester.pumpWidget(wrap(app.TastePage(
      folders: const [],
      ensureStorage: () async => true,
      sample: const [
        app.TasteSong(artist: 'Ebi', title: 'X', genre: 'Pop', year: '1995'),
        app.TasteSong(artist: 'Ebi', title: 'Y', genre: 'Pop', year: '1998'),
      ],
    )));
    await tester.pump();
    expect(find.text('خواننده‌های محبوب'), findsOneWidget);
    expect(find.byType(app.EqualizerBars), findsWidgets);

    await tester.pumpWidget(wrap(app.SettingsPage(
      light: false,
      onLightChanged: (_) {},
      folders: const ['/storage/emulated/0/Music'],
      appVersion: '1.5.0',
      onRestore: () {},
    )));
    await tester.pump();
    expect(find.text('بازگردانی از بکاپ'), findsOneWidget);
    expect(find.text('جستجوی آنلاین'), findsOneWidget);
    expect(find.byType(app.EqualizerBars), findsWidgets);
  });
}

void guardTests() {
  test('multi-folder guard only allows selected folders', () {
    final folders = [
      '/storage/emulated/0/Music',
      '/storage/emulated/0/Telegram'
    ];
    expect(app.isInSelectedFolders('/storage/emulated/0/Music/a.mp3', folders),
        isTrue);
    expect(
        app.isInSelectedFolders('/storage/emulated/0/Telegram/b.mp3', folders),
        isTrue);
    expect(
        app.isInSelectedFolders('/storage/emulated/0/Download/c.mp3', folders),
        isFalse);
    expect(
        app.isInSelectedFolders('/storage/emulated/0/Music/sub/d.mp3', folders),
        isFalse);
    expect(app.isRootFolder('/storage/emulated/0'), isTrue);
    expect(app.isRootFolder('/storage/emulated/0/Music'), isFalse);
  });

  test('taste stats from tags', () {
    final st = app.computeTaste(const [
      app.TasteSong(artist: 'Ebi', title: 'X', genre: 'Pop', year: '1995'),
      app.TasteSong(
          artist: 'Ebi', title: 'Y', genre: 'Pop, Ballad', year: '1998'),
      app.TasteSong(artist: 'هایده', title: 'ز', genre: 'سنتی', year: '1975'),
    ]);
    expect(st.total, 3);
    expect(st.artists.first.key, 'Ebi');
    expect(st.genres.first.key, 'Pop');
    expect(st.decades.first.key, '1990');
    expect(st.languages.first.key, 'انگلیسی/لاتین');
    expect(st.summary, contains('Ebi'));
  });

  test('taste rereads current tags after repair', () async {
    final dir = await Directory.systemTemp.createTemp('tagnava_taste');
    try {
      final f = File('${dir.path}/song.mp3');
      await f.writeAsBytes([0xFF, 0xFB, ...List.filled(200, 0)]);
      await writeTags(f.path, 'mp3',
          {'artist': 'Googosh', 'title': 'Tolou', 'genre': 'Rock'});
      var st = app.computeTaste(await app.loadTasteSongs([dir.path]));
      expect(st.artists.first.key, 'Googosh');
      await writeTags(f.path, 'mp3',
          {'artist': 'New Artist', 'title': 'New', 'genre': 'Pop'});
      st = app.computeTaste(await app.loadTasteSongs([dir.path]));
      expect(st.artists.first.key, 'New Artist');
      expect(st.genres.first.key, 'Pop');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('taste uses corrected data without touching file', () async {
    final dir = await Directory.systemTemp.createTemp('tagnava_taste2');
    try {
      final f = File('${dir.path}/Googosh - Tolou.mp3');
      // فایل واقعی با ffmpeg ساخته می‌شود تا مدت داشته باشد.
      final r = await Process.run('ffmpeg', [
        '-y',
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:duration=1',
        '-codec:a',
        'libmp3lame',
        f.path,
      ]);
      expect(r.exitCode, 0);
      await writeTags(f.path, 'mp3',
          {'artist': 'Googosh', 'title': 'Tolou', 'genre': 'Rock'});
      final before = await f.readAsBytes();
      final st = app.computeTaste(
          await app.loadTasteSongs([dir.path], searcher: _FakeSearcher()));
      expect(st.artists.first.key, 'Googoosh');
      expect(st.genres.first.key, 'Pop');
      expect(st.decades.first.key, '1990');
      expect(await f.readAsBytes(), before);
      expect(await f.exists(), isTrue);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}

class _FakeSearcher extends Searcher {
  @override
  Future<List<Candidate>> itunesCandidates(String artist, String title) async =>
      [
        Candidate(
            artist: 'Googoosh',
            title: 'Tolou',
            year: '1995',
            genre: 'Pop',
            duration: 1,
            via: 'iTunes'),
      ];
  @override
  Future<List<Candidate>> musicbrainzCandidates(
          String artist, String title) async =>
      [];
}
