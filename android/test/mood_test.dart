// تست حال‌وهوا: امتیازدهی، کیفیت داده، Deezer (بدون شبکه) و زمان‌بندی کش.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunetag/engine.dart';
import 'package:tunetag/main.dart' as app;

void main() {
  group('moodScores', () {
    test('Persian genre + lyrics keywords', () {
      final s = moodScores('پاپ', 'شادی و خنده و رقص تا صبح', 'جشن');
      expect(s['happy'], greaterThan(5));
      expect(s['sad'], 0);
    });

    test('English genre + lyrics keywords', () {
      final sad = moodScores('Blues', 'tears and goodbye, so lonely', 'Blue');
      expect(sad['sad'], greaterThan(sad['happy']!));
      final love = moodScores('Ballad', 'I love you forever darling', 'Kiss');
      expect(love['romantic'], greaterThan(5));
    });

    test('calm and focus from instrumental genre', () {
      final s = moodScores('Instrumental, Ambient', '', 'Night');
      expect(s['calm'], greaterThan(0));
      expect(s['focus'], greaterThan(0));
      expect(s['energetic'], 0);
    });

    test('energetic rock/rap, empty song scores zero', () {
      expect(moodScores('Rock', 'fire and power, run wild', '')['energetic'],
          greaterThan(5));
      expect(moodScores('', '', '').values.every((v) => v == 0), isTrue);
    });

    test('Arabic yeh/kaf in lyrics still match Persian keywords', () {
      // «شادي» با ي عربی
      expect(moodScores('', 'شادي و خنده', '')['happy'], greaterThan(0));
    });

    test('timing: scoring 1000 songs', () {
      final sw = Stopwatch()..start();
      var total = 0.0;
      for (var i = 0; i < 1000; i++) {
        total += moodScores('Pop', 'شادی خنده رقص love dance happy', 'جشن $i')
            ['happy']!;
      }
      sw.stop();
      // ignore: avoid_print
      print('moodScores x1000: ${sw.elapsedMilliseconds}ms (total=$total)');
      expect(total, greaterThan(0));
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });
  });

  group('data quality', () {
    test('only certain/cleaned/done are mood-eligible', () {
      expect(moodEligibleStatuses, {'certain', 'cleaned', 'done'});
      for (final bad in ['uncertain', 'unknown', 'mix-skip', '']) {
        expect(moodEligibleStatuses.contains(bad), isFalse);
      }
    });

    test('junk tags are excluded', () {
      for (final (artist, title) in [
        ('', 'Song'),
        ('Unknown Artist', 'Song'),
        ('Ebi', ''),
        ('Ebi', 'Track 03'),
        ('Ebi', '03'),
        ('RadioJavan', 'Song'),
        ('Ebi', 'Song www.example.com'),
        ('---', 'Song'),
        ('Ebi', '***'),
        ('ناشناس', 'آهنگ'),
      ]) {
        expect(isJunkArtistTitle(artist, title), isTrue,
            reason: '$artist / $title');
      }
      expect(isJunkArtistTitle('Googoosh', 'Tolou'), isFalse);
      expect(isJunkArtistTitle('هایده', 'سوغاتی'), isFalse);
      expect(isJunkArtistTitle('311', 'Amber'), isFalse);
    });
  });

  group('Deezer parse (fixture, no network)', () {
    test('artist id prefers exact normalized match', () {
      final data = {
        'data': [
          {'id': 11, 'name': 'Ebi Band'},
          {'id': 22, 'name': 'Ebi'},
        ],
      };
      expect(parseDeezerArtistId(data, 'ebi'), 22);
      expect(parseDeezerArtistId({'data': []}, 'Ebi'), isNull);
    });

    test('related drops junk artist names', () {
      final related = parseDeezerRelated({
        'data': [
          {
            'id': 1,
            'name': 'Dariush',
            'picture_medium': 'https://e-cdns.dzcdn.net/dariush.jpg',
          },
          {
            'id': 5,
            'name': 'Evil',
            'picture_medium': 'https://evil.example/x.jpg',
          },
          {'id': 2, 'name': 'Unknown Artist'},
          {'id': 3, 'name': ''},
          {'id': 4, 'name': 'radiojavan.com'},
        ],
      });
      expect(related.map((a) => a.name), ['Dariush', 'Evil']);
      expect(related.first.pictureUrl,
          'https://e-cdns.dzcdn.net/dariush.jpg');
      expect(related.last.pictureUrl, '');
    });

    test('tracks drop junk entries, keep real ones', () {
      final tracks = parseDeezerTracks({
        'data': [
          {
            'title': 'Shabe Eshgh',
            'artist': {
              'name': 'Dariush',
              'picture_medium': 'https://e-cdns.dzcdn.net/dariush.jpg',
            },
            'album': {'cover_medium': 'https://img.example/c.jpg'},
            'link': 'https://www.deezer.com/track/1',
            'rank': 123456,
            'genre': 'Pop',
          },
          {
            'title': 'Song',
            'artist': {'name': 'Unknown Artist'},
            'album': {'cover_medium': ''},
            'link': 'https://www.deezer.com/track/2',
          },
          {
            'title': 'Track 01',
            'artist': {'name': 'Someone'},
            'album': {},
            'link': 'https://www.deezer.com/track/3',
          },
          {
            'title': 'No Link',
            'artist': {'name': 'Someone'},
            'album': {},
            'link': '',
          },
          {
            'title': 'Http Link',
            'artist': {'name': 'Someone'},
            'album': {},
            'link': 'http://www.deezer.com/track/5',
          },
          {
            'title': 'Site Song radiojavan',
            'artist': {'name': 'Someone'},
            'album': {},
            'link': 'https://www.deezer.com/track/6',
          },
        ],
      });
      expect(tracks.length, 1);
      expect(tracks.single.artist, 'Dariush');
      expect(tracks.single.coverUrl, 'https://img.example/c.jpg');
      expect(tracks.single.rank, 123456);
      expect(tracks.single.genre, 'Pop');
      expect(tracks.single.artistPictureUrl,
          'https://e-cdns.dzcdn.net/dariush.jpg');
    });
  });

  group('filterDiscoveries', () {
    DeezerTrack t(String artist, String title) => DeezerTrack(
        artist: artist,
        title: title,
        link: 'https://www.deezer.com/track/x');

    test('owned exact + similar, library artist, duplicates removed', () {
      final owned = {ownedTrackKey('Googoosh', 'Tolou')};
      final library = {norm('Ebi'), norm('Googoosh')};
      final out = filterDiscoveries(
        [
          t('Googoosh', 'Tolou'), // owned exact + library artist
          t('Googosh', 'Tolou'), // owned similar spelling
          t('Ebi', 'New Song'), // library artist
          t('Dariush', 'Shabe Eshgh'),
          t('Dariush', 'Shabe Eshgh'), // exact duplicate
          t('Dariush', 'Shabe Eshgh!'), // near duplicate
          t('Unknown Artist', 'Junk'),
          t('Hayedeh', 'Soghati'),
        ],
        owned,
        library,
        ownedSongs: [('Googoosh', 'Tolou')],
      );
      expect(out.map((e) => '${e.artist} - ${e.title}'),
          ['Dariush - Shabe Eshgh', 'Hayedeh - Soghati']);
    });
  });

  group('owned variants + backfill', () {
    DeezerTrack t(String artist, String title) => DeezerTrack(
        artist: artist,
        title: title,
        link: 'https://www.deezer.com/track/x');

    test('ownedTrackKey normalizes feat/collaboration/version variants', () {
      final base = ownedTrackKey('Googoosh', 'Tolou');
      expect(ownedTrackKey('Googoosh feat. Ebi', 'Tolou'), base);
      expect(ownedTrackKey('Googoosh & Ebi', 'Tolou (feat. Ebi)'), base);
      expect(ownedTrackKey('Googoosh', 'Tolou (Live)'), base);
      expect(ownedTrackKey('Googoosh', 'Tolou - Remix'), base);
      expect(ownedTrackKey('Googoosh ft Ebi', 'Tolou (Acoustic Version)'),
          base);
      expect(splitArtistNames('A & B feat. C'), ['A', 'B', 'C']);
      expect(ownedTrackKey('Googoosh', 'Tolou feat. Ebi'), base);
    });

    test('title-only + feat/version owned excluded, next candidates fill 5',
        () {
      final ownedSongs = [('Googoosh', 'Tolou'), ('Ebi', 'Khalij')];
      final out = filterDiscoveries(
        [
          t('Dariush', 'Tolou'), // same title, other artist
          t('Hayedeh', 'Tolou (Live)'), // version of owned title
          t('Googoosh feat. Ebi', 'Tolou'), // feat variant
          t('Moein', 'Khalij (feat. Someone)'), // feat in title
          t('Andy', 'Shadi'),
          t('Shadmehr', 'Jashn'),
          t('Leila', 'Khandeh'),
          t('Shohreh', 'Bahar'),
          t('Sattar', 'Malakeh'),
          t('Vigen', 'Setareh'),
        ],
        {for (final (a, title) in ownedSongs) ownedTrackKey(a, title)},
        {},
        ownedSongs: ownedSongs,
      );
      expect(out.length, greaterThanOrEqualTo(5));
      expect(out.take(5).map((e) => e.title),
          ['Shadi', 'Jashn', 'Khandeh', 'Bahar', 'Malakeh']);
      expect(out.map((e) => canonicalTrackTitle(e.title)),
          isNot(contains('tolou')));
    });

    test('title-only works from ownedKeys alone', () {
      final out = filterDiscoveries(
        [t('Dariush', 'Tolou'), t('Andy', 'Shadi')],
        {ownedTrackKey('Googoosh', 'Tolou')},
        {},
      );
      expect(out.map((e) => e.title), ['Shadi']);
    });
  });

  group('discoveries differ per mood (same pool)', () {
    DeezerTrack t(String title) => DeezerTrack(
        artist: 'Moein',
        title: title,
        link: 'https://www.deezer.com/track/x');
    test('sad vs happy from same pool: strong first, neutral backfill, '
        'opposite excluded, both fill 5', () {
      DeezerTrack by(String artist, String title) => DeezerTrack(
          artist: artist,
          title: title,
          link: 'https://www.deezer.com/track/x');
      final pool = [
        by('A1', 'Delam Gerefteh'), by('A2', 'Soghoot'), by('A3', 'Ghamgin'),
        by('B1', 'Shadi'), by('B2', 'Jashn'), by('B3', 'Khandeh'),
        by('C1', 'Khalegh'), by('C2', 'Malakeh'), by('C3', 'Setareh'),
        by('C4', 'Majnoon'),
      ];
      final sad = sortDiscoveriesForMood(pool, 'sad');
      final happy = sortDiscoveriesForMood(pool, 'happy');
      expect(sad.length, greaterThanOrEqualTo(5));
      expect(happy.length, greaterThanOrEqualTo(5));
      expect(sad.take(3).map((e) => e.title),
          ['Delam Gerefteh', 'Soghoot', 'Ghamgin']);
      expect(happy.take(3).map((e) => e.title),
          ['Shadi', 'Jashn', 'Khandeh']);
      // Clearly opposite titles never backfill the other mood.
      expect(sad.map((e) => e.title),
          isNot(anyOf(contains('Shadi'), contains('Jashn'))));
      expect(happy.map((e) => e.title),
          isNot(anyOf(contains('Soghoot'), contains('Ghamgin'))));
      expect(sad.take(5).map((e) => e.title).toSet(),
          isNot(equals(happy.take(5).map((e) => e.title).toSet())));
    });
    test('tiered: strong title > genre medium > weak related top by rank',
        () {
      DeezerTrack by(String artist, String title,
              {String genre = '', int rank = 0}) =>
          DeezerTrack(
              artist: artist,
              title: title,
              genre: genre,
              rank: rank,
              link: 'https://www.deezer.com/track/x');
      final out = sortDiscoveriesForMood([
        by('Weak Low', 'Baran', rank: 10),
        by('Weak High', 'Setareh', rank: 999),
        by('Medium', 'Malakeh', genre: 'Dance'),
        by('Opposite', 'Ghamgin', rank: 5000),
        by('Strong', 'Shadi'),
      ], 'happy');
      expect(out.map((e) => e.title),
          ['Shadi', 'Malakeh', 'Setareh', 'Baran']);
    });
    test('strict dedupe: same title once, max two per artist', () {
      final out = filterDiscoveries(
        [t('Shadi'), t('Jashn'), t('Bahar'),
         const DeezerTrack(artist: 'Andy', title: 'Shadi',
             link: 'https://www.deezer.com/track/y')],
        {}, {});
      expect(out.map((e) => e.title), ['Shadi', 'Jashn']);
    });
    test('all mood keeps related tracks, specific ranks strong first '
        'and backfills neutral', () {
      final pool = [t('Khalegh'), t('Shadi')];
      expect(sortDiscoveriesForMood(pool, 'all').length, 2);
      final happy = sortDiscoveriesForMood(pool, 'happy');
      expect(happy.length, 2);
      expect(happy.first.title, 'Shadi');
      expect(happy.last.title, 'Khalegh');
    });
    test('local net score keeps sad pop out of happy', () {
      final sadSong = moodScores('Pop', 'گریه و اشک و تنهایی', 'Delam Gerefteh');
      expect(moodNetScore(sadSong, 'sad'), greaterThan(0));
      expect(moodNetScore(sadSong, 'happy'), lessThanOrEqualTo(0));
    });
  });

  group('recommendation cache + timing', () {
    test('reco cache key/parse fresh vs stale', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final key = recoCacheKey('happy', ['Ebi', 'Googoosh']);
      expect(key, 'v6|happy|0|ebi,googoosh');
      final entry = recoCacheEntry(
          [const DeezerTrack(title: 'X', artist: 'Y', link: 'https://d/1')], now);
      expect(parseRecoCacheEntry(entry, now)!.single.title, 'X');
      final stale = recoCacheEntry(const [],
          now - const Duration(days: 8).inMilliseconds);
      expect(parseRecoCacheEntry(stale, now), isNull);
      expect(deezerCacheFresh(now, now), isTrue);
      expect(
          deezerCacheFresh(
              now - const Duration(days: 7).inMilliseconds, now),
          isFalse);
    });

    test('cached Deezer discover is instant and offline-safe', () async {
      final dir = await Directory.systemTemp.createTemp('tagnava_deezer');
      try {
        final now = DateTime.now().millisecondsSinceEpoch;
        Map<String, dynamic> hit(Object data) => {'ts': now, 'data': data};
        final cacheFile = File('${dir.path}/deezer_cache.json');
        await cacheFile.writeAsString(jsonEncode({
          'https://api.deezer.com/search/artist?q=Ebi': hit({
            'data': [
              {'id': 1, 'name': 'Ebi'}
            ]
          }),
          'https://api.deezer.com/artist/1/related': hit({
            'data': [
              {'id': 2, 'name': 'Dariush'}
            ]
          }),
          'https://api.deezer.com/artist/2/top?limit=25': hit({
            'data': [
              {
                'title': 'Owned One',
                'artist': {'name': 'Dariush'},
                'album': {},
                'link': 'https://www.deezer.com/track/2',
              },
              {
                'title': 'Tolou (Live)',
                'artist': {'name': 'Dariush'},
                'album': {},
                'link': 'https://www.deezer.com/track/3',
              },
              {
                'title': 'Shabe Eshgh',
                'artist': {'name': 'Dariush'},
                'album': {'cover_medium': 'https://img.example/c.jpg'},
                'link': 'https://www.deezer.com/track/1',
                'rank': 777,
              },
              {
                'title': 'New Song',
                'artist': {'name': 'Dariush'},
                'album': {},
                'link': 'https://www.deezer.com/track/4',
              },
            ]
          }),
        }));
        final client =
            DeezerClient(cacheFile: cacheFile.path, online: false);
        final sw = Stopwatch()..start();
        final found = await client.discover(
          ['Ebi'],
          {ownedTrackKey('Dariush', 'Owned One')},
          {norm('Ebi')},
          ownedSongs: [('Dariush', 'Owned One'), ('Googoosh', 'Tolou')],
        );
        sw.stop();
        // ignore: avoid_print
        print('cached discover: ${sw.elapsedMilliseconds}ms');
        expect(found.map((e) => e.title), ['Shabe Eshgh', 'New Song']);
        expect(sw.elapsedMilliseconds, lessThan(1000));
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('local picks / artist picks / seeds fill to 5', () {
    app.TasteSong song(String artist, String title,
            {String genre = '', String lyrics = ''}) =>
        app.TasteSong(
            artist: artist,
            title: title,
            genre: genre,
            lyrics: lyrics,
            path: '/music/$title.mp3',
            coverBytes: const [1, 2, 3],
            status: 'certain');

    final library = [
      song('Happy Artist', 'Jashn', genre: 'Pop', lyrics: 'شادی و خنده'),
      song('Happy Artist', 'Neutral One', genre: 'Rock'),
      song('Other One', 'Neutral Two', genre: 'Pop'),
      song('Other Two', 'Neutral Three', genre: 'Jazz'),
      song('Other Three', 'Neutral Four', genre: 'Jazz'),
      song('Other Four', 'Neutral Five', genre: 'Jazz'),
      song('Sad Artist', 'Delam Gerefteh',
          genre: 'Pop', lyrics: 'گریه و اشک و تنهایی'),
    ];

    test('happy local picks: strong, affinity, neutral fill; sad excluded',
        () {
      final picks = app.localMoodPicks(library, 'happy');
      expect(picks.length, 5);
      expect(picks.first.title, 'Jashn');
      expect(picks.map((e) => e.title),
          containsAll(['Neutral One', 'Neutral Two', 'Neutral Three']));
      expect(picks.map((e) => e.title),
          isNot(contains('Delam Gerefteh')));
      final sadPicks = app.localMoodPicks(library, 'sad');
      expect(sadPicks.length, 5);
      expect(sadPicks.first.title, 'Delam Gerefteh');
      expect(sadPicks.map((e) => e.title), isNot(contains('Jashn')));
    });

    test('artist picks: only fresh artists, with Deezer link', () {
      final discoveries = [
        const DeezerTrack(
            artist: 'Happy Artist',
            title: 'New Song',
            link: 'https://www.deezer.com/track/9',
            artistId: 999),
        const DeezerTrack(
            artist: 'Discovery One',
            title: 'Shadi',
            link: 'https://www.deezer.com/track/1',
            artistId: 111,
            artistPictureUrl: 'https://e-cdns.dzcdn.net/one.jpg'),
        const DeezerTrack(
            artist: 'Discovery Two feat. Happy Artist',
            title: 'Jashn',
            link: 'https://www.deezer.com/track/2',
            artistId: 222),
        const DeezerTrack(
            artist: 'Discovery Three',
            title: 'Bahar',
            link: 'https://www.deezer.com/track/3',
            artistId: 333),
      ];
      final picks = app.moodArtistPicks(library, discoveries, 'happy');
      expect(picks.map((a) => a.name),
          ['Discovery One', 'Discovery Three']);
      expect(picks.first.pictureUrl,
          'https://e-cdns.dzcdn.net/one.jpg');
      expect(picks.first.link, 'https://www.deezer.com/artist/111');
    });

    test('seed artists fill to 5 and split collaborations', () {
      final seeds = app.moodSeedArtists(library, 'happy');
      expect(seeds.length, 5);
      expect(seeds.first, 'Happy Artist');
      final collab = [
        song('A & B', 'Jashn', genre: 'Pop', lyrics: 'شادی و خنده'),
        ...library.skip(2),
      ];
      final collabSeeds = app.moodSeedArtists(collab, 'happy');
      expect(collabSeeds.length, 5);
      expect(collabSeeds.take(2), ['A', 'B']);
    });
  });

  test('spotify search url', () {
    expect(spotifySearchUrl('Moein Delam Gerefteh'),
        'https://open.spotify.com/search/Moein%20Delam%20Gerefteh');
    expect(spotifySearchUrl('  Andy  '),
        'https://open.spotify.com/search/Andy');
  });

  testWidgets('mood page: no own songs, offline note',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: app.MoodPage(
          folders: const ['/music'],
          ensureStorage: () async => true,
          online: false,
          onlineToggleOn: false,
          sample: const [
            app.TasteSong(
                artist: 'Googoosh',
                title: 'Jashn',
                genre: 'Pop',
                lyrics: 'شادی و خنده',
                path: '/music/a.mp3',
                status: 'certain'),
            app.TasteSong(
                artist: 'Someone',
                title: 'Maybe Happy',
                genre: 'Pop',
                path: '/music/b.mp3',
                status: 'uncertain'),
            app.TasteSong(
                artist: 'Unknown Artist',
                title: 'Junk Happy',
                genre: 'Pop',
                path: '/music/c.mp3',
                status: 'certain'),
            app.TasteSong(
                artist: 'Mixer',
                title: 'Happy Mix',
                genre: 'Dance',
                path: '/music/d.mp3',
                status: 'mix-skip'),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('حال‌وهوا'), findsOneWidget);
    expect(find.text('آهنگ‌ها'), findsOneWidget);
    expect(find.text('خواننده‌ها'), findsOneWidget);
    expect(find.text('تازه‌سازی'), findsNWidgets(2));
    expect(find.text('Jashn'), findsNothing); // آهنگ خود کاربر نمی‌آید
    expect(find.text('Maybe Happy'), findsNothing);
    expect(find.text('Junk Happy'), findsNothing);
    expect(find.text('Happy Mix'), findsNothing);
    expect(find.text('جستجوی آنلاین خاموش است'), findsOneWidget);
    for (final label in ['همه', 'شاد', 'غمگین', 'عاشقانه', 'آرام', 'پرانرژی', 'تمرکز']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });
}
