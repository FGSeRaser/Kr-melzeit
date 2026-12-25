import 'package:flutter/material.dart';

import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'onboarding.dart';

/// Farben, damit man die Babys (z. B. Zwillinge) auf einen Blick unterscheidet.
const babyColors = [KColors.peach, KColors.sky, KColors.mint, KColors.lavender, KColors.sun];

Color babyColor(String id) {
  final store = AppStore.instance;
  final i = store.babies.indexWhere((b) => b.id == id);
  return babyColors[(i < 0 ? 0 : i) % babyColors.length];
}

/// Umschalter zwischen den Babys – erscheint nur, wenn es mehr als eins gibt.
class BabyChips extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  const BabyChips({super.key, this.padding = const EdgeInsets.only(bottom: 12)});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    if (store.babies.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final b in store.babies)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: CircleAvatar(backgroundColor: babyColor(b.id), radius: 8),
                  label: Text(b.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: b.id == store.activeId,
                  onSelected: (_) => store.selectBaby(b.id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void showAddBaby(BuildContext context) => showKSheet(
      context,
      SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Weiteres Baby',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Z. B. für Zwillinge – jedes Baby bekommt eigene Mahlzeiten, '
                'Erinnerungen, U-Termine und eine eigene Entwicklungs-Reise.'),
            const SizedBox(height: 16),
            const BabyForm(addNew: true),
          ],
        ),
      ),
    );

void showEditBaby(BuildContext context, Baby b) => showKSheet(
      context,
      SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: BabyForm(existing: b),
      ),
    );

/// Liste aller Babys für „Mehr“: bearbeiten, auswählen, hinzufügen, löschen.
class BabiesCard extends StatelessWidget {
  const BabiesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final multi = store.babies.length > 1;
    return KCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final b in store.babies)
            ListTile(
              leading: EmojiBubble(emoji: '👶', color: babyColor(b.id)),
              title: Text(b.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('Geboren am ${fmtDate(b.birthday)} · '
                  '${b.feeding == 'flasche' ? 'Fläschchen' : b.feeding == 'stillen' ? 'Stillen' : 'Fläschchen & Stillen'}'
                  '${multi && b.id == store.activeId ? '\nGerade ausgewählt' : ''}'),
              isThreeLine: multi && b.id == store.activeId,
              onTap: () => showEditBaby(context, b),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.edit_outlined),
                  if (multi)
                    IconButton(
                      tooltip: 'Baby löschen',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(
                            context,
                            '${b.displayName} löschen?',
                            'Alle Mahlzeiten, Windeln, Gewichte, U-Termine und Entwicklungsschritte '
                                'von ${b.displayName} werden gelöscht – auch auf dem verbundenen Handy.',
                            ok: 'Löschen')) {
                          await store.deleteBaby(b.id);
                        }
                      },
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: OutlinedButton.icon(
              onPressed: () => showAddBaby(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Weiteres Baby (z. B. Zwilling)'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ),
        ],
      ),
    );
  }
}
