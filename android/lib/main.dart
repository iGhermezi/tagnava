// TagNava — Copyright (C) 2026 Matin Zahedi
// Licensed under the GNU General Public License v3.0; see LICENSE.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine.dart';
import 'tags.dart';

/// پالت رنگ؛ تم تیره/روشن با تعویض همین یک نمونه عوض می‌شود.
class Pal {
  final Color bg, card, cream, muted, deep, gradientTop, border, borderStrong;
  final bool light;
  const Pal(
      {required this.bg,
      required this.card,
      required this.cream,
      required this.muted,
      required this.deep,
      required this.gradientTop,
      required this.border,
      required this.borderStrong,
      required this.light});
  // تیره: نزدیک‌مشکیِ شرابی (کارت‌های تیره‌ی اسپاتیفای) با هویت زرشکی/طلایی.
  static const dark = Pal(
      bg: Color(0xFF140B0F),
      card: Color(0xFF24141B),
      cream: Color(0xFFF7F0E8),
      muted: Color(0xFFD9BBAE),
      deep: Color(0xFF5E1220),
      gradientTop: Color(0xFF6B1626),
      border: Color(0x2EE6CFC4),
      borderStrong: Color(0x4DE6CFC4),
      light: false);
  static const lightPal = Pal(
      bg: Color(0xFFFAF3EA),
      card: Color(0xFFFFFFFF),
      cream: Color(0xFF2B1A1E),
      muted: Color(0xFF7A5C58),
      deep: Color(0xFFF6E3D8),
      gradientTop: Color(0xFFF3D9BE),
      border: Color(0x2E7A1F2B),
      borderStrong: Color(0x4D7A1F2B),
      light: true);

  /// کارت برجسته‌تر از کارت پایه (لایه‌ی دوم اسپاتیفای).
  Color get elevated =>
      light ? const Color(0xFFFFFBF5) : const Color(0xFF2E1A22);

  /// سطح نرم برای چیپ/ردیف انتخاب‌نشده.
  Color get soft => light ? const Color(0xFFF3E7D9) : const Color(0xFF33202A);

  /// طلایی خوانا روی پس‌زمینه‌ی هر تم (طلایی روشن روی کرم خوانا نیست).
  Color get accentText => light ? const Color(0xFF96560A) : kGold;

  /// گرادیان نارنجی→طلایی (امضای ساوندکلاد، با طلایی تگ‌نوا).
  LinearGradient get accentGradient => const LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: [kOrange, kGold],
      );

  /// گرادیان قهرمان: زرشکی عمیق تا نارنجی گرم.
  LinearGradient get heroGradient => LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: light
            ? const [Color(0xFFF0C9A8), Color(0xFFF7E3D8)]
            : const [Color(0xFF7A1F2B), Color(0xFF3A1019)],
      );
  List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: light ? 0.08 : 0.38),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];
}

Pal pal = Pal.dark;

// ایمیل پشتیبانی؛ برای عوض‌کردنش فقط همین خط را تغییر بده.
const SUPPORT_EMAIL =
    'tagnava@muse.ai'; // ایمیل میوس پشتیبانی؛ وقتی آماده شد اینجا بگذار
const CARD_NUMBER = '6219861992194471';
const CARD_DISPLAY = '6219 8619 9219 4471';
const CARD_NAME = 'متین زاهدی';
const kRepoUrl = 'https://github.com/iGhermezi/tagnava';
const kBg = Color(0xFF140B0F);
const kBurgundy = Color(0xFF7A1F2B);
const kGold = Color(0xFFE8B34B);
const kOrange = Color(0xFFFF7A1A); // نارنجی ساوندکلاد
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

/// شعاع‌های یکدست: کارت بزرگ، ردیف، چیپ قرصی.
const double kRadiusCard = 24;
const double kRadiusRow = 20;
const double kRadiusPill = 999;

/// تزئین کارت موسیقی: سطح تیره/روشن، گوشه‌ی گرد بزرگ، سایه‌ی نرم.
BoxDecoration musicCard(
    {Color? color,
    double radius = kRadiusCard,
    bool shadow = true,
    Color? borderColor}) {
  return BoxDecoration(
    color: color ?? pal.card,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor ?? pal.border),
    boxShadow: shadow ? pal.cardShadow : null,
  );
}

/// نوارهای اکولایزر با گرادیان نارنجی→طلایی؛ امضای موج ساوندکلاد.
/// فقط تزئینی است و برای صفحه‌خوان پنهان می‌شود.
class EqualizerBars extends StatelessWidget {
  final double height;
  final int bars;
  const EqualizerBars({super.key, this.height = 18, this.bars = 7});
  static const _levels = [0.45, 0.8, 0.55, 1.0, 0.65, 0.9, 0.5, 0.75, 0.4];
  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < bars; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Container(
                width: 4,
                height: height * _levels[i % _levels.length],
                decoration: BoxDecoration(
                  gradient: pal.accentGradient,
                  borderRadius: BorderRadius.circular(kRadiusPill),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// خط باریک گرادیانی شرابی→نارنجی→طلایی با لوزی طلایی وسط؛
/// جداکننده‌ی تزئینی کشو، جای اکولایزر تکراری. فقط تزئینی است.
class GradientRule extends StatelessWidget {
  final double width;
  const GradientRule({super.key, this.width = 120});
  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: 12,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            height: 2.8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusPill),
              gradient: LinearGradient(colors: [
                const Color(0xFF9C2438).withValues(alpha: 0),
                const Color(0xFF9C2438).withValues(alpha: 0.75),
                kOrange.withValues(alpha: 0.9),
                kGold.withValues(alpha: 0.75),
                kGold.withValues(alpha: 0),
              ], stops: const [
                0,
                0.18,
                0.5,
                0.82,
                1
              ]),
            ),
          ),
          Transform.rotate(
            angle: 0.7853981633974483, // ۴۵ درجه: مربع می‌شود لوزی
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: kGold,
                borderRadius: BorderRadius.circular(1.2),
                boxShadow: [
                  BoxShadow(
                      color: kGold.withValues(alpha: 0.45), blurRadius: 7),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// نشان امضای TagNava: تگ زرشکی با بند و موج صدای طلایی، دوبعدی و
/// متحرک؛ قهرمان حالت خالی. تاب و شناور آرام، رقص میله‌های موج،
/// برق طلایی عبوری و هاله‌ی تپنده — هم‌حرکت با نسخه‌ی ویندوز.
/// با خاموش بودن انیمیشن سیستم ثابت می‌ماند؛ فقط تزئینی است.
class TagEmblem extends StatefulWidget {
  final double size;
  const TagEmblem({super.key, this.size = 210});
  @override
  State<TagEmblem> createState() => _TagEmblemState();
}

class _TagEmblemState extends State<TagEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 8400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: reduced
            ? CustomPaint(painter: _TagEmblemPainter(1.05))
            : AnimatedBuilder(
                animation: _c,
                builder: (_, __) =>
                    CustomPaint(painter: _TagEmblemPainter(_c.value * 8.4)),
              ),
      ),
    );
  }
}

class _TagEmblemPainter extends CustomPainter {
  final double phase; // ثانیه‌ی انیمیشن، هم‌فرمول با ویندوز
  const _TagEmblemPainter(this.phase);

