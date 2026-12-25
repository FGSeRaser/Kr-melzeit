import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'babies.dart';
import 'sheets.dart';
import 'update_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final baby = store.baby;
        if (baby == null) return const SizedBox();
        final now = DateTime.now();
        final assessment = FeedingLogic.assess(
          baby: baby,
          feedings: store.feedings,
          weightKg: store.latestWeight,
          now: now,
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const UpdateCard(),
            _Header(baby: baby, now: now),
            const SizedBox(height: 12),
            const BabyChips(),
            _NextMealCard(now: now),
            const SizedBox(height: 14),
            const _QuickAdd(),
            const SectionTitle('Wie läuft das Trinken?'),
            _AmpelCard(a: assessment, now: now),
            const SizedBox(height: 10),
            InfoNote(
              emoji: '🩺',
              text:
                  'Bei Fieber, wenn ${baby.displayName} sehr schlapp wirkt oder viel weniger nasse Windeln hat: '
                  'lieber direkt die Kinderarztpraxis anrufen – egal, was die Ampel zeigt.',
            ),
            const SectionTitle('Als Nächstes'),
            _UpNext(baby: baby, now: now),
            SectionTitle(
              'Heute',
              trailing: TextButton(
                onPressed: () => AppStore.tab.value = 1,
                child: const Text('Ganzer Verlauf'),
              ),
            ),
            EntryList(entries: store.entriesOn(now)),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final Baby baby;
  final DateTime now;
  const _Header({required this.baby, required this.now});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        const EmojiBubble(emoji: '👶', color: KColors.peach, size: 58),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting(now),
                  style: t.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              Text(ageSentence(baby, now),
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ],
    );
  }
}

class _NextMealCard extends StatelessWidget {
  final DateTime now;
  const _NextMealCard({required this.now});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final last = store.lastFeeding;
    final next = store.nextFeedingTime;
    final on = store.remindersOn;
    final t = Theme.of(context).textTheme;

