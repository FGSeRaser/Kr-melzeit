import 'dart:math';

import 'package:flutter/material.dart';

import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';
import 'babies.dart';
import 'sheets.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final days = [for (var i = 6; i >= 0; i--) addDays(now, -i)];
        final totals = [for (final d in days) store.dayTotal(d)];

        final dayGroups = <Widget>[];
        for (var i = 0; i < 30; i++) {
          final day = addDays(now, -i);
          final entries = store.entriesOn(day);
          if (entries.isEmpty) continue;
          final feeds = entries.whereType<Feeding>().length;
          final diapers = entries.whereType<Diaper>().length;
          final ml = store.dayTotal(day);
          dayGroups.add(Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              '${fmtDayLabel(day, now)}  ·  $ml ml  ·  $feeds Mahlzeiten  ·  $diapers Windeln',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ));
          dayGroups.add(EntryList(entries: entries));
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const PageHeader('Verlauf', 'Die letzten Tage auf einen Blick'),
            const BabyChips(),
            KCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('🍼 Trinkmenge pro Tag (ml)',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  _Bars(days: days, totals: totals),
                ],
              ),
            ),
            SectionTitle(
              '⚖️ Gewicht',
              trailing: TextButton.icon(
                onPressed: () => showWeightDialog(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Eintragen'),
              ),
            ),
            const _WeightCard(),
            const SectionTitle('📖 Tagebuch'),
            if (dayGroups.isEmpty)
              const InfoNote(
                  emoji: '✏️',
                  text: 'Hier erscheinen alle Mahlzeiten und Windeln der letzten 30 Tage.')
            else
              ...dayGroups,
          ],
        );
      },
    );
  }
}

class _Bars extends StatelessWidget {
  final List<DateTime> days;
  final List<int> totals;
  const _Bars({required this.days, required this.totals});

  @override
  Widget build(BuildContext context) {
    final maxV = max(1, totals.fold<int>(0, (a, b) => a > b ? a : b));
    return SizedBox(
      height: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(totals[i] == 0 ? '' : '${totals[i]}',
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Container(
                      height: max(4.0, 115.0 * totals[i] / maxV),
                      decoration: BoxDecoration(
                        color: i == days.length - 1
                            ? KColors.coral
                            : KColors.peach.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      i == days.length - 1 ? 'Heute' : wochentage[days[i].weekday - 1],
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WeightCard extends StatelessWidget {
  const _WeightCard();

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final w = store.weights;
    if (w.isEmpty) {
      return const KCard(
        child: Text(
            'Noch kein Gewicht eingetragen. Mit dem Gewicht kann Krümelzeit die Trinkmenge besser einschätzen.'),
      );
    }
    final recent = w.reversed.take(6).toList();
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (w.length >= 2)
            SizedBox(
              height: 130,
              width: double.infinity,
              child: CustomPaint(
                painter: _WeightPainter(w, Theme.of(context).colorScheme.primary),
              ),
            ),
          if (w.length >= 2) const SizedBox(height: 8),
          for (final e in recent)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Text('⚖️', style: TextStyle(fontSize: 20)),
              title: Text(fmtKg(e.kg),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              trailing: Text(fmtDate(e.date)),
              onLongPress: () async {
                if (await confirm(context, 'Gewicht löschen?',
                    '${fmtKg(e.kg)} vom ${fmtDate(e.date)} wird gelöscht.')) {
                  await store.deleteWeight(e.id);
                }
              },
            ),
          Text('Gedrückt halten zum Löschen',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _WeightPainter extends CustomPainter {
  final List<WeightEntry> w;
  final Color color;
  _WeightPainter(this.w, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (w.length < 2) return;
    final t0 = w.first.date.millisecondsSinceEpoch.toDouble();
    final t1 = w.last.date.millisecondsSinceEpoch.toDouble();
    final kgs = w.map((e) => e.kg).toList();
    final minKg = kgs.reduce((a, b) => a < b ? a : b);
    final maxKg = kgs.reduce((a, b) => a > b ? a : b);
    final span = (t1 - t0) == 0 ? 1.0 : (t1 - t0);
    final kSpan = (maxKg - minKg) == 0 ? 1.0 : (maxKg - minKg);

    Offset pt(WeightEntry e) => Offset(
          10 + (size.width - 20) * (e.date.millisecondsSinceEpoch - t0) / span,
          size.height - 10 - (size.height - 20) * (e.kg - minKg) / kSpan,
        );

    final first = pt(w.first);
    final path = Path()..moveTo(first.dx, first.dy);
    for (final e in w.skip(1)) {
      final p = pt(e);
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final dot = Paint()..color = color;
    for (final e in w) {
      canvas.drawCircle(pt(e), 4.5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _WeightPainter oldDelegate) => true;
}
