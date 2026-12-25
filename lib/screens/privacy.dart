// Datenschutzerklärung – in der App und als PRIVACY.md im Repo
// Von FGSeRaser · https://github.com/FGSeRaser
import 'package:flutter/material.dart';

import '../widgets.dart';

/// Kontaktangaben des Verantwortlichen. Vor einer Veröffentlichung im
/// Play Store hier Name, Anschrift und E-Mail eintragen.
const privacyContact = 'FGSeRaser – Kontakt über https://github.com/FGSeRaser';
const privacyDate = 'Dezember 2026';

class PrivacySection {
  final String title;
  final String text;
  const PrivacySection(this.title, this.text);
}

const privacySections = [
  PrivacySection('Kurz gesagt',
      'Krümelzeit speichert alles nur auf deinem Handy. Nur wenn du „Familie verbinden“ '
          'einschaltest, werden die Einträge verschlüsselt über Google Firebase mit dem anderen Handy abgeglichen. '
          'Es gibt keine Werbung, kein Tracking, keine Analyse und kein Benutzerkonto.'),
  PrivacySection('Verantwortlich',
      '$privacyContact'),
  PrivacySection('Daten auf deinem Handy',
      'Name und Geburtstag des Babys, Mahlzeiten, Windeln, Gewicht, Termine, Fragen, Entwicklungsschritte und '
          'Einstellungen werden lokal in der App gespeichert. Sie verlassen das Handy nicht, solange die Verbindung '
          'ausgeschaltet ist. Beim Deinstallieren der App oder mit „Alles zurücksetzen“ werden sie gelöscht.'),
  PrivacySection('Familie verbinden (freiwillig)',
      'Wenn du die Verbindung einschaltest, werden die oben genannten Einträge sowie die gewählte Rolle (z. B. Mama, Papa, Oma) und eine '
          'zufällige, anonyme Nutzer-Kennung an Google Firebase (Cloud Firestore, anonyme Anmeldung) übertragen '
          'und dort unter eurem Familien-Code gespeichert. Die Übertragung ist verschlüsselt (HTTPS). Zugriff haben '
          'nur Handys, die mit eurem Code verbunden sind. Rechtsgrundlage ist deine Einwilligung (Art. 6 Abs. 1 lit. a '
          'und – soweit Gesundheitsdaten betroffen sind – Art. 9 Abs. 2 lit. a DSGVO), die du beim Verbinden gibst und '
          'jederzeit widerrufen kannst.'),
  PrivacySection('Google Firebase',
      'Anbieter ist Google Ireland Limited, Gordon House, Barrow Street, Dublin 4, Irland. Google verarbeitet die Daten '
          'als Auftragsverarbeiter. Eine Übermittlung in die USA ist möglich; Google ist unter dem EU-US Data Privacy '
          'Framework zertifiziert. Mehr: https://firebase.google.com/support/privacy'),
  PrivacySection('Löschen',
      '„Trennen“ beendet den Abgleich für dieses Handy. „Alle Daten auf dem Server löschen“ entfernt sämtliche '
          'Einträge eurer Familie aus Firebase. Die Einträge auf den Handys bleiben dabei erhalten.'),
  PrivacySection('Updates',
      'Die App fragt bei GitHub (GitHub Inc., USA) nach, ob es eine neue Version gibt, und lädt sie auf Wunsch von dort. '
          'Dabei wird deine IP-Adresse an GitHub übermittelt. Mehr: https://docs.github.com/site-policy/privacy-policies'),
  PrivacySection('Erinnerungen & Kalender',
      'Erinnerungen werden nur auf deinem Handy geplant. Beim Übertragen in den Kalender öffnet sich deine Kalender-App; '
          'was dort passiert, regelt deren Anbieter.'),
  PrivacySection('Deine Rechte',
      'Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit '
          'und Widerruf deiner Einwilligung sowie das Recht auf Beschwerde bei einer Datenschutz-Aufsichtsbehörde.'),
];

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Datenschutz')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text('Datenschutzerklärung',
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          Text('Stand: $privacyDate', style: t.bodySmall),
          const SizedBox(height: 12),
          for (final s in privacySections)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.title,
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    SelectableText(s.text, style: const TextStyle(height: 1.4)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

void openPrivacy(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));

/// Einwilligung vor dem Verbinden.
class ConsentBox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const ConsentBox({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          title: const Text(
              'Ich bin einverstanden, dass unsere Einträge (auch Gewicht und Trinkmengen) über Google Firebase '
              'zwischen unseren Handys abgeglichen werden. Widerruf jederzeit über „Trennen“.'),
        ),
        TextButton(
          onPressed: () => openPrivacy(context),
          child: const Text('Datenschutzerklärung lesen'),
        ),
      ],
    );
  }
}