  Path _tagPath(double s) => Path()
    ..moveTo(-0.34 * s, 0)
    ..lineTo(-0.16 * s, -0.20 * s)
    ..lineTo(0.28 * s, -0.20 * s)
    ..quadraticBezierTo(0.34 * s, -0.20 * s, 0.34 * s, -0.14 * s)
    ..lineTo(0.34 * s, 0.14 * s)
    ..quadraticBezierTo(0.34 * s, 0.20 * s, 0.28 * s, 0.20 * s)
    ..lineTo(-0.16 * s, 0.20 * s)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final paint = Paint()..isAntiAlias = true;
    final sway =
        (13.0 + 3.0 * math.sin(2 * math.pi * phase / 4.2)) * math.pi / 180;
    final floatY = 0.012 * s * math.sin(2 * math.pi * phase / 2.8 + 1.0);
    // هاله‌ی طلایی تپنده پشت تگ
    final pulse = 0.5 + 0.5 * math.sin(2 * math.pi * phase / 2.1);
    paint.shader = RadialGradient(colors: [
      kGold.withValues(alpha: (26 + 22 * pulse) / 255),
      const Color(0xFF9C2438).withValues(alpha: (18 + 12 * pulse) / 255),
      const Color(0xFF9C2438).withValues(alpha: 0),
    ], stops: const [
      0,
      0.65,
      1
    ]).createShader(Rect.fromCircle(
        center: Offset(s / 2, s / 2 + floatY), radius: s * 0.48));
    canvas.drawCircle(Offset(s / 2, s / 2 + floatY), s * 0.48, paint);
    paint.shader = null;
    canvas.save();
    canvas.translate(s / 2, s / 2 + floatY);
    canvas.rotate(sway);
    final tag = _tagPath(s);
    // بند طلایی: حلقه‌ای از سوراخ تگ به بالا (پشت بدنه)
    final hole = Offset(-0.235 * s, 0);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.2, s * 0.013)
      ..strokeCap = StrokeCap.round
      ..color = kGold;
    final string = Path()
      ..moveTo(hole.dx - 0.01 * s, hole.dy - 0.03 * s)
      ..cubicTo(
          -0.38 * s, -0.16 * s, -0.34 * s, -0.40 * s, -0.20 * s, -0.40 * s)
      ..cubicTo(-0.07 * s, -0.40 * s, -0.10 * s, -0.16 * s, hole.dx + 0.025 * s,
          hole.dy - 0.025 * s);
    canvas.drawPath(string, paint);
    // سایه‌ی نرم زیر تگ
    paint
      ..style = PaintingStyle.fill
      ..color = Colors.black.withValues(alpha: 0.37)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.save();
    canvas.translate(0, 0.028 * s);
    canvas.drawPath(tag, paint);
    canvas.restore();
    paint.maskFilter = null;
    // بدنه‌ی زرشکی با لبه‌ی طلایی
    paint.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFA52A3A), Color(0xFF7A1226), Color(0xFF4D0A18)],
      stops: [0, 0.55, 1],
    ).createShader(Rect.fromLTRB(-0.34 * s, -0.20 * s, 0.34 * s, 0.20 * s));
    canvas.drawPath(tag, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, s * 0.012)
      ..color = kGold;
    canvas.drawPath(tag, paint);
    // برق طلایی عبوری، بریده‌شده داخل تگ
    canvas.save();
    canvas.clipPath(tag);
    final frac = ((phase + 0.6) / 4.2) % 1.0;
    final bandX = (-0.52 + 1.15 * frac) * s;
    paint
      ..style = PaintingStyle.fill
      ..shader = LinearGradient(colors: [
        const Color(0xFFF7EAD2).withValues(alpha: 0),
        const Color(0xFFF7EAD2).withValues(alpha: 0.25),
        const Color(0xFFF7EAD2).withValues(alpha: 0),
      ]).createShader(Rect.fromLTRB(bandX - 0.09 * s, 0, bandX + 0.09 * s, 1));
    final band = Path()
      ..moveTo(bandX - 0.02 * s, -0.24 * s)
      ..lineTo(bandX + 0.16 * s, -0.24 * s)
      ..lineTo(bandX + 0.02 * s, 0.24 * s)
      ..lineTo(bandX - 0.16 * s, 0.24 * s)
      ..close();
    canvas.drawPath(band, paint);
    canvas.restore();
    paint.shader = null;
    // سوراخ تگ با حلقه‌ی طلایی
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF2A060D);
    canvas.drawCircle(hole, 0.034 * s, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, s * 0.012)
      ..color = kGold;
    canvas.drawCircle(hole, 0.034 * s, paint);
    // موج صدای کرم/طلایی؛ میله‌ها با فاز خودشان می‌رقصند
    const baseH = [0.10, 0.17, 0.24, 0.15, 0.27, 0.19, 0.11];
    paint.style = PaintingStyle.fill;
    for (var i = 0; i < baseH.length; i++) {
      final level = 0.85 + 0.30 * (0.5 + 0.5 * math.sin(phase * 2.4 + i * 0.9));
      final barH = math.min(0.30, baseH[i] * level) * s;
      final barW = 0.026 * s;
      final x = (-0.075 + i * 0.055) * s;
      paint.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [kOrange, kGold, Color(0xFFF7EAD2)],
        stops: [0, 0.5, 1],
      ).createShader(Rect.fromLTRB(x, -barH / 2, x + 1, barH / 2));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, 0), width: barW, height: barH),
              Radius.circular(barW / 2)),
          paint);
    }
    paint.shader = null;
    // نت کوچک گوشه‌ی بالا-راست تگ (کشیده‌شده، نه فونت)
    paint.color = const Color(0xFFF7EAD2);
    final head = Offset(0.245 * s, -0.105 * s);
    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(-0.35);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset.zero, width: 0.042 * s, height: 0.028 * s),
        paint);
    canvas.restore();
    final stemX = head.dx + 0.018 * s;
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.8, s * 0.009)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(stemX, head.dy), Offset(stemX, head.dy - 0.075 * s), paint);
    final flag = Path()
      ..moveTo(stemX, head.dy - 0.075 * s)
      ..quadraticBezierTo(stemX + 0.045 * s, head.dy - 0.062 * s,
          stemX + 0.038 * s, head.dy - 0.018 * s)
      ..quadraticBezierTo(
          stemX + 0.024 * s, head.dy - 0.042 * s, stemX, head.dy - 0.038 * s)
      ..close();
    paint.style = PaintingStyle.fill;
    canvas.drawPath(flag, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TagEmblemPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

/// آیکن داخل دایره‌ی نرم طلایی؛ برای ردیف‌های کشو/تنظیمات/حال‌وهوا.
Widget iconBadge(IconData icon, {double size = 40, Color? color}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: kGold.withValues(alpha: pal.light ? 0.22 : 0.16),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, color: color ?? pal.accentText, size: size * 0.55),
  );
}

String faNum(Object n) => n
    .toString()
    .replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

Map<String, dynamic> candidateToJson(Candidate c) => {
      'artist': c.artist,
      'title': c.title,
      'album': c.album,
      'year': c.year,
      'genre': c.genre,
      'track': c.track,
      'artworkUrl': c.artworkUrl,
      'sourceUrl': c.sourceUrl,
      'via': c.via,
      'duration': c.duration,
      'tier': c.tier,
    };
Candidate candidateFromJson(Map<String, dynamic> j) => Candidate(
      artist: j['artist'] ?? '',
      title: j['title'] ?? '',
      album: j['album'] ?? '',
      year: j['year'] ?? '',
      genre: j['genre'] ?? '',
      track: j['track'] ?? '',
      artworkUrl: j['artworkUrl'] ?? '',
      sourceUrl: j['sourceUrl'] ?? '',
      via: j['via'] ?? '',
      duration: (j['duration'] ?? 0).toDouble(),
      tier: j['tier'] ?? '',
    );
Map<String, dynamic> rowToJson(SongRow r) => {
      'file': r.file,
      'path': r.path,
      'format': r.format,
      'duration': r.duration,
      'misnamed': r.misnamed,
      'selected': r.selected,
      'oldArtist': r.oldArtist,
      'oldTitle': r.oldTitle,
      'oldAlbum': r.oldAlbum,
      'status': r.status,
      'note': r.note,
      'proposal': r.proposal == null ? null : candidateToJson(r.proposal!),
      'candidates': r.candidates.map(candidateToJson).toList(),
    };
SongRow rowFromJson(Map<String, dynamic> j) => SongRow(
      file: j['file'] ?? '',
      path: j['path'] ?? '',
      format: j['format'] ?? '',
      duration: (j['duration'] ?? 0).toDouble(),
      misnamed: j['misnamed'] ?? false,
      selected: j['selected'] ?? false,
      oldArtist: j['oldArtist'] ?? '',
      oldTitle: j['oldTitle'] ?? '',
      oldAlbum: j['oldAlbum'] ?? '',
      status: j['status'] ?? 'unknown',
      note: j['note'] ?? '',
      proposal: j['proposal'] == null
          ? null
          : candidateFromJson(j['proposal'] as Map<String, dynamic>),
      candidates: ((j['candidates'] ?? []) as List)
          .map((e) => candidateFromJson(e as Map<String, dynamic>))
          .toList(),
    );

void main() => runApp(const TagNavaApp());

String _faDigits(String s) => s
    .replaceAllMapped(RegExp(r'[0-9]'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)])
    .replaceAll('.', '٫');

/// تم کامل برنامه (هر دو حالت تیره/روشن)؛ جدا شده تا پیش‌نمایش‌ها
/// دقیقاً با همان تم واقعی رندر شوند. `pal` باید قبلش ست شده باشد.
ThemeData tagNavaTheme(bool light) {
  return ThemeData(
    useMaterial3: true,
    brightness: light ? Brightness.light : Brightness.dark,
    scaffoldBackgroundColor: pal.bg,
    fontFamily: 'Vazirmatn',
    // تایپوگرافی مرتب (آیتونز) با تیترهای درشت (اسپاتیفای).
    textTheme: TextTheme(
      headlineMedium: TextStyle(
          color: pal.cream,
          fontWeight: FontWeight.w800,
          fontSize: 28,
          height: 1.3),
      titleLarge: TextStyle(
          color: pal.cream, fontWeight: FontWeight.w800, fontSize: 22),
      titleMedium: TextStyle(
          color: pal.cream, fontWeight: FontWeight.w700, fontSize: 16),
      bodyMedium: TextStyle(color: pal.cream, fontSize: 14, height: 1.6),
      bodySmall: TextStyle(color: pal.muted, fontSize: 12, height: 1.5),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: pal.bg,
      foregroundColor: pal.cream,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontFamily: 'Vazirmatn',
          color: pal.cream,
          fontWeight: FontWeight.w800,
          fontSize: 22),
    ),
    cardTheme: CardThemeData(
      color: pal.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusCard),
          side: BorderSide(color: pal.border)),
    ),
    // ردیف‌های تمیز آیتونز: گوشه‌ی گرد، عنوان نیمه‌درشت.
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusRow)),
      titleTextStyle: TextStyle(
          fontFamily: 'Vazirmatn',
          color: pal.cream,
          fontWeight: FontWeight.w600,
          fontSize: 15),
      subtitleTextStyle: TextStyle(
          fontFamily: 'Vazirmatn', color: pal.muted, fontSize: 12, height: 1.5),
    ),
    // چیپ‌های قرصی اسپاتیفای.
    chipTheme: ChipThemeData(
      backgroundColor: pal.soft,
      selectedColor: kGold,
      side: BorderSide(color: pal.border),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusPill)),
      labelStyle: TextStyle(
          fontFamily: 'Vazirmatn',
          color: pal.cream,
          fontWeight: FontWeight.w700),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: pal.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(
          fontFamily: 'Vazirmatn',
          color: pal.cream,
          fontWeight: FontWeight.w800,
          fontSize: 20),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: pal.elevated,
      contentTextStyle: TextStyle(
          fontFamily: 'Vazirmatn',
          color: pal.cream,
          fontWeight: FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusPill)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected)
              ? const Color(0xFF2A1A05)
              : pal.muted),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? kGold : pal.soft),
      trackOutlineColor: WidgetStatePropertyAll(pal.borderStrong),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: kOrange,
      linearTrackColor: pal.soft,
      circularTrackColor: pal.soft,
    ),
    dividerTheme: DividerThemeData(color: pal.border, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kGold,
        foregroundColor: const Color(0xFF2A1A05),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusPill)),
        textStyle: const TextStyle(
            fontFamily: 'Vazirmatn', fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: pal.cream,
        side: BorderSide(color: pal.borderStrong),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusPill)),
        textStyle: const TextStyle(
            fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: pal.accentText,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusPill)),
        textStyle: const TextStyle(
            fontFamily: 'Vazirmatn', fontWeight: FontWeight.w700),
      ),
    ),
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
  );
}

class TagNavaApp extends StatefulWidget {
  const TagNavaApp({super.key});
  @override
  State<TagNavaApp> createState() => _TagNavaAppState();
}

class _TagNavaAppState extends State<TagNavaApp> {
  bool light = false;

