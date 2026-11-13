import 'package:flutter/services.dart';

/// Bridge to the native notification capture layer.
///
/// The native NotificationListenerService buffers captures in a local Room
/// queue while the app is closed. This channel lets Dart drain that buffer into
/// the on-device store on the next app or background run, then acknowledge the
/// rows so they are not ingested twice. Captures never travel any further than
/// this device.
class CaptureChannel {
  const CaptureChannel();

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
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> drainCaptures() =>
      _drain('drainCaptures');

  Future<List<Map<String, dynamic>>> drainGaps() => _drain('drainGaps');

  Future<void> ackCaptures(List<int> ids) => _ack('ackCaptures', ids);

  Future<void> ackGaps(List<int> ids) => _ack('ackGaps', ids);

  Future<List<Map<String, dynamic>>> _drain(String method) async {
    try {
      final result =
          await _channel.invokeListMethod<Map<dynamic, dynamic>>(method);
      if (result == null) return const [];
      return result
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<void> _ack(String method, List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>(method, ids);
    } on PlatformException {
      // Best effort; unacked rows are re-drained and the store dedupes them.
    } on MissingPluginException {
      // Ignored.
    }
  }
}
