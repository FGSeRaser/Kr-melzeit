import 'package:flutter/material.dart';

import 'logic.dart';
import 'models.dart';
import 'theme.dart';

// ---------- U-Untersuchungen (gelbes Kinder-Untersuchungsheft) ----------

class UExam {
  final String code;
  final String when;
  final String info;

  /// tag, woche, monat (Lebenstag / Lebenswoche / Lebensmonat)
  final String unit;
  final int from;
  final int to;

  const UExam(this.code, this.when, this.unit, this.from, this.to, this.info);

  DateTime start(DateTime b) {
    switch (unit) {
      case 'tag':
        return addDays(b, from - 1);
      case 'woche':
        return addDays(b, (from - 1) * 7);
      default:
        return addMonths(dateOnly(b), from - 1);
    }
  }

  DateTime end(DateTime b) {
    switch (unit) {
      case 'tag':
        return addDays(b, to - 1);
      case 'woche':
        return addDays(b, to * 7 - 1);
      default:
        final next = addMonths(dateOnly(b), to);
        return addDays(next, -1);
    }
  }
}

const uExams = [
  UExam('U1', 'direkt nach der Geburt', 'tag', 1, 1,
      'Die allererste Untersuchung – meist schon im Kreißsaal erledigt.'),
  UExam('U2', '3.–10. Lebenstag', 'tag', 3, 10,
      'Gründlicher Check in den ersten Lebenstagen. Oft noch in der Klinik, sonst in der Kinderarztpraxis.'),
  UExam('U3', '4.–5. Lebenswoche', 'woche', 4, 5,
      'Wie wächst und trinkt euer Baby? Gute Gelegenheit für alle Fragen der ersten Wochen.'),
  UExam('U4', '3.–4. Lebensmonat', 'monat', 3, 4,
      'Entwicklung, Bewegung und Kontakt werden angeschaut. Fragen zu Schlaf und Trinken sind willkommen.'),
  UExam('U5', '6.–7. Lebensmonat', 'monat', 6, 7,
      'Drehen, Greifen, Brabbeln – und oft die Frage nach dem Start mit Brei.'),
  UExam('U6', '10.–12. Lebensmonat', 'monat', 10, 12,
      'Rund um den ersten Geburtstag: Krabbeln, Hochziehen, erste Wörter.'),
  UExam('U7', '21.–24. Lebensmonat', 'monat', 21, 24,
      'Laufen, Sprechen, Spielen – die Entwicklung im zweiten Lebensjahr.'),
  UExam('U7a', '34.–36. Lebensmonat', 'monat', 34, 36,
      'Kurz vor dem dritten Geburtstag. Häufig geht es auch um Sprache und Sehen.'),
  UExam('U8', '46.–48. Lebensmonat', 'monat', 46, 48,
      'Mit etwa vier Jahren: Bewegung, Sprache und Miteinander.'),
  UExam('U9', '60.–64. Lebensmonat', 'monat', 60, 64,
      'Die letzte U vor der Schule.'),
];

class UInfo {
  final UExam exam;
  final DateTime start;
  final DateTime end;
  final UStatus? status;

  const UInfo(this.exam, this.start, this.end, this.status);

  bool get done => status?.done ?? false;

  String get windowText {
    if (sameDay(start, end)) return fmtDate(start);
    if (start.year == end.year) return '${fmtDateShort(start)}–${fmtDate(end)}';
    return '${fmtDate(start)}–${fmtDate(end)}';
  }

  /// done, termin, jetzt, bald, vorbei
  String state(DateTime now) {
    if (done) return 'done';
    final w = status?.when;
    if (w != null && !w.isBefore(dateOnly(now))) return 'termin';
    final today = dateOnly(now);
    if (today.isBefore(start)) return 'bald';
    if (today.isAfter(end)) return 'vorbei';
    return 'jetzt';
  }

  String stateText(DateTime now) {
    switch (state(now)) {
      case 'done':
        return 'Erledigt ✓';
      case 'termin':
        final w = status!.when!;
        final label = fmtDayLabel(w, now);
        final day = label.contains(',') ? fmtDate(w) : label;
        return 'Termin: $day um ${fmtTime(w)} Uhr';
      case 'jetzt':
        return 'Jetzt dran – Termin machen!';
      case 'bald':
        return 'ab ${fmtDate(start)}';
      default:
        return 'Zeitraum vorbei – erledigt? Antippen zum Abhaken';
    }
  }