  File get _themeFile => File('${Directory.systemTemp.path}/tagnava_theme.txt');

  @override
  void initState() {
    super.initState();
    _themeFile.readAsString().then((v) {
      if (mounted && v.trim() == 'light') setState(() => light = true);
    }).catchError((_) {});
  }

  void _setLight(bool v) {
    setState(() => light = v);
    _themeFile
        .writeAsString(v ? 'light' : 'dark')
        .catchError((_) => _themeFile);
  }

  @override
  Widget build(BuildContext context) {
    pal = light ? Pal.lightPal : Pal.dark;
    return MaterialApp(
      title: 'TagNava',
      debugShowCheckedModeBanner: false,
      theme: tagNavaTheme(light),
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
  // برای صفحه‌ی حال‌وهوا: مسیر فایل (پخش)، متن آهنگ (امتیاز) و کاور.
  final String path, lyrics;
  final List<int>? coverBytes;
  // وضعیت شناسایی (certain/cleaned/done/uncertain/unknown/mix-skip)؛
  // تحلیل حال‌وهوا فقط سه‌تای اول را می‌گیرد.
  final String status;
  const TasteSong(
      {this.artist = '',
      this.title = '',
      this.genre = '',
      this.year = '',
      this.path = '',
      this.lyrics = '',
      this.coverBytes,
      this.status = ''});
}

class TasteStats {
  final int total;
  final List<MapEntry<String, int>> artists, genres, decades, languages;
  const TasteStats(
      this.total, this.artists, this.genres, this.decades, this.languages);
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
          .take(n)
          .toList();
  String decade(String year) {
    final y =
        int.tryParse(RegExp(r'(19|20)\d\d').firstMatch(year)?.group(0) ?? '');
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
          style: TextStyle(
              fontFamily: 'Vazirmatn',
              color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: Text(
          'برای خواندن و درست‌کردن تگ آهنگ‌ها به دسترسی فایل‌ها نیاز داریم. فقط پوشه‌هایی که خودت انتخاب می‌کنی دست می‌خورند.\n\nبرای اسکن دقیق، همه‌ی پوشه‌های آهنگت را انتخاب کن تا تکراری‌ها و ناقص‌ها درست پیدا شوند.',
          style: TextStyle(
              fontFamily: 'Vazirmatn', color: pal.muted, height: 1.7)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('بعداً')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kGold),
            onPressed: () => Navigator.pop(context, true),
            child: Text('ادامه',
                style: TextStyle(
                    color: Color(0xFF2A1A05), fontWeight: FontWeight.w700))),
      ],
    );
  }
}

/// قوانین؛ متن کامل داخل «مشاهده قوانین».
const String kRulesText =
    'برای پیدا کردن تگ درست، اسم خواننده و اسم آهنگ به iTunes و MusicBrainz و Cover Art Archive و LRCLIB فرستاده می‌شود. مثل هر درخواست اینترنتی، آدرس IP دستگاهت را هم می‌بینند.\n\n'
    'برای پیشنهادهای حال‌وهوا، اسم خواننده‌های محبوبت و اسم آهنگ‌ها ممکن است به Deezer فرستاده شود تا آهنگ‌های تازه پیشنهاد شود.\n\n'
    'حساب کاربری و آمار و ردیاب نداریم و فایل آهنگت جایی فرستاده نمی‌شود.\n\n'
    'جستجوی آنلاین را هر وقت خواستی از تنظیمات خاموش کن؛ آن‌وقت هیچ درخواستی بیرون نمی‌رود.';

class RulesTextDialog extends StatelessWidget {
  const RulesTextDialog({super.key});
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: pal.card,
      title: Text('قوانین',
          style: TextStyle(
              fontFamily: 'Vazirmatn',
              color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: SingleChildScrollView(
        child: Text(kRulesText,
            style: TextStyle(
                fontFamily: 'Vazirmatn', color: pal.muted, height: 1.7)),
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
          style: TextStyle(
              fontFamily: 'Vazirmatn',
              color: pal.cream,
              fontWeight: FontWeight.w800)),
      content: Text('برای ادامه، قوانین را بپذیر.',
          style: TextStyle(
              fontFamily: 'Vazirmatn', color: pal.muted, height: 1.7)),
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
            child: Text('انصراف', style: TextStyle(fontFamily: 'Vazirmatn'))),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kGold),
            onPressed: () => Navigator.pop(context, true),
            child: Text('قوانین را می‌پذیرم',
                style: TextStyle(
                    fontFamily: 'Vazirmatn',
                    color: Color(0xFF2A1A05),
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
  const HomePage(
      {super.key,
      this.light = false,
      this.onLightChanged = _noop,
      this.initialFolders = const []});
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
  final Map<String, String> embeddedLyrics = {};
  String scanStatus = '';
  double scanProgress = 0;
  double _menuTurns = 0;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String appVersion = '—';
  bool onlineSearch = true;
  // داده‌ی اصلاح‌شده‌ی کتابخانه یک بار ساخته و بین اسکن/سلیقه/حال‌وهوا
  // مشترک است؛ صفحه‌ی حال‌وهوا کتابخانه را دوباره اسکن نمی‌کند.
  List<TasteSong>? _correctedCache;
  String _correctedKey = '';
  bool _correctedOnline = false;
  String _rowsKey = '';
  bool _rowsOnline = false;
  bool _disclosureAccepted = false;
  File get _prefsFile =>
      File('${Directory.systemTemp.path}/tagnava_prefs.json');
  Future<void> _loadPrefs() async {
    try {
      final m =
          jsonDecode(await _prefsFile.readAsString()) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        onlineSearch = m['onlineSearch'] != false;
        _disclosureAccepted = m['disclosureAccepted'] == true;
      });
    } catch (_) {}
  }

  void _savePrefs() {
    _prefsFile
        .writeAsString(jsonEncode({
          'onlineSearch': onlineSearch,
          'disclosureAccepted': _disclosureAccepted,
        }))
        .catchError((_) => _prefsFile);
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
    final title =
        r.proposal?.title.isNotEmpty == true ? r.proposal!.title : r.clueTitle;
    return '${norm(artist)}|${norm(title)}';
  }

