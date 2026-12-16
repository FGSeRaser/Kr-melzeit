import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../logic.dart';
import '../models.dart';
import '../store.dart';
import '../widgets.dart';

// ---------- Mahlzeit eintragen / bearbeiten ----------

class FeedingSheet extends StatefulWidget {
  final Feeding? existing;
  const FeedingSheet({super.key, this.existing});

  @override
  State<FeedingSheet> createState() => _FeedingSheetState();
}

class _FeedingSheetState extends State<FeedingSheet> {
  final store = AppStore.instance;
  final note = TextEditingController();
  late String kind;
  late int ml;
  int? minutes;
  String side = 'L';
  late DateTime time;
  Timer? _timer;
  DateTime? _timerStart;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final last = store.lastFeeding;
    final presets = store.settings.presets;
    kind = e?.kind ??
        (store.baby?.feeding == 'stillen' ? 'stillen' : (last?.kind ?? 'flasche'));
    ml = e?.ml ?? last?.ml ?? (presets.isNotEmpty ? presets.first : 60);
    minutes = e?.minutes;
    side = e?.side ?? 'L';
    time = e?.time ?? DateTime.now();
    note.text = e?.note ?? '';
  }

  @override
  void dispose() {
    _timer?.cancel();
    note.dispose();
    super.dispose();
  }

  void _toggleTimer() {
    final start = _timerStart;
    if (_timer != null && start != null) {
      final secs = DateTime.now().difference(start).inSeconds;
      _timer?.cancel();
      setState(() {
        _timer = null;
        minutes = max(1, (secs / 60).ceil());
      });
      return;
    }
    setState(() {
      _timerStart = DateTime.now();
      time = DateTime.now();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.existing == null ? 'Mahlzeit eintragen' : 'Mahlzeit bearbeiten',
            style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (widget.existing != null &&
              widget.existing!.meta.describe(widget.existing!.time).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(widget.existing!.meta.describe(widget.existing!.time),
                  style: t.bodySmall),
            ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'flasche', label: Text('🍼 Flasche')),
              ButtonSegment(value: 'muttermilch', label: Text('Abgepumpt')),
              ButtonSegment(value: 'stillen', label: Text('🤱 Stillen')),
            ],
            selected: {kind},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => kind = s.first),
          ),
          const SizedBox(height: 20),
          if (kind != 'stillen') ..._amountPart(context) else ..._breastPart(context),
          const SizedBox(height: 18),
          _timePart(context),
          const SizedBox(height: 14),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                hintText: 'Notiz (optional), z. B. „hat gespuckt“'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Speichern'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          if (widget.existing != null)
            TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eintrag löschen'),
            ),
        ],
      ),
    );
  }

  List<Widget> _amountPart(BuildContext context) {
    final big = Theme.of(context)
        .textTheme
        .displaySmall
        ?.copyWith(fontWeight: FontWeight.w900);
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            iconSize: 28,
            onPressed: () => setState(() => ml = max(0, ml - 5)),
            icon: const Icon(Icons.remove_rounded),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('$ml ml', style: big),
          ),
          IconButton.filledTonal(
            iconSize: 28,
            onPressed: () => setState(() => ml = min(400, ml + 5)),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      Slider(
        value: min(400, max(0, ml)).toDouble(),
        min: 0,
        max: 400,
        divisions: 80,
        label: '$ml ml',
        onChanged: (v) => setState(() => ml = v.round()),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final p in store.settings.presets)
            ChoiceChip(
              label: Text('$p ml'),
              selected: ml == p,
              onSelected: (_) => setState(() => ml = p),
            ),
        ],
      ),
    ];
  }

  List<Widget> _breastPart(BuildContext context) {
    final running = _timer != null;
    final start = _timerStart;
    final secs =
        running && start != null ? DateTime.now().difference(start).inSeconds : 0;
    final big = Theme.of(context)
        .textTheme
        .displaySmall
        ?.copyWith(fontWeight: FontWeight.w900);
    return [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'L', label: Text('Links')),
          ButtonSegment(value: 'R', label: Text('Rechts')),
          ButtonSegment(value: 'LR', label: Text('Beide')),
        ],
        selected: {side},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => side = s.first),
      ),
      const SizedBox(height: 16),
      Center(
        child: Text(
          running
              ? '${two(secs ~/ 60)}:${two(secs % 60)}'
              : (minutes == null ? '– Min' : '$minutes Min'),
          style: big,
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: _toggleTimer,
        icon: Icon(running ? Icons.stop_rounded : Icons.play_arrow_rounded),
        label: Text(running ? 'Stopp' : 'Stoppuhr starten'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      ),
      if (!running)
        Slider(
          value: (minutes ?? 0).toDouble(),
          min: 0,
          max: 60,
          divisions: 60,
          label: '${minutes ?? 0} Min',
          onChanged: (v) =>
              setState(() => minutes = v.round() == 0 ? null : v.round()),
        ),
    ];
  }

  Widget _timePart(BuildContext context) {
    final now = DateTime.now();
    final isNow = now.difference(time).inMinutes.abs() < 2;
    void ago(int m) =>
        setState(() => time = DateTime.now().subtract(Duration(minutes: m)));
    return KCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🕒 ', style: TextStyle(fontSize: 20)),
              Expanded(
                child: Text(
                  '${fmtDayLabel(time, now)}, ${fmtTime(time)} Uhr',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: _pickTime, child: const Text('Ändern')),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Jetzt'),
                selected: isNow,
                onSelected: (_) => setState(() => time = DateTime.now()),
              ),
              ActionChip(label: const Text('vor 15 Min'), onPressed: () => ago(15)),
              ActionChip(label: const Text('vor 30 Min'), onPressed: () => ago(30)),
              ActionChip(label: const Text('vor 1 Std'), onPressed: () => ago(60)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time),
      helpText: 'Uhrzeit der Mahlzeit',
    );
    if (picked == null) return;
    final now = DateTime.now();
    DateTime t;
    if (widget.existing != null) {
      t = DateTime(time.year, time.month, time.day, picked.hour, picked.minute);
    } else {
      t = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
      if (t.isAfter(now.add(const Duration(minutes: 5)))) {
        t = DateTime(now.year, now.month, now.day - 1, picked.hour, picked.minute);
      }
    }
    setState(() => time = t);
  }

  Future<void> _save() async {
    final start = _timerStart;
    if (_timer != null && start != null) {
      _timer?.cancel();
      _timer = null;
      minutes = max(1, (DateTime.now().difference(start).inSeconds / 60).ceil());
    }
    final breast = kind == 'stillen';
    final f = Feeding(
      id: widget.existing?.id ?? newId(),
      time: time,
      kind: kind,
      ml: breast ? null : ml,
      minutes: breast ? minutes : null,
      side: breast ? side : null,
      note: note.text.trim(),
    );
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (widget.existing == null) {
      await store.addFeeding(f);
    } else {
      await store.updateFeeding(f);
    }
    nav.pop();
    final next = store.nextFeedingTime;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(next == null
          ? 'Gespeichert ✓'
          : 'Gespeichert ✓  ·  Nächste Mahlzeit ca. ${fmtTime(next)} Uhr'),
    ));
  }

  Future<void> _delete() async {
    final e = widget.existing;
    if (e == null) return;
    final nav = Navigator.of(context);
    if (await confirm(context, 'Eintrag löschen?',
        '${e.label} um ${fmtTime(e.time)} Uhr wird gelöscht.')) {
      await store.deleteFeeding(e.id);
      nav.pop();
    }
  }
}

