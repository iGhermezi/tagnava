// تست واحد موتور Dart — بدون شبکه، بدون پکیج.
// اجرا: dart test/engine_test.dart  (یا dart run test/engine_test.dart)
import 'dart:io';

import '../lib/engine.dart';

int _failures = 0;
int _checks = 0;

void check(String name, bool condition, [Object? detail]) {
  _checks++;
  if (condition) {
    print('PASS: $name');
  } else {
    _failures++;
    print('FAIL: $name${detail != null ? '  -> $detail' : ''}');
  }
}

/// Searcher جعلی: هیچ گزینه‌ای برنمی‌گرداند (بدون شبکه).
class EmptySearcher extends Searcher {
  @override
  Future<List<Candidate>> itunesCandidates(String artist, String title) async =>
      [];

  @override
  Future<List<Candidate>> musicbrainzCandidates(
          String artist, String title) async =>
      [];
}

/// Searcher جعلی با گزینه‌های ثابت iTunes.
class FakeSearcher extends Searcher {
  final List<Candidate> itunesResult;
  FakeSearcher(this.itunesResult);

  @override
  Future<List<Candidate>> itunesCandidates(String artist, String title) async =>
      itunesResult;

  @override
  Future<List<Candidate>> musicbrainzCandidates(
          String artist, String title) async =>
      [];
}

