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
      await _push();
      await _pull();
      lastDuration = sw.elapsed;
      lastSync = DateTime.now();
      error = null;
      errorDetail = null;
      return true;
    } catch (e) {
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
