import 'dart:math';

import 'models.dart';

// ---------- Datum & Zeit ----------

String two(int n) => n.toString().padLeft(2, '0');
String fmtTime(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String fmtDate(DateTime d) => '${two(d.day)}.${two(d.month)}.${d.year}';
String fmtDateShort(DateTime d) => '${two(d.day)}.${two(d.month)}.';

const wochentage = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// Ganze Kalendertage von [from] bis [to] (sommerzeitsicher).
int dayDiff(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String fmtDayLabel(DateTime d, [DateTime? now]) {
  final diff = dayDiff(d, now ?? DateTime.now());
  if (diff == 0) return 'Heute';
  if (diff == 1) return 'Gestern';
  if (diff == -1) return 'Morgen';
  return '${wochentage[d.weekday - 1]}, ${fmtDateShort(d)}';
}

String fmtDuration(Duration d) {
  final total = d.inMinutes.abs();
  final h = total ~/ 60;
  final m = total % 60;
  if (h == 0) return '$m Min';
  if (m == 0) return '$h Std';
  return '$h Std $m Min';
}

String fmtMinutes(int minutes) => fmtDuration(Duration(minutes: minutes));

String fmtClock(int minutesOfDay) =>
    '${two(minutesOfDay ~/ 60)}:${two(minutesOfDay % 60)}';

int daysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;

DateTime addMonths(DateTime d, int months) {
  final total = d.month - 1 + months;
  final y = d.year + (total ~/ 12);
  final m = total % 12 + 1;
  return DateTime(y, m, min(d.day, daysInMonth(y, m)));
}

DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

int ageInWeeks(DateTime birthday, DateTime now) =>
    max(0, dayDiff(birthday, now)) ~/ 7;

String _tage(int d) => d == 1 ? '1 Tag' : '$d Tage';

String ageText(DateTime b, DateTime now) {
  final days = dayDiff(b, now);
  if (days <= 0) return '0 Tage';
  if (days < 7) return _tage(days);
  var months = (now.year - b.year) * 12 + now.month - b.month;
  if (now.day < b.day) months--;
  if (months < 1) {
    final w = days ~/ 7;
    final d = days % 7;
    final ws = w == 1 ? '1 Woche' : '$w Wochen';
    return d == 0 ? ws : '$ws und ${_tage(d)}';
  }
  if (months < 24) {
    final d = dayDiff(addMonths(b, months), now);
    final ms = months == 1 ? '1 Monat' : '$months Monate';
    return d == 0 ? ms : '$ms und ${_tage(d)}';
  }
  final y = months ~/ 12;
  final m = months % 12;
  final ys = y == 1 ? '1 Jahr' : '$y Jahre';
  if (m == 0) return ys;
  return '$ys und ${m == 1 ? '1 Monat' : '$m Monate'}';
}

String ageSentence(Baby b, DateTime now) {
  final d = dayDiff(b.birthday, now);
  if (d < 0) return '${b.displayName} kommt bald 💛';
  if (d == 0) return 'Willkommen, ${b.displayName}! 💛';
  return '${b.displayName} ist ${ageText(b.birthday, now)} alt';
}

String greeting(DateTime n) {
  final h = n.hour;
  if (h < 5) return 'Gute Nacht 🌙';
  if (h < 11) return 'Guten Morgen ☀️';
  if (h < 17) return 'Hallo 👋';
  if (h < 22) return 'Guten Abend 🌆';
  return 'Gute Nacht 🌙';
}

// ---------- Trink-Ampel ----------

enum Ampel { gruen, gelb, orange, neutral }

class FeedingAssessment {
  final Ampel ampel;
  final String title;
  final String text;
  final int last24;
  final int? target;
  final String basis;

  const FeedingAssessment({
    required this.ampel,
    required this.title,
    required this.text,
    required this.last24,
    this.target,
    this.basis = 'Richtwert',
  });
}

class FeedingLogic {
  /// Grober Tages-Richtwert in ml – nur zur Orientierung.
  /// Erste Woche: ca. (Lebenstag − 1) × 70 ml.
  /// Danach: ca. 150 ml pro kg (bis ~4 Monate), dann ca. 130 ml pro kg,
  /// höchstens etwa 1000 ml. Ab Beikost-Alter keine strenge Bewertung mehr.
  static int? dailyTarget(Baby baby, double? kg, DateTime now) {
    final days = dayDiff(baby.birthday, now);
    final lebenstag = days + 1;
    if (lebenstag <= 1) return null;
    if (lebenstag <= 7) {
      var t = (lebenstag - 1) * 70;
      if (kg != null) t = min(t, (kg * 150).round());
      return t;
    }
    if (kg == null) return null;
    final weeks = days / 7;
    if (weeks < 17) return min(1000, (kg * 150).round());
    if (weeks < 26) return min(1000, (kg * 130).round());
    return null;
  }

  static int dayTotal(List<Feeding> feedings, DateTime day) => feedings
      .where((f) => !f.isBreast && sameDay(f.time, day))
      .fold<int>(0, (s, f) => s + (f.ml ?? 0));

  static bool _hasEntries(List<Feeding> feedings, DateTime day) =>
      feedings.any((f) => !f.isBreast && sameDay(f.time, day));

  /// Durchschnitt der letzten 7 abgeschlossenen Tage (mind. 3 Tage mit Einträgen).
  static int? personalAverage(List<Feeding> feedings, DateTime now) {
    final totals = <int>[];
    for (var i = 1; i <= 7; i++) {
      final day = addDays(now, -i);
      if (_hasEntries(feedings, day)) totals.add(dayTotal(feedings, day));
    }
    if (totals.length < 3) return null;
    return (totals.reduce((a, b) => a + b) / totals.length).round();
  }

  static FeedingAssessment assess({
    required Baby baby,
    required List<Feeding> feedings,
    required double? weightKg,
    required DateTime now,
  }) {
    final name = baby.displayName;
    final from = now.subtract(const Duration(hours: 24));
    final recent =
        feedings.where((f) => f.time.isAfter(from) && !f.time.isAfter(now)).toList();
    final last24 = recent.fold<int>(0, (s, f) => s + (f.ml ?? 0));
    final breastCount = recent.where((f) => f.isBreast).length;
    final bottleCount = recent.length - breastCount;

    if (recent.isEmpty) {
      return FeedingAssessment(
        ampel: Ampel.neutral,
        title: 'Noch keine Mahlzeit in den letzten 24 Std',
        text: 'Trag die nächste Mahlzeit ein – dann behält Krümelzeit den Überblick für dich.',
        last24: 0,
      );
    }
    if (breastCount > bottleCount) {
      return FeedingAssessment(
        ampel: Ampel.neutral,
        title: 'Stillmahlzeiten',
        text: 'Beim Stillen kennt niemand die genaue Menge – deshalb bewertet Krümelzeit hier nichts. '
            'Gute Zeichen sind regelmäßig nasse Windeln und dass $name gut zunimmt. '
            'Das schaut sich auch eure Hebamme gern mit dir an.',
        last24: last24,
      );
    }
    final first = feedings.isEmpty ? null : feedings.first.time;
    if (first == null || now.difference(first).inHours < 24) {
      return FeedingAssessment(
        ampel: Ampel.neutral,
        title: 'Wir lernen euch kennen',
        text: 'Nach den ersten 24 Stunden mit Einträgen gibt es hier eine Einschätzung. Bis dahin: einfach eintragen.',
        last24: last24,
      );
    }

    var target = dailyTarget(baby, weightKg, now);
    var basis = 'Richtwert';
    if (target == null) {
      target = personalAverage(feedings, now);
      basis = 'euer Schnitt';
    }
    if (target == null || target <= 0) {
      final older = dayDiff(baby.birthday, now) >= 26 * 7;
      return FeedingAssessment(
        ampel: Ampel.neutral,
        title: '$last24 ml in den letzten 24 Std',
        text: older
            ? 'Mit Beikost wird die Milchmenge ganz natürlich weniger – deshalb bewertet Krümelzeit das jetzt nicht mehr streng.'
            : 'Für eine Einschätzung fehlt noch das Gewicht oder ein paar Tage mit Einträgen. Trag das Gewicht unter „Verlauf“ ein.',
        last24: last24,
      );
    }

    // Mehrere Tage hintereinander deutlich weniger?
    var lowDays = 0;
    for (var i = 1; i <= 3; i++) {
      final day = addDays(now, -i);
      if (!_hasEntries(feedings, day)) break;
      if (dayTotal(feedings, day) < target * 0.7) {
        lowDays++;
      } else {
        break;
      }
    }

    if (lowDays >= 3) {
      return FeedingAssessment(
        ampel: Ampel.orange,
        title: 'Seit ein paar Tagen weniger',
        text: '$name trinkt seit mehreren Tagen deutlich weniger als sonst. '
            'Sprich am besten mit deiner Hebamme oder eurer Kinderarztpraxis darüber.',
        last24: last24,
        target: target,
        basis: basis,
      );
    }
    if (last24 < target * 0.7) {
      return FeedingAssessment(
        ampel: Ampel.gelb,
        title: 'Heute etwas weniger',
        text: 'In den letzten 24 Stunden waren es $last24 ml. Das kommt vor – '
            'Babys haben auch mal schwächere Tage. Einfach weiter beobachten. 💛',
        last24: last24,
        target: target,
        basis: basis,
      );
    }
    return FeedingAssessment(
      ampel: Ampel.gruen,
      title: 'Alles im grünen Bereich',
      text: '$last24 ml in den letzten 24 Stunden. Das passt gut – weiter so! 🌱',
      last24: last24,
      target: target,
      basis: basis,
    );
  }

  // ---------- Nächste Mahlzeit ----------

  static bool isNight(DateTime t, AppSettings st) {
    final m = t.hour * 60 + t.minute;
    final s = st.nightStartMin;
    final e = st.nightEndMin;
    if (s == e) return false;
    return s > e ? (m >= s || m < e) : (m >= s && m < e);
  }

  static DateTime? nextFeeding(Feeding? last, AppSettings st) {
    if (last == null) return null;
    var base = last.time;
    final dur = last.minutes;
    if (!st.fromStart && dur != null) base = base.add(Duration(minutes: dur));
    final mins = isNight(base, st) ? st.nightIntervalMin : st.dayIntervalMin;
    return base.add(Duration(minutes: mins));
  }
}
