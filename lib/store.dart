import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'logic.dart';
import 'models.dart';
import 'notifications.dart';
import 'sync.dart';

/// Hält alle Daten der App und speichert sie lokal auf dem Handy.
class AppStore extends ChangeNotifier {
  AppStore._();
  static final AppStore instance = AppStore._();

  /// Aktiver Tab unten (0 Heute, 1 Verlauf, 2 Termine, 3 Entwicklung, 4 Mehr)
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);

  static const _key = 'kruemelzeit_v1';
  SharedPreferences? _prefs;

  Baby? baby;
  List<Feeding> feedings = [];
  List<Diaper> diapers = [];
  List<WeightEntry> weights = [];
  List<CustomAppointment> appointments = [];
  Map<String, UStatus> uStatus = {};
  Map<String, DateTime> milestonesDone = {};
  AppSettings settings = AppSettings();

  // ---------- Laden & Speichern ----------

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final b = j['baby'];
      baby = b == null ? null : Baby.fromJson(b as Map<String, dynamic>);
      feedings = _list(j['feedings'], Feeding.fromJson);
      diapers = _list(j['diapers'], Diaper.fromJson);
      weights = _list(j['weights'], WeightEntry.fromJson);
      appointments = _list(j['appointments'], CustomAppointment.fromJson);
      uStatus = ((j['uStatus'] ?? <String, dynamic>{}) as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, UStatus.fromJson(v as Map<String, dynamic>)));
      milestonesDone = ((j['milestones'] ?? <String, dynamic>{}) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, DateTime.parse(v as String)));
      settings = j['settings'] == null
          ? AppSettings()
          : AppSettings.fromJson(j['settings'] as Map<String, dynamic>);
      _sort();
    } catch (e) {
      debugPrint('Krümelzeit: Daten konnten nicht geladen werden: $e');
    }
  }

  /// Verbindet den Store mit der Mama-&-Papa-Verbindung.
  void attachSync() {
    final sync = SyncService.instance;
    sync.exportAll = syncItems;
    sync.applyRemote = applyRemote;
  }

  void _out(String key, Map<String, dynamic>? data) =>
      SyncService.instance.queue(key, data);

  /// Alle abzugleichenden Einträge als Schlüssel → Daten.
  SyncItems syncItems() {
    final m = <String, Map<String, dynamic>?>{};
    final b = baby;
    if (b != null) m['baby'] = b.toJson();
    for (final f in feedings) {
      m['feeding:${f.id}'] = f.toJson();
    }
    for (final d in diapers) {
      m['diaper:${d.id}'] = d.toJson();
    }
    for (final w in weights) {
      m['weight:${w.id}'] = w.toJson();
    }
    for (final a in appointments) {
      m['appt:${a.id}'] = a.toJson();
    }
    uStatus.forEach((k, v) => m['u:$k'] = v.toJson());
    milestonesDone
        .forEach((k, v) => m['ms:$k'] = {'date': v.toIso8601String()});
    return m;
  }

  /// Änderungen vom anderen Handy übernehmen (ohne sie zurückzuschicken).
  Future<void> applyRemote(SyncItems changes) async {
    var feedingsChanged = false;
    final changedAppts = <CustomAppointment>[];
    final changedU = <String>[];
    for (final e in changes.entries) {
      final k = e.key;
      final d = e.value;
      try {
        if (k == 'baby') {
          if (d != null) baby = Baby.fromJson(d);
          continue;
        }
        final i = k.indexOf(':');
        if (i < 0) continue;
        final type = k.substring(0, i);
        final id = k.substring(i + 1);
        switch (type) {
          case 'feeding':
            feedings.removeWhere((x) => x.id == id);
            if (d != null) feedings.add(Feeding.fromJson(d));
            feedingsChanged = true;
          case 'diaper':
            diapers.removeWhere((x) => x.id == id);
            if (d != null) diapers.add(Diaper.fromJson(d));
          case 'weight':
            weights.removeWhere((x) => x.id == id);
            if (d != null) weights.add(WeightEntry.fromJson(d));
          case 'appt':
            for (final old in appointments.where((x) => x.id == id).toList()) {
              await Notifier.cancel(old.notificationId);
            }
            appointments.removeWhere((x) => x.id == id);
            if (d != null) {
              final a = CustomAppointment.fromJson(d);
              appointments.add(a);
              changedAppts.add(a);
            }
          case 'u':
            if (d == null) {
              uStatus.remove(id);
            } else {
              uStatus[id] = UStatus.fromJson(d);
            }
            changedU.add(id);
          case 'ms':
            final date = d == null ? null : DateTime.tryParse('${d['date']}');
            if (date == null) {
              milestonesDone.remove(id);
            } else {
              milestonesDone[id] = date;
            }
        }
      } catch (err) {
        debugPrint('Krümelzeit: Eintrag $k vom anderen Handy unlesbar: $err');
      }
    }
    await _changed();
    if (feedingsChanged) await rescheduleFeedingReminder();
    for (final a in changedAppts) {
      await _scheduleAppointment(a);
    }
    for (final c in changedU) {
      await _scheduleU(c);
    }
  }

  static List<T> _list<T>(
      dynamic raw, T Function(Map<String, dynamic>) parse) {
    if (raw is! List) return <T>[];
    return raw.map((e) => parse(e as Map<String, dynamic>)).toList();
  }

  Map<String, dynamic> toJson() => {
        'baby': baby?.toJson(),
        'feedings': feedings.map((e) => e.toJson()).toList(),
        'diapers': diapers.map((e) => e.toJson()).toList(),
        'weights': weights.map((e) => e.toJson()).toList(),
        'appointments': appointments.map((e) => e.toJson()).toList(),
        'uStatus': uStatus.map((k, v) => MapEntry(k, v.toJson())),
        'milestones':
            milestonesDone.map((k, v) => MapEntry(k, v.toIso8601String())),
        'settings': settings.toJson(),
      };

  void _sort() {
    feedings.sort((a, b) => a.time.compareTo(b.time));
    diapers.sort((a, b) => a.time.compareTo(b.time));
    weights.sort((a, b) => a.date.compareTo(b.date));
  }

  Future<void> _changed() async {
    _sort();
    notifyListeners();
    await _prefs?.setString(_key, jsonEncode(toJson()));
  }

  // ---------- Baby ----------

  Future<void> setBaby(Baby b) async {
    baby = b;
    _out('baby', b.toJson());
    await _changed();
    await rescheduleAll();
  }

  // ---------- Mahlzeiten ----------

  Feeding? get lastFeeding => feedings.isEmpty ? null : feedings.last;

  DateTime? get nextFeedingTime =>
      FeedingLogic.nextFeeding(lastFeeding, settings);

  int dayTotal(DateTime day) => FeedingLogic.dayTotal(feedings, day);

  /// „Mama“/„Papa“, wenn die Handys verbunden sind – sonst null.
  String? get me {
    final sync = SyncService.instance;
    return sync.connected ? sync.who : null;
  }

  void _stampNew(EntryMeta m) {
    m.createdAt ??= DateTime.now();
    m.by ??= me;
  }

  Future<void> addFeeding(Feeding f) async {
    _stampNew(f.meta);
    feedings.add(f);
    _out('feeding:${f.id}', f.toJson());
    await _changed();
    await rescheduleFeedingReminder();
  }

  Future<void> updateFeeding(Feeding f) async {
    final i = feedings.indexWhere((e) => e.id == f.id);
    if (i >= 0) {
      final old = feedings[i];
      f.meta
        ..createdAt = old.meta.createdAt
        ..by = old.meta.by
        ..editedAt = old.meta.editedAt
        ..editedBy = old.meta.editedBy;
      if (jsonEncode(old.coreJson()) != jsonEncode(f.coreJson())) {
        f.meta
          ..editedAt = DateTime.now()
          ..editedBy = me;
      }
      feedings[i] = f;
    }
    _out('feeding:${f.id}', f.toJson());
    await _changed();
    await rescheduleFeedingReminder();
  }

  Future<void> deleteFeeding(String id) async {
    feedings.removeWhere((e) => e.id == id);
    _out('feeding:$id', null);
    await _changed();
    await rescheduleFeedingReminder();
  }

  Future<Feeding> quickBottle(int ml, {DateTime? at}) async {
    final kind = lastFeeding?.kind == 'muttermilch' ? 'muttermilch' : 'flasche';
    final f = Feeding(id: newId(), time: at ?? DateTime.now(), kind: kind, ml: ml);
    await addFeeding(f);
    return f;
  }

  Future<Feeding> quickBreast(String side, {DateTime? at}) async {
    final f = Feeding(
        id: newId(), time: at ?? DateTime.now(), kind: 'stillen', side: side);
    await addFeeding(f);
    return f;
  }

  Future<void> rescheduleFeedingReminder() async {
    await Notifier.cancel(Notifier.feedingId);
    if (!settings.remindersOn) return;
    final next = nextFeedingTime;
    if (next == null) return;
    final at = next.subtract(Duration(minutes: settings.preWarnMin));
    if (!at.isAfter(DateTime.now())) return;
    await Notifier.scheduleFeeding(
      at: at,
      mealTime: next,
      name: baby?.displayName ?? 'Dein Baby',
      mode: settings.reminderMode,
      preWarn: settings.preWarnMin > 0,
    );
  }

  Future<void> snooze(int minutes) async {
    await Notifier.scheduleSnooze(baby?.displayName ?? 'dein Baby',
        settings.reminderMode, DateTime.now().add(Duration(minutes: minutes)));
  }

  Future<void> setRemindersOn(bool on) async {
    settings.remindersOn = on;
    await _changed();
    await rescheduleFeedingReminder();
  }

  // ---------- Windeln ----------

  Future<void> addDiaper(Diaper d) async {
    _stampNew(d.meta);
    diapers.add(d);
    _out('diaper:${d.id}', d.toJson());
    await _changed();
  }

  Future<void> updateDiaper(Diaper d) async {
    final i = diapers.indexWhere((e) => e.id == d.id);
    if (i >= 0) {
      final old = diapers[i];
      d.meta
        ..createdAt = old.meta.createdAt
        ..by = old.meta.by
        ..editedAt = old.meta.editedAt
        ..editedBy = old.meta.editedBy;
      if (old.kind != d.kind || old.time != d.time) {
        d.meta
          ..editedAt = DateTime.now()
          ..editedBy = me;
      }
      diapers[i] = d;
    }
    _out('diaper:${d.id}', d.toJson());
    await _changed();
  }

  Future<void> deleteDiaper(String id) async {
    diapers.removeWhere((e) => e.id == id);
    _out('diaper:$id', null);
    await _changed();
  }

  // ---------- Gewicht ----------

  double? get latestWeight => weights.isEmpty ? null : weights.last.kg;

  Future<void> addWeight(WeightEntry w) async {
    _stampNew(w.meta);
    weights.add(w);
    _out('weight:${w.id}', w.toJson());
    await _changed();
  }

  Future<void> deleteWeight(String id) async {
    weights.removeWhere((e) => e.id == id);
    _out('weight:$id', null);
    await _changed();
  }

  // ---------- Termine ----------

  Future<void> saveAppointment(CustomAppointment a) async {
    final i = appointments.indexWhere((e) => e.id == a.id);
    if (i >= 0) {
      appointments[i] = a;
    } else {
      appointments.add(a);
    }
    _out('appt:${a.id}', a.toJson());
    await _changed();
    await _scheduleAppointment(a);
  }

  Future<void> deleteAppointment(CustomAppointment a) async {
    appointments.removeWhere((e) => e.id == a.id);
    _out('appt:${a.id}', null);
    await Notifier.cancel(a.notificationId);
    await _changed();
  }

  Future<void> _scheduleAppointment(CustomAppointment a) async {
    await Notifier.cancel(a.notificationId);
    if (settings.apptReminders && a.remind) {
      await Notifier.scheduleAppointment(
          a.notificationId, '${a.title}${_openQ(a.questions)}', a.when);
    }
  }

  static String _openQ(List<Question> qs) {
    final n = qs.where((q) => !q.done).length;
    if (n == 0) return '';
    return n == 1 ? ' · 1 Frage notiert' : ' · $n Fragen notiert';
  }

  Future<void> setU(String code, UStatus s) async {
    uStatus[code] = s;
    _out('u:$code', s.toJson());
    await _changed();
    await _scheduleU(code);
  }

  Future<void> _scheduleU(String code) async {
    final idx = uExams.indexWhere((e) => e.code == code);
    if (idx < 0) return;
    final id = 100 + idx;
    await Notifier.cancel(id);
    final s = uStatus[code];
    final when = s?.when;
    if (settings.apptReminders && s != null && !s.done && when != null) {
      await Notifier.scheduleAppointment(
          id, 'Vorsorge-Untersuchung $code (gelbes Heft mitnehmen)${_openQ(s.questions)}', when);
    }
  }

  // ---------- Entwicklung ----------

  Future<void> setMilestone(String id, DateTime date) async {
    milestonesDone[id] = date;
    _out('ms:$id', {'date': date.toIso8601String()});
    await _changed();
  }

  Future<void> unsetMilestone(String id) async {
    milestonesDone.remove(id);
    _out('ms:$id', null);
    await _changed();
  }

  // ---------- Einstellungen ----------

  Future<void> updateSettings(void Function(AppSettings s) change) async {
    change(settings);
    await _changed();
    await rescheduleAll();
  }

  Future<void> rescheduleAll() async {
    await rescheduleFeedingReminder();
    for (final a in appointments) {
      await _scheduleAppointment(a);
    }
    for (final e in uExams) {
      await _scheduleU(e.code);
    }
  }

  Future<void> resetAll() async {
    // Zurücksetzen löscht nur dieses Handy – die Familie bleibt beim anderen Handy erhalten
    await SyncService.instance.leave();
    await Notifier.cancel(Notifier.feedingId);
    for (final a in appointments) {
      await Notifier.cancel(a.notificationId);
    }
    for (var i = 0; i < uExams.length; i++) {
      await Notifier.cancel(100 + i);
    }
    baby = null;
    feedings = [];
    diapers = [];
    weights = [];
    appointments = [];
    uStatus = {};
    milestonesDone = {};
    settings = AppSettings();
    tab.value = 0;
    await _changed();
  }

  /// Alle Einträge eines Tages (Mahlzeiten + Windeln), neueste zuerst.
  List<Object> entriesOn(DateTime day) {
    final list = <Object>[
      ...feedings.where((f) => sameDay(f.time, day)),
      ...diapers.where((d) => sameDay(d.time, day)),
    ];
    DateTime t(Object o) => o is Feeding ? o.time : (o as Diaper).time;
    list.sort((a, b) => t(b).compareTo(t(a)));
    return list;
  }
}
