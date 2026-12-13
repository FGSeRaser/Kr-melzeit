import 'package:flutter/material.dart';

import '../data.dart';
import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class AppointmentsScreen extends StatelessWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final baby = store.baby;
        if (baby == null) return const SizedBox();
        final now = DateTime.now();
        final us = uTimeline(baby.birthday, store.uStatus);
        final appts = [...store.appointments]..sort((a, b) => a.when.compareTo(b.when));
        final cutoff = now.subtract(const Duration(hours: 2));
        final upcoming = appts.where((a) => !a.when.isBefore(cutoff)).toList();
        final past = appts.where((a) => a.when.isBefore(cutoff)).toList().reversed.toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const PageHeader('Termine', 'Vorsorge und alles, was ansteht'),
            SectionTitle(
              '📅 Eigene Termine',
              trailing: FilledButton.tonalIcon(
                onPressed: () => showKSheet(context, const AppointmentSheet()),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Termin'),
              ),
            ),
            if (upcoming.isEmpty)
              const KCard(
                child: Text(
                    'Keine Termine geplant. Hebamme, Kinderarzt, Impfung? Einfach mit „Termin“ hinzufügen.'),
              )
            else
              KCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  for (final a in upcoming) _ApptTile(a: a, now: now),
                ]),
              ),
            const SectionTitle('🩺 Vorsorge-Untersuchungen (U-Heft)'),
            for (final u in us)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _UCard(u: u, now: now),
              ),
            const InfoNote(
              emoji: '📒',
              text: 'Die Zeiträume richten sich nach dem gelben Kinder-Untersuchungsheft. '
                  'Den genauen Termin machst du mit eurer Kinderarztpraxis aus – und trägst ihn hier ein, '
                  'dann erinnert dich Krümelzeit am Vorabend.',
            ),
            if (past.isNotEmpty) ...[
              const SectionTitle('Vergangene Termine'),
              Opacity(
                opacity: 0.65,
                child: KCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final a in past) _ApptTile(a: a, now: now),
                  ]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ApptTile extends StatelessWidget {
  final CustomAppointment a;
  final DateTime now;
  const _ApptTile({required this.a, required this.now});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const EmojiBubble(emoji: '📅', color: KColors.sky),
      title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        '${fmtDayLabel(a.when, now)}, ${fmtDate(a.when)} · ${fmtTime(a.when)} Uhr'
        '${a.note.isEmpty ? '' : '\n${a.note}'}',
      ),
      trailing: Icon(a.remind ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
      onTap: () => showKSheet(context, AppointmentSheet(existing: a)),
    );
  }
}

class _UCard extends StatelessWidget {
  final UInfo u;
  final DateTime now;
  const _UCard({required this.u, required this.now});

