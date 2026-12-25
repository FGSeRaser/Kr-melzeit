import 'package:flutter/material.dart';

String newId() => DateTime.now().microsecondsSinceEpoch.toString();

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

/// Wer hat einen Eintrag wann gespeichert (und ggf. geändert).
class EntryMeta {
  DateTime? createdAt;
  String? by;
  DateTime? editedAt;
  String? editedBy;

  EntryMeta({this.createdAt, this.by, this.editedAt, this.editedBy});

  Map<String, dynamic> toJson() => {
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        if (by != null) 'by': by,
        if (editedAt != null) 'editedAt': editedAt!.toIso8601String(),
        if (editedBy != null) 'editedBy': editedBy,
      };

  factory EntryMeta.fromJson(Map<String, dynamic> j) => EntryMeta(
        createdAt: _date(j['createdAt']),
        by: j['by'] as String?,
        editedAt: _date(j['editedAt']),
        editedBy: j['editedBy'] as String?,
      );

  /// z. B. „Papa · hinzugefügt 11:55“ oder „hinzugefügt 11:55 · geändert 12:10 (Mama)“
  String describe(DateTime entryTime) {
    final parts = <String>[];
    final b = by;
    if (b != null && b.isNotEmpty) parts.add(b);
    final c = createdAt;
    if (c != null) {
      final sameDay = c.year == entryTime.year && c.month == entryTime.month && c.day == entryTime.day;
      final t = '${c.hour.toString().padLeft(2, '0')}:${c.minute.toString().padLeft(2, '0')}';
      parts.add(sameDay
          ? 'hinzugefügt $t'
          : 'hinzugefügt ${c.day.toString().padLeft(2, '0')}.${c.month.toString().padLeft(2, '0')}. $t');
    }
    final e = editedAt;
    if (e != null) {
      final t = '${e.hour.toString().padLeft(2, '0')}:${e.minute.toString().padLeft(2, '0')}';
      final eb = editedBy;
      parts.add(eb == null || eb.isEmpty ? 'geändert $t' : 'geändert $t ($eb)');
    }
    return parts.join(' · ');
  }
}

/// Eine Frage, die man beim Termin stellen möchte.
class Question {
  String text;
  bool done;
  String? by;

  Question({required this.text, this.done = false, this.by});

  Map<String, dynamic> toJson() =>
      {'text': text, 'done': done, if (by != null) 'by': by};

  factory Question.fromJson(Map<String, dynamic> j) => Question(
        text: (j['text'] ?? '') as String,
        done: (j['done'] ?? false) as bool,
        by: j['by'] as String?,
      );

  Question copy() => Question(text: text, done: done, by: by);
}

List<Question> _questions(dynamic raw) => raw is List
    ? raw.map((e) => Question.fromJson(e as Map<String, dynamic>)).toList()
    : <Question>[];

/// Id des ersten Babys – so bleiben ältere Daten und Abgleich kompatibel.
const mainBabyId = 'main';

class Baby {
  /// Eindeutige Id. Das erste Baby heißt immer „main“.
  final String id;
  String name;
  DateTime birthday;

  /// flasche, stillen, beides
  String feeding;

  // Fütter-Plan pro Baby (null = Standard aus den Einstellungen).
  // Wichtig z. B. bei Zwillingen, die unterschiedlich trinken.
  List<int>? presets;
  int? dayIntervalMin;
  int? nightIntervalMin;
  bool? remindersOn;

  Baby({
    this.id = mainBabyId,
    required this.name,
    required this.birthday,
    this.feeding = 'flasche',
    this.presets,
    this.dayIntervalMin,
    this.nightIntervalMin,
    this.remindersOn,
  });

  String get displayName => name.trim().isEmpty ? 'Dein Baby' : name.trim();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'birthday': birthday.toIso8601String(),
        'feeding': feeding,
        if (presets != null) 'presets': presets,
        if (dayIntervalMin != null) 'dayIntervalMin': dayIntervalMin,
        if (nightIntervalMin != null) 'nightIntervalMin': nightIntervalMin,
        if (remindersOn != null) 'remindersOn': remindersOn,
      };

  factory Baby.fromJson(Map<String, dynamic> j) => Baby(
        id: (j['id'] ?? mainBabyId) as String,
        name: (j['name'] ?? '') as String,
        birthday: _date(j['birthday']) ?? DateTime.now(),
        feeding: (j['feeding'] ?? 'flasche') as String,
        presets: (j['presets'] as List?)?.map((e) => (e as num).toInt()).toList(),
        dayIntervalMin: (j['dayIntervalMin'] as num?)?.toInt(),
        nightIntervalMin: (j['nightIntervalMin'] as num?)?.toInt(),
        remindersOn: j['remindersOn'] as bool?,
      );
}