  Set<String> _versionSet(SongRow r) {
    final t = r.proposal?.title ?? r.clueTitle;
    return versionRe
        .allMatches(t)
        .map((m) => m.group(1)!.toLowerCase())
        .toSet();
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
      if (r.status != 'certain' && r.status != 'cleaned' && r.status != 'done')
        continue;
      final key = _dupKey(r);
      if (key != '|') groups.putIfAbsent(key, () => []).add(r);
    }
    final clusters = <List<SongRow>>[];
    for (final g in groups.values) {
      if (g.length < 2) continue;
      final used = <SongRow>{};
      for (final r in g) {
        if (used.contains(r)) continue;
        final cluster = g
            .where((o) =>
                _versionSet(o).toString() == _versionSet(r).toString() &&
                (o.duration - r.duration).abs() <= 2)
            .toList();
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
      _lastOnlineCheck =
          null; // دوباره چک کن؛ اگر هنوز قطع بود دیالوگ تکرار می‌شود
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
              style: TextStyle(fontFamily: 'Vazirmatn', color: pal.muted)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('شروع از اول')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () => Navigator.pop(ctx, true),
                child:
                    Text('ادامه', style: TextStyle(color: Color(0xFF2A1A05)))),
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
    if (folders.isEmpty ||
        folders.any(isRootFolder) ||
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
        artist: a,
        title: t,
        album: al,
        artworkUrl: art,
        via: 'iTunes',
        duration: 300);
    rows = [
      SongRow(
          file: '01 - Setarehaye Sorbi.mp3',
          path: '/x/1.mp3',
          format: 'mp3',
          duration: 305,
          status: 'certain',
          selected: true,
          oldArtist: 'Ebi GahMusic.com',
          oldTitle: 'Setarehaye Sorbi',
          proposal: c('Ebi', 'Setarehaye Sorbi', 'Setarehaye Sorbi', '')),
      SongRow(
          file: '07 Shekveh.mp3',
          path: '/x/2.mp3',
          format: 'mp3',
          duration: 280,
          status: 'uncertain',
          oldArtist: 'Leila Forouhar',
          oldTitle: 'Shekveh',
          candidates: [
            c('Leila Forouhar', 'Shekveh', 'Shance', ''),
            c('Leila Forouhar', 'Shekveh (Live)', 'Live', ''),
          ]),
      SongRow(
          file: 'Shohreh - [ Listen2Music.ir].mp3',
          path: '/x/3.mp3',
          format: 'mp3',
          duration: 260,
          status: 'cleaned',
          oldArtist: 'Shohreh [ Listen2Music.ir]',
          oldTitle: 'Kalaghe Dom Siyah',
          proposal: Candidate(
              artist: 'Shohreh',
              title: 'Kalaghe Dom Siyah',
              album: 'Panjereha',
              via: 'تگ فعلی تمیز‌شده')),
      SongRow(
          file: 'lori.editt.mp3',
          path: '/x/4.mp3',
          format: 'mp3',
          duration: 200,
          status: 'unknown'),
      SongRow(
          file: 'Radio-Alizo-Siavash-Ghomayshi Mix.mp3',
          path: '/x/5.mp3',
          format: 'mp3',
          duration: 900,
          status: 'mix-skip',
          oldArtist: 'Radio Alizo',
          oldTitle: 'Siavash Ghomayshi Mix'),
      SongRow(
          file: 'Hayedeh - Dashtestani.mp3',
          path: '/x/6.mp3',
          format: 'm4a',
          duration: 320,
          status: 'certain',
          selected: true,
          misnamed: true,
          oldArtist: 'Hayedeh',
          oldTitle: 'Dashtestani',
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
      appliedCount = 3;
      coverCount = 2;
      lyricsCount = 2;
      applyFinished = true;
      _correctedCache = null;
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
      await _channel.invokeMethod('startService', {'title': title, 'text': ''});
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
              Text('کپی شد', style: TextStyle(color: kCertain, fontSize: 13)),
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
                  ScaffoldMessenger.of(ctx)
                      .showSnackBar(const SnackBar(content: Text('کپی شد')));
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
            title: Text('حمایت از سازنده', style: TextStyle(color: pal.cream)),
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

  Future<void> _openPrivacy() => _openUrl('$kRepoUrl/blob/main/PRIVACY.md');

  Future<void> _shareApp() async {
    try {
      await _channel.invokeMethod('shareText', {
        'text':
            'TagNava — تگ، کاور و متن آهنگ‌ها را مرتب کن\n$kRepoUrl/releases',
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
        body =
            'نسخه‌ی ${_faDigits(tag.replaceFirst(RegExp(r"^v"), ""))} منتشر شده.';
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
      await _channel.invokeMethod(
          'stopService', {'doneTitle': doneTitle, 'doneText': doneText});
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
      setState(() => message =
          'پوشه‌ی اصلی گوشی را نمی‌شود اسکن کرد؛ پوشه‌ی آهنگ‌ها را انتخاب کن');
      return;
    }
    final donePaths = resume ? rows.map((r) => r.path).toSet() : <String>{};
    _rowsKey = folders.join('|');
    _rowsOnline = onlineSearch;
    _correctedCache = null;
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
          ...Directory(dirPath).listSync().whereType<File>().where((f) => [
                '.mp3',
                '.m4a',
                '.flac'
              ].contains(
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
            _serviceUpdate(
                'در حال اسکن و شناسایی',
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
          if (tag.lyrics != null) embeddedLyrics[f.path] = tag.lyrics!;
        } catch (e) {
          error = '$e';
        }
        final info = FileInfo(
          file: name,
          path: f.path,
          ext: ext,
          format: format,
          duration: tag.duration,
          artist: tag.artist,
          title: tag.title,
          album: tag.album,
          year: tag.year,
          genre: tag.genre,
          track: tag.track,
          hasCover: tag.hasCover,
          hasLyrics: tag.hasLyrics,
          misnamed: format != ext,
          error: error,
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
      setState(
          () => message = 'بعضی آهنگ‌ها مال این پوشه نیستند؛ از اول اسکن کن');
      return;
    }
    queue = rows.where((r) => r.selected && r.proposal != null).toList();
    if (queue.isEmpty && !(deleteDuplicates && duplicatePaths.isNotEmpty))
      return;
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
            'artist': tag.artist,
            'title': tag.title,
            'album': tag.album,
            'year': tag.year,
            'genre': tag.genre,
            'track': tag.track,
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
          row.path,
          row.format,
          {
            'artist': meta.artist,
            'title': meta.title,
            'album': meta.album,
            'year': meta.year,
            'genre': meta.genre,
            'track': meta.track,
          },
          cover: cover,
          lyrics: lyrics,
          clearMissing: cleaned,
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
      for (final path
          in duplicatePaths.where((p) => isInSelectedFolders(p, folders))) {
        final file = File(path);
        try {
          if (!await file.exists()) continue;
          setState(() {
            currentStage = 'حذف تکراری‌ها';
          });
          _serviceUpdate('در حال اعمال تغییرات', 'حذف تکراری‌ها', 100);
          final dupDir = Directory(
              '${File(path).parent.path}/_musicfixer_backup/duplicates');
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
      _correctedCache = null;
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
            path,
            format,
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
      setState(
          () => message = 'بعضی آهنگ‌ها مال این پوشه نیستند؛ از اول اسکن کن');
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
                onPressed: () => Navigator.pop(ctx, false), child: Text('نه')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kGold),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('بله', style: TextStyle(color: Color(0xFF2A1A05)))),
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
            center: const Alignment(0.9, -0.9),
            radius: 1.7,
            colors: [pal.gradientTop, pal.bg],
            stops: const [0, 0.75],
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
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 10),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: pal.cardShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset('assets/icon.png', width: 46, height: 46),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text('تگ، کاور و متن آهنگ‌ها را مرتب کن',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: pal.cream)),
          ),
          const EqualizerBars(height: 16, bars: 5),
          SizedBox(width: 6),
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

  /// داده‌ی اصلاح‌شده، بدون اسکن دوباره: اول کش، بعد نتیجه‌ی اسکن
  /// موجود، و فقط اگر هیچ‌کدام نبود loadTasteSongs (با کش جست‌وجوی
  /// موجود). نتیجه کش می‌شود تا بازکردن بعدی فوری باشد.
  Future<List<TasteSong>> _correctedSongs(bool online,
      {void Function(int done, int total)? onProgress}) async {
    final key = folders.join('|');
    final cached = _correctedCache;
    if (cached != null &&
        _correctedKey == key &&
        (_correctedOnline || !online)) {
      return cached;
    }
    List<TasteSong> songs;
    var usedOnline = online;
    if (rows.isNotEmpty && _rowsKey == key && (_rowsOnline || !online)) {
      usedOnline = _rowsOnline;
      songs = [
        for (final r in rows)
          if (r.proposal != null &&
              (r.status == 'certain' ||
                  r.status == 'cleaned' ||
                  r.status == 'done'))
            TasteSong(
                artist: r.proposal!.artist,
                title: r.proposal!.title,
                genre: r.proposal!.genre,
                year: r.proposal!.year,
                path: r.path,
                lyrics: embeddedLyrics[r.path] ?? '',
                coverBytes: embeddedCovers[r.path],
                status: r.status)
          else
            TasteSong(
                artist: r.clueArtist.isNotEmpty ? r.clueArtist : r.oldArtist,
                title: r.clueTitle.isNotEmpty ? r.clueTitle : r.oldTitle,
                path: r.path,
                lyrics: embeddedLyrics[r.path] ?? '',
                coverBytes: embeddedCovers[r.path],
                status: r.status),
      ];
    } else {
      if (folders.isEmpty || !await _ensureStorage()) return [];
      final searcher = Searcher(
          cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
          online: online);
      songs = await loadTasteSongs(folders,
          searcher: searcher, onProgress: onProgress);
    }
    _correctedCache = songs;
    _correctedKey = key;
    _correctedOnline = usedOnline;
    return songs;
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
              online: online,
              loader: (onProgress) =>
                  _correctedSongs(online, onProgress: onProgress)),
        ),
      ),
    );
  }

  Future<void> _openMood() async {
    // سوییچ آنلاین و قوانین رعایت می‌شود؛ خاموش/نپذیرفتن یعنی فقط محلی.
    final consent = onlineSearch && await _ensureOnlineConsent();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: MoodPage(
              folders: List.of(folders),
              ensureStorage: _ensureStorage,
              online: consent,
              onlineToggleOn: onlineSearch,
              loader: (onProgress) =>
                  _correctedSongs(consent, onProgress: onProgress)),
        ),
      ),
    );
  }

  void _openDrawer() {
    setState(() => _menuTurns += 0.5);
    _scaffoldKey.currentState?.openEndDrawer();
  }

  Widget _drawerRow(IconData icon, String label, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            leading: iconBadge(icon),
            title: Text(label,
                style: TextStyle(
                    color: pal.cream,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            onTap: onTap,
          )),
    );
  }

  Widget _settingsDrawer() {
    return Drawer(
      backgroundColor: pal.bg,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadiusDirectional.horizontal(start: Radius.circular(28)),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              pal.gradientTop.withValues(alpha: pal.light ? 0.55 : 0.8),
              pal.bg
            ],
            stops: const [0, 0.45],
          ),
        ),
        child: SafeArea(
          child: Material(
              type: MaterialType.transparency,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const SizedBox(height: 24),
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: pal.cardShadow,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(32),
                        child: Image.asset('assets/icon.png',
                            width: 104, height: 104),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Center(child: GradientRule()),
                  const SizedBox(height: 18),
                  _drawerRow(Icons.favorite, 'سلیقه‌ی من', () {
                    Navigator.pop(context);
                    _openTaste();
                  }),
                  _drawerRow(Icons.mood, 'حال‌وهوا', () {
                    Navigator.pop(context);
                    _openMood();
                  }),
                  _drawerRow(
                      Icons.restore,
                      'بازگردانی از بکاپ',
                      folders.isEmpty
                          ? null
                          : () {
                              Navigator.pop(context);
                              restore();
                            }),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          secondary: iconBadge(widget.light
                              ? Icons.light_mode
                              : Icons.dark_mode),
                          title: Text('تم روشن',
                              style: TextStyle(
                                  color: pal.cream,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600)),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                          value: widget.light,
                          onChanged: widget.onLightChanged,
                        )),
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
                  _drawerRow(Icons.shield_outlined, 'حریم خصوصی', () {
                    Navigator.pop(context);
                    _openPrivacy();
                  }),
                  _drawerRow(Icons.volunteer_activism, 'حمایت از سازنده', () {
                    Navigator.pop(context);
                    _openDonate();
                  }),
                  _drawerRow(Icons.code, 'GitHub', () {
                    Navigator.pop(context);
                    _openGitHub();
                  }),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          leading: iconBadge(Icons.info_outline),
                          title: Text('نسخه ${_faDigits(appVersion)}',
                              style: TextStyle(
                                  color: pal.cream,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600)),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                        )),
                  ),
                  const SizedBox(height: 16),
                ],
              )),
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
    // دکمه‌ی اصلی: قرص گرادیان نارنجی→طلایی (اسپاتیفای + ساوندکلاد).
    return Container(
      decoration: BoxDecoration(
        gradient: onTap == null ? null : pal.accentGradient,
        color: onTap == null ? pal.soft : null,
        borderRadius: BorderRadius.circular(kRadiusPill),
        boxShadow: onTap == null ? null : pal.cardShadow,
      ),
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: const Color(0xFF2A1A05),
          disabledForegroundColor: pal.muted,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kRadiusPill)),
          textStyle: const TextStyle(
              fontFamily: 'Vazirmatn',
              fontSize: 16,
              fontWeight: FontWeight.w800),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _ghostButton(String label, VoidCallback? onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: pal.cream,
        backgroundColor: pal.card.withValues(alpha: 0.65),
        side: BorderSide(color: pal.borderStrong),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusPill)),
        textStyle: const TextStyle(
            fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }

  Widget _emptyView() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // نشان امضای برنامه: تگ طلایی متحرک.
              const TagEmblem(),
              SizedBox(height: 26),
              Text('هنوز اسکنی انجام نشده',
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: pal.cream)),
              SizedBox(height: 8),
              Text('پوشه‌ی آهنگ‌ها را انتخاب کن تا شروع کنیم',
                  style: TextStyle(fontSize: 15, color: pal.muted)),
              SizedBox(height: 26),
              for (final f in folders)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 6, 6),
                  decoration:
                      musicCard(color: pal.elevated, radius: kRadiusPill),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.folder, color: pal.accentText, size: 18),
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
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  _ghostButton(folders.isEmpty ? 'انتخاب پوشه' : 'افزودن پوشه',
                      pickFolder),
                  _goldButton('اسکن و شناسایی', folders.isEmpty ? null : scan),
                ],
              ),
              if (message != null) ...[
                SizedBox(height: 18),
                Text(message!, style: TextStyle(color: kUnknown)),
              ],
            ],
          ),
        ),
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
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                  color: pal.accentText)),
          SizedBox(height: 10),
          const EqualizerBars(height: 24, bars: 11),
          SizedBox(height: 18),
          LinearProgressIndicator(
            value: scanProgress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(kRadiusPill),
            backgroundColor: pal.soft,
            valueColor: const AlwaysStoppedAnimation(kOrange),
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
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: musicCard(radius: kRadiusRow, shadow: false),
                  child: Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        dense: true,
                        leading: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                              color: statusColor[r.status],
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color:
                                      statusColor[r.status]!.withOpacity(0.4),
                                  width: 3)),
                        ),
                        title: Text(r.file,
                            textDirection: TextDirection.ltr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: pal.cream,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                        subtitle: Text(statusLabel[r.status] ?? r.status,
                            style: TextStyle(color: pal.muted, fontSize: 12)),
                      )),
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
        borderRadius: BorderRadius.circular(kRadiusPill),
      ),
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: pal.muted.withOpacity(0.2),
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        SizedBox(width: 12),
        Expanded(
            child: Column(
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
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 6, 4),
      decoration: musicCard(color: pal.elevated, radius: kRadiusPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
                color: statusColor[status], shape: BoxShape.circle),
          ),
          SizedBox(width: 7),
          Text('${statusLabel[status]} ${faNum(sel)}/${faNum(total)}',
              style: TextStyle(
                  fontSize: 13, color: pal.cream, fontWeight: FontWeight.w700)),
          if (applicable)
            SizedBox(
              width: 34,
              height: 34,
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
    final visible = rows.where((r) => !appliedPaths.contains(r.path)).toList();
    final selected = rows.where((r) => r.selected).length;
    final official =
        rows.where((r) => r.selected && r.status != 'cleaned').length;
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ghostButton('انتخاب پوشه', pickFolder),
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
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in [
                'certain',
                'uncertain',
                'cleaned',
                'done',
                'unknown',
                'mix-skip'
              ])
                if (_count(s) > 0) _categoryChip(s),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
          decoration: musicCard(radius: kRadiusRow, shadow: false),
          child: Row(
            children: [
              Text('حذف تکراری‌ها',
                  style: TextStyle(
                      color: pal.cream,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
              if (deleteDuplicates && duplicatePaths.isNotEmpty)
                Text('  ${faNum(duplicatePaths.length)} تکراری',
                    style: TextStyle(color: kUnknown, fontSize: 13)),
              const Spacer(),
              Switch(
                value: deleteDuplicates,
                onChanged: (v) => setState(() {
                  deleteDuplicates = v;
                  if (v) _detectDuplicates();
                }),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: pal.heroGradient,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: kGold.withValues(alpha: 0.35)),
            boxShadow: pal.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('خلاصه‌ی تغییرات',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: pal.cream)),
                  SizedBox(width: 10),
                  const EqualizerBars(height: 16, bars: 5),
                  const Spacer(),
                  Text('${faNum(selected)} آهنگ انتخاب شده',
                      style: TextStyle(
                          color: pal.accentText,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                      child: _summaryItem(
                          'تگ رسمی + کاور + متن', official, kCertain)),
                  Expanded(
                      child: _summaryItem(
                          'فقط تمیزکردن واترمارک', cleaned, kCleaned)),
                  Expanded(
                      child:
                          _summaryItem('دست‌نخورده می‌ماند', untouched, kMix)),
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
            itemBuilder: (_, i) =>
                Entrance(index: i, child: _rowTile(visible[i])),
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
                  color: color, fontSize: 24, fontWeight: FontWeight.w800)),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(color: pal.muted, fontSize: 11)),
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
        width: size,
        height: size,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : _letterTile(row, size),
        errorBuilder: (_, __, ___) => _letterTile(row, size),
      );
    } else if (embedded != null) {
      child = Image.memory(Uint8List.fromList(embedded),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _letterTile(row, size));
    } else {
      child = _letterTile(row, size);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(14), child: child);
  }

  Widget _letterTile(SongRow row, double size) {
    final name = row.proposal?.artist.isNotEmpty == true
        ? row.proposal!.artist
        : row.file;
    final letter = name.isEmpty ? '♪' : name[0].toUpperCase();
    final hue = (name.hashCode.abs() % 360).toDouble();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            HSLColor.fromAHSL(1, hue, 0.5, 0.42).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, 0.55, 0.24).toColor(),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(letter,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.45,
              fontWeight: FontWeight.w800)),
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
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: 6),
          Text(statusLabel[status]!,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w700)),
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: musicCard(color: pal.elevated),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _coverTile(row, 64),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.file,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: pal.cream,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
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
                              border:
                                  Border.all(color: kUnknown.withOpacity(0.65)),
                            ),
                            child: Text('تکراری — حذف می‌شود',
                                style:
                                    TextStyle(color: kUnknown, fontSize: 12)),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pal.muted, fontSize: 12)),
          SizedBox(height: 3),
          Text('پیشنهاد: $proposalText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: pal.cream, fontSize: 14, fontWeight: FontWeight.w600)),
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
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: musicCard(color: pal.elevated, radius: 28),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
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
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: musicCard(color: pal.elevated, radius: 28),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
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
                    fontSize: 56,
                    fontWeight: FontWeight.w800,
                    color: pal.accentText)),
            SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('در حال اعمال تغییرات',
                    style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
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
          minHeight: 10,
          borderRadius: BorderRadius.circular(kRadiusPill),
          backgroundColor: pal.soft,
          valueColor: const AlwaysStoppedAnimation(kOrange),
        ),
        SizedBox(height: 14),
        const EqualizerBars(height: 20, bars: 9),
        if (current != null) ...[
          SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: pal.heroGradient,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: kGold.withValues(alpha: 0.5)),
              boxShadow: pal.cardShadow,
            ),
            child: Row(
              children: [
                _coverTile(current!, 72),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${current!.proposal?.artist} — ${current!.proposal?.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: pal.cream,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                      Text(current!.file,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.muted, fontSize: 12)),
                      SizedBox(height: 6),
                      Text('الان: $currentStage…',
                          style: TextStyle(
                              color: pal.accentText,
                              fontWeight: FontWeight.w700)),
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: musicCard(
        color: isCurrent ? pal.deep : pal.card,
        radius: kRadiusRow,
        shadow: isCurrent,
        borderColor: isCurrent ? kGold.withValues(alpha: 0.6) : pal.border,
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
          _coverTile(row, 44),
          SizedBox(width: 10),
          Expanded(
            child: Text('${row.proposal?.artist} — ${row.proposal?.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: done || isCurrent ? pal.cream : pal.muted)),
          ),
          Text(
            done
                ? (applyNotes[row.path] ?? '')
                : isCurrent
                    ? 'در حال انجام…'
                    : 'در صف',
            style: TextStyle(color: done ? kCertain : pal.muted, fontSize: 12),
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
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              gradient: pal.heroGradient,
              shape: BoxShape.circle,
              border: Border.all(color: kGold.withValues(alpha: 0.4)),
              boxShadow: pal.cardShadow,
            ),
            child: Icon(hasErrors ? Icons.warning_amber : Icons.check_circle,
                size: 72, color: hasErrors ? kUncertain : kCertain),
          ),
          SizedBox(height: 16),
          const EqualizerBars(height: 20, bars: 9),
          SizedBox(height: 18),
          Text(hasErrors ? 'تغییرات با چند خطا تمام شد' : 'تغییرات تمام شد',
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w800, color: pal.cream)),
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
            spacing: 10,
            runSpacing: 10,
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
      opacity: Tween(begin: 0.35, end: 0.9)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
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

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(children: [
          Text(t,
              style: TextStyle(
                  color: pal.accentText,
                  fontWeight: FontWeight.w800,
                  fontSize: 16)),
          SizedBox(width: 10),
          const EqualizerBars(height: 14, bars: 5),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    // فقط بازگردانی از بکاپ و جستجوی آنلاین؛ بقیه در سایدبار هستند.
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.cream,
        title: const Text('تنظیمات',
            style: TextStyle(
                fontFamily: 'Vazirmatn',
                fontWeight: FontWeight.w800,
                fontSize: 22)),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 16),
            child: Center(child: EqualizerBars(height: 16, bars: 5)),
          ),
        ],
      ),
      body: SafeArea(
        child: Material(
            type: MaterialType.transparency,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                _section('ایمنی'),
                Container(
                  decoration: musicCard(color: pal.elevated),
                  child: Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        leading: iconBadge(Icons.restore),
                        title: Text('بازگردانی از بکاپ',
                            style: TextStyle(
                                color: pal.cream, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            widget.folders.isEmpty
                                ? 'اول پوشه‌ی آهنگ‌ها را انتخاب کن'
                                : widget.folders.join('\n'),
                            style: TextStyle(color: pal.muted, fontSize: 12)),
                        onTap: widget.onRestore,
                      )),
                ),
                _section('حریم خصوصی'),
                Container(
                  decoration: musicCard(color: pal.elevated),
                  child: Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        secondary: iconBadge(Icons.cloud_outlined),
                        title: Text('جستجوی آنلاین',
                            style: TextStyle(
                                color: pal.cream, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            _online
                                ? 'اسم خواننده و آهنگ برای شناسایی فرستاده می‌شود'
                                : 'فقط تگ فعلی تمیز می‌شود؛ چیزی فرستاده نمی‌شود',
                            style: TextStyle(color: pal.muted, fontSize: 12)),
                        value: _online,
                        onChanged: (v) {
                          setState(() => _online = v);
                          widget.onOnlineSearchChanged(v);
                        },
                      )),
                ),
              ],
            )),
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
          return Directory(dir).listSync().whereType<File>().where((f) => [
                '.mp3',
                '.m4a',
                '.flac'
              ].any((e) => f.path.toLowerCase().endsWith(e)));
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
      file: name,
      path: f.path,
      ext: ext,
      format: format,
      duration: tag.duration,
      artist: tag.artist,
      title: tag.title,
      album: tag.album,
      year: tag.year,
      genre: tag.genre,
      track: tag.track,
      hasCover: tag.hasCover,
      hasLyrics: tag.hasLyrics,
      misnamed: format != ext,
      error: error,
    );
    TasteSong? song;
    var status = '';
    if (searcher != null) {
      try {
        final row = await matchRow(info, searcher);
        status = row.status;
        final p = row.proposal;
        if ((row.status == 'certain' ||
                row.status == 'cleaned' ||
                row.status == 'done') &&
            p != null) {
          song = TasteSong(
              artist: p.artist,
              title: p.title,
              genre: p.genre,
              year: p.year,
              path: f.path,
              lyrics: tag.lyrics ?? '',
              coverBytes: tag.coverBytes,
              status: status);
        }
      } catch (_) {}
    }
    if (song == null) {
      final (artist, title) = identity(name, info);
      song = TasteSong(
          artist: artist.isNotEmpty ? artist : (tag.artist ?? ''),
          title: title.isNotEmpty ? title : (tag.title ?? ''),
          genre: cleanGenre(tag.genre),
          year: cleanYear(tag.year),
          path: f.path,
          lyrics: tag.lyrics ?? '',
          coverBytes: tag.coverBytes,
          status: status);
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
  final Future<List<TasteSong>> Function(
      void Function(int done, int total)? onProgress)? loader;
  const TastePage(
      {super.key,
      required this.folders,
      required this.ensureStorage,
      this.online = false,
      this.sample,
      this.loader});
  @override
  State<TastePage> createState() => _TastePageState();
}