// ---------- Windel ----------

class DiaperSheet extends StatelessWidget {
  const DiaperSheet({super.key});

  @override
  Widget build(BuildContext context) {
    Widget choice(String emoji, String label, String kind) => Expanded(
          child: KCard(
            padding: const EdgeInsets.symmetric(vertical: 20),
            onTap: () async {
              final nav = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              await AppStore.instance.addDiaper(
                  Diaper(id: newId(), time: DateTime.now(), kind: kind));
              nav.pop();
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                  SnackBar(content: Text('$label eingetragen ✓')));
            },
            child: Column(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 34)),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Windel eintragen',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Wird mit der aktuellen Uhrzeit gespeichert.'),
          const SizedBox(height: 16),
          Row(children: [
            choice('💧', 'Nass', 'nass'),
            const SizedBox(width: 10),
            choice('💩', 'Voll', 'voll'),
            const SizedBox(width: 10),
            choice('💧💩', 'Beides', 'beides'),
          ]),
        ],
      ),
    );
  }
}

// ---------- Gewicht ----------

double? parseWeight(String s) {
  final cleaned =
      s.trim().replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), '');
  final v = double.tryParse(cleaned);
  if (v == null || v <= 0) return null;
  return v > 30 ? v / 1000 : v;
}

Future<void> showWeightDialog(BuildContext context) async {
  final ctrl = TextEditingController();
  final kg = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Gewicht eintragen ⚖️'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration:
            const InputDecoration(hintText: 'z. B. 4,2 (kg) oder 4200 (g)'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, parseWeight(ctrl.text)),
            child: const Text('Speichern')),
      ],
    ),
  );
  if (kg == null) return;
  await AppStore.instance
      .addWeight(WeightEntry(id: newId(), date: DateTime.now(), kg: kg));
}
