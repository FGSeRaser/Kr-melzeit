import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'logic.dart';
import 'models.dart';
import 'notifications.dart';
import 'sync.dart';

/// Hält alle Daten der App und speichert sie lokal auf dem Handy.
///
/// Mehrere Babys: Alle Einträge tragen eine `babyId`. Die öffentlichen Listen
/// ([feedings], [diapers], [weights], [uStatus], [milestonesDone]) zeigen immer
/// nur das gerade gewählte Baby ([baby]).
class AppStore extends ChangeNotifier {
  AppStore._();
  static final AppStore instance = AppStore._();

  /// Aktiver Tab unten (0 Heute, 1 Verlauf, 2 Termine, 3 Entwicklung, 4 Mehr)
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);

  static const _key = 'kruemelzeit_v1';
  SharedPreferences? _prefs;

  final List<Baby> babies = [];
  String activeBabyId = mainBabyId;

  final List<Feeding> _feedings = [];
  final List<Diaper> _diapers = [];
  final List<WeightEntry> _weights = [];
  List<CustomAppointment> appointments = [];

  /// babyId → U-Code → Status
  final Map<String, Map<String, UStatus>> _u = {};

  /// babyId → Meilenstein-Id → Datum
  final Map<String, Map<String, DateTime>> _ms = {};
  AppSettings settings = AppSettings();

  // ---------- Aktives Baby ----------

  /// Das gerade gewählte Baby (null = noch keins angelegt).
  Baby? get baby {
    for (final b in babies) {
      if (b.id == activeBabyId) return b;
    }
    return babies.isEmpty ? null : babies.first;
  }

  String get _aid => baby?.id ?? mainBabyId;

  /// Id des gerade gewählten Babys (für neue Einträge).
  String get activeId => _aid;

  Baby? babyById(String id) {
    for (final b in babies) {
      if (b.id == id) return b;
    }
    return null;
  }

  List<Feeding> get feedings => _feedings.where((f) => f.babyId == _aid).toList();
  List<Diaper> get diapers => _diapers.where((d) => d.babyId == _aid).toList();
  List<WeightEntry> get weights => _weights.where((w) => w.babyId == _aid).toList();
  Map<String, UStatus> get uStatus => _u.putIfAbsent(_aid, () => <String, UStatus>{});
  Map<String, DateTime> get milestonesDone => _ms.putIfAbsent(_aid, () => <String, DateTime>{});

  List<Feeding> feedingsOf(String babyId) =>
      _feedings.where((f) => f.babyId == babyId).toList();

  Future<void> selectBaby(String id) async {
    if (babyById(id) == null) return;
    activeBabyId = id;
    await _changed();
  }

  // ---------- Fütter-Plan (pro Baby, sonst Standard) ----------

  List<int> get presets => baby?.presets ?? settings.presets;
  bool get remindersOn => baby?.remindersOn ?? settings.remindersOn;

  /// Einstellungen mit dem Fütter-Plan des Babys [b] (für die Berechnung).
  AppSettings planFor(Baby? b) {
    final s = AppSettings.fromJson(settings.toJson());
    if (b == null) return s;
    s.dayIntervalMin = b.dayIntervalMin ?? s.dayIntervalMin;
    s.nightIntervalMin = b.nightIntervalMin ?? s.nightIntervalMin;
    s.remindersOn = b.remindersOn ?? s.remindersOn;
    s.presets = b.presets ?? s.presets;
    return s;
  }

  /// Ändert den Fütter-Plan des gewählten Babys (wird mit dem anderen Handy abgeglichen).
  Future<void> updatePlan(void Function(Baby b) change) async {
    final b = baby;
    if (b == null) return;
    b.presets ??= [...settings.presets];
    b.dayIntervalMin ??= settings.dayIntervalMin;
    b.nightIntervalMin ??= settings.nightIntervalMin;
    b.remindersOn ??= settings.remindersOn;
    change(b);
    b.presets!.sort();
    _out(_babyKey(b.id), b.toJson());
    await _changed();
    await rescheduleFeedingReminder(b.id);
  }

  // ---------- Laden & Speichern ----------

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      settings = j['settings'] == null
          ? AppSettings()
          : AppSettings.fromJson(j['settings'] as Map<String, dynamic>);
      babies.clear();
      if (j['babies'] is List) {
        babies.addAll(_list(j['babies'], Baby.fromJson));
      } else if (j['baby'] != null) {
        // Alte Version: genau ein Baby
        babies.add(Baby.fromJson(j['baby'] as Map<String, dynamic>));
      }
      activeBabyId = (j['activeBaby'] ?? mainBabyId) as String;
      _feedings
        ..clear()
        ..addAll(_list(j['feedings'], Feeding.fromJson));
      _diapers
        ..clear()
        ..addAll(_list(j['diapers'], Diaper.fromJson));
      _weights
        ..clear()
        ..addAll(_list(j['weights'], WeightEntry.fromJson));
      appointments = _list(j['appointments'], CustomAppointment.fromJson);
      _u.clear();
      _ms.clear();
      if (j['u'] is Map) {
        (j['u'] as Map<String, dynamic>).forEach((bid, m) {
          _u[bid] = (m as Map<String, dynamic>).map(
              (k, v) => MapEntry(k, UStatus.fromJson(v as Map<String, dynamic>)));
        });
      } else if (j['uStatus'] is Map) {
        _u[mainBabyId] = (j['uStatus'] as Map<String, dynamic>).map(
            (k, v) => MapEntry(k, UStatus.fromJson(v as Map<String, dynamic>)));
      }
      if (j['ms'] is Map) {
        (j['ms'] as Map<String, dynamic>).forEach((bid, m) {
          _ms[bid] = (m as Map<String, dynamic>)
              .map((k, v) => MapEntry(k, DateTime.parse(v as String)));
        });
      } else if (j['milestones'] is Map) {
        _ms[mainBabyId] = (j['milestones'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, DateTime.parse(v as String)));
      }
      _sort();
    } catch (e) {
      debugPrint('Krümelzeit: Daten konnten nicht geladen werden: $e');
    }
  }

  static List<T> _list<T>(
      dynamic raw, T Function(Map<String, dynamic>) parse) {
    if (raw is! List) return <T>[];
    return raw.map((e) => parse(e as Map<String, dynamic>)).toList();
  }

  Map<String, dynamic> toJson() => {
        'babies': babies.map((b) => b.toJson()).toList(),
        'activeBaby': activeBabyId,
        'feedings': _feedings.map((e) => e.toJson()).toList(),
        'diapers': _diapers.map((e) => e.toJson()).toList(),
        'weights': _weights.map((e) => e.toJson()).toList(),
        'appointments': appointments.map((e) => e.toJson()).toList(),
        'u': _u.map((bid, m) => MapEntry(bid, m.map((k, v) => MapEntry(k, v.toJson())))),
        'ms': _ms.map((bid, m) =>
            MapEntry(bid, m.map((k, v) => MapEntry(k, v.toIso8601String())))),
        'settings': settings.toJson(),
      };

  void _sort() {
    _feedings.sort((a, b) => a.time.compareTo(b.time));
    _diapers.sort((a, b) => a.time.compareTo(b.time));
    _weights.sort((a, b) => a.date.compareTo(b.date));
  }

  Future<void> _changed() async {
    _sort();
    notifyListeners();
    await _prefs?.setString(_key, jsonEncode(toJson()));
  }

  // ---------- Abgleich-Schlüssel ----------
  // Das erste Baby („main“) nutzt die alten Schlüssel (baby, u:U3, ms:lachen),
  // weitere Babys hängen ihre Id an (baby:<id>, u:<id>:U3, ms:<id>:lachen).

  static String _babyKey(String id) => id == mainBabyId ? 'baby' : 'baby:$id';
  static String _uKey(String bid, String code) =>
      bid == mainBabyId ? 'u:$code' : 'u:$bid:$code';
  static String _msKey(String bid, String ms) =>
      bid == mainBabyId ? 'ms:$ms' : 'ms:$bid:$ms';

  /// „x:y“ → (main, x:y) bzw. „bid:code“ → (bid, code)
  static (String, String) _splitBaby(String rest) {
    final i = rest.indexOf(':');
    if (i < 0) return (mainBabyId, rest);
    return (rest.substring(0, i), rest.substring(i + 1));
  }

  // ---------- Abgleich ----------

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
    for (final b in babies) {
      m[_babyKey(b.id)] = b.toJson();
    }
    for (final f in _feedings) {
      m['feeding:${f.id}'] = f.toJson();
    }
    for (final d in _diapers) {
      m['diaper:${d.id}'] = d.toJson();
    }
    for (final w in _weights) {
      m['weight:${w.id}'] = w.toJson();
    }
    for (final a in appointments) {
      m['appt:${a.id}'] = a.toJson();
    }
    _u.forEach((bid, map) => map.forEach((k, v) => m[_uKey(bid, k)] = v.toJson()));
    _ms.forEach((bid, map) => map.forEach(
        (k, v) => m[_msKey(bid, k)] = {'date': v.toIso8601String()}));
    return m;
  }

  /// Änderungen vom anderen Handy übernehmen (ohne sie zurückzuschicken).
  Future<void> applyRemote(SyncItems changes) async {
    final feedBabies = <String>{};
    final changedAppts = <CustomAppointment>[];
    final changedU = <(String, String)>[];
    var babiesChanged = false;
    for (final e in changes.entries) {
      final k = e.key;
      final d = e.value;
      try {
        if (k == 'baby' || k.startsWith('baby:')) {
          final id = k == 'baby' ? mainBabyId : k.substring(5);
          babies.removeWhere((b) => b.id == id);
          if (d != null) {
            final b = Baby.fromJson({...d, 'id': id});
            if (id == mainBabyId) {
              babies.insert(0, b);
            } else {
              babies.add(b);
            }
          }
          babiesChanged = true;
          feedBabies.add(id);
          continue;
        }
        final i = k.indexOf(':');
        if (i < 0) continue;
        final type = k.substring(0, i);
        final rest = k.substring(i + 1);
        switch (type) {
          case 'feeding':
            {
              for (final o in _feedings.where((x) => x.id == rest)) {
                feedBabies.add(o.babyId);
              }
              _feedings.removeWhere((x) => x.id == rest);
              if (d != null) {
                final f = Feeding.fromJson(d);
                _feedings.add(f);
                feedBabies.add(f.babyId);
              }
            }
          case 'diaper':
            _diapers.removeWhere((x) => x.id == rest);
            if (d != null) _diapers.add(Diaper.fromJson(d));
          case 'weight':
            _weights.removeWhere((x) => x.id == rest);
            if (d != null) _weights.add(WeightEntry.fromJson(d));
          case 'appt':
            for (final old in appointments.where((x) => x.id == rest).toList()) {
              await Notifier.cancel(old.notificationId);
            }
            appointments.removeWhere((x) => x.id == rest);
            if (d != null) {
              final a = CustomAppointment.fromJson(d);
              appointments.add(a);
              changedAppts.add(a);
            }
          case 'u':
            {
              final (bid, code) = _splitBaby(rest);
              final map = _u.putIfAbsent(bid, () => <String, UStatus>{});
              if (d == null) {
                map.remove(code);
              } else {
                map[code] = UStatus.fromJson(d);
              }
              changedU.add((bid, code));
            }
          case 'ms':
            {
              final (bid, id) = _splitBaby(rest);
              final map = _ms.putIfAbsent(bid, () => <String, DateTime>{});
              final date = d == null ? null : DateTime.tryParse('${d['date']}');
              if (date == null) {
                map.remove(id);
              } else {
                map[id] = date;
              }
            }
        }
      } catch (err) {
        debugPrint('Krümelzeit: Eintrag $k vom anderen Handy unlesbar: $err');
      }
    }
    if (babiesChanged && babyById(activeBabyId) == null && babies.isNotEmpty) {
      activeBabyId = babies.first.id;
    }
    await _changed();
    for (final bid in feedBabies) {
      await rescheduleFeedingReminder(bid);
    }
    for (final a in changedAppts) {
      await _scheduleAppointment(a);
    }
    for (final (bid, code) in changedU) {
      await _scheduleU(bid, code);
    }
  }

  // ---------- Babys ----------

  /// Legt das Baby an oder ändert es (gleiche Id).
  Future<void> setBaby(Baby b) async {
    final i = babies.indexWhere((x) => x.id == b.id);
    if (i >= 0) {
      final old = babies[i];
      // Fütter-Plan beim Bearbeiten nicht verlieren
      b.presets ??= old.presets;
      b.dayIntervalMin ??= old.dayIntervalMin;
      b.nightIntervalMin ??= old.nightIntervalMin;
      b.remindersOn ??= old.remindersOn;
      babies[i] = b;
    } else {
      babies.add(b);
    }
    if (babies.length == 1) activeBabyId = b.id;
    _out(_babyKey(b.id), b.toJson());
    await _changed();
    await rescheduleAll();
  }

  /// Weiteres Baby anlegen und direkt auswählen.
  Future<void> addBaby(Baby b) async {
    babies.add(b);
    activeBabyId = b.id;
    _out(_babyKey(b.id), b.toJson());
    await _changed();
    await rescheduleAll();
  }

  /// Baby samt seiner Einträge löschen (das letzte Baby kann nicht gelöscht werden).
  Future<void> deleteBaby(String id) async {
    if (babies.length <= 1) return;
    await Notifier.cancel(Notifier.feedingIdFor(id));
    for (final f in _feedings.where((x) => x.babyId == id)) {
      _out('feeding:${f.id}', null);
    }
    for (final d in _diapers.where((x) => x.babyId == id)) {
      _out('diaper:${d.id}', null);
    }
    for (final w in _weights.where((x) => x.babyId == id)) {
      _out('weight:${w.id}', null);
    }
    (_u[id] ?? {}).forEach((code, _) => _out(_uKey(id, code), null));
    (_ms[id] ?? {}).forEach((ms, _) => _out(_msKey(id, ms), null));
    for (var i = 0; i < uExams.length; i++) {
      await Notifier.cancel(Notifier.uIdFor(id, i));
    }
    _feedings.removeWhere((x) => x.babyId == id);
    _diapers.removeWhere((x) => x.babyId == id);
    _weights.removeWhere((x) => x.babyId == id);
    _u.remove(id);
    _ms.remove(id);
    babies.removeWhere((b) => b.id == id);
    _out(_babyKey(id), null);
    if (activeBabyId == id) activeBabyId = babies.first.id;
    await _changed();
  }

  // ---------- Mahlzeiten ----------

  Feeding? get lastFeeding {
    final f = feedings;
    return f.isEmpty ? null : f.last;
  }

  DateTime? get nextFeedingTime =>
      FeedingLogic.nextFeeding(lastFeeding, planFor(baby));

  DateTime? nextFeedingFor(String babyId) {
    final f = feedingsOf(babyId);
    return FeedingLogic.nextFeeding(f.isEmpty ? null : f.last, planFor(babyById(babyId)));
  }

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
    _feedings.add(f);
    _out('feeding:${f.id}', f.toJson());
    await _changed();
    await rescheduleFeedingReminder(f.babyId);
  }

  Future<void> updateFeeding(Feeding f) async {
    final i = _feedings.indexWhere((e) => e.id == f.id);
    if (i >= 0) {
      final old = _feedings[i];
      f.babyId = old.babyId;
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
      _feedings[i] = f;
    }
    _out('feeding:${f.id}', f.toJson());
    await _changed();
    await rescheduleFeedingReminder(f.babyId);
  }

  Future<void> deleteFeeding(String id) async {
    final bids = _feedings.where((e) => e.id == id).map((e) => e.babyId).toSet();
    _feedings.removeWhere((e) => e.id == id);
    _out('feeding:$id', null);
    await _changed();
    for (final b in bids) {
      await rescheduleFeedingReminder(b);
    }
  }

  Future<Feeding> quickBottle(int ml, {DateTime? at}) async {
    final kind = lastFeeding?.kind == 'muttermilch' ? 'muttermilch' : 'flasche';
    final f = Feeding(
        id: newId(), time: at ?? DateTime.now(), kind: kind, ml: ml, babyId: _aid);
    await addFeeding(f);
    return f;
  }

  Future<Feeding> quickBreast(String side, {DateTime? at}) async {
    final f = Feeding(
        id: newId(),
        time: at ?? DateTime.now(),
        kind: 'stillen',
        side: side,
        babyId: _aid);
    await addFeeding(f);
    return f;
  }

  /// Plant die Erinnerung an die nächste Mahlzeit – für ein Baby oder (ohne Id) für alle.
  Future<void> rescheduleFeedingReminder([String? babyId]) async {
    final ids = babyId == null ? babies.map((b) => b.id).toList() : [babyId];
    for (final id in ids) {
      final b = babyById(id);
      await Notifier.cancel(Notifier.feedingIdFor(id));
      if (b == null) continue;
      final plan = planFor(b);
      if (!plan.remindersOn) continue;
      final next = nextFeedingFor(id);
      if (next == null) continue;
      final at = next.subtract(Duration(minutes: settings.preWarnMin));
      if (!at.isAfter(DateTime.now())) continue;
      await Notifier.scheduleFeeding(
        id: Notifier.feedingIdFor(id),
        babyId: id,
        at: at,
        mealTime: next,
        name: b.displayName,
        mode: settings.reminderMode,
        preWarn: settings.preWarnMin > 0,
      );
    }
  }

  Future<void> snooze(int minutes, [String? babyId]) async {
    final id = babyId ?? _aid;
    await Notifier.scheduleSnooze(
        id: Notifier.feedingIdFor(id),
        babyId: id,
        name: babyById(id)?.displayName ?? 'dein Baby',
        mode: settings.reminderMode,
        at: DateTime.now().add(Duration(minutes: minutes)));
  }

  /// Erinnerung für das gewählte Baby an/aus.
  Future<void> setRemindersOn(bool on) => updatePlan((b) => b.remindersOn = on);

  // ---------- Windeln ----------

  Future<void> addDiaper(Diaper d) async {
    _stampNew(d.meta);
    _diapers.add(d);
    _out('diaper:${d.id}', d.toJson());
    await _changed();
  }

  Future<void> updateDiaper(Diaper d) async {
    final i = _diapers.indexWhere((e) => e.id == d.id);
    if (i >= 0) {
      final old = _diapers[i];
      d.babyId = old.babyId;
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
      _diapers[i] = d;
    }
    _out('diaper:${d.id}', d.toJson());
    await _changed();
  }

  Future<void> deleteDiaper(String id) async {
    _diapers.removeWhere((e) => e.id == id);
    _out('diaper:$id', null);
    await _changed();
  }

  // ---------- Gewicht ----------

  double? get latestWeight {
    final w = weights;
    return w.isEmpty ? null : w.last.kg;
  }

  Future<void> addWeight(WeightEntry w) async {
    _stampNew(w.meta);
    _weights.add(w);
    _out('weight:${w.id}', w.toJson());
    await _changed();
  }

  Future<void> deleteWeight(String id) async {
    _weights.removeWhere((e) => e.id == id);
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

  /// Status einer U-Untersuchung des gewählten Babys setzen.
  Future<void> setU(String code, UStatus s) async {
    final bid = _aid;
    _u.putIfAbsent(bid, () => <String, UStatus>{})[code] = s;
    _out(_uKey(bid, code), s.toJson());
    await _changed();
    await _scheduleU(bid, code);
  }

  Future<void> _scheduleU(String bid, String code) async {
    final idx = uExams.indexWhere((e) => e.code == code);
    if (idx < 0) return;
    final id = Notifier.uIdFor(bid, idx);
    await Notifier.cancel(id);
    final s = _u[bid]?[code];
    final when = s?.when;
    if (settings.apptReminders && s != null && !s.done && when != null) {
      final name = babies.length > 1 ? ' von ${babyById(bid)?.displayName ?? ''}' : '';
      await Notifier.scheduleAppointment(
          id,
          'Vorsorge-Untersuchung $code$name (gelbes Heft mitnehmen)${_openQ(s.questions)}',
          when);
    }
  }

  // ---------- Entwicklung ----------

  Future<void> setMilestone(String id, DateTime date) async {
    final bid = _aid;
    _ms.putIfAbsent(bid, () => <String, DateTime>{})[id] = date;
    _out(_msKey(bid, id), {'date': date.toIso8601String()});
    await _changed();
  }

  Future<void> unsetMilestone(String id) async {
    final bid = _aid;
    _ms[bid]?.remove(id);
    _out(_msKey(bid, id), null);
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
    for (final b in babies) {
      for (final e in uExams) {
        await _scheduleU(b.id, e.code);
      }
    }
  }

  Future<void> resetAll() async {
    // Zurücksetzen löscht nur dieses Handy – die Familie bleibt beim anderen Handy erhalten
    await SyncService.instance.leave();
    for (final b in babies) {
      await Notifier.cancel(Notifier.feedingIdFor(b.id));
      for (var i = 0; i < uExams.length; i++) {
        await Notifier.cancel(Notifier.uIdFor(b.id, i));
      }
    }
    for (final a in appointments) {
      await Notifier.cancel(a.notificationId);
    }
    babies.clear();
    activeBabyId = mainBabyId;
    _feedings.clear();
    _diapers.clear();
    _weights.clear();
    appointments = [];
    _u.clear();
    _ms.clear();
    settings = AppSettings();
    tab.value = 0;
    await _changed();
  }

  /// Alle Einträge eines Tages (Mahlzeiten + Windeln) des gewählten Babys, neueste zuerst.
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
