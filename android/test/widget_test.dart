// TagNava smoke test: the app opens and shows its hero title.

import 'package:flutter_test/flutter_test.dart';

import 'package:tunetag/main.dart';
import 'package:tunetag/main.dart' as app;

void main() {
  testWidgets('App opens with hero title', (WidgetTester tester) async {
    await tester.pumpWidget(const TagNavaApp());
    await tester.pump();

    expect(find.text('تگ، کاور و متن آهنگ‌ها را مرتب کن'), findsOneWidget);
  });
  guardTests();
}

void guardTests() {
  test('multi-folder guard only allows selected folders', () {
    final folders = ['/storage/emulated/0/Music', '/storage/emulated/0/Telegram'];
    expect(app.isInSelectedFolders('/storage/emulated/0/Music/a.mp3', folders), isTrue);
    expect(app.isInSelectedFolders('/storage/emulated/0/Telegram/b.mp3', folders), isTrue);
    expect(app.isInSelectedFolders('/storage/emulated/0/Download/c.mp3', folders), isFalse);
    expect(app.isInSelectedFolders('/storage/emulated/0/Music/sub/d.mp3', folders), isFalse);
    expect(app.isRootFolder('/storage/emulated/0'), isTrue);
    expect(app.isRootFolder('/storage/emulated/0/Music'), isFalse);
  });

  test('taste stats from tags', () {
    final st = app.computeTaste(const [
      app.TasteSong(artist: 'Ebi', title: 'X', genre: 'Pop', year: '1995'),
      app.TasteSong(artist: 'Ebi', title: 'Y', genre: 'Pop, Ballad', year: '1998'),
      app.TasteSong(artist: 'هایده', title: 'ز', genre: 'سنتی', year: '1975'),
    ]);
    expect(st.total, 3);
    expect(st.artists.first.key, 'Ebi');
    expect(st.genres.first.key, 'Pop');
    expect(st.decades.first.key, '1990');
    expect(st.languages.first.key, 'انگلیسی/لاتین');
    expect(st.summary, contains('Ebi'));
  });
}
