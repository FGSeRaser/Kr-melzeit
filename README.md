# 🌙 Krümelzeit

Das Baby-Tagebuch für Eltern – übersichtlich, schnell und familienfreundlich.

**Von [FGSeRaser](https://github.com/FGSeRaser)**

## Was die App kann

| | |
|---|---|
| 🍼 **Mahlzeiten in einem Tipp** | Schnellwahl-Mengen, Stillen links/rechts mit Stoppuhr, Uhrzeit „jetzt“, „vor 15 Min“ oder frei wählbar |
| ⏰ **Erinnerung an die nächste Mahlzeit** | z. B. 20 ml um 0:15 → Erinnerung um 4:15. Tag/Nacht getrennt, leise, normal oder als Wecker, „+15 Min“ |
| 🟢 **Trink-Ampel ohne Meckern** | bewertet nie eine einzelne Mahlzeit, sondern 24 Stunden und den Verlauf über mehrere Tage |
| 👶👶 **Mehrere Babys** | z. B. Zwillinge: eigene Mahlzeiten, Erinnerungen, Schnellwahl, U-Termine und Roadmap pro Kind – „Auch eintragen für …“ mit einem Tipp |
| 🧷 **Windeln** | mit Uhrzeit (auch gestern), mehrere nachtragen, bearbeiten |
| 🩺 **U-Untersuchungen U1–U9** | Zeiträume automatisch aus dem Geburtstag, Termin, Erinnerung am Vorabend, Fragen-Liste, abhaken |
| 📅 **Kalender** | jeden Termin mit einem Tipp in Google, Samsung, Proton, Outlook & Co. übernehmen |
| ❓ **Fragen für den Arzt** | schnell notieren, beim Termin abhaken |
| 🌱 **Entwicklungs-Roadmap** | über 30 Schritte mit dem Namen des Babys („Mia fängt jetzt an zu verstehen, dass du nicht weg bist …“) |
| 👨‍👩‍👧 **Familie verbinden** | Mama, Papa, Oma, Opa, Tante … sehen alle Einträge – mit „wer hat wann eingetragen“ |
| 🔄 **Updates in der App** | neue Version mit einem Tipp installieren |
| 🌙 **Dunkler Modus** | fürs Fläschchen um 3 Uhr nachts |
| 🔒 **Datenschutz** | alles lokal, Abgleich nur nach Einwilligung, keine Werbung, kein Tracking – [Datenschutzerklärung](PRIVACY.md) |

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

## 🔐 Firebase einrichten (für „Familie verbinden“)

Die Regeln in [`firestore.rules`](firestore.rules) sorgen dafür, dass nur verbundene Handys die Einträge ihrer Familie lesen und schreiben können:

- Familien lassen sich nicht auflisten oder durchsuchen – man braucht den 12-stelligen Code.
- Jedes Handy trägt sich als Mitglied ein. Nur Mitglieder sehen die Einträge.
- Einträge werden auf Format und Größe geprüft, alles andere ist gesperrt.

**Einspielen:** Firebase-Konsole → *Firestore Database* → *Regeln* → Inhalt von `firestore.rules` einfügen → *Veröffentlichen*.
Wichtig: Erst **alle verbundenen Handys auf Version 1.5.0 oder neuer** aktualisieren und einmal öffnen (sie tragen sich dann als Mitglied ein), danach die Regeln veröffentlichen.

---

Von **[FGSeRaser](https://github.com/FGSeRaser)** · mit 💛 für alle müden Eltern