class _TastePageState extends State<TastePage> with WidgetsBindingObserver {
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
    void progress(int d, int t) {
      if (mounted && gen == _generation) {
        setState(() {
          _done = d;
          _total = t;
        });
      }
    }

    if (widget.loader != null) {
      songs = await widget.loader!(progress);
    } else if (widget.folders.isNotEmpty && await widget.ensureStorage()) {
      final searcher = Searcher(
          cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
          online: widget.online);
      songs = await loadTasteSongs(widget.folders,
          searcher: searcher, onProgress: progress);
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
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: musicCard(color: pal.elevated),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
          child: Row(children: [
            Text(title,
                style: TextStyle(
                    color: pal.accentText,
                    fontWeight: FontWeight.w800,
                    fontSize: 17)),
            SizedBox(width: 10),
            const EqualizerBars(height: 14, bars: 5),
          ]),
        ),
        for (final e in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Text(e.key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: pal.cream, fontWeight: FontWeight.w600)),
              ),
              SizedBox(width: 10),
              SizedBox(
                width: 110,
                child: LinearProgressIndicator(
                  value: max == 0 ? 0 : e.value / max,
                  minHeight: 9,
                  borderRadius: BorderRadius.circular(kRadiusPill),
                  backgroundColor: pal.soft,
                  valueColor: const AlwaysStoppedAnimation(kOrange),
                ),
              ),
              SizedBox(width: 10),
              SizedBox(
                width: 52,
                child: Text(
                    percent && stats!.total > 0
                        ? '${faNum((e.value * 100 / stats!.total).round())}٪'
                        : faNum(e.value),
                    style: TextStyle(
                        color: pal.accentText, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = stats;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.cream,
        title: Text('سلیقه‌ی من',
            style: TextStyle(
                fontFamily: 'Vazirmatn',
                fontWeight: FontWeight.w800,
                fontSize: 22)),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 16),
            child: Center(child: EqualizerBars(height: 16, bars: 5)),
          ),
        ],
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
                          Icon(Icons.favorite_border,
                              size: 72, color: pal.muted),
                          SizedBox(height: 16),
                          Text(
                              widget.folders.isEmpty
                                  ? 'اول پوشه‌ی آهنگ‌ها را انتخاب کن'
                                  : 'تگی پیدا نشد',
                              style: TextStyle(
                                  color: pal.cream,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: pal.heroGradient,
                          borderRadius: BorderRadius.circular(28),
                          border:
                              Border.all(color: kGold.withValues(alpha: 0.35)),
                          boxShadow: pal.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Text('${faNum(st.total)} آهنگ',
                                  style: TextStyle(
                                      color: pal.accentText,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800)),
                              Spacer(),
                              const EqualizerBars(height: 24, bars: 9),
                            ]),
                            if (st.summary.isNotEmpty) ...[
                              SizedBox(height: 10),
                              Text(st.summary,
                                  style: TextStyle(
                                      color: pal.cream,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      height: 1.7)),
                            ],
                          ],
                        ),
                      ),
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