    String big;
    String sub;
    if (last == null || next == null) {
      big = 'Bereit? 🍼';
      sub = 'Trag die erste Mahlzeit ein – dann rechnet Krümelzeit die nächste aus.';
    } else {
      big = 'ca. ${fmtTime(next)} Uhr';
      final diff = next.difference(now);
      sub = diff.isNegative ? 'fällig seit ${fmtDuration(diff)}' : 'in ${fmtDuration(diff)}';
      if (!sameDay(next, now)) sub = '$sub (${fmtDayLabel(next, now).toLowerCase()})';
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark(context)
              ? const [Color(0xFF6B4048), Color(0xFF45303D)]
              : const [KColors.peach, KColors.coral],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Nächste Mahlzeit',
                    style: TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(big,
                    style: t.headlineMedium?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w900)),
                Text(sub, style: t.bodyLarge?.copyWith(color: Colors.white)),
                if (last != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Letzte: ${sameDay(last.time, now) ? '' : '${fmtDayLabel(last.time, now)} '}'
                    '${fmtTime(last.time)} Uhr · ${last.amountText}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
                for (final other in store.babies.where((b) => b.id != store.activeId))
                  if (store.nextFeedingFor(other.id) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${other.displayName}: ca. ${fmtTime(store.nextFeedingFor(other.id)!)} Uhr',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              Material(
                color: Colors.white.withValues(alpha: on ? 0.95 : 0.25),
                shape: const CircleBorder(),
                child: IconButton(
                  iconSize: 30,
                  tooltip: on ? 'Erinnerung ausschalten' : 'Erinnerung einschalten',
                  onPressed: () => store.setRemindersOn(!on),
                  icon: Icon(
                    on ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
                    color: on ? KColors.coral : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(on ? 'Erinnerung\nan' : 'Erinnerung\naus',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd();

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

// Gewählte Zeit für den Schnell-Eintrag. Bleibt erhalten, solange die App offen ist
// (z. B. immer „vor 15 Min“, weil man meist erst nach dem Bäuerchen einträgt).
int _quickAgoMin = 0; // 0 = jetzt
DateTime? _quickFixed; // fest gewählte Uhrzeit (gilt nur für den nächsten Eintrag)

class _QuickAddState extends State<_QuickAdd> {
  DateTime get _quickTime =>
      _quickFixed ?? DateTime.now().subtract(Duration(minutes: _quickAgoMin));

  String get _quickLabel {
    final fixed = _quickFixed;
    if (fixed != null) return 'um ${fmtTime(fixed)} Uhr';
    if (_quickAgoMin == 0) return 'jetzt';
    return 'vor $_quickAgoMin Min';
  }

  Future<void> _pickQuickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_quickTime),
      helpText: 'Wann hat sie getrunken?',
    );
    if (picked == null) return;
    final now = DateTime.now();
    var t = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
    if (t.isAfter(now.add(const Duration(minutes: 5)))) {
      t = t.subtract(const Duration(days: 1));
    }
    setState(() => _quickFixed = t);
  }

  Future<void> _quick(
      BuildContext context, Future<Feeding> Function(DateTime at) add) async {
    final messenger = ScaffoldMessenger.of(context);
    final store = AppStore.instance;
    final f = await add(_quickTime);
    if (mounted) setState(() => _quickFixed = null);
    final next = store.nextFeedingTime;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('${f.isBreast ? f.label : f.amountText} um ${fmtTime(f.time)} Uhr eingetragen'
          '${next != null ? ' · nächste ca. ${fmtTime(next)}' : ''}'),
      action: SnackBarAction(
          label: 'Rückgängig', onPressed: () => store.deleteFeeding(f.id)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final baby = store.baby;
    final last = store.lastFeeding;
    final presets = store.presets;
    final breast = baby?.feeding == 'stillen' ||
        (baby?.feeding == 'beides' && last?.kind == 'stillen');
    final lastMl = last?.ml;

    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('⚡ Mit einem Tipp eintragen ($_quickLabel)',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Wann getrunken?', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final m in const [0, 10, 15, 20, 30])
                ChoiceChip(
                  label: Text(m == 0 ? 'Jetzt' : 'vor $m Min'),
                  selected: _quickFixed == null && _quickAgoMin == m,
                  onSelected: (_) => setState(() {
                    _quickFixed = null;
                    _quickAgoMin = m;
                  }),
                ),
              ChoiceChip(
                avatar: const Icon(Icons.schedule_rounded, size: 18),
                label: Text(_quickFixed == null
                    ? 'Uhrzeit …'
                    : '${fmtTime(_quickFixed!)} Uhr'),
                selected: _quickFixed != null,
                onSelected: (_) => _pickQuickTime(),
              ),
            ],
          ),
          const Divider(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!breast) ...[
                for (final p in presets)
                  ActionChip(
                    avatar: const Text('🍼'),
                    label: Text('$p ml'),
                    onPressed: () => _quick(context, (at) => store.quickBottle(p, at: at)),
                  ),
                if (lastMl != null && !presets.contains(lastMl))
                  ActionChip(
                    avatar: const Text('↺'),
                    label: Text('wie zuletzt ($lastMl ml)'),
                    onPressed: () => _quick(context, (at) => store.quickBottle(lastMl, at: at)),
                  ),
              ] else ...[
                ActionChip(
                  avatar: const Text('🤱'),
                  label: const Text('Links'),
                  onPressed: () => _quick(context, (at) => store.quickBreast('L', at: at)),
                ),
                ActionChip(
                  avatar: const Text('🤱'),
                  label: const Text('Rechts'),
                  onPressed: () => _quick(context, (at) => store.quickBreast('R', at: at)),
                ),
                ActionChip(
                  avatar: const Text('🤱'),
                  label: const Text('Beide'),
                  onPressed: () => _quick(context, (at) => store.quickBreast('LR', at: at)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showKSheet(context, const FeedingSheet()),
                  icon: const Text('🍼', style: TextStyle(fontSize: 18)),
                  label: const Text('Mahlzeit'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    textStyle: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SmallAction(
                emoji: '💧',
                label: 'Windel',
                onTap: () => showKSheet(context, const DiaperSheet()),
              ),
              const SizedBox(width: 8),
              _SmallAction(
                emoji: '⚖️',
                label: 'Gewicht',
                onTap: () => showWeightDialog(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  final String emoji;
  final String label;
  final VoidCallback onTap;
  const _SmallAction(
      {required this.emoji, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 74,
      height: 54,
      child: FilledButton.tonal(
        onPressed: onTap,
        style: FilledButton.styleFrom(padding: EdgeInsets.zero),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

Color ampelColor(Ampel a) => switch (a) {
      Ampel.gruen => KColors.green,
      Ampel.gelb => KColors.yellow,
      Ampel.orange => KColors.orange,
      Ampel.neutral => KColors.sky,
    };

class _AmpelCard extends StatelessWidget {
  final FeedingAssessment a;
  final DateTime now;
  const _AmpelCard({required this.a, required this.now});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final color = ampelColor(a.ampel);
    final today = store.feedings.where((f) => sameDay(f.time, now)).toList();
    final todayMl = today.fold<int>(0, (s, f) => s + (f.ml ?? 0));
    final wet = store.diapers.where((d) => sameDay(d.time, now) && d.isWet).length;
    final target = a.target;
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 10)
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(a.title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(a.text),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill('🍼 ${today.length}× heute', color: color),
              Pill('$todayMl ml heute', color: color),
              Pill('${a.last24} ml in 24 Std', color: color),
              if (target != null) Pill('Orientierung ~$target ml/Tag (${a.basis})'),
              Pill('💧 $wet nasse Windeln'),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpNext extends StatelessWidget {
  final Baby baby;
  final DateTime now;
  const _UpNext({required this.baby, required this.now});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final tiles = <Widget>[];

    final u = nextU(baby.birthday, store.uStatus, now);
    if (u != null) {
      tiles.add(_tile(context, '🩺', u.stateColor(now),
          '${u.exam.code} · ${u.stateText(now)}',
          'Zeitraum: ${u.windowText}${(u.status?.questions ?? const <Question>[]).isEmpty ? '' : '\n${questionSummary(u.status!.questions)}'}',
          2));
    }

    final appts = store.appointments.where((a) => a.when.isAfter(now)).toList()
      ..sort((a, b) => a.when.compareTo(b.when));
    if (appts.isNotEmpty) {
      final a = appts.first;
      tiles.add(_tile(context, '📅', KColors.sky, a.title,
          '${fmtDayLabel(a.when, now)}, ${fmtDate(a.when)} um ${fmtTime(a.when)} Uhr'
          '${a.questions.isEmpty ? '' : '\n${questionSummary(a.questions)}'}',
          2));
    }

    final current = currentMilestones(baby, store.milestonesDone, now);
    if (current.isNotEmpty) {
      final m = current.first;
      tiles.add(_tile(context, m.emoji, m.color, 'Gerade spannend: ${m.title}',
          m.textFor(baby.displayName), 3));
    }

    if (tiles.isEmpty) {
      return const KCard(child: Text('Gerade steht nichts an. Genießt die Zeit! 💛'));
    }
    return KCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: tiles),
    );
  }

  Widget _tile(BuildContext context, String emoji, Color color, String title,
      String subtitle, int tab) {
    return ListTile(
      leading: EmojiBubble(emoji: emoji, color: color),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => AppStore.tab.value = tab,
    );
  }
}

/// Liste von Mahlzeiten und Windeln (für Heute und Verlauf).
class EntryList extends StatelessWidget {
  final List<Object> entries;
  const EntryList({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const KCard(child: Text('Noch nichts eingetragen.'));
    }
    return KCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final e in entries)
            if (e is Feeding)
              ListTile(
                leading: EmojiBubble(
                    emoji: e.emoji,
                    color: e.isBreast ? KColors.lavender : KColors.peach,
                    size: 40),
                title: Text(e.amountText,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: _EntrySubtitle(
                    main: e.note.isEmpty ? e.label : '${e.label} · ${e.note}',
                    meta: e.meta.describe(e.time)),
                isThreeLine: e.meta.describe(e.time).isNotEmpty,
                trailing: Text(fmtTime(e.time),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                onTap: () => showKSheet(context, FeedingSheet(existing: e)),
              )
            else if (e is Diaper)
              ListTile(
                leading: EmojiBubble(emoji: e.emoji, color: KColors.sky, size: 40),
                title: Text(e.label),
                subtitle: e.meta.describe(e.time).isEmpty
                    ? null
                    : _EntrySubtitle(main: null, meta: e.meta.describe(e.time)),
                trailing: Text(fmtTime(e.time),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                onTap: () => showKSheet(context, DiaperSheet(existing: e)),
              ),
        ],
      ),
    );
  }
}

/// Untertitel eines Eintrags: Art/Notiz plus „Papa · hinzugefügt 11:55“.
class _EntrySubtitle extends StatelessWidget {
  final String? main;
  final String meta;
  const _EntrySubtitle({required this.main, required this.meta});

  @override
  Widget build(BuildContext context) {
    final m = main;
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m != null) Text(m, maxLines: 2, overflow: TextOverflow.ellipsis),
        if (meta.isNotEmpty) Text(meta, style: small),
      ],
    );
  }
}
