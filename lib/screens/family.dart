// Mama & Papa verbinden – Oberfläche
// Von FGSeRaser · https://github.com/FGSeRaser

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'privacy.dart';

/// Karte unter „Mehr“: Verbindung anlegen, beitreten, Status, trennen.
class FamilyCard extends StatelessWidget {
  const FamilyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = SyncService.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (!sync.configured) {
          return const KCard(
            child: Row(
              children: [
                EmojiBubble(emoji: '👨‍👩‍👧', color: KColors.sky),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                      'Die Verbindung zwischen zwei Handys ist in dieser Version noch nicht eingerichtet.'),
                ),
              ],
            ),
          );
        }
        if (!sync.connected) return const _NotConnected();
        return const _Connected();
      },
    );
  }
}

class _NotConnected extends StatelessWidget {
  const _NotConnected();

  @override
  Widget build(BuildContext context) {
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              EmojiBubble(emoji: '👨‍👩‍👧', color: KColors.sky),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Verbindet zwei Handys: Beide tragen ein, beide sehen alle Einträge – auch unterwegs.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => showCreateFamily(context),
            icon: const Icon(Icons.add_link_rounded),
            label: const Text('Verbindung erstellen'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showJoinFamily(context),
            icon: const Icon(Icons.pin_outlined),
            label: const Text('Code vom anderen Handy eingeben'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
        ],
      ),
    );
  }
}

class _Connected extends StatelessWidget {
  const _Connected();

  @override
  Widget build(BuildContext context) {
    final sync = SyncService.instance;
    final t = Theme.of(context).textTheme;
    final last = sync.lastSync;
    final err = sync.error;
    String status;
    final dur = sync.lastDuration;
    final durText = dur == null
        ? ''
        : ' (${(dur.inMilliseconds / 1000).toStringAsFixed(1).replaceAll('.', ',')} s)';
    if (sync.showBusy) {
      status = 'Gleiche ab …';
    } else if (sync.uploaded) {
      status = 'Alles abgeglichen ✓ · ${fmtTime(last!)} Uhr$durText';
    } else if (err != null) {
      status = err;
    } else if (last != null) {
      status = 'Zuletzt abgeglichen: ${fmtDayLabel(last, DateTime.now())}, ${fmtTime(last!)} Uhr';
    } else {
      status = 'Noch nicht abgeglichen';
    }
    if (sync.pendingCount > 0 && !sync.showBusy) {
      status += ' · ${sync.pendingCount} warten auf Upload';
    }
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const EmojiBubble(emoji: '✅', color: KColors.mint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Verbunden – dieses Handy: ${sync.who}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(status, style: t.bodySmall),
                    if (!sync.showBusy && sync.errorDetail != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: SelectableText('Details: ${sync.errorDetail}',
                            style: t.bodySmall?.copyWith(fontSize: 10.5)),
                      ),
                  ],
                ),
              ),
              if (sync.showBusy)
                const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
              sync.uploaded
                  ? 'Familien-Code fürs andere Handy – bereit ✓'
                  : 'Familien-Code fürs andere Handy (erst nutzen, wenn „Alles abgeglichen ✓“ steht):',
              style: t.labelLarge),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _copy(context, sync.prettyCode),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: KColors.sky.withValues(alpha: 0.18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      sync.prettyCode,
                      textAlign: TextAlign.center,
                      style: t.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2),
                    ),
                  ),
                  const Icon(Icons.copy_rounded),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => launchUrl(
              Uri.parse('https://wa.me/?text=${Uri.encodeComponent('Krümelzeit-Code zum Verbinden: ${sync.prettyCode}\n\nIn Krümelzeit unter „Mehr“ → „Code vom anderen Handy eingeben“ → „Einfügen“.')}'),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.send_rounded),
            label: const Text('Code per WhatsApp schicken'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: sync.showBusy ? null : () => sync.syncNow(manual: true),
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Jetzt abgleichen'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () async {
                  if (await confirm(
                      context,
                      'Verbindung trennen?',
                      'Die Einträge bleiben auf diesem Handy. Neue Einträge werden dann nicht mehr abgeglichen.',
                      ok: 'Trennen')) {
                    await sync.leave();
                  }
                },
                child: const Text('Trennen'),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: sync.showBusy
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    if (await confirm(
                        context,
                        'Alle Daten auf dem Server löschen?',
                        'Alle Einträge eurer Familie werden aus Google Firebase gelöscht und die Verbindung '
                            'wird für beide Handys beendet. Die Einträge auf den Handys bleiben erhalten.',
                        ok: 'Endgültig löschen')) {
                      final ok = await sync.deleteServerData();
                      messenger.showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'Server-Daten gelöscht ✓ – die Verbindung ist beendet.'
                              : (sync.error ?? 'Löschen hat nicht geklappt.'))));
                    }
                  },
            icon: const Icon(Icons.delete_forever_outlined, size: 18),
            label: const Text('Alle Daten auf dem Server löschen'),
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context, String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Code kopiert ✓')));
  }
}

