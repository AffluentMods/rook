import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// Bridge to the native notification capture layer.
///
/// The native NotificationListenerService buffers captures in a local Room
/// queue while the app is closed. This channel lets Dart drain that buffer into
/// the on-device store on the next app or background run, then acknowledge the
/// rows so they are not ingested twice. Captures never travel any further than
/// this device.
///
/// In a WorkManager background isolate, MainActivity is not running so
/// CapturePlugin is not registered on the headless FlutterEngine. When a
/// drain/ack call hits MissingPluginException on Android, this class falls back
/// to reading and updating Room's SQLite file directly.
class CaptureChannel {
  const CaptureChannel({this.overrideDbPath});

  /// Optional path to a capture SQLite database, for tests.
  final String? overrideDbPath;

  static const MethodChannel _channel =
      MethodChannel('labs.affluent.rook/capture');

  Future<bool> isCaptureEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isCaptureEnabled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openCaptureSettings() async {
    try {
      await _channel.invokeMethod<void>('openCaptureSettings');
    } on PlatformException {
      // Surfaced on resume by the settings screen re-checking status.
    } on MissingPluginException {
      // No capture layer on this platform.
    }
  }

  Future<void> setDiscoveryMode(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setDiscoveryMode', enabled);
    } on PlatformException {
      // Ignored.
    } on MissingPluginException {
      // Ignored.
    }
  }

  Future<bool> isDiscoveryEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isDiscoveryEnabled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Asks the listener to store the tracked notifications still in the shade,
  /// so one that arrived before its app was tracked, or while the listener was
  /// unbound, is not missed. Returns how many it stored, or null when the
  /// listener is not connected.
  Future<int?> captureActive() async {
    try {
      return await _channel.invokeMethod<int>('captureActive');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<int> pendingCount() async {
    try {
      return await _channel.invokeMethod<int>('pendingCount') ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return _pendingCountDirect();
    }
  }

  Future<List<Map<String, dynamic>>> drainCaptures() async {
    try {
      final result =
          await _channel.invokeListMethod<Map<dynamic, dynamic>>('drainCaptures');
      if (result == null) return const [];
      return result
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return _drainCapturesDirect();
    }
  }

  Future<List<Map<String, dynamic>>> drainGaps() async {
    try {
      final result =
          await _channel.invokeListMethod<Map<dynamic, dynamic>>('drainGaps');
      if (result == null) return const [];
      return result
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return _drainGapsDirect();
    }
  }

  Future<void> ackCaptures(List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ackCaptures', ids);
    } on PlatformException {
      // Best effort; unacked rows are re-drained and the store dedupes them.
    } on MissingPluginException {
      await _ackCapturesDirect(ids);
    }
  }

  Future<void> ackGaps(List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ackGaps', ids);
    } on PlatformException {
      // Best effort; unacked rows are re-drained and the store dedupes them.
    } on MissingPluginException {
      await _ackGapsDirect(ids);
    }
  }

  Future<Database?> _openCaptureDb() async {
    final String path;
    if (overrideDbPath != null) {
      path = overrideDbPath!;
    } else if (Platform.isAndroid) {
      final docs = await getApplicationDocumentsDirectory();
      path = p.join(p.dirname(docs.path), 'databases', 'rook_capture.db');
    } else {
      return null;
    }
    if (!File(path).existsSync()) return null;
    try {
      final db = sqlite3.open(path);
      db.execute('PRAGMA busy_timeout = 5000');
      return db;
    } catch (_) {
      return null;
    }
  }

  Future<int> _pendingCountDirect() async {
    final db = await _openCaptureDb();
    if (db == null) return 0;
    try {
      final rows = db.select(
          "SELECT COUNT(*) AS c FROM captures WHERE status = 'PENDING'");
      return rows.isEmpty ? 0 : (rows.first['c'] as int? ?? 0);
    } catch (_) {
      return 0;
    } finally {
      db.dispose();
    }
  }

  Future<List<Map<String, dynamic>>> _drainCapturesDirect() async {
    final db = await _openCaptureDb();
    if (db == null) return const [];
    try {
      final rows = db.select(
          "SELECT id, uuid, packageName, title, text, bigText, subText, postedAt, capturedAt "
          "FROM captures WHERE status = 'PENDING' ORDER BY capturedAt ASC LIMIT 100");
      return [
        for (final r in rows)
          {
            'id': r['id'],
            'uuid': r['uuid'],
            'package': r['packageName'],
            'title': r['title'],
            'text': r['text'],
            'bigText': r['bigText'],
            'subText': r['subText'],
            'postedAt': r['postedAt'],
            'capturedAt': r['capturedAt'],
          },
      ];
    } catch (_) {
      return const [];
    } finally {
      db.dispose();
    }
  }

  Future<void> _ackCapturesDirect(List<int> ids) async {
    final db = await _openCaptureDb();
    if (db == null) return;
    try {
      db.execute('BEGIN');
      final stmt =
          db.prepare("UPDATE captures SET status = 'UPLOADED' WHERE id = ?");
      try {
        for (final id in ids) {
          stmt.execute([id]);
        }
      } finally {
        stmt.dispose();
      }
      db.execute('COMMIT');
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    } finally {
      db.dispose();
    }
  }

  Future<List<Map<String, dynamic>>> _drainGapsDirect() async {
    final db = await _openCaptureDb();
    if (db == null) return const [];
    try {
      final rows = db.select(
          'SELECT id, deviceId, startedAt, endedAt, reason '
          'FROM gap_markers WHERE uploaded = 0 AND endedAt IS NOT NULL');
      return [
        for (final r in rows)
          {
            'id': r['id'],
            'deviceId': r['deviceId'],
            'startedAt': r['startedAt'],
            'endedAt': r['endedAt'],
            'reason': r['reason'],
          },
      ];
    } catch (_) {
      return const [];
    } finally {
      db.dispose();
    }
  }

  Future<void> _ackGapsDirect(List<int> ids) async {
    final db = await _openCaptureDb();
    if (db == null) return;
    try {
      db.execute('BEGIN');
      final stmt =
          db.prepare('UPDATE gap_markers SET uploaded = 1 WHERE id = ?');
      try {
        for (final id in ids) {
          stmt.execute([id]);
        }
      } finally {
        stmt.dispose();
      }
      db.execute('COMMIT');
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
    } finally {
      db.dispose();
    }
  }
}
