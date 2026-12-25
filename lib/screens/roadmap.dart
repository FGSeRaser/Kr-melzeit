import 'package:flutter/material.dart';

import '../data.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'babies.dart';

class RoadmapScreen extends StatelessWidget {
  const RoadmapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final baby = store.baby;
        if (baby == null) return const SizedBox();
        final now = DateTime.now();
        final name = baby.displayName;
        final week = ageInWeeks(baby.birthday, now);
        final current = currentMilestones(baby, store.milestonesDone, now);
        final soon = soonMilestones(baby, store.milestonesDone, now);
        final doneCount = store.milestonesDone.length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            PageHeader('Entwicklung',
                'Was ${name == 'Dein Baby' ? 'dein Baby' : name} gerade alles lernt'),
            const BabyChips(),
            _AgeHero(baby: baby, now: now, week: week, doneCount: doneCount),
            const SizedBox(height: 12),
            const InfoNote(
              emoji: '💛',
              color: KColors.peach,
              text: 'Jedes Kind hat sein eigenes Tempo. Die Zeitangaben sind grobe Richtwerte – '
                  'manche Babys sind früher dran, manche später, und manche überspringen einen Schritt ganz. '
                  'Wenn dich etwas beschäftigt, sprich es bei der nächsten U-Untersuchung an.',
            ),
            const SectionTitle('🌟 Gerade spannend'),
            if (current.isEmpty)
              KCard(
                child: Text(soon.isEmpty
                    ? 'Alles, was in diesem Alter typisch ist, ist schon abgehakt – toll! 🎉'
                    : 'Gerade ist eine kleine Pause – unter „Bald“ siehst du, was als Nächstes kommt.'),
              )
            else
              for (final m in current)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _Highlight(m: m, name: name),
                ),
            if (soon.isNotEmpty) ...[
              const SectionTitle('🔜 Bald'),
              for (final m in soon)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: KCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => showKSheet(context, MilestoneSheet(m: m)),
                    child: Row(children: [
                      EmojiBubble(emoji: m.emoji, color: m.color, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(m.title,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Pill(m.rangeText, color: m.color),
                    ]),
                  ),
                ),
            ],
            const SectionTitle('🗺️ Die ganze Reise'),
            for (var i = 0; i < milestones.length; i++)
              _TimelineTile(
                m: milestones[i],
                week: week,
                achieved: store.milestonesDone[milestones[i].id],
                isLast: i == milestones.length - 1,
              ),
          ],
        );
      },
    );
  }
}

class _AgeHero extends StatelessWidget {
  final Baby baby;
  final DateTime now;
  final int week;
  final int doneCount;
  const _AgeHero(
      {required this.baby, required this.now, required this.week, required this.doneCount});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark(context)
              ? const [Color(0xFF2F4A44), Color(0xFF2A3346)]
              : const [KColors.mint, KColors.sky],
        ),
      ),
      child: Row(
        children: [
          const Text('🌱', style: TextStyle(fontSize: 44)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ageSentence(baby, now),
                    style: t.titleLarge?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('Lebenswoche ${week + 1} · $doneCount Schritte geschafft',
                    style: const TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> markMilestone(BuildContext context, Milestone m) async {
  final store = AppStore.instance;
  final baby = store.baby;
  if (baby == null) return;
  final now = DateTime.now();
  final first = dateOnly(baby.birthday).isAfter(now) ? dateOnly(now) : dateOnly(baby.birthday);
  final messenger = ScaffoldMessenger.of(context);
  final date = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: first,
    lastDate: now,
    helpText: 'Wann hat ${baby.displayName} das geschafft?',
  );
  if (date == null) return;
  await store.setMilestone(m.id, date);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
      content: Text('🎉 Juhu! ${baby.displayName}: „${m.title}“ geschafft!')));
}

class _Highlight extends StatelessWidget {
  final Milestone m;
  final String name;
  const _Highlight({required this.m, required this.name});

  @override
  Widget build(BuildContext context) {
    return KCard(
      color: m.color.withValues(alpha: isDark(context) ? 0.18 : 0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EmojiBubble(emoji: m.emoji, color: m.color, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w900)),
                    Text('${m.category} · ${m.rangeText}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(m.textFor(name), style: const TextStyle(fontSize: 15.5, height: 1.4)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: () => markMilestone(context, m),
              child: const Text('Geschafft! 🎉'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  final Milestone m;
  final int week;
  final DateTime? achieved;
  final bool isLast;
  const _TimelineTile(
      {required this.m, required this.week, required this.achieved, required this.isLast});

  @override
  Widget build(BuildContext context) {
    final a = achieved;
    final isCurrent = a == null && week >= m.fromWeek && week <= m.toWeek;
    final isPast = a == null && week > m.toWeek;
    final lineColor = Theme.of(context).colorScheme.outlineVariant;

    Widget dot;
    if (a != null) {
      dot = Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(color: KColors.green, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
      );
    } else if (isCurrent) {
      dot = Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: KColors.coral,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: KColors.coral.withValues(alpha: 0.5), blurRadius: 8)],
        ),
      );
    } else {
      dot = Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isPast ? lineColor : Colors.transparent,
          border: Border.all(color: lineColor, width: 2),
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                const SizedBox(height: 18),
                dot,
                if (!isLast)
                  Expanded(child: Container(width: 2, color: lineColor)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KCard(
                padding: const EdgeInsets.all(12),
                color: isCurrent ? m.color.withValues(alpha: 0.22) : null,
                onTap: () => showKSheet(context, MilestoneSheet(m: m)),
                child: Row(
                  children: [
                    Text(m.emoji, style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.title,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            a != null ? 'Geschafft am ${fmtDate(a)} 🎉' : m.rangeText,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (isCurrent) const Pill('jetzt', color: KColors.coral),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MilestoneSheet extends StatelessWidget {
  final Milestone m;
  const MilestoneSheet({super.key, required this.m});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final name = store.baby?.displayName ?? 'Dein Baby';
        final a = store.milestonesDone[m.id];
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: EmojiBubble(emoji: m.emoji, color: m.color, size: 84)),
              const SizedBox(height: 12),
              Text(m.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [Pill(m.category, color: m.color), Pill(m.rangeText, color: m.color)],
              ),
              const SizedBox(height: 16),
              Text(m.textFor(name), style: const TextStyle(fontSize: 16, height: 1.45)),
              const SizedBox(height: 20),
              if (a != null) ...[
                KCard(
                  color: KColors.green.withValues(alpha: 0.2),
                  child: Text('🎉 Geschafft am ${fmtDate(a)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                TextButton(
                  onPressed: () => store.unsetMilestone(m.id),
                  child: const Text('Doch noch nicht – zurücksetzen'),
                ),
              ] else
                FilledButton(
                  onPressed: () => markMilestone(context, m),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                  child: const Text('Geschafft! 🎉'),
                ),
            ],
          ),
        );
      },
    );
  }
}