Future<void> main() async {
  // --- داوری (آینه‌ی تست دسکتاپ) ---
  final cand =
      Candidate(artist: 'Ebi', title: 'Setarehaye Sorbi', duration: 305);
  var (tier, scores) = judge('Ebi', 'Setarehaye Sorbi', 304.8, cand);
  check('judge certain', tier == 'certain', tier);
  check('judge scores keys',
      scores.containsKey('title_sim') && scores.containsKey('dur_diff'),
      scores);
  (tier, _) = judge('Ebi', 'Setarehaye Sorbi', 200, cand);
  check('judge duration far -> none', tier == null, tier);
  (tier, _) = judge(
      'Ebi',
      'Setarehaye Sorbi',
      304.8,
      Candidate(
          artist: 'Ebi', title: 'Setarehaye Sorbi (Live)', duration: 305));
  check('judge Live version -> uncertain', tier == 'uncertain', tier);

  // --- شباهت ---
  check('sim identical == 1', sim('Tolou Kon', 'Tolou Kon') == 1.0);
  check('sim ee/i variant high', sim('Behesht', 'Bihesht') > 0.85,
      sim('Behesht', 'Bihesht'));
  check('sim gestalt sanity', sim('abcd', 'abce') > 0.7 && sim('abcd', 'abce') < 0.8,
      sim('abcd', 'abce'));
  check('sim empty == 0', sim('', 'Ebi') == 0.0);

  // --- تمیزکردن واترمارک ---
  check('cleanText artist watermark',
      cleanText('Ebi GahMusic.com', 'artist') == 'Ebi',
      cleanText('Ebi GahMusic.com', 'artist'));
  check('cleanText bracket watermark',
      cleanText('Tolou Kon [ Listen2Music.ir]') == 'Tolou Kon',
      cleanText('Tolou Kon [ Listen2Music.ir]'));
  check('cleanAlbum site -> empty', cleanAlbum('GahMusic.com') == '');
  check('cleanYear extracts', cleanYear('Released 1998-01-01') == '1998');
  check('cleanGenre site -> empty', cleanGenre('GahMusic') == '');

  // --- سرنخ: تگ اول، اسم فایل دوم ---
  final tagged = FileInfo(
      file: 'Other - Song.mp3', artist: 'Ebi', title: 'Tolou Kon');
  check('identity tag-first',
      identity(tagged.file, tagged) == ('Ebi', 'Tolou Kon'),
      identity(tagged.file, tagged));
  final untagged = FileInfo(file: 'Ebi - Tolou Kon.mp3');
  check('identity filename fallback',
      identity(untagged.file, untagged) == ('Ebi', 'Tolou Kon'),
      identity(untagged.file, untagged));
  check('parseFilename artist - title',
      parseFilename('Ebi - Tolou Kon.mp3') == ('Ebi', 'Tolou Kon'),
      parseFilename('Ebi - Tolou Kon.mp3'));
  check('parseFilename title only',
      parseFilename('Tolou Kon.flac') == ('', 'Tolou Kon'),
      parseFilename('Tolou Kon.flac'));

  // --- ریمیکس / میکس ---
  check('isMix remix filename',
      isMix('Remix Dor Dor.mp3', FileInfo(), 200));
  check('isMix longer than 15min', isMix('concert.mp3', FileInfo(), 20 * 60));
  check('isMix normal song false',
      !isMix('Ebi - Tolou Kon.mp3', FileInfo(), 240));

  // --- تغییر نام ---
  final renameRow = SongRow(
    file: 'song one.mp3',
    format: 'mp3',
    oldTitle: 'Old (Piano Version)',
    proposal: Candidate(artist: 'New Artist', title: 'New Title'),
  );
  check('planRename latin + version suffix',
      planRename(renameRow) == 'New Artist - New Title (Piano Version).mp3',
      planRename(renameRow));
  final persianRow = SongRow(
    file: 'song.mp3',
    format: 'mp3',
    proposal: Candidate(artist: 'ابی', title: 'طلوع کن'),
  );
  check('planRename non-latin -> null', planRename(persianRow) == null,
      planRename(persianRow));
  check('planRename no proposal -> null',
      planRename(SongRow(file: 'x.mp3', format: 'mp3')) == null);

  // --- matchRow: fallback تمیزکردن تگ فعلی ---
  final dirty = FileInfo(
    file: 'song.mp3',
    path: 'song.mp3',
    ext: 'mp3',
    format: 'mp3',
    duration: 240,
    artist: 'Ebi GahMusic.com',
    title: 'Tolou Kon',
    album: 'GahMusic.com',
  );
  final cleanedRow = await matchRow(dirty, EmptySearcher());
  check('matchRow cleaned fallback status', cleanedRow.status == 'cleaned',
      cleanedRow.status);
  check('matchRow cleaned via',
      cleanedRow.proposal?.via == 'تگ فعلی تمیز\u200Cشده',
      cleanedRow.proposal?.via);
  check('matchRow cleaned artist', cleanedRow.proposal?.artist == 'Ebi',
      cleanedRow.proposal?.artist);
  check('matchRow cleaned album empty', cleanedRow.proposal?.album == '',
      cleanedRow.proposal?.album);

  // --- matchRow: دو «قطعی» متفاوت -> تنزل به نامطمئن ---
  final info = FileInfo(
    file: 'Ebi - Setarehaye Sorbi.mp3',
    path: 'Ebi - Setarehaye Sorbi.mp3',
    ext: 'mp3',
    format: 'mp3',
    duration: 304.8,
    artist: 'Ebi',
    title: 'Setarehaye Sorbi',
  );
  final twoCertain = FakeSearcher([
    Candidate(
        artist: 'Ebi',
        title: 'Setarehaye Sorbi',
        duration: 305,
        via: 'iTunes'),
    Candidate(
        artist: 'Ebi Hamedi',
        title: 'Setarehaye Sorbi',
        duration: 305.5,
        via: 'iTunes'),
  ]);
  final demoted = await matchRow(info, twoCertain);
  check('matchRow two different certain -> uncertain',
      demoted.status == 'uncertain', demoted.status);
  check('matchRow demoted candidates all uncertain',
      demoted.candidates.every((c) => c.tier == 'uncertain'),
      demoted.candidates.map((c) => c.tier).toList());

  // --- matchRow: یک قطعی تنها ---
  final oneCertain = FakeSearcher([
    Candidate(
        artist: 'Ebi',
        title: 'Setarehaye Sorbi',
        album: 'Setarehaye Sorbi',
        year: '1998',
        genre: 'Pop',
        duration: 305,
        via: 'iTunes'),
  ]);
  final certainRow = await matchRow(info, oneCertain);
  check('matchRow single certain', certainRow.status == 'certain',
      certainRow.status);
  check('matchRow certain proposal via iTunes',
      certainRow.proposal?.via == 'iTunes', certainRow.proposal?.via);

  // --- matchRow: میکس دست‌نخورده ---
  final mixRow = await matchRow(
      FileInfo(
          file: 'Ebi Remix.mp3',
          path: 'Ebi Remix.mp3',
          format: 'mp3',
          duration: 240,
          artist: 'Ebi',
          title: 'Tolou Kon'),
      EmptySearcher());
  check('matchRow mix-skip', mixRow.status == 'mix-skip', mixRow.status);

  print('---');
  print('$_checks checks, $_failures failures');
  exitCode = _failures == 0 ? 0 : 1;
}
