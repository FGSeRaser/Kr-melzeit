# 🌙 Krümelzeit

Das Baby-Tagebuch für Eltern – übersichtlich, schnell und familienfreundlich.

**Von [FGSeRaser](https://github.com/FGSeRaser)**

## Was die App kann

- **🍼 Mahlzeiten in einem Tipp:** Schnellwahl-Mengen (z. B. 20 · 60 · 90 · 120 ml), Stillen links/rechts mit Stoppuhr, Uhrzeit „jetzt“ oder „vor 15 Min“
- **⏰ Erinnerung an die nächste Mahlzeit:** z. B. 20 ml um 0:15 Uhr → Erinnerung um 4:15 Uhr. Abstand getrennt für Tag und Nacht, leise, normal oder als Wecker, mit Vorwarnung und „+15 Min“
- **🟢 Trink-Ampel ohne Meckern:** bewertet nie eine einzelne Mahlzeit, sondern die letzten 24 Stunden und den Verlauf über mehrere Tage
- **🩺 U-Untersuchungen U1–U9:** Zeiträume automatisch aus dem Geburtstag, Termin eintragen, Erinnerung am Vorabend, abhaken mit Notizen
- **📅 Eigene Termine:** Hebamme, Kinderarzt, Impfung usw.
- **🌱 Entwicklungs-Roadmap:** über 30 Schritte vom ersten Lächeln bis zum Trockenwerden, mit dem Namen des Babys („Mia fängt jetzt an zu verstehen, dass du nicht weg bist …“), abhaken mit Datum
- **📊 Verlauf:** Trinkmenge der letzten 7 Tage, Gewichtskurve, Tagebuch
- **🌙 Dunkler Modus** für die Nacht
- Alle Daten bleiben nur auf dem Handy

> Krümelzeit gibt grobe Orientierung und ersetzt keine Beratung durch Hebamme oder Kinderarzt.

## ⬇️ Download

**[Krümelzeit.apk herunterladen](https://github.com/FGSeRaser/Kr-melzeit/releases/latest/download/Kruemelzeit.apk)**

Der Link zeigt immer auf die neueste Version. Die APK aufs Android-Handy laden und installieren (eventuell „Installation aus unbekannten Quellen“ erlauben).

## Wie die APK entsteht

Bei jedem Push auf `main` baut GitHub Actions die App automatisch und veröffentlicht sie als neues Release. Ältere Releases werden dabei gelöscht, es bleibt nur das neueste.

Der Ordner `android/` liegt nicht im Repo. Er wird bei jedem Build mit `flutter create` erzeugt und mit `tool/patch_android.py` angepasst (Name, Icon, Erinnerungen, Signatur).

Lokal bauen:

```bash
flutter create --platforms=android --org de.fgseraser --project-name kruemelzeit .
python3 tool/patch_android.py
flutter build apk --release
```

Die App wird immer mit dem Schlüssel `tool/kruemelzeit.jks` signiert. Neue Versionen lassen sich deshalb direkt über die alte installieren, ohne dass Daten verloren gehen.
