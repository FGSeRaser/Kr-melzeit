// Termine in den Kalender übernehmen (Google, Samsung, Proton, Outlook … – jede Kalender-App)
// Von FGSeRaser · https://github.com/FGSeRaser
import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:url_launcher/url_launcher.dart';

import 'logic.dart';

/// Öffnet die Kalender-App mit einem fertig ausgefüllten Termin.
/// Gibt es keine Kalender-App, öffnet sich Google Kalender im Browser.
Future<bool> addToCalendar({
  required String title,
  required DateTime start,
  Duration duration = const Duration(hours: 1),
  String description = '',
  String location = '',
}) async {
  final end = start.add(duration);
  try {
    final ok = await Add2Calendar.addEvent2Cal(Event(
      title: title,
      description: description,
      location: location,
      startDate: start,
      endDate: end,
    ));
    if (ok) return true;
  } catch (_) {}
  String f(DateTime d) {
    final u = d.toUtc();
    return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}00Z';
  }

  final uri = Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': title,
    'dates': '${f(start)}/${f(end)}',
    'details': description,
    'location': location,
  });
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