  Color stateColor(DateTime now) {
    switch (state(now)) {
      case 'done':
        return KColors.green;
      case 'termin':
        return KColors.sky;
      case 'jetzt':
        return KColors.coral;
      case 'bald':
        return KColors.lavender;
      default:
        return Colors.grey;
    }
  }
}

List<UInfo> uTimeline(DateTime birthday, Map<String, UStatus> st) => [
      for (final e in uExams)
        UInfo(e, e.start(birthday), e.end(birthday), st[e.code]),
    ];

UInfo? nextU(DateTime birthday, Map<String, UStatus> st, DateTime now) {
  final today = dateOnly(now);
  for (final u in uTimeline(birthday, st)) {
    if (u.done) continue;
    if (u.exam.code == 'U1') continue;
    if (today.isAfter(u.end) && u.status?.when == null) continue;
    return u;
  }
  return null;
}

// ---------- Entwicklungs-Roadmap ----------

class Milestone {
  final String id;
  final String emoji;
  final String category;
  final int fromWeek;
  final int toWeek;
  final String title;
  final String text;

  const Milestone(this.id, this.emoji, this.category, this.fromWeek,
      this.toWeek, this.title, this.text);

  String textFor(String name) {
    if (name != 'Dein Baby') return text.replaceAll('{name}', name);
    // Ohne Namen: am Satzanfang „Dein Baby“, mitten im Satz „dein Baby“.
    var t = text;
    if (t.startsWith('{name}')) t = t.replaceFirst('{name}', 'Dein Baby');
    return t.replaceAll('{name}', 'dein Baby');
  }

  String get rangeText {
    if (toWeek < 13) return 'ca. $fromWeek–$toWeek Wochen';
    if (toWeek > 160) {
      return 'ca. ${(fromWeek / 52).round()}–${(toWeek / 52).round()} Jahre';
    }
    final f = (fromWeek / 4.345).round();
    final t = (toWeek / 4.345).round();
    return 'ca. $f–$t Monate';
  }

  Color get color => categoryColor(category);
}

Color categoryColor(String c) {
  switch (c) {
    case 'Bewegung':
      return KColors.mint;
    case 'Greifen & Sinne':
      return KColors.sky;
    case 'Sprache':
      return KColors.lavender;
    case 'Gefühle & Verstehen':
      return KColors.peach;
    default:
      return KColors.sun;
  }
}