/// برچسب فارسی هر حال‌وهوا (شناسه‌ها در engine.dart).
const Map<String, String> moodLabels = {
  'all': 'همه',
  'happy': 'شاد',
  'sad': 'غمگین',
  'romantic': 'عاشقانه',
  'calm': 'آرام',
  'energetic': 'پرانرژی',
  'focus': 'تمرکز',
};

/// آهنگ‌های محلی یک حال‌وهوا، لایه‌ای تا پنج‌تا پر شود:
/// ۱) قوی: امتیاز خالص مثبت؛ ۲) وابستگی: خواننده/سبکش در همین حال
/// آهنگ قوی دارد ولی خودش خنثی است؛ ۳) خنثی: نشانه‌ای ندارد و
/// آشکارا مخالف هم نیست. آهنگ مخالفِ قوی (مثلاً غمگین در لیست شاد)
/// هیچ‌وقت برای پرکردن نمی‌آید. تازه‌سازی پنجره‌ی بعدی را می‌چرخاند.
List<TasteSong> localMoodPicks(List<TasteSong> eligible, String mood,
    {int offset = 0, int limit = 5}) {
  final seen = <String>{};
  final songs = <TasteSong>[];
  for (final song in eligible) {
    if (seen.add(ownedTrackKey(song.artist, song.title))) songs.add(song);
  }
  final scores = [
    for (final song in songs) moodScores(song.genre, song.lyrics, song.title),
  ];
  List<String> genresOf(TasteSong song) => song.genre
      .split(RegExp(r'[,;/]'))
      .map(norm)
      .where((g) => g.isNotEmpty)
      .toList();
  final artistFreq = <String, int>{};
  final genreFreq = <String, int>{};
  final artistAffinity = <String, double>{};
  final strongGenres = <String>{};
  for (var i = 0; i < songs.length; i++) {
    final artistKey = norm(songs[i].artist);
    artistFreq[artistKey] = (artistFreq[artistKey] ?? 0) + 1;
    for (final g in genresOf(songs[i])) {
      genreFreq[g] = (genreFreq[g] ?? 0) + 1;
    }
    if (mood != 'all' && moodNetScore(scores[i], mood) > 0) {
      artistAffinity[artistKey] =
          (artistAffinity[artistKey] ?? 0) + moodNetScore(scores[i], mood);
      strongGenres.addAll(genresOf(songs[i]));
    }
  }
  final opposite = moodOpposite[mood];
  // (آهنگ، لایه، امتیاز درون لایه، ترتیب اصلی)
  final ranked = <(TasteSong, int, double, int)>[];
  for (var i = 0; i < songs.length; i++) {
    final song = songs[i];
    final freq = (artistFreq[norm(song.artist)] ?? 0).toDouble();
    if (mood == 'all') {
      final total = scores[i].values.fold(0.0, (a, b) => a + b);
      ranked.add((song, total > 0 ? 2 : 1, total + freq / 100, i));
      continue;
    }
    final net = moodNetScore(scores[i], mood);
    final oppositeScore = opposite == null ? 0.0 : (scores[i][opposite] ?? 0);
    // آشکارا مخالف: نشانه‌ی مخالف قوی و امتیاز خالص نامثبت.
    if (net < 0 || (oppositeScore >= 4 && net <= 0)) continue;
    if (net > 0) {
      ranked.add((song, 3, net, i));
    } else if ((artistAffinity[norm(song.artist)] ?? 0) > 0 ||
        genresOf(song).any(strongGenres.contains) ||
        moodNetScore(moodScores(song.genre, '', ''), mood) > 0) {
      ranked.add((song, 2, freq, i));
    } else {
      final genrePopularity = genresOf(song)
          .fold(0, (sum, g) => sum + (genreFreq[g] ?? 0))
          .toDouble();
      ranked.add((song, 1, freq + genrePopularity / 100, i));
    }
  }
  ranked.sort((a, b) {
    if (a.$2 != b.$2) return b.$2 - a.$2;
    final byScore = b.$3.compareTo(a.$3);
    return byScore != 0 ? byScore : a.$4 - b.$4;
  });
  if (ranked.isEmpty) return const [];
  final start = offset % ranked.length;
  final count = limit < ranked.length ? limit : ranked.length;
  return [
    for (var i = 0; i < count; i++) ranked[(start + i) % ranked.length].$1
  ];
}

/// خواننده‌های یک حال‌وهوا تا پنج‌تا: اول محبوب‌های همین حال، بعد
/// خواننده‌های کشف تازه، بعد پرتکرارهای کتابخانه (مخالف‌های آشکار
/// آخر)؛ پس لیست فقط خواننده‌های خود کاربر نیست و با یک خواننده‌ی
/// شاد هم خالی نمی‌ماند.
/// یک خواننده در لیست حال‌وهوا با عکسش: عکس پروفایل Deezer برای
/// کشف تازه، کاور آهنگ خودش برای خواننده‌ی محلی، وگرنه حرف اول.
class MoodArtistPick {
  final String name;
  final String pictureUrl;
  final List<int>? coverBytes;
  final String link;
  const MoodArtistPick(this.name,
      {this.pictureUrl = '', this.coverBytes, this.link = ''});
}