  @override
  Widget build(BuildContext context) {
    final c = u.stateColor(now);
    final state = u.state(now);
    final note = u.status?.note ?? '';
    return KCard(
      onTap: () => showKSheet(context, USheet(u: u)),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(u.exam.code,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u.exam.when, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(u.windowText, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(
                  u.stateText(now),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: state == 'vorbei' ? null : HSLColor.fromColor(c).withLightness(isDark(context) ? 0.7 : 0.38).toColor(),
                  ),
                ),
                if (note.isNotEmpty)
                  Text('📝 $note', maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial,
    {String help = 'Datum wählen'}) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(now.year - 6),
    lastDate: DateTime(now.year + 7),
    helpText: help,
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
    helpText: 'Uhrzeit wählen',
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

// ---------- U-Untersuchung bearbeiten ----------

class USheet extends StatefulWidget {
  final UInfo u;
  const USheet({super.key, required this.u});

  @override
  State<USheet> createState() => _USheetState();
}

class _USheetState extends State<USheet> {
  DateTime? when;
  bool done = false;
  final note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final s = widget.u.status;
    when = s?.when;
    done = s?.done ?? false;
    note.text = s?.note ?? '';
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final t = Theme.of(context).textTheme;
    final w = when;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${u.exam.code} – Vorsorge',
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${u.exam.when} · ${u.windowText}'),
          const SizedBox(height: 12),
          InfoNote(emoji: '💡', text: u.exam.info),
          const SizedBox(height: 16),
          KCard(
            child: Row(
              children: [
                const Text('📅', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    w == null
                        ? 'Noch kein Termin eingetragen'
                        : '${fmtDate(w)} um ${fmtTime(w)} Uhr',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (w != null)
                  IconButton(
                      onPressed: () => setState(() => when = null),
                      icon: const Icon(Icons.close_rounded)),
                TextButton(
                  onPressed: () async {
                    final now = DateTime.now();
                    var initial = w ?? (u.start.isAfter(now) ? u.start : now);
                    initial = DateTime(initial.year, initial.month, initial.day,
                        w?.hour ?? 9, w?.minute ?? 0);
                    final picked = await pickDateTime(context, initial,
                        help: 'Termin für ${u.exam.code}');
                    if (picked != null) setState(() => when = picked);
                  },
                  child: Text(w == null ? 'Eintragen' : 'Ändern'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: done,
            onChanged: (v) => setState(() => done = v),
            title: const Text('Erledigt ✓'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          TextField(
            controller: note,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                hintText: 'Notizen, z. B. Gewicht, Größe, was der Arzt gesagt hat'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () async {
              final nav = Navigator.of(context);
              await AppStore.instance.setU(u.exam.code,
                  UStatus(when: when, done: done, note: note.text.trim()));
              nav.pop();
            },
            icon: const Icon(Icons.check_rounded),
            label: const Text('Speichern'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          ),
        ],
      ),
    );
  }
}

// ---------- Eigener Termin ----------

class AppointmentSheet extends StatefulWidget {
  final CustomAppointment? existing;
  const AppointmentSheet({super.key, this.existing});

  @override
  State<AppointmentSheet> createState() => _AppointmentSheetState();
}

class _AppointmentSheetState extends State<AppointmentSheet> {
  final title = TextEditingController();
  final note = TextEditingController();
  late DateTime when;
  bool remind = true;

  static const suggestions = [
    'Hebamme',
    'Kinderarzt',
    'Impfung',
    'Babyschwimmen',
    'Krabbelgruppe',
    'Babymassage',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final tomorrow = addDays(DateTime.now(), 1);
    when = e?.when ?? DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10, 0);
    title.text = e?.title ?? '';
    note.text = e?.note ?? '';
    remind = e?.remind ?? true;
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.existing == null ? 'Neuer Termin' : 'Termin bearbeiten',
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(
            controller: title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Was steht an?'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in suggestions)
                ActionChip(
                  label: Text(s),
                  onPressed: () => setState(() => title.text = s),
                ),
            ],
          ),
          const SizedBox(height: 14),
          KCard(
            onTap: () async {
              final picked = await pickDateTime(context, when, help: 'Wann ist der Termin?');
              if (picked != null) setState(() => when = picked);
            },
            child: Row(
              children: [
                const Text('🕒', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${fmtDayLabel(when)}, ${fmtDate(when)} um ${fmtTime(when)} Uhr',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Text('Ändern'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: note,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Notiz (optional)'),
          ),
          SwitchListTile(
            value: remind,
            onChanged: (v) => setState(() => remind = v),
            title: const Text('Erinnern (am Vorabend)'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Speichern'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          ),
          if (widget.existing != null)
            TextButton.icon(
              onPressed: () async {
                final e = widget.existing;
                if (e == null) return;
                final nav = Navigator.of(context);
                if (await confirm(context, 'Termin löschen?', '„${e.title}“ wird gelöscht.')) {
                  await AppStore.instance.deleteAppointment(e);
                  nav.pop();
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Termin löschen'),
            ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final text = title.text.trim();
    final nav = Navigator.of(context);
    await AppStore.instance.saveAppointment(CustomAppointment(
      id: widget.existing?.id ?? newId(),
      title: text.isEmpty ? 'Termin' : text,
      when: when,
      note: note.text.trim(),
      remind: remind,
    ));
    nav.pop();
  }
}
