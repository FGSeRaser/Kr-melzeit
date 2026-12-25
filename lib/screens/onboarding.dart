import 'package:flutter/material.dart';

import '../logic.dart';
import '../models.dart';
import '../notifications.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'family.dart';
import 'sheets.dart';

/// Formular für Name, Geburtstag und Ernährung – genutzt beim Start und in den Einstellungen.
class BabyForm extends StatefulWidget {
  final Baby? existing;
  final bool firstStart;

  /// Weiteres Baby anlegen (z. B. Zwilling)
  final bool addNew;
  const BabyForm({super.key, this.existing, this.firstStart = false, this.addNew = false});

  @override
  State<BabyForm> createState() => _BabyFormState();
}

class _BabyFormState extends State<BabyForm> {
  final name = TextEditingController();
  final weight = TextEditingController();
  late DateTime birthday;
  String feeding = 'flasche';
  int interval = 180;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    name.text = e?.name ?? '';
    birthday = e?.birthday ?? dateOnly(DateTime.now());
    feeding = e?.feeding ?? 'flasche';
    interval = AppStore.instance.settings.dayIntervalMin;
  }

  @override
  void dispose() {
    name.dispose();
    weight.dispose();
    super.dispose();
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: birthday.isAfter(now) ? now : birthday,
      firstDate: DateTime(now.year - 6),
      lastDate: DateTime(now.year + 1),
      helpText: 'Geburtstag (oder errechneter Termin)',
    );
    if (d != null) setState(() => birthday = d);
  }

  Future<void> _save() async {
    final store = AppStore.instance;
    final nav = Navigator.of(context);
    final kg = parseWeight(weight.text);
    final night = interval >= 240 ? interval : interval + 60;
    if (widget.addNew) {
      final b = Baby(
        id: newId(),
        name: name.text.trim(),
        birthday: birthday,
        feeding: feeding,
        dayIntervalMin: interval,
        nightIntervalMin: night,
      );
      await store.addBaby(b);
      if (kg != null) {
        await store.addWeight(
            WeightEntry(id: newId(), date: DateTime.now(), kg: kg, babyId: b.id));
      }
      if (nav.canPop()) nav.pop();
      return;
    }
    if (widget.firstStart) {
      await store.updateSettings((s) {
        s.dayIntervalMin = interval;
        s.nightIntervalMin = night;
      });
      if (kg != null) {
        await store.addWeight(WeightEntry(id: newId(), date: DateTime.now(), kg: kg));
      }
      await Notifier.requestPermissions();
    }
    await store.setBaby(Baby(
        id: widget.existing?.id ?? mainBabyId,
        name: name.text.trim(),
        birthday: birthday,
        feeding: feeding));
    if (!widget.firstStart && nav.canPop()) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final label = t.titleSmall?.copyWith(fontWeight: FontWeight.w800);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Wie heißt euer Baby?', style: label),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Name (optional)'),
        ),
        const SizedBox(height: 18),
        Text('Geburtstag', style: label),
        const SizedBox(height: 8),
        KCard(
          onTap: _pickBirthday,
          child: Row(
            children: [
              const Text('🎂', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(fmtDate(birthday),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              const Text('Ändern'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('Wie trinkt euer Baby?', style: label),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'flasche', label: Text('🍼 Flasche')),
            ButtonSegment(value: 'stillen', label: Text('🤱 Stillen')),
            ButtonSegment(value: 'beides', label: Text('Beides')),
          ],
          selected: {feeding},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => feeding = s.first),
        ),
        if (widget.firstStart || widget.addNew) ...[
          const SizedBox(height: 18),
          Text('Aktuelles Gewicht', style: label),
          const SizedBox(height: 8),
          TextField(
            controller: weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                hintText: 'z. B. 3,4 kg oder 3400 g (optional, hilft bei der Einschätzung)'),
          ),
          const SizedBox(height: 18),
          Text('Wie oft ungefähr trinken? (für die Erinnerung)', style: label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in [120, 150, 180, 210, 240])
                ChoiceChip(
                  label: Text('alle ${fmtMinutes(m)}'),
                  selected: interval == m,
                  onSelected: (_) => setState(() => interval = m),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Kannst du später jederzeit ändern – auch getrennt für Tag und Nacht.',
              style: t.bodySmall),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          child: Text(widget.firstStart
              ? 'Los geht’s 💛'
              : widget.addNew
                  ? 'Baby hinzufügen 💛'
                  : 'Speichern'),
        ),
      ],
    );
  }
}

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Center(
              child: Container(
                width: 110,
                height: 110,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [KColors.peach, KColors.coral]),
                ),
                child: const Text('👶', style: TextStyle(fontSize: 56)),
              ),
            ),
            const SizedBox(height: 18),
            Text('Willkommen bei Krümelzeit',
                textAlign: TextAlign.center,
                style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(
              'Mahlzeiten, Erinnerungen, U-Termine und alles, was euer Baby gerade lernt – an einem Ort.',
              textAlign: TextAlign.center,
              style: t.bodyLarge,
            ),
            const SizedBox(height: 26),
            const BabyForm(firstStart: true),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => showJoinFamily(context),
              icon: const Icon(Icons.pin_outlined),
              label: const Text('Schon auf dem anderen Handy eingerichtet? Code eingeben'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            const SizedBox(height: 16),
            Text(
                'Die Daten bleiben auf diesem Handy – außer ihr verbindet zwei Handys unter „Mehr“.',
                textAlign: TextAlign.center,
                style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}