List<MoodArtistPick> moodArtistPicks(
    List<TasteSong> eligible, List<DeezerTrack> discoveries, String mood,
    {int offset = 0, int limit = 5}) {
  // فقط خواننده‌ی تازه: هر نفرِ همکاری‌های کتابخانه حذف می‌شود.
  final owned = <String>{
    for (final s in eligible)
      for (final part in splitArtistNames(s.artist)) norm(part),
  }..remove('');
  final picks = <MoodArtistPick>[];
  final seen = <String>{};
  for (final track in discoveries) {
    final parts = splitArtistNames(track.artist);
    if (parts.any((part) => owned.contains(norm(part)))) continue;
    final name = parts.first.trim();
    if (name.isEmpty || !seen.add(norm(name))) continue;
    picks.add(MoodArtistPick(name,
        pictureUrl: track.artistPictureUrl, link: track.artistLink));
  }
  if (picks.isEmpty) return const [];
  final start = offset % picks.length;
  final count = limit < picks.length ? limit : picks.length;
  return [for (var i = 0; i < count; i++) picks[(start + i) % picks.length]];
}

/// بذرهای Deezer برای یک حال‌وهوا: محبوب‌های همین حال اول، بعد
/// پرتکرارهای کتابخانه تا پنج‌تا پر شود (همکاری‌ها شکسته می‌شوند)؛
/// وگرنه حالِ کم‌آهنگ با یک بذر، کشف تازه‌ای پیدا نمی‌کرد.
List<String> moodSeedArtists(List<TasteSong> eligible, String mood,
    {int limit = 5}) {
  final weighted = <String, double>{};
  final counts = <String, int>{};
  final firstSeen = <String, int>{};
  for (var i = 0; i < eligible.length; i++) {
    final song = eligible[i];
    firstSeen.putIfAbsent(song.artist, () => i);
    counts[song.artist] = (counts[song.artist] ?? 0) + 1;
    final net = mood == 'all'
        ? 1.0
        : moodNetScore(moodScores(song.genre, song.lyrics, song.title), mood);
    if (net > 0) weighted[song.artist] = (weighted[song.artist] ?? 0) + net;
  }
  final byWeight = weighted.keys.toList()
    ..sort((a, b) {
      final byNet = weighted[b]!.compareTo(weighted[a]!);
      return byNet != 0 ? byNet : (firstSeen[a] ?? 0) - (firstSeen[b] ?? 0);
    });
  final byCount = counts.keys.toList()
    ..sort((a, b) {
      final byFreq = counts[b]!.compareTo(counts[a]!);
      return byFreq != 0 ? byFreq : (firstSeen[a] ?? 0) - (firstSeen[b] ?? 0);
    });
  final seeds = <String>[];
  final seen = <String>{};
  for (final name in [...byWeight, ...byCount]) {
    for (final part in splitArtistNames(name)) {
      if (part.trim().isNotEmpty && seen.add(norm(part))) seeds.add(part);
      if (seeds.length >= limit) return seeds;
    }
  }
  return seeds;
}

/// حال‌وهوا: از کتابخانه‌ی خود کاربر (امتیاز سبک+متن+اسم روی داده‌ی
/// اصلاح‌شده‌ی loadTasteSongs، بدون دست‌کاری فایل) و کشف‌های تازه از
/// Deezer بر اساس خواننده‌های محبوب. آنلاین خاموش = فقط محلی.
class MoodPage extends StatefulWidget {
  final List<String> folders;
  final Future<bool> Function() ensureStorage;
  final bool online; // سوییچ روشن + قوانین پذیرفته‌شده
  final bool onlineToggleOn;
  final List<TasteSong>? sample; // برای پیش‌نمایش/تست
  final List<DeezerTrack>? sampleDiscoveries;
  final Future<List<TasteSong>> Function(
      void Function(int done, int total)? onProgress)? loader;
  const MoodPage(
      {super.key,
      required this.folders,
      required this.ensureStorage,
      this.online = false,
      this.onlineToggleOn = true,
      this.sample,
      this.sampleDiscoveries,
      this.loader});
  @override
  State<MoodPage> createState() => _MoodPageState();
}

class _MoodPageState extends State<MoodPage> {
  static const _channel = MethodChannel('tunetag/storage');
  String mood = 'all';
  int _songOffset = 0;
  int _artistOffset = 0;
  bool loading = true;
  int _done = 0;
  int _total = 0;
  List<TasteSong> songs = [];
  // فقط اصلاح‌شده‌های قطعی/تمیز/درست‌شده و بدون تگ آشغال.
  List<TasteSong> get eligible => [
        for (final s in songs)
          if (moodEligibleStatuses.contains(s.status) &&
              !isJunkArtistTitle(s.artist, s.title))
            s,
      ];
  bool discovering = false;
  List<DeezerTrack> discoveries = [];
  int _discoverGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<DeezerTrack> _freshSample(String forMood) {
    final ownedSongs = <(String, String)>[
      for (final s in songs)
        if (!isJunkArtistTitle(s.artist, s.title)) (s.artist, s.title),
    ];
    return sortDiscoveriesForMood(
        filterDiscoveries(
            widget.sampleDiscoveries ?? [],
            {for (final (a, ti) in ownedSongs) ownedTrackKey(a, ti)},
            {
              for (final s in songs)
                for (final part in splitArtistNames(s.artist)) norm(part)
            },
            ownedSongs: ownedSongs),
        forMood);
  }

  Future<void> _load() async {
    if (widget.sample != null) {
      songs = widget.sample!;
      discoveries = _freshSample(mood);
      loading = false;
      return;
    }
    void progress(int d, int t) {
      if (mounted) {
        setState(() {
          _done = d;
          _total = t;
        });
      }
    }

    final List<TasteSong> loaded;
    if (widget.loader != null) {
      loaded = await widget.loader!(progress);
    } else {
      if (widget.folders.isEmpty || !await widget.ensureStorage()) {
        if (mounted) setState(() => loading = false);
        return;
      }
      final searcher = Searcher(
          cacheFile: '${Directory.systemTemp.path}/tunetag_cache.json',
          online: widget.online);
      loaded = await loadTasteSongs(widget.folders,
          searcher: searcher, onProgress: progress);
    }
    if (!mounted) return;
    setState(() {
      songs = loaded;
      loading = false;
    });
    if (widget.online && eligible.isNotEmpty) _discover(eligible);
  }

  File get _recoCacheFile =>
      File('${Directory.systemTemp.path}/tagnava_mood_reco_cache.json');

