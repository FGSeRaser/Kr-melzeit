// In-App-Aktualisierung: prüft das neueste GitHub-Release und installiert es.
// Von FGSeRaser · https://github.com/FGSeRaser
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

import 'version.dart';

class UpdateInfo {
  final String version;
  final String url;
  const UpdateInfo(this.version, this.url);
}

class Updater extends ChangeNotifier {
  Updater._();
  static final Updater instance = Updater._();

  static const _api =
      'https://api.github.com/repos/FGSeRaser/Kr-melzeit/releases/latest';

  UpdateInfo? available;
  bool checking = false;
  DateTime? lastCheck;
  String? error;

  /// Fortschritt in Prozent während des Downloads, sonst null.
  int? progress;
  String? status;

  bool get downloading => progress != null;

  static List<int> parse(String v) {
    final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
    if (m == null) return const [0, 0, 0];
    return [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }

  /// true, wenn [remote] neuer ist als [local] (z. B. „v1.4.1-build12“ > „1.4.0“).
  static bool isNewer(String remote, String local) {
    final a = parse(remote);
    final b = parse(local);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  /// Prüft auf ein neues Release. Mit [onlyIfStale] höchstens alle 6 Stunden.
  Future<void> check({bool silent = false, bool onlyIfStale = false}) async {
    final lc = lastCheck;
    if (onlyIfStale &&
        lc != null &&
        DateTime.now().difference(lc) < const Duration(hours: 6)) {
      return;
    }
    if (checking || downloading) return;
    checking = true;
    if (!silent) error = null;
    notifyListeners();
    try {
      final r = await http.get(Uri.parse(_api), headers: {
        'Accept': 'application/vnd.github+json'
      }).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('GitHub ${r.statusCode}');
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final tag = (j['tag_name'] ?? '') as String;
      String? url;
      for (final a in (j['assets'] as List?) ?? const []) {
        final m = a as Map<String, dynamic>;
        if (((m['name'] ?? '') as String).toLowerCase().endsWith('.apk')) {
          url = m['browser_download_url'] as String?;
          break;
        }
      }
      final p = parse(tag);
      available = (url != null && isNewer(tag, appVersion))
          ? UpdateInfo('${p[0]}.${p[1]}.${p[2]}', url)
          : null;
      lastCheck = DateTime.now();
      error = null;
    } catch (e) {
      debugPrint('Krümelzeit-Update: $e');
      if (!silent) error = 'Konnte nicht nach Updates suchen – Internet da?';
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  /// Lädt die neue APK herunter und öffnet die Installation.
  void install() {
    final u = available;
    if (u == null || downloading) return;
    progress = 0;
    status = 'Lade herunter …';
    error = null;
    notifyListeners();
    try {
      OtaUpdate()
          .execute(u.url, destinationFilename: 'Kruemelzeit-${u.version}.apk')
          .listen(
        (OtaEvent e) {
          switch (e.status) {
            case OtaStatus.DOWNLOADING:
              progress = int.tryParse(e.value ?? '') ?? progress;
              status = 'Lade herunter … ${progress ?? 0} %';
            case OtaStatus.INSTALLING:
              progress = null;
              status = 'Installation geöffnet – bitte „Aktualisieren“ tippen.';
            case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
              progress = null;
              status = null;
              error = 'Bitte erlauben: Krümelzeit darf Apps installieren '
                  '(Einstellungen → Apps → Krümelzeit → Unbekannte Apps installieren). '
                  'Danach nochmal tippen.';
            default:
              progress = null;
              status = null;
              error = 'Update fehlgeschlagen (${e.status.name}). '
                  'Alternativ über den Download-Link auf GitHub installieren.';
          }
          notifyListeners();
        },
        onError: (Object e) {
          progress = null;
          status = null;
          error = 'Update fehlgeschlagen: $e';
          notifyListeners();
        },
      );
    } catch (e) {
      progress = null;
      status = null;
      error = 'Update fehlgeschlagen: $e';
      notifyListeners();
    }
  }
}