const milestones = [
  Milestone('stimme', '👂', 'Gefühle & Verstehen', 0, 6, 'Erkennt deine Stimme',
      '{name} kennt deine Stimme schon aus dem Bauch und beruhigt sich oft, wenn du leise sprichst oder summst. Erzähl einfach, was du gerade machst – {name} hört gern zu.'),
  Milestone('blicke', '👀', 'Greifen & Sinne', 0, 8, 'Schaut dir in die Augen',
      '{name} sieht in den ersten Wochen am schärfsten auf etwa 20–30 cm – genau der Abstand zu deinem Gesicht beim Füttern. Blickkontakt ist jetzt das Größte.'),
  Milestone('laecheln', '😊', 'Gefühle & Verstehen', 4, 10, 'Erstes echtes Lächeln',
      '{name} schenkt dir vielleicht schon das erste echte Lächeln – nicht im Schlaf, sondern ganz bewusst für dich. Lächle zurück, das ist euer erstes Gespräch.'),
  Milestone('kopf', '💪', 'Bewegung', 4, 12, 'Hebt in Bauchlage den Kopf',
      '{name} wird stärker im Nacken und kann in Bauchlage den Kopf kurz anheben. Kurze Bauchzeiten im wachen Zustand – mit dir in der Nähe – sind ein tolles Training.'),
  Milestone('folgen', '🎯', 'Greifen & Sinne', 6, 14, 'Folgt Dingen mit den Augen',
      '{name} verfolgt jetzt Gesichter und bunte Dinge mit den Augen, wenn du sie langsam hin und her bewegst.'),
  Milestone('gurren', '🗣️', 'Sprache', 6, 14, 'Gurrt und plaudert',
      '{name} entdeckt die eigene Stimme: Gurren, Quietschen, „Ah“ und „Oh“. Antworte und mach Pausen – so lernt {name}, wie Unterhalten geht.'),
  Milestone('haende', '🙌', 'Greifen & Sinne', 8, 16, 'Entdeckt die eigenen Hände',
      '{name} findet die eigenen Hände superspannend, schaut sie an und steckt sie in den Mund. So wird der eigene Körper erkundet.'),
  Milestone('lachen', '😂', 'Gefühle & Verstehen', 12, 20, 'Lacht laut',
      '{name} lacht jetzt richtig laut – beim Kitzeln, bei Grimassen oder lustigen Geräuschen. Eins der schönsten Geräusche der Welt!'),
  Milestone('greifen', '✋', 'Greifen & Sinne', 12, 22, 'Greift gezielt',
      '{name} greift immer gezielter – nach Rasseln, deinen Haaren und allem, was in Reichweite ist. Kleine Teile ab jetzt lieber wegräumen.'),
  Milestone('stuetzen', '🐢', 'Bewegung', 12, 24, 'Stützt sich auf die Unterarme',
      'In Bauchlage stützt sich {name} jetzt auf die Unterarme und schaut sich neugierig um.'),
  Milestone('drehen', '🔄', 'Bewegung', 16, 30, 'Dreht sich',
      '{name} bewegt sich jetzt mehr und dreht sich womöglich schon vom Rücken auf den Bauch – oder andersherum. Ab jetzt nie mehr allein auf dem Wickeltisch oder Sofa lassen!'),
  Milestone('beikost', '🥄', 'Essen & Alltag', 17, 30, 'Interesse am Essen',
      'Zwischen dem 5. und 7. Monat zeigen viele Babys Interesse an eurem Essen: {name} schaut jedem Bissen nach und macht vielleicht schon den Mund auf. Den Start mit Brei besprichst du am besten mit Hebamme oder Kinderarztpraxis.'),
  Milestone('handwechsel', '🔁', 'Greifen & Sinne', 20, 30, 'Gibt Spielzeug von Hand zu Hand',
      '{name} kann Dinge jetzt von einer Hand in die andere geben, dreht sie, schüttelt sie und klopft damit – Forschen in Vollzeit.'),
  Milestone('zahn', '🦷', 'Essen & Alltag', 16, 52, 'Erstes Zähnchen',
      'Bei vielen Babys zeigt sich um den 6. Monat das erste Zähnchen – manchmal deutlich früher oder später. Sabbern und Kauen auf allem gehören oft dazu.'),
  Milestone('brabbeln', '🎶', 'Sprache', 24, 44, 'Brabbelt Silben',
      '„Ba-ba-ba“, „da-da-da“: {name} reiht jetzt Silben aneinander und übt fleißig. Sprich und sing viel – {name} hört ganz genau zu.'),
  Milestone('sitzen', '🪑', 'Bewegung', 26, 40, 'Sitzt frei',
      '{name} kann bald oder schon ohne Hilfe sitzen und hat so beide Hände frei zum Spielen.'),
  Milestone('fremdeln', '🫣', 'Gefühle & Verstehen', 26, 40, 'Fremdelt',
      '{name} unterscheidet jetzt klar zwischen vertrauten und fremden Gesichtern und sucht bei Fremden deine Nähe. Das ist ein gutes Zeichen: Die Bindung zu dir ist stark.'),
  Milestone('objekt', '🙈', 'Gefühle & Verstehen', 32, 52, 'Weiß: Du bist nicht weg',
      '{name} fängt jetzt an zu verstehen, dass du nicht weg bist, wenn du aus dem Raum gehst – Menschen und Dinge gibt es weiter, auch wenn man sie nicht sieht. Kuckuck-Spiele machen jetzt riesigen Spaß! Manchmal fällt das Loslassen dadurch auch schwerer – ganz normal.'),
  Milestone('krabbeln', '🐛', 'Bewegung', 30, 48, 'Krabbelt',
      '{name} wird mobil! Ob Robben, Krabbeln oder Po-Rutschen – jedes Baby findet seinen eigenen Weg. Zeit, Steckdosen, Treppen und Kabel zu sichern. Manche Babys überspringen das Krabbeln auch ganz.'),
  Milestone('hochziehen', '🧗', 'Bewegung', 34, 48, 'Zieht sich zum Stehen hoch',
      '{name} zieht sich an Sofa, Tisch oder deinen Beinen hoch und steht stolz da. Wackelige Möbel jetzt lieber sichern.'),
  Milestone('pinzette', '🤏', 'Greifen & Sinne', 36, 52, 'Pinzettengriff',
      '{name} kann jetzt winzige Dinge zwischen Daumen und Zeigefinger greifen – Krümel, Erbsen, Fussel. Achtung bei allem, was verschluckt werden kann!'),
  Milestone('winken', '👋', 'Sprache', 36, 56, 'Winkt und klatscht',
      '{name} winkt zum Abschied, klatscht in die Hände und macht Gesten nach. Spiele wie „Backe, backe Kuchen“ sind jetzt der Hit.'),
  Milestone('moebel', '🛋️', 'Bewegung', 40, 56, 'Läuft an Möbeln entlang',
      '{name} hangelt sich an Möbeln entlang durchs Zimmer – das Laufen ist nicht mehr weit.'),
  Milestone('zeigen', '👉', 'Sprache', 40, 60, 'Zeigt auf Dinge',
      '{name} zeigt mit dem Finger auf Dinge, die spannend sind, und schaut dich dabei an. Benenne, was {name} zeigt – so wachsen die Wörter.'),
  Milestone('worte', '💬', 'Sprache', 40, 64, 'Erste Wörter',
      '„Mama“, „Papa“, „ba“ für Ball: {name} sagt die ersten Wörter mit Bedeutung. Freu dich über jeden Versuch und sag das Wort einfach richtig nach – ohne zu verbessern.'),
  Milestone('schritte', '👣', 'Bewegung', 44, 78, 'Erste freie Schritte',
      'Der große Moment: {name} macht die ersten Schritte ganz allein! Manche Kinder laufen schon mit 10 Monaten, andere erst mit 18 – beides ist völlig normal.'),
  Milestone('becher', '🥤', 'Essen & Alltag', 44, 72, 'Trinkt aus dem Becher',
      '{name} übt, aus einem offenen Becher zu trinken. Es geht noch einiges daneben – das gehört dazu.'),
  Milestone('loeffel', '🍽️', 'Essen & Alltag', 56, 90, 'Isst selbst mit dem Löffel',
      '{name} will selbst essen und versucht es mit Löffel und Fingern. Es wird gekleckert – und genau so lernt man es.'),
  Milestone('verstehen', '📚', 'Sprache', 56, 96, 'Versteht schon ganz viel',
      '{name} versteht viel mehr, als gesagt werden kann: „Hol mal den Ball“ klappt jetzt oft schon. Jeden Monat kommen neue Wörter dazu.'),
  Milestone('rennen', '🏃', 'Bewegung', 70, 110, 'Rennt und klettert',
      '{name} rennt, klettert und erkundet alles. Ab jetzt heißt es: Augen auf und Spielplatz statt Sofa.'),
  Milestone('saetze', '🗨️', 'Sprache', 78, 120, 'Zwei-Wort-Sätze',
      '„Ball haben“, „Papa weg“: {name} verbindet jetzt zwei Wörter zu kleinen Sätzen. Die Sprache explodiert förmlich.'),
  Milestone('selber', '✊', 'Gefühle & Verstehen', 78, 156, 'Will alles selber machen',
      '„Nein!“ und „Selber!“ – {name} entdeckt den eigenen Willen. Wutanfälle in dieser Phase sind anstrengend, aber ein wichtiger Entwicklungsschritt. Tief durchatmen hilft – vor allem dir. 😉'),
  Milestone('trocken', '🚽', 'Essen & Alltag', 104, 208, 'Wird trocken',
      'Irgendwann zwischen 2 und 4 Jahren wird {name} trocken – tagsüber meist früher als nachts. Das ist kein Wettrennen: Druck macht es eher schwerer.'),
];

List<Milestone> currentMilestones(
        Baby baby, Map<String, DateTime> done, DateTime now) =>
    milestones.where((m) {
      final w = ageInWeeks(baby.birthday, now);
      return w >= m.fromWeek && w <= m.toWeek && !done.containsKey(m.id);
    }).toList();

List<Milestone> soonMilestones(
        Baby baby, Map<String, DateTime> done, DateTime now) =>
    milestones.where((m) {
      final w = ageInWeeks(baby.birthday, now);
      return m.fromWeek > w && m.fromWeek <= w + 8 && !done.containsKey(m.id);
    }).toList();