// ---------- Dialoge ----------

/// Wer benutzt dieses Handy? Mama, Papa, Oma, Opa, Tante … oder ein eigener Name.
const whoOptions = ['Mama', 'Papa', 'Oma', 'Opa', 'Tante', 'Onkel', 'Geschwister', 'Babysitter'];
const whoEmoji = {
  'Mama': '👩', 'Papa': '👨', 'Oma': '👵', 'Opa': '👴', 'Tante': '👩‍🦰',
  'Onkel': '🧔', 'Geschwister': '🧒', 'Babysitter': '🧑‍🍼',
};

class _WhoPicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _WhoPicker({required this.value, required this.onChanged});

  Future<void> _custom(BuildContext context) async {
    final ctrl = TextEditingController(text: whoOptions.contains(value) ? '' : value);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eigener Name'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'z. B. Lisa oder Tagesmutter'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('OK')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) onChanged(name);
  }

  @override
  Widget build(BuildContext context) {
    final custom = !whoOptions.contains(value);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final w in whoOptions)
          ChoiceChip(
            label: Text('${whoEmoji[w]} $w'),
            selected: value == w,
            onSelected: (_) => onChanged(w),
          ),
        ChoiceChip(
          label: Text(custom ? '✏️ $value' : '✏️ Eigener Name'),
          selected: custom,
          onSelected: (_) => _custom(context),
        ),
      ],
    );
  }
}

Future<void> showCreateFamily(BuildContext context) async {
  final sync = SyncService.instance;
  var who = sync.who;
  var consent = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Verbindung erstellen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Wer benutzt dieses Handy? (Mama, Papa, Oma, Opa …)'),
            const SizedBox(height: 10),
            _WhoPicker(value: who, onChanged: (v) => setState(() => who = v)),
            const SizedBox(height: 12),
            const Text(
                'Danach bekommst du einen Code. Den tippt ihr auf dem anderen Handy unter „Mehr“ ein.'),
            const SizedBox(height: 8),
            ConsentBox(value: consent, onChanged: (v) => setState(() => consent = v)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: consent ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Erstellen')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  await sync.createFamily(who);
}

/// Gibt true zurück, wenn das Beitreten geklappt hat.
Future<bool> showJoinFamily(BuildContext context) async {
  final sync = SyncService.instance;
  if (!sync.configured) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Die Verbindung ist in dieser Version noch nicht eingerichtet.')));
    return false;
  }
  final ctrl = TextEditingController();
  var who = sync.who == 'Mama' ? 'Papa' : 'Mama';
  String? err;
  var busy = false;
  var consent = false;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Mit anderem Handy verbinden'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
                'Code vom anderen Handy (dort unter „Mehr“ → „Mama & Papa verbinden“):'),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2),
              decoration: InputDecoration(
                hintText: 'ABCD-EFGH-2345',
                errorText: err,
                errorMaxLines: 6,
                suffixIcon: IconButton(
                  tooltip: 'Einfügen',
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    final text = d?.text ?? '';
                    // Code aus einer Nachricht herausfischen (z. B. „…: ABCD-EFGH-2345“)
                    final m = RegExp(r'[A-Za-z0-9]{4}-[A-Za-z0-9]{4}-[A-Za-z0-9]{4}').firstMatch(text);
                    setState(() => ctrl.text = (m?.group(0) ?? text).trim().toUpperCase());
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Wer benutzt dieses Handy? (Mama, Papa, Oma, Opa …)'),
            const SizedBox(height: 8),
            _WhoPicker(value: who, onChanged: (v) => setState(() => who = v)),
            const SizedBox(height: 6),
            ConsentBox(value: consent, onChanged: (v) => setState(() => consent = v)),
            if (busy) ...[
              const SizedBox(height: 14),
              const LinearProgressIndicator(),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
            onPressed: busy || !consent
                ? null
                : () async {
                    final nav = Navigator.of(ctx);
                    setState(() {
                      busy = true;
                      err = null;
                    });
                    final ok = await sync.joinFamily(ctrl.text, who);
                    if (ok) {
                      nav.pop(true);
                    } else {
                      setState(() {
                        busy = false;
                        final d = sync.errorDetail;
                        err = (sync.error ?? 'Verbinden hat nicht geklappt.') +
                            (d == null ? '' : '\n($d)');
                      });
                    }
                  },
            child: const Text('Verbinden'),
          ),
        ],
      ),
    ),
  );
  if (result == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Verbunden ✓ – Einträge werden jetzt abgeglichen.')));
  }
  return result == true;
}
