import 'package:flutter/material.dart';

import '../theme.dart';
import '../updater.dart';
import '../version.dart';
import '../widgets.dart';

/// Hinweis „Neue Version verfügbar“ mit Aktualisieren-Knopf.
/// [always] = auch anzeigen, wenn kein Update da ist (für „Mehr“).
class UpdateCard extends StatelessWidget {
  final bool always;
  const UpdateCard({super.key, this.always = false});

  @override
  Widget build(BuildContext context) {
    final up = Updater.instance;
    return ListenableBuilder(
      listenable: up,
      builder: (context, _) {
        final u = up.available;
        final err = up.error;
        if (u == null && !always) return const SizedBox.shrink();
        final t = Theme.of(context).textTheme;
        return Padding(
          padding: EdgeInsets.only(bottom: always ? 0 : 14),
          child: KCard(
            color: u != null ? KColors.mint.withValues(alpha: 0.28) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  u != null
                      ? '🎉 Neue Version ${u.version} verfügbar'
                      : 'Krümelzeit $appVersion',
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  u != null
                      ? 'Du hast $appVersion. Das Update dauert nur einen Moment, eure Einträge bleiben erhalten.'
                      : (up.checking
                          ? 'Suche nach Updates …'
                          : up.lastCheck == null
                              ? 'Noch nicht nach Updates gesucht.'
                              : 'Du hast die neueste Version ✓'),
                  style: t.bodyMedium,
                ),
                if (up.status != null) ...[
                  const SizedBox(height: 8),
                  Text(up.status!, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
                if (up.downloading) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: (up.progress ?? 0) / 100),
                ],
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 12),
                if (u != null)
                  FilledButton.icon(
                    onPressed: up.downloading ? null : up.install,
                    icon: const Icon(Icons.system_update_rounded),
                    label: const Text('Jetzt aktualisieren'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: up.checking ? null : () => up.check(),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Nach Updates suchen'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