  Future<void> _discover(List<TasteSong> loaded,
      {bool bypassCache = false}) async {
    final gen = ++_discoverGen;
    final forMood = mood;
    // بذرها: محبوب‌های همین حال اول، بعد پرتکرارها تا پنج‌تا؛
    // وگرنه حالِ کم‌آهنگ با یک بذر کشف تازه‌ای پیدا نمی‌کرد.
    final topArtists = moodSeedArtists(loaded, forMood);
    final key = recoCacheKey(forMood, topArtists, offset: _songOffset);
    // کش پیشنهادها: بازکردن دوباره‌ی صفحه فوری است، بدون شبکه.
    try {
      if (bypassCache) throw 'refresh';
      final cache = jsonDecode(await _recoCacheFile.readAsString())
          as Map<String, dynamic>;
      final hit = parseRecoCacheEntry(
          cache[key], DateTime.now().millisecondsSinceEpoch);
      if (hit != null) {
        if (mounted && gen == _discoverGen) {
          setState(() => discoveries = hit);
        }
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => discovering = true);
    // مالکیت از کل کتابخانه است، نه فقط آهنگ‌های واجد شرایط حال‌وهوا:
    // آهنگی که کاربر دارد با هر وضعیتی نباید کشف تازه شود.
    final library = songs.isNotEmpty ? songs : loaded;
    final ownedSongs = <(String, String)>[
      for (final s in library)
        if (!isJunkArtistTitle(s.artist, s.title)) (s.artist, s.title),
    ];
    final owned = {
      for (final (artist, title) in ownedSongs) ownedTrackKey(artist, title),
    };
    final libraryArtists = {
      for (final s in library)
        for (final part in splitArtistNames(s.artist))
          if (part.trim().isNotEmpty) norm(part),
    };
    // سبک‌های همین حال در کتابخانه‌ی کاربر، برای لایه‌ی متوسط کشف‌ها.
    final preferredGenres = <String>{
      for (final s in loaded)
        if (forMood == 'all' ||
            moodNetScore(moodScores(s.genre, s.lyrics, s.title), forMood) > 0)
          ...s.genre.split(RegExp(r'[,;/]')).map((g) => g.trim()),
    }..remove('');
    final artistGenres = <String, String>{
      for (final s in library)
        if (s.genre.trim().isNotEmpty) s.artist: s.genre,
    };
    final client = DeezerClient(
        cacheFile: '${Directory.systemTemp.path}/tagnava_deezer_cache.json',
        online: true);
    // استخر بزرگ (۶۰) تا بعد از حذف خودی‌ها و مخالف‌ها هنوز برای
    // پنج کشف تازه نامزد بماند (backfill).
    final found = sortDiscoveriesForMood(
            await client.discover(topArtists, owned, libraryArtists,
                maxTracks: 60, offset: _songOffset, ownedSongs: ownedSongs),
            forMood,
            artistGenres: artistGenres,
            preferredGenres: preferredGenres)
        .take(20)
        .toList();
    try {
      Map<String, dynamic> cache = {};
      try {
        cache = jsonDecode(await _recoCacheFile.readAsString())
            as Map<String, dynamic>;
      } catch (_) {}
      cache[key] = recoCacheEntry(found, DateTime.now().millisecondsSinceEpoch);
      await _recoCacheFile.writeAsString(jsonEncode(cache));
    } catch (_) {}
    if (mounted && gen == _discoverGen) {
      setState(() {
        discoveries = found;
        discovering = false;
      });
    }
  }

  /// خواننده‌های کوتاه: محبوب‌های همین حال + کشف تازه + پرتکرارها،
  /// تا پنج‌تا؛ تازه‌سازی پنجره‌ی بعدی را نشان می‌دهد.
  List<MoodArtistPick> get _artistPicks =>
      moodArtistPicks(eligible, discoveries, mood, offset: _artistOffset);

  void _refreshList(bool songsList) {
    setState(() {
      if (songsList) {
        _songOffset += 5;
        discoveries = widget.sample != null ? _freshSample(mood) : [];
      } else {
        _artistOffset += 5;
      }
    });
    if (songsList &&
        widget.sample == null &&
        widget.online &&
        eligible.isNotEmpty) {
      _discover(eligible, bypassCache: true);
    }
  }

  Future<void> _openLink(String url) async {
    try {
      await _channel.invokeMethod('openUrl', {'url': url});
    } catch (_) {}
  }

  /// همیشه بپرس دیزر یا اسپاتیفای؛ انتخاب یاد گرفته نمی‌شود.
  Future<void> _chooseLink(String deezerUrl, String spotifyQuery) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: pal.card,
          title: Text('باز کردن در',
              style: TextStyle(color: pal.cream, fontFamily: 'Vazirmatn')),
          content: Text('کجا باز شود؟',
              style: TextStyle(color: pal.muted, fontFamily: 'Vazirmatn')),
          actions: [
            TextButton(
              onPressed:
                  deezerUrl.isEmpty ? null : () => Navigator.pop(ctx, 'deezer'),
              child: Text('دیزر',
                  style: TextStyle(color: kGold, fontFamily: 'Vazirmatn')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'spotify'),
              child: Text('اسپاتیفای',
                  style: TextStyle(color: kGold, fontFamily: 'Vazirmatn')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('انصراف',
                  style: TextStyle(color: pal.muted, fontFamily: 'Vazirmatn')),
            ),
          ],
        ),
      ),
    );
    if (choice == 'deezer') {
      await _openLink(deezerUrl);
    } else if (choice == 'spotify') {
      await _openLink(spotifySearchUrl(spotifyQuery));
    }
  }

  static final Map<String, Future<List<int>?>> _imageCache = {};

  /// عکس شبکه با کش دیسکی هفت‌روزه (کاور کشف و پروفایل خواننده)؛
  /// خطا یعنی null و کاشی حرف اول.
  static Future<List<int>?> _loadCachedImage(String url) {
    return _imageCache.putIfAbsent(url, () async {
      final dir =
          Directory('${Directory.systemTemp.path}/tagnava_mood_image_cache');
      final file = File(
          '${dir.path}/${base64Url.encode(utf8.encode(url)).replaceAll('=', '')}');
      bool isImage(List<int> b) =>
          b.length > 8 &&
          ((b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) ||
              (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E));
      try {
        if (await file.exists() &&
            DateTime.now().difference(await file.lastModified()) <
                const Duration(days: 7)) {
          final cached = await file.readAsBytes();
          if (isImage(cached)) return cached;
        }
      } catch (_) {}
      try {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5);
        final request = await client.getUrl(Uri.parse(url));
        request.headers.set(HttpHeaders.userAgentHeader, 'TagNava/1.4');
        final response =
            await request.close().timeout(const Duration(seconds: 5));
        if (response.statusCode != 200) return null;
        final data = await response
            .fold<List<int>>([], (all, chunk) => all..addAll(chunk));
        if (!isImage(data)) return null;
        try {
          await dir.create(recursive: true);
          await file.writeAsBytes(data, flush: true);
        } catch (_) {}
        return data;
      } catch (_) {
        return null;
      }
    });
  }

  Widget _cover({List<int>? bytes, String url = '', String name = ''}) {
    const size = 60.0;
    Widget child;
    if (url.isNotEmpty) {
      child = FutureBuilder<List<int>?>(
        future: _loadCachedImage(url),
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data != null && data.isNotEmpty) {
            return Image.memory(Uint8List.fromList(data),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _letter(name, size));
          }
          if (bytes != null && bytes.isNotEmpty) {
            return Image.memory(Uint8List.fromList(bytes),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _letter(name, size));
          }
          return _letter(name, size);
        },
      );
    } else if (bytes != null && bytes.isNotEmpty) {
      child = Image.memory(Uint8List.fromList(bytes),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _letter(name, size));
    } else {
      child = _letter(name, size);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(14), child: child);
  }

  Widget _letter(String name, double size) {
    final letter = name.isEmpty ? '♪' : name[0].toUpperCase();
    final hue = (name.hashCode.abs() % 360).toDouble();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            HSLColor.fromAHSL(1, hue, 0.5, 0.42).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, 0.55, 0.24).toColor(),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(letter,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.45,
              fontWeight: FontWeight.w800)),
    );
  }

  Widget _sectionTitle(String title, {bool? refreshSongs}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Row(children: [
          Text(title,
              style: TextStyle(
                  color: pal.accentText,
                  fontWeight: FontWeight.w800,
                  fontSize: 18)),
          SizedBox(width: 10),
          const EqualizerBars(height: 15, bars: 5),
          Spacer(),
          if (refreshSongs != null)
            TextButton.icon(
              onPressed: () => _refreshList(refreshSongs),
              icon: Icon(Icons.refresh, size: 18, color: pal.accentText),
              label: Text('تازه‌سازی',
                  style: TextStyle(
                      color: pal.accentText,
                      fontFamily: 'Vazirmatn',
                      fontWeight: FontWeight.w700)),
            ),
        ]),
      );

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text(text, style: TextStyle(color: pal.muted)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        foregroundColor: pal.cream,
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text('حال‌وهوا',
            style: TextStyle(
                fontFamily: 'Vazirmatn',
                fontWeight: FontWeight.w800,
                fontSize: 22)),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 16),
            child: Center(child: EqualizerBars(height: 16, bars: 5)),
          ),
        ],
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
            : songs.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.mood, size: 72, color: pal.muted),
                          SizedBox(height: 16),
                          Text(
                              widget.folders.isEmpty && widget.sample == null
                                  ? 'اول پوشه‌ی آهنگ‌ها را انتخاب کن'
                                  : 'تگی پیدا نشد',
                              style: TextStyle(
                                  color: pal.cream,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final id in moodChipIds)
                            ChoiceChip(
                              label: Text(moodLabels[id]!),
                              selected: mood == id,
                              onSelected: (_) {
                                if (mood == id) return;
                                setState(() {
                                  mood = id;
                                  _songOffset = 0;
                                  _artistOffset = 0;
                                  discoveries = widget.sample != null
                                      ? _freshSample(id)
                                      : [];
                                });
                                // کشف تازه برای هر حال جدا گرفته می‌شود
                                // (کش Deezer یعنی تعویض چیپ سریع است)؛
                                // مرتب‌سازی دوباره‌ی همان لیست قبلی
                                // همان آهنگ‌ها را در هر حال نشان می‌داد.
                                if (widget.sample == null &&
                                    widget.online &&
                                    eligible.isNotEmpty) {
                                  _discover(eligible);
                                }
                              },
                              labelStyle: TextStyle(
                                  fontFamily: 'Vazirmatn',
                                  color: mood == id
                                      ? const Color(0xFF2A1A05)
                                      : pal.cream,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15),
                              selectedColor: kGold,
                              backgroundColor: pal.elevated,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              labelPadding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              side: BorderSide(
                                  color: mood == id ? kOrange : pal.border),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(kRadiusPill)),
                              showCheckmark: false,
                            ),
                        ],
                      ),
                      _sectionTitle('آهنگ‌ها', refreshSongs: true),
                      if (!widget.online)
                        _note(widget.onlineToggleOn
                            ? 'برای کشف‌های تازه قوانین را بپذیر'
                            : 'جستجوی آنلاین خاموش است')
                      else if (discovering)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: kGold, strokeWidth: 2.5),
                            ),
                            SizedBox(width: 12),
                            Text('در حال پیدا کردن آهنگ‌های تازه…',
                                style: TextStyle(color: pal.muted)),
                          ]),
                        )
                      else if (discoveries.isEmpty)
                        _note('آهنگ تازه‌ای پیدا نشد')
                      else
                        for (final track in discoveries.take(5))
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: musicCard(
                                color: pal.elevated, radius: kRadiusRow),
                            child: Material(
                                type: MaterialType.transparency,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  leading: _cover(
                                      url: track.coverUrl, name: track.artist),
                                  title: Text(track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: pal.cream,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700)),
                                  subtitle: Text(track.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: pal.muted)),
                                  trailing:
                                      iconBadge(Icons.open_in_new, size: 36),
                                  onTap: () => _chooseLink(track.link,
                                      '${track.artist} ${track.title}'),
                                )),
                          ),
                      _sectionTitle('خواننده‌ها', refreshSongs: false),
                      if (_artistPicks.isEmpty)
                        _note('خواننده‌ای پیدا نشد')
                      else
                        for (final artist in _artistPicks)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: musicCard(
                                color: pal.elevated, radius: kRadiusRow),
                            child: Material(
                                type: MaterialType.transparency,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  leading: _cover(
                                      url: artist.pictureUrl,
                                      bytes: artist.coverBytes,
                                      name: artist.name),
                                  title: Text(artist.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: pal.cream,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700)),
                                  trailing:
                                      iconBadge(Icons.open_in_new, size: 36),
                                  onTap: () =>
                                      _chooseLink(artist.link, artist.name),
                                )),
                          ),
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
        backgroundColor: pal.bg,
        foregroundColor: pal.cream,
        title: Text('انتخاب پوشه',
            style: TextStyle(
                fontFamily: 'Vazirmatn',
                fontWeight: FontWeight.w800,
                fontSize: 22)),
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
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: dirs.length + audios.length,
                itemBuilder: (_, i) {
                  if (i < dirs.length) {
                    final d = dirs[i];
                    final name =
                        d.uri.pathSegments.where((e) => e.isNotEmpty).last;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: musicCard(radius: kRadiusRow, shadow: false),
                      child: Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                            leading: iconBadge(Icons.folder),
                            title: Text(name,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    color: pal.cream,
                                    fontWeight: FontWeight.w600)),
                            onTap: () => setState(() => current = d.path),
                          )),
                    );
                  }
                  final f = audios[i - dirs.length];
                  return ListTile(
                    dense: true,
                    leading:
                        Icon(Icons.music_note, color: pal.accentText, size: 20),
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
                            horizontal: 28, vertical: 15),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(kRadiusPill))),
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
