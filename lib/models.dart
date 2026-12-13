import 'package:flutter/material.dart';

String newId() => DateTime.now().microsecondsSinceEpoch.toString();

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

class Baby {
  String name;
  DateTime birthday;

  /// flasche, stillen, beides
  String feeding;

  Baby({required this.name, required this.birthday, this.feeding = 'flasche'});

  String get displayName => name.trim().isEmpty ? 'Dein Baby' : name.trim();

  Map<String, dynamic> toJson() => {
        'name': name,
        'birthday': birthday.toIso8601String(),
        'feeding': feeding,
      };

  factory Baby.fromJson(Map<String, dynamic> j) => Baby(
        name: (j['name'] ?? '') as String,
        birthday: _date(j['birthday']) ?? DateTime.now(),
        feeding: (j['feeding'] ?? 'flasche') as String,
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

  Feeding({
    required this.id,
    required this.time,
    required this.kind,
    this.ml,
    this.minutes,
    this.side,
    this.note = '',
  });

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
      };

  factory Feeding.fromJson(Map<String, dynamic> j) => Feeding(
        id: (j['id'] ?? newId()) as String,
        time: _date(j['time']) ?? DateTime.now(),
        kind: (j['kind'] ?? 'flasche') as String,
        ml: (j['ml'] as num?)?.toInt(),
        minutes: (j['minutes'] as num?)?.toInt(),
        side: j['side'] as String?,
        note: (j['note'] ?? '') as String,
      );
}

class Diaper {
  final String id;
  DateTime time;

  /// nass, voll, beides
  String kind;

  Diaper({required this.id, required this.time, required this.kind});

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
      {'id': id, 'time': time.toIso8601String(), 'kind': kind};

  factory Diaper.fromJson(Map<String, dynamic> j) => Diaper(
        id: (j['id'] ?? newId()) as String,
        time: _date(j['time']) ?? DateTime.now(),
        kind: (j['kind'] ?? 'nass') as String,
      );
}

class WeightEntry {
  final String id;
  DateTime date;
  double kg;

  WeightEntry({required this.id, required this.date, required this.kg});

  Map<String, dynamic> toJson() =>
      {'id': id, 'date': date.toIso8601String(), 'kg': kg};

  factory WeightEntry.fromJson(Map<String, dynamic> j) => WeightEntry(
        id: (j['id'] ?? newId()) as String,
        date: _date(j['date']) ?? DateTime.now(),
        kg: (j['kg'] as num?)?.toDouble() ?? 0,
      );
}

String fmtKg(double kg) => '${kg.toStringAsFixed(2).replaceAll('.', ',')} kg';

class CustomAppointment {
  final String id;
  String title;
  DateTime when;
  String note;
  bool remind;

  CustomAppointment({
    required this.id,
    required this.title,
    required this.when,
    this.note = '',
    this.remind = true,
  });

  int get notificationId => 2000 + (id.hashCode & 0x7ffff);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'when': when.toIso8601String(),
        'note': note,
        'remind': remind,
      };

  factory CustomAppointment.fromJson(Map<String, dynamic> j) =>
      CustomAppointment(
        id: (j['id'] ?? newId()) as String,
        title: (j['title'] ?? 'Termin') as String,
        when: _date(j['when']) ?? DateTime.now(),
        note: (j['note'] ?? '') as String,
        remind: (j['remind'] ?? true) as bool,
      );
}

class UStatus {
  DateTime? when;
  bool done;
  String note;

  UStatus({this.when, this.done = false, this.note = ''});

  Map<String, dynamic> toJson() =>
      {'when': when?.toIso8601String(), 'done': done, 'note': note};

  factory UStatus.fromJson(Map<String, dynamic> j) => UStatus(
        when: _date(j['when']),
        done: (j['done'] ?? false) as bool,
        note: (j['note'] ?? '') as String,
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