String sideLabel(String s) => s == 'L'
    ? 'links'
    : s == 'R'
        ? 'rechts'
        : 'beide Seiten';

class Feeding {
  final String id;
  DateTime time;

  /// flasche, muttermilch, stillen
  String kind;
  int? ml;
  int? minutes;

  /// L, R, LR
  String? side;
  String note;
  EntryMeta meta;
  String babyId;

  Feeding({
    required this.id,
    required this.time,
    required this.kind,
    this.ml,
    this.minutes,
    this.side,
    this.note = '',
    EntryMeta? meta,
    this.babyId = mainBabyId,
  }) : meta = meta ?? EntryMeta();

  /// Die eigentlichen Daten ohne „wer/wann eingetragen“ – zum Vergleichen.
  Map<String, dynamic> coreJson() => {
        'time': time.toIso8601String(),
        'kind': kind,
        'ml': ml,
        'minutes': minutes,
        'side': side,
        'note': note,
      };

  bool get isBreast => kind == 'stillen';

  String get emoji => isBreast ? '🤱' : '🍼';

  String get label {
    switch (kind) {
      case 'muttermilch':
        return 'Abgepumpte Milch';
      case 'stillen':
        final s = side;
        return s == null ? 'Stillen' : 'Stillen (${sideLabel(s)})';
      default:
        return 'Fläschchen';
    }
  }

  String get amountText {
    if (isBreast) return minutes == null ? 'Stillen' : '$minutes Min';
    return ml == null ? '–' : '$ml ml';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'time': time.toIso8601String(),
        'kind': kind,
        'ml': ml,
        'minutes': minutes,
        'side': side,
        'note': note,
        'babyId': babyId,
        ...meta.toJson(),
      };

  factory Feeding.fromJson(Map<String, dynamic> j) => Feeding(
        id: (j['id'] ?? newId()) as String,
        time: _date(j['time']) ?? DateTime.now(),
        kind: (j['kind'] ?? 'flasche') as String,
        ml: (j['ml'] as num?)?.toInt(),
        minutes: (j['minutes'] as num?)?.toInt(),
        side: j['side'] as String?,
        note: (j['note'] ?? '') as String,
        meta: EntryMeta.fromJson(j),
        babyId: (j['babyId'] ?? mainBabyId) as String,
      );
}

class Diaper {
  final String id;
  DateTime time;

  /// nass, voll, beides
  String kind;

  EntryMeta meta;
  String babyId;

  Diaper(
      {required this.id,
      required this.time,
      required this.kind,
      EntryMeta? meta,
      this.babyId = mainBabyId})
      : meta = meta ?? EntryMeta();

  bool get isWet => kind != 'voll';

  String get emoji => kind == 'nass'
      ? '💧'
      : kind == 'voll'
          ? '💩'
          : '💧💩';

  String get label => kind == 'nass'
      ? 'Nasse Windel'
      : kind == 'voll'
          ? 'Volle Windel'
          : 'Nass + voll';

  Map<String, dynamic> toJson() =>
      {'id': id, 'time': time.toIso8601String(), 'kind': kind, 'babyId': babyId, ...meta.toJson()};

  factory Diaper.fromJson(Map<String, dynamic> j) => Diaper(
        id: (j['id'] ?? newId()) as String,
        time: _date(j['time']) ?? DateTime.now(),
        kind: (j['kind'] ?? 'nass') as String,
        meta: EntryMeta.fromJson(j),
        babyId: (j['babyId'] ?? mainBabyId) as String,
      );
}

class WeightEntry {
  final String id;
  DateTime date;
  double kg;

  EntryMeta meta;
  String babyId;

  WeightEntry(
      {required this.id,
      required this.date,
      required this.kg,
      EntryMeta? meta,
      this.babyId = mainBabyId})
      : meta = meta ?? EntryMeta();

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'kg': kg,
        'babyId': babyId,
        ...meta.toJson()
      };

  factory WeightEntry.fromJson(Map<String, dynamic> j) => WeightEntry(
        id: (j['id'] ?? newId()) as String,
        date: _date(j['date']) ?? DateTime.now(),
        kg: (j['kg'] as num?)?.toDouble() ?? 0,
        meta: EntryMeta.fromJson(j),
        babyId: (j['babyId'] ?? mainBabyId) as String,
      );
}

