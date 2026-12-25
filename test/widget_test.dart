import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kruemelzeit/updater.dart';
import 'package:kruemelzeit/version.dart';
import 'package:kruemelzeit/data.dart';
import 'package:kruemelzeit/logic.dart';
import 'package:kruemelzeit/models.dart';
import 'package:kruemelzeit/sync.dart';

void main() {
  test('Alter wird verständlich angezeigt', () {
    expect(ageText(DateTime(2026, 1, 1), DateTime(2026, 3, 5)), '2 Monate und 4 Tage');
    expect(ageText(DateTime(2026, 1, 1), DateTime(2026, 1, 16)), '2 Wochen und 1 Tag');
  });

  test('Nächste Mahlzeit: 20 ml um 0:15, nachts 4 Std → 4:15', () {
    final s = AppSettings(nightIntervalMin: 240);
    final f = Feeding(id: '1', time: DateTime(2026, 12, 13, 0, 15), kind: 'flasche', ml: 20);
    expect(FeedingLogic.nextFeeding(f, s), DateTime(2026, 12, 13, 4, 15));
  });

  test('Einmal wenig getrunken → kein Alarm, nur gelb', () {
    final baby = Baby(name: 'Mia', birthday: DateTime(2026, 10, 1));
    final now = DateTime(2026, 12, 13, 20, 0);
    final feeds = <Feeding>[];
    for (var d = 5; d >= 1; d--) {
      for (var h = 0; h < 6; h++) {
        feeds.add(Feeding(id: '$d$h', time: DateTime(2026, 12, 13 - d, 2 + h * 4), kind: 'flasche', ml: 130));
      }
    }
    feeds.add(Feeding(id: 'x', time: DateTime(2026, 12, 13, 8), kind: 'flasche', ml: 60));
    final a = FeedingLogic.assess(baby: baby, feedings: feeds, weightKg: 5.0, now: now);
    expect(a.ampel, isNot(Ampel.orange));
  });

  test('U2-Zeitraum: 3.–10. Lebenstag', () {
    final b = DateTime(2026, 12, 1);
    final u2 = uExams.firstWhere((e) => e.code == 'U2');
    expect(u2.start(b), DateTime(2026, 12, 3));
    expect(u2.end(b), DateTime(2026, 12, 10));
  });

  test('Roadmap-Texte nutzen den Namen', () {
    final m = milestones.firstWhere((e) => e.id == 'objekt');
    expect(m.textFor('Mia').startsWith('Mia fängt jetzt an zu verstehen'), isTrue);
  });

  test('Familien-Code wird lesbar angezeigt und tolerant eingelesen', () {
    expect(SyncService.formatCode('ABCDEFGH2345'), 'ABCD-EFGH-2345');
    expect(SyncService.normalizeCode(' abcd-efgh 2345 '), 'ABCDEFGH2345');
    expect(SyncService.validCode('ABCDEFGH2345'), isTrue);
    expect(SyncService.validCode('ABCD'), isFalse);
  });

  test('Tippfehler-Varianten 2/Z werden mit ausprobiert', () {
    final v = SyncService.codeVariants('N222JRUMBTTJ');
    expect(v.first, 'N222JRUMBTTJ');
    expect(v, contains('NZZZJRUMBTTJ'));
    expect(v, contains('N222JRVMBTTJ'));
    expect(v.length, lessThanOrEqualTo(32));
  });

  test('Wer/wann eingetragen wird angezeigt', () {
    final m = EntryMeta(createdAt: DateTime(2026, 12, 16, 11, 55), by: 'Papa');
    expect(m.describe(DateTime(2026, 12, 16, 11, 53)), 'Papa · hinzugefügt 11:55');
    final f = Feeding(id: '1', time: DateTime(2026, 12, 16, 11, 53), kind: 'flasche', ml: 70, meta: m);
    final back = Feeding.fromJson(f.toJson());
    expect(back.meta.by, 'Papa');
    expect(back.meta.createdAt, DateTime(2026, 12, 16, 11, 55));
  });

  test('Fragen bleiben beim Speichern erhalten', () {
    final u = UStatus(questions: [Question(text: 'Trinkt sie genug?', by: 'Mama')]);
    final back = UStatus.fromJson(u.toJson());
    expect(back.questions.single.text, 'Trinkt sie genug?');
    expect(back.questions.single.by, 'Mama');
    expect(UStatus.fromJson({}).questions, isEmpty);
  });

  test('App-Version passt zur pubspec.yaml', () {
    final pub = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(pub);
    expect(m?.group(1), appVersion);
  });

  test('Update-Vergleich', () {
    expect(Updater.isNewer('v1.4.1-build12', '1.4.0'), isTrue);
    expect(Updater.isNewer('v1.4.0-build12', '1.4.0'), isFalse);
    expect(Updater.isNewer('v1.3.9-build12', '1.4.0'), isFalse);
    expect(Updater.isNewer('v2.0.0-build1', '1.9.9'), isTrue);
  });

  test('Mehrere Babys: Id und Fütter-Plan bleiben erhalten', () {
    final b = Baby(id: 'x1', name: 'Noah', birthday: DateTime(2026, 12, 10), dayIntervalMin: 150, presets: [30, 50]);
    final back = Baby.fromJson(b.toJson());
    expect(back.id, 'x1');
    expect(back.dayIntervalMin, 150);
    expect(back.presets, [30, 50]);
    // Alte Daten ohne Id gehören zum ersten Baby
    expect(Baby.fromJson({'name': 'Malia', 'birthday': '2026-12-10T00:00:00.000'}).id, mainBabyId);
    expect(Feeding.fromJson({'id': '1', 'time': '2026-12-16T11:53:00.000', 'kind': 'flasche'}).babyId, mainBabyId);
  });
}
