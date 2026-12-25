// Mama-&-Papa-Verbindung: gleicht alle Einträge zwischen zwei (oder mehr) Handys ab.
// Von FGSeRaser · https://github.com/FGSeRaser
//
// Technik: Google Firebase (anonyme Anmeldung + Firestore) über die REST-Schnittstelle.
// Jede Änderung wird als eigenes Dokument unter families/<Familien-Code>/items/ gespeichert.
// Offline-Änderungen werden gemerkt und beim nächsten Abgleich nachgeschickt.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_config.dart';

typedef SyncItems = Map<String, Map<String, dynamic>?>;

/// Unter dem Code gibt es (für uns) keine Familie auf dem Server.
class _NoFamily implements Exception {
  @override
  String toString() => 'NoFamily';
}

class _Pending {
  final Map<String, dynamic>? data;
  final int at;
  const _Pending(this.data, this.at);

  Map<String, dynamic> toJson() => {'data': data, 'at': at};
  factory _Pending.fromJson(Map<String, dynamic> j) =>
      _Pending(j['data'] as Map<String, dynamic>?, (j['at'] ?? 0) as int);
}

class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _key = 'kruemelzeit_sync_v1';
  /// Alle Zeichen, die in Codes vorkommen dürfen (auch ältere Codes).
  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  /// Neue Codes nur ohne Verwechsler (kein 2/Z, 5/S, 8/B, U/V).
  static const _newAlphabet = '345679ACDEFGHJKLMNPQRTWXY';

  /// Zeichen, die beim Abtippen gern verwechselt werden.
  static const _lookalikes = {
    '2': 'Z', 'Z': '2', '5': 'S', 'S': '5', '8': 'B', 'B': '8', 'U': 'V', 'V': 'U',
  };
  static const codeLength = 12;
  static const _interval = Duration(seconds: 30);

  SharedPreferences? _prefs;

  /// Eine dauerhafte Verbindung zum Server (Keep-Alive) statt für jede Anfrage
  /// eine neue – spart DNS, TLS-Handshake und damit viele Sekunden pro Abgleich.
  final http.Client _http = IOClient(HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 90));

  /// true, wenn der Abgleich von Hand gestartet wurde (nur dann dreht der Kreis).
  bool _manual = false;
  bool get showBusy => busy && _manual;

  /// Wie lange der letzte Abgleich gedauert hat.
  Duration? lastDuration;

  /// Familien-Code (ohne Bindestriche). null = nicht verbunden.
  String? familyId;

  /// „Mama“ oder „Papa“ (wer dieses Handy benutzt)
  String who = 'Mama';

  String? _uid;
  String? _refreshToken;
  String? _idToken;
  DateTime? _tokenUntil;
  DateTime? _cursor; // Serverzeit des neuesten abgeholten Eintrags

  /// „<Familie>|<Nutzer-Id>“, wenn dieses Handy dort als Mitglied eingetragen ist.
  String? _memberOf;

  /// Familie, deren Familien-Dokument sicher existiert (dann nie neu anlegen).
  String? _famOk;
  final Map<String, _Pending> _pending = {};

  DateTime? lastSync;
  String? error;

  /// Technische Fehlermeldung (für die Fehlersuche, klein angezeigt).
  String? errorDetail;

  /// true, sobald alle Einträge dieses Handys auf dem Server liegen.
  bool get uploaded => connected && lastSync != null && _pending.isEmpty && error == null;
  bool busy = false;

  Timer? _timer;
  Timer? _debounce;
  bool _foreground = true;

  /// Vom AppStore gesetzt: alle Einträge als Schlüssel → Daten
  SyncItems Function()? exportAll;

  /// Vom AppStore gesetzt: Änderungen vom anderen Handy übernehmen
  Future<void> Function(SyncItems changes)? applyRemote;

  bool get configured => FirebaseConfig.isSet;
  bool get connected => familyId != null;
  int get pendingCount => _pending.length;

  String get prettyCode => formatCode(familyId ?? '');

  static String formatCode(String c) {
    final b = StringBuffer();
    for (var i = 0; i < c.length; i++) {
      if (i > 0 && i % 4 == 0) b.write('-');
      b.write(c[i]);
    }
    return b.toString();
  }

  static String normalizeCode(String input) =>
      input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Mögliche Tippfehler-Varianten (2↔Z, 5↔S, 8↔B, U↔V), höchstens [limit] Stück.
  static List<String> codeVariants(String c, {int limit = 32}) {
    final out = <String>[c];
    for (var i = 0; i < c.length && out.length < limit; i++) {
      final alt = _lookalikes[c[i]];
      if (alt == null) continue;
      final n = out.length;
      for (var j = 0; j < n && out.length < limit; j++) {
        final v = out[j];
        out.add(v.substring(0, i) + alt + v.substring(i + 1));
      }
    }
    return out;
  }

  static bool validCode(String c) =>
      c.length == codeLength && c.split('').every(_alphabet.contains);

  // ---------- Laden & Speichern ----------

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_key);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        familyId = j['familyId'] as String?;
        who = (j['who'] ?? 'Mama') as String;
        _uid = j['uid'] as String?;
        _refreshToken = j['refresh'] as String?;
        _idToken = j['idToken'] as String?;
        final tu = j['tokenUntil'] as String?;
        _tokenUntil = tu == null ? null : DateTime.tryParse(tu);
        _memberOf = j['memberOf'] as String?;
        _famOk = j['famOk'] as String?;
        final c = j['cursor'] as String?;
        _cursor = c == null ? null : DateTime.tryParse(c);
        final ls = j['lastSync'] as String?;
        lastSync = ls == null ? null : DateTime.tryParse(ls);
        final p = (j['pending'] ?? <String, dynamic>{}) as Map<String, dynamic>;
        _pending
          ..clear()
          ..addAll(p.map((k, v) =>
              MapEntry(k, _Pending.fromJson(v as Map<String, dynamic>))));
      } catch (e) {
        debugPrint('Krümelzeit-Sync: Zustand nicht lesbar: $e');
      }
    }
    WidgetsBinding.instance.addObserver(this);
    _restartTimer();
    if (connected) unawaited(syncNow());
  }

  Future<void> _save() async {
    await _prefs?.setString(
      _key,
      jsonEncode({
        'familyId': familyId,
        'who': who,
        'uid': _uid,
        'refresh': _refreshToken,
        'idToken': _idToken,
        'tokenUntil': _tokenUntil?.toIso8601String(),
        'cursor': _cursor?.toUtc().toIso8601String(),
        'memberOf': _memberOf,
        'famOk': _famOk,
        'lastSync': lastSync?.toIso8601String(),
        'pending': _pending.map((k, v) => MapEntry(k, v.toJson())),
      }),
    );
  }

  // ---------- App im Vorder-/Hintergrund ----------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _restartTimer();
    if (_foreground && connected) unawaited(syncNow());
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!connected || !configured || !_foreground) return;
    _timer = Timer.periodic(_interval, (_) => syncNow());
  }

  // ---------- Änderungen von diesem Handy ----------

  /// Merkt eine lokale Änderung (data == null bedeutet gelöscht) und schickt sie bald los.
  void queue(String key, Map<String, dynamic>? data) {
    if (!connected) return;
    _pending[key] = _Pending(data, DateTime.now().millisecondsSinceEpoch);
    unawaited(_save());
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () => syncNow());
  }

  // ---------- Verbinden / Trennen ----------

  static String _newCode() {
    final r = Random.secure();
    return List.generate(
        codeLength, (_) => _newAlphabet[r.nextInt(_newAlphabet.length)]).join();
  }

  /// Neue Familie anlegen: alle Einträge dieses Handys werden hochgeladen.
  Future<bool> createFamily(String whoName) async {
    familyId = _newCode();
    who = whoName;
    _cursor = null;
    _memberOf = null;
    _famOk = null;
    _pending.clear();
    final all = exportAll?.call() ?? <String, Map<String, dynamic>?>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    all.forEach((k, v) => _pending[k] = _Pending(v, now));
    await _save();
    _restartTimer();
    notifyListeners();
    return syncNow(manual: true);
  }

  /// Einer bestehenden Familie beitreten. Die Daten der Familie haben Vorrang,
  /// Einträge, die nur auf diesem Handy existieren, werden dazugelegt.
  Future<bool> joinFamily(String code, String whoName) async {
    final c = normalizeCode(code);
    if (!validCode(c)) {
      error = 'Der Code muss $codeLength Zeichen haben (z. B. ABCD-EFGH-2345).';
      notifyListeners();
      return false;
    }
    final oldFamily = familyId;
    familyId = c;
    who = whoName;
    _cursor = null;
    _pending.clear();
    busy = true;
    _manual = true;
    error = null;
    errorDetail = null;
    notifyListeners();
    try {
      await _ensureToken();
      var remoteKeys = <String>{};
      for (final v in codeVariants(c)) {
        familyId = v;
        _cursor = null;
        try {
          await _ensureMember(v, mayCreate: false);
        } on _NoFamily {
          continue; // gibt es nicht → nächste Schreibweise probieren
        }
        remoteKeys = await _pull();
        if (remoteKeys.isNotEmpty) break;
      }
      if (remoteKeys.isEmpty) {
        familyId = oldFamily;
        error = 'Unter diesem Code ist noch nichts gespeichert. '
            'Auf dem anderen Handy muss unter dem Code „Alles abgeglichen ✓“ stehen. '
            'Am sichersten den Code per WhatsApp schicken und hier mit „Einfügen“ übernehmen.';
        return false;
      }
      final local = exportAll?.call() ?? <String, Map<String, dynamic>?>{};
      final now = DateTime.now().millisecondsSinceEpoch;
      local.forEach((k, v) {
        if (v != null && !remoteKeys.contains(k)) _pending[k] = _Pending(v, now);
      });
      await _push();
      _famOk = familyId;
      lastSync = DateTime.now();
      return true;
    } catch (e) {
      familyId = oldFamily;
      error = _friendly(e);
      errorDetail = _short(e);
      return false;
    } finally {
      busy = false;
      _manual = false;
      await _save();
      _restartTimer();
      notifyListeners();
    }
  }

  /// Verbindung trennen. Die Einträge bleiben auf diesem Handy erhalten.
  Future<void> leave() async {
    final fam = familyId;
    final uid = _uid;
    if (fam != null && uid != null && configured) {
      try {
        await _ensureToken();
        await _commit([
          {'delete': '$_db/families/$fam/members/$uid'}
        ]);
      } catch (_) {}
    }
    _memberOf = null;
    _famOk = null;
    familyId = null;
    _cursor = null;
    _pending.clear();
    lastSync = null;
    error = null;
    errorDetail = null;
    await _save();
    _restartTimer();
    notifyListeners();
  }

  // ---------- Abgleich ----------

  Future<bool> syncNow({bool manual = false}) async {
    if (!connected || !configured) return false;
    if (busy) {
      // Läuft schon – bei Knopfdruck wenigstens den Kreis zeigen
      if (manual && !_manual) {
        _manual = true;
        notifyListeners();
      }
      return false;
    }
    busy = true;
    _manual = manual;
    if (manual) notifyListeners();
    final sw = Stopwatch()..start();
    try {
      await _ensureToken();
      final fam = familyId!;
      await _ensureMember(fam, mayCreate: _famOk != fam);
      _famOk = fam;
      await _push();
      await _pull();
      lastDuration = sw.elapsed;
      lastSync = DateTime.now();
      error = null;
      errorDetail = null;
      return true;
    } on _NoFamily {
      error = 'Die Familie gibt es auf dem Server nicht mehr. '
          'Bitte „Trennen“ und neu verbinden.';
      errorDetail = null;
      return false;
    } catch (e) {
      // Kein Zugriff (z. B. neue Anmeldung) → Mitgliedschaft beim nächsten Mal neu eintragen
      if (e.toString().contains('403')) _memberOf = null;
      error = _friendly(e);
      errorDetail = _short(e);
      debugPrint('Krümelzeit-Sync: $e');
      return false;
    } finally {
      busy = false;
      _manual = false;
      await _save();
      notifyListeners();
    }
  }

  static String _short(Object e) {
    final s = e.toString().replaceAll(RegExp(r'\s+'), ' ');
    return s.length > 220 ? '${s.substring(0, 220)} …' : s;
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('Failed host lookup')) {
      return 'Server nicht erreichbar – Internet für Krümelzeit gesperrt '
          '(Mobile Daten/Datensparmodus) oder ein privates DNS/Werbeblocker blockt googleapis.com.';
    }
    if (s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('TimeoutException')) {
      return 'Kein Internet – wird später automatisch abgeglichen.';
    }
    if (s.contains('PERMISSION_DENIED') || s.contains('403')) {
      return 'Kein Zugriff – die Firestore-Regeln erlauben das Speichern nicht.';
    }
    if (s.contains('NOT_FOUND') || s.contains(' 404')) {
      return 'Die Firestore-Datenbank fehlt im Firebase-Projekt.';
    }
    if (s.contains('ADMIN_ONLY_OPERATION') || s.contains('OPERATION_NOT_ALLOWED')) {
      return 'Anonyme Anmeldung ist in Firebase nicht eingeschaltet.';
    }
    return 'Abgleich fehlgeschlagen – wird später erneut versucht.';
  }

  // ---------- Anmeldung (anonym) ----------

  Future<void> _ensureToken() async {
    final until = _tokenUntil;
    if (_idToken != null &&
        until != null &&
        until.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      return;
    }
    final rt = _refreshToken;
    if (rt != null) {
      final r = await _http
          .post(
            Uri.parse(
                'https://securetoken.googleapis.com/v1/token?key=${FirebaseConfig.apiKey}'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'grant_type': 'refresh_token', 'refresh_token': rt},
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        _idToken = j['id_token'] as String?;
        _refreshToken = (j['refresh_token'] as String?) ?? rt;
        _uid = (j['user_id'] as String?) ?? _uid;
        _tokenUntil = DateTime.now().add(
            Duration(seconds: int.tryParse('${j['expires_in']}') ?? 3600));
        return;
      }
    }
    final r = await _http
        .post(
          Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${FirebaseConfig.apiKey}'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'returnSecureToken': true}),
        )
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw Exception('Anmeldung ${r.statusCode}: ${r.body}');
    }
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    _idToken = j['idToken'] as String?;
    _refreshToken = j['refreshToken'] as String?;
    _uid = j['localId'] as String?;
    _tokenUntil = DateTime.now()
        .add(Duration(seconds: int.tryParse('${j['expiresIn']}') ?? 3600));
  }

  // ---------- Firestore ----------

  String get _db =>
      'projects/${FirebaseConfig.projectId}/databases/(default)/documents';

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $_idToken',
        'Content-Type': 'application/json',
      };

  Future<http.Response> _commit(List<Map<String, dynamic>> writes) => _http
      .post(
        Uri.parse('https://firestore.googleapis.com/v1/$_db:commit'),
        headers: _headers,
        body: jsonEncode({'writes': writes}),
      )
      .timeout(const Duration(seconds: 25));

  /// Trägt dieses Handy als Mitglied der Familie ein. Nur Mitglieder dürfen
  /// laut Firestore-Regeln Einträge lesen und schreiben.
  /// [mayCreate]: Familie anlegen, falls es sie noch nicht gibt (beim Erstellen
  /// und einmalig für Familien aus älteren Versionen).
  Future<void> _ensureMember(String fam, {required bool mayCreate}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Keine Anmeldung');
    if (_memberOf == '$fam|$uid') return;
    if (mayCreate) {
      final r = await _commit([
        {
          'update': {
            'name': '$_db/families/$fam',
            'fields': {
              'createdBy': {'stringValue': uid}
            },
          },
          'updateTransforms': [
            {'fieldPath': 'createdAt', 'setToServerValue': 'REQUEST_TIME'}
          ],
          'currentDocument': {'exists': false},
        }
      ]);
      // „gibt es schon“ (400/403/409) ist hier normal
      if (r.statusCode >= 500) throw Exception('Familie ${r.statusCode}: ${r.body}');
    }
    final r = await _commit([
      {
        'update': {
          'name': '$_db/families/$fam/members/$uid',
          'fields': {
            'who': {'stringValue': who}
          },
        },
        'updateTransforms': [
          {'fieldPath': 'joinedAt', 'setToServerValue': 'REQUEST_TIME'}
        ],
      }
    ]);
    if (r.statusCode == 403 || r.statusCode == 404) throw _NoFamily();
    if (r.statusCode != 200) throw Exception('Mitglied ${r.statusCode}: ${r.body}');
    _memberOf = '$fam|$uid';
  }

  /// Namen aller Dokumente einer Unter-Sammlung (items/members) der Familie.
  Future<List<String>> _listDocs(String fam, String collection) async {
    final r = await _http
        .post(
          Uri.parse('https://firestore.googleapis.com/v1/$_db/families/$fam:runQuery'),
          headers: _headers,
          body: jsonEncode({
            'structuredQuery': {
              'from': [
                {'collectionId': collection}
              ],
              'select': {'fields': <Map<String, dynamic>>[]},
            }
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw Exception('Liste ${r.statusCode}: ${r.body}');
    final out = <String>[];
    for (final row in jsonDecode(r.body) as List<dynamic>) {
      final doc = (row as Map<String, dynamic>)['document'];
      if (doc is Map<String, dynamic> && doc['name'] is String) out.add(doc['name'] as String);
    }
    return out;
  }

  /// Löscht ALLE Daten der Familie auf dem Server (Einträge, Mitglieder, Familie)
  /// und trennt dieses Handy. Die Einträge auf den Handys bleiben erhalten.
  Future<bool> deleteServerData() async {
    final fam = familyId;
    if (fam == null || !configured) return false;
    busy = true;
    _manual = true;
    error = null;
    notifyListeners();
    try {
      await _ensureToken();
      await _ensureMember(fam, mayCreate: false);
      final items = await _listDocs(fam, 'items');
      for (var i = 0; i < items.length; i += 400) {
        final part = items.sublist(i, min(i + 400, items.length));
        final r = await _commit([for (final n in part) {'delete': n}]);
        if (r.statusCode != 200) throw Exception('Löschen ${r.statusCode}: ${r.body}');
      }
      final own = '$_db/families/$fam/members/$_uid';
      final members = await _listDocs(fam, 'members');
      final others = members.where((m) => !m.endsWith('/members/$_uid')).toList();
      if (others.isNotEmpty) {
        await _commit([for (final n in others) {'delete': n}]);
      }
      await _commit([
        {'delete': '$_db/families/$fam'}
      ]);
      await _commit([
        {'delete': own}
      ]);
      busy = false;
      _manual = false;
      await leave();
      return true;
    } catch (e) {
      error = _friendly(e);
      errorDetail = _short(e);
      return false;
    } finally {
      busy = false;
      _manual = false;
      notifyListeners();
    }
  }

  static String _docId(String key) =>
      key.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');

  Future<void> _push() async {
    final fam = familyId;
    if (fam == null || _pending.isEmpty) return;
    final snapshot = Map<String, _Pending>.from(_pending);
    final keys = snapshot.keys.toList();
    for (var i = 0; i < keys.length; i += 400) {
      final part = keys.sublist(i, min(i + 400, keys.length));
      final writes = [
        for (final k in part)
          {
            'update': {
              'name': '$_db/families/$fam/items/${_docId(k)}',
              'fields': {
                'key': {'stringValue': k},
                'data': {
                  'stringValue': snapshot[k]?.data == null
                      ? ''
                      : jsonEncode(snapshot[k]?.data)
                },
                'deleted': {'booleanValue': snapshot[k]?.data == null},
                'updatedAt': {'integerValue': '${snapshot[k]?.at ?? 0}'},
                'by': {'stringValue': who},
                'uid': {'stringValue': _uid ?? ''},
              },
            },
            'updateTransforms': [
              {'fieldPath': 'serverTime', 'setToServerValue': 'REQUEST_TIME'}
            ],
          }
      ];
      final r = await _http
          .post(
            Uri.parse('https://firestore.googleapis.com/v1/$_db:commit'),
            headers: _headers,
            body: jsonEncode({'writes': writes}),
          )
          .timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) {
        throw Exception('Hochladen ${r.statusCode}: ${r.body}');
      }
      for (final k in part) {
        // Nur entfernen, wenn in der Zwischenzeit nicht erneut geändert
        if (_pending[k]?.at == snapshot[k]?.at) _pending.remove(k);
      }
    }
  }

  /// Holt neue Einträge ab und gibt alle gesehenen Schlüssel zurück.
  Future<Set<String>> _pull() async {
    final fam = familyId;
    if (fam == null) return <String>{};
    final cursor = _cursor;
    final query = <String, dynamic>{
      'from': [
        {'collectionId': 'items'}
      ],
      'orderBy': [
        {
          'field': {'fieldPath': 'serverTime'},
          'direction': 'ASCENDING'
        }
      ],
    };
    if (cursor != null) {
      // Kleiner Überlapp, damit nichts verloren geht (doppelt übernehmen schadet nicht)
      final from = cursor.subtract(const Duration(seconds: 60)).toUtc();
      query['where'] = {
        'fieldFilter': {
          'field': {'fieldPath': 'serverTime'},
          'op': 'GREATER_THAN',
          'value': {'timestampValue': from.toIso8601String()},
        }
      };
    }
    final r = await _http
        .post(
          Uri.parse(
              'https://firestore.googleapis.com/v1/$_db/families/$fam:runQuery'),
          headers: _headers,
          body: jsonEncode({'structuredQuery': query}),
        )
        .timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) {
      throw Exception('Abholen ${r.statusCode}: ${r.body}');
    }
    final rows = jsonDecode(r.body) as List<dynamic>;
    final changes = <String, Map<String, dynamic>?>{};
    final seen = <String>{};
    var newest = cursor;
    for (final row in rows) {
      final doc = (row as Map<String, dynamic>)['document'];
      if (doc is! Map<String, dynamic>) continue;
      final f = (doc['fields'] ?? <String, dynamic>{}) as Map<String, dynamic>;
      final key = _str(f['key']);
      if (key == null || key.isEmpty) continue;
      seen.add(key);
      final st = _time(f['serverTime']);
      if (st != null && (newest == null || st.isAfter(newest))) newest = st;
      if (_pending.containsKey(key)) continue; // eigene, noch nicht gesendete Änderung gewinnt
      final deleted = (f['deleted'] as Map<String, dynamic>?)?['booleanValue'] == true;
      final raw = _str(f['data']) ?? '';
      if (deleted || raw.isEmpty) {
        changes[key] = null;
      } else {
        try {
          changes[key] = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {}
      }
    }
    if (changes.isNotEmpty) await applyRemote?.call(changes);
    _cursor = newest;
    return seen;
  }

  static String? _str(dynamic v) =>
      v is Map<String, dynamic> ? v['stringValue'] as String? : null;

  static DateTime? _time(dynamic v) {
    if (v is! Map<String, dynamic>) return null;
    final s = v['timestampValue'] as String?;
    if (s == null) return null;
    // Firestore liefert bis zu 9 Nachkommastellen – Dart braucht höchstens 6
    final cut = s.replaceFirstMapped(
        RegExp(r'\.(\d{6})\d+'), (m) => '.${m.group(1)}');
    return DateTime.tryParse(cut);
  }
}