String fmtKg(double kg) => '${kg.toStringAsFixed(2).replaceAll('.', ',')} kg';

class CustomAppointment {
  final String id;
  String title;
  DateTime when;
  String note;
  bool remind;
  List<Question> questions;

  CustomAppointment({
    required this.id,
    required this.title,
    required this.when,
    this.note = '',
    this.remind = true,
    List<Question>? questions,
  }) : questions = questions ?? [];

  int get notificationId => 2000 + (id.hashCode & 0x7ffff);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'when': when.toIso8601String(),
        'note': note,
        'remind': remind,
        'questions': questions.map((q) => q.toJson()).toList(),
      };

  factory CustomAppointment.fromJson(Map<String, dynamic> j) =>
      CustomAppointment(
        id: (j['id'] ?? newId()) as String,
        title: (j['title'] ?? 'Termin') as String,
        when: _date(j['when']) ?? DateTime.now(),
        note: (j['note'] ?? '') as String,
        remind: (j['remind'] ?? true) as bool,
        questions: _questions(j['questions']),
      );
}

class UStatus {
  DateTime? when;
  bool done;
  String note;

  List<Question> questions;

  UStatus({this.when, this.done = false, this.note = '', List<Question>? questions})
      : questions = questions ?? [];

  Map<String, dynamic> toJson() => {
        'when': when?.toIso8601String(),
        'done': done,
        'note': note,
        'questions': questions.map((q) => q.toJson()).toList(),
      };

  factory UStatus.fromJson(Map<String, dynamic> j) => UStatus(
        when: _date(j['when']),
        done: (j['done'] ?? false) as bool,
        note: (j['note'] ?? '') as String,
        questions: _questions(j['questions']),
      );
}

class AppSettings {
  List<int> presets;
  int dayIntervalMin;
  int nightIntervalMin;
  int nightStartMin;
  int nightEndMin;
  bool remindersOn;

  /// leise, normal, wecker
  String reminderMode;
  int preWarnMin;

  /// true = ab Beginn der Mahlzeit rechnen, false = ab Ende (nur beim Stillen mit Dauer)
  bool fromStart;
  bool apptReminders;

  /// system, hell, dunkel
  String theme;

  AppSettings({
    List<int>? presets,
    this.dayIntervalMin = 180,
    this.nightIntervalMin = 240,
    this.nightStartMin = 22 * 60,
    this.nightEndMin = 6 * 60,
    this.remindersOn = true,
    this.reminderMode = 'normal',
    this.preWarnMin = 0,
    this.fromStart = true,
    this.apptReminders = true,
    this.theme = 'system',
  }) : presets = presets ?? [20, 60, 90, 120];

  ThemeMode get themeMode => theme == 'hell'
      ? ThemeMode.light
      : theme == 'dunkel'
          ? ThemeMode.dark
          : ThemeMode.system;

  Map<String, dynamic> toJson() => {
        'presets': presets,
        'dayIntervalMin': dayIntervalMin,
        'nightIntervalMin': nightIntervalMin,
        'nightStartMin': nightStartMin,
        'nightEndMin': nightEndMin,
        'remindersOn': remindersOn,
        'reminderMode': reminderMode,
        'preWarnMin': preWarnMin,
        'fromStart': fromStart,
        'apptReminders': apptReminders,
        'theme': theme,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        presets: (j['presets'] as List?)
            ?.map((e) => (e as num).toInt())
            .toList(),
        dayIntervalMin: (j['dayIntervalMin'] as num?)?.toInt() ?? 180,
        nightIntervalMin: (j['nightIntervalMin'] as num?)?.toInt() ?? 240,
        nightStartMin: (j['nightStartMin'] as num?)?.toInt() ?? 22 * 60,
        nightEndMin: (j['nightEndMin'] as num?)?.toInt() ?? 6 * 60,
        remindersOn: (j['remindersOn'] ?? true) as bool,
        reminderMode: (j['reminderMode'] ?? 'normal') as String,
        preWarnMin: (j['preWarnMin'] as num?)?.toInt() ?? 0,
        fromStart: (j['fromStart'] ?? true) as bool,
        apptReminders: (j['apptReminders'] ?? true) as bool,
        theme: (j['theme'] ?? 'system') as String,
      );
}
