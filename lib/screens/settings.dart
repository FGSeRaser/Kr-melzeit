import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic.dart';
import '../models.dart';
import '../notifications.dart';
import '../store.dart';
import '../theme.dart';
import '../version.dart';
import '../widgets.dart';
import 'update_card.dart';
import 'family.dart';
import 'babies.dart';
import 'onboarding.dart';
import 'privacy.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final baby = store.baby;
        if (baby == null) return const SizedBox();
        final s = store.settings;
        final plan = store.planFor(baby);
        Future<void> upd(void Function(AppSettings s) f) => store.updateSettings(f);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const PageHeader('Mehr', 'Alles so einstellen, wie es für euch passt'),

            // ---------- Baby ----------
            const SectionTitle('👶 Babys'),
            const BabiesCard(),

            // ---------- Mama & Papa ----------
            const SectionTitle('👨‍👩‍👧 Familie verbinden (Mama, Papa, Oma …)'),
            const FamilyCard(),

            // ---------- Schnellwahl ----------
            SectionTitle(store.babies.length > 1
                ? '⚡ Schnellwahl & Erinnerung für ${baby.displayName}'
                : '⚡ Schnellwahl-Mengen'),
            const BabyChips(),
            KCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Antippen zum Ändern, gedrückt halten zum Entfernen.'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < store.presets.length; i++)
                        GestureDetector(
                          onLongPress: () => store.updatePlan((b) => b.presets!.removeAt(i)),
                          child: ActionChip(
                            avatar: const Text('🍼'),
                            label: Text('${store.presets[i]} ml'),
                            onPressed: () async {
                              final v = await _askMl(context, store.presets[i]);
                              if (v != null) {
                                await store.updatePlan((b) => b.presets![i] = v);
                              }
                            },
                          ),
                        ),
                      if (store.presets.length < 6)
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Menge'),
                          onPressed: () async {
                            final v = await _askMl(context, null);
                            if (v != null) {
                              await store.updatePlan((b) => b.presets!.add(v));
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // ---------- Erinnerungen ----------
            const SectionTitle('⏰ Erinnerung an die nächste Mahlzeit'),
            KCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: store.remindersOn,
                    onChanged: (v) => store.setRemindersOn(v),
                    title: Text(
                        store.babies.length > 1
                            ? 'Erinnerungen für ${baby.displayName}'
                            : 'Erinnerungen',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(store.remindersOn ? 'An' : 'Aus'),
                  ),
                  const SizedBox(height: 4),
                  const Text('Wie soll erinnert werden?'),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'leise', label: Text('🔕 Leise')),
                      ButtonSegment(value: 'normal', label: Text('🔔 Normal')),
                      ButtonSegment(value: 'wecker', label: Text('⏰ Wecker')),
                    ],
                    selected: {s.reminderMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => upd((x) => x.reminderMode = v.first),
                  ),
                  const SizedBox(height: 16),
                  _Stepper(
                    label: '☀️ Abstand tagsüber',
                    value: fmtMinutes(plan.dayIntervalMin),
                    onMinus: () => store.updatePlan((b) => b.dayIntervalMin = (b.dayIntervalMin! - 15).clamp(30, 600).toInt()),
                    onPlus: () => store.updatePlan((b) => b.dayIntervalMin = (b.dayIntervalMin! + 15).clamp(30, 600).toInt()),
                  ),
                  _Stepper(
                    label: '🌙 Abstand nachts',
                    value: fmtMinutes(plan.nightIntervalMin),
                    onMinus: () => store.updatePlan((b) => b.nightIntervalMin = (b.nightIntervalMin! - 15).clamp(30, 720).toInt()),
                    onPlus: () => store.updatePlan((b) => b.nightIntervalMin = (b.nightIntervalMin! + 15).clamp(30, 720).toInt()),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('🌙 Nacht ist von – bis'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () async {
                            final v = await _askClock(context, s.nightStartMin, 'Nacht beginnt um');
                            if (v != null) await upd((x) => x.nightStartMin = v);
                          },
                          child: Text(fmtClock(s.nightStartMin)),
                        ),
                        const Text('–'),
                        TextButton(
                          onPressed: () async {
                            final v = await _askClock(context, s.nightEndMin, 'Nacht endet um');
                            if (v != null) await upd((x) => x.nightEndMin = v);
                          },
                          child: Text(fmtClock(s.nightEndMin)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Vorwarnung (z. B. um das Fläschchen vorzubereiten)'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final m in [0, 5, 10, 15, 30])
                        ChoiceChip(
                          label: Text(m == 0 ? 'keine' : '$m Min vorher'),
                          selected: s.preWarnMin == m,
                          onSelected: (_) => upd((x) => x.preWarnMin = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Abstand rechnen ab'),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Beginn der Mahlzeit')),
                      ButtonSegment(value: false, label: Text('Ende (Stillen)')),
                    ],
                    selected: {s.fromStart},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => upd((x) => x.fromStart = v.first),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Notifier.showTest(s.reminderMode),
                          icon: const Icon(Icons.notifications_outlined),
                          label: const Text('Test'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Notifier.requestPermissions();
                            await store.rescheduleAll();
                          },
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text('Erlaubnis'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const _PermissionHint(),
                ],
              ),
            ),

            // ---------- Termine ----------
            const SectionTitle('📅 Termine'),
            KCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: s.apptReminders,
                onChanged: (v) => upd((x) => x.apptReminders = v),
                title: const Text('An Termine erinnern'),
                subtitle: const Text('Am Vorabend um 18 Uhr'),
              ),
            ),

            // ---------- Darstellung ----------
            const SectionTitle('🎨 Darstellung'),
            KCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Dunkler Modus schont nachts die Augen – ideal fürs Fläschchen um 3 Uhr.'),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('Automatisch')),
                      ButtonSegment(value: 'hell', label: Text('☀️ Hell')),
                      ButtonSegment(value: 'dunkel', label: Text('🌙 Dunkel')),
                    ],
                    selected: {s.theme},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => upd((x) => x.theme = v.first),
                  ),
                ],
              ),
            ),

            // ---------- Daten ----------
            const SectionTitle('🗂️ Daten'),
            KCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ListTile(
                leading: const Icon(Icons.delete_forever_outlined),
                title: const Text('Alles zurücksetzen'),
                subtitle: const Text('Löscht alle Einträge auf diesem Handy'),
                onTap: () async {
                  if (await confirm(context, 'Wirklich alles löschen?',
                      'Alle Mahlzeiten, Termine, Entwicklungsschritte und Einstellungen werden gelöscht. Das kann nicht rückgängig gemacht werden.',
                      ok: 'Alles löschen')) {
                    await store.resetAll();
                  }
                },
              ),
            ),

            // ---------- Updates ----------
            const SectionTitle('🔄 Updates'),
            const UpdateCard(always: true),

            // ---------- Über ----------
            const SectionTitle('💛 Über Krümelzeit'),
            KCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Krümelzeit $appVersion',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 4),
                  const Text('Entwickelt von FGSeRaser'),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: () => launchUrl(Uri.parse('https://github.com/FGSeRaser'),
                        mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('github.com/FGSeRaser'),
                  ),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: () => openPrivacy(context),
                    icon: const Icon(Icons.privacy_tip_outlined),
                    label: const Text('Datenschutzerklärung'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Krümelzeit ist ein Tagebuch und gibt grobe Orientierung. Es ersetzt keine Beratung durch Hebamme oder Kinderarzt.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static Future<int?> _askMl(BuildContext context, int? current) async {
    final ctrl = TextEditingController(text: current?.toString() ?? '');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Menge in ml'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'ml'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text.trim());
              Navigator.pop(ctx, v == null || v <= 0 ? null : v.clamp(5, 400).toInt());
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  static Future<int?> _askClock(BuildContext context, int current, String help) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: help,
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }
}

class _Stepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  const _Stepper(
      {required this.label, required this.value, required this.onMinus, required this.onPlus});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          IconButton.filledTonal(onPressed: onMinus, icon: const Icon(Icons.remove_rounded)),
          SizedBox(
            width: 92,
            child: Text(value,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          IconButton.filledTonal(onPressed: onPlus, icon: const Icon(Icons.add_rounded)),
        ],
      ),
    );
  }
}

class _PermissionHint extends StatelessWidget {
  const _PermissionHint();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<bool>>(
      future: Future.wait([Notifier.notificationsAllowed(), Notifier.canExact()]),
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) return const SizedBox();
        if (d[0] && d[1]) {
          return const Text('✅ Benachrichtigungen und genaue Uhrzeit sind erlaubt.');
        }
        return Text(
          !d[0]
              ? '⚠️ Benachrichtigungen sind aus. Tippe auf „Erlaubnis“.'
              : '⚠️ „Wecker & Erinnerungen“ ist nicht erlaubt – die Erinnerung kann sich dann um ein paar Minuten verspäten. Tippe auf „Erlaubnis“.',
        );
      },
    );
  }
}
