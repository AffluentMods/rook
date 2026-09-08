import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keystore-backed store for the Gmail credentials, the issuer sender list, and
/// the last sync time. On Android this is EncryptedSharedPreferences, whose
/// keys live in the Android Keystore, so the app password never lands in plain
/// preferences or a file. Nothing here ever leaves the device.
class SecureStore {
  SecureStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _keyGmailAddress = 'gmail_address';
  static const _keyGmailAppPassword = 'gmail_app_password';
  static const _keySenders = 'issuer_senders';
  static const _keyLastSynced = 'last_synced_ms';

  /// The known issuer senders across all five institutions, plus Amazon's order
  /// and shipment addresses for enrichment. Offered as a one-tap starting point
  /// when no senders are configured; the list stays fully editable.
  static const List<String> defaultIssuerSenders = [
    'capitalone@notification.capitalone.com',
    'AmericanExpress@welcome.americanexpress.com',
    'citicards@info6.citi.com',
    'alerts@info6.citi.com', // Citi weekly balance alert
    'customer.service@servicing.synchrony.com',
    'statements@mail.synchronybank.com',
    'noreply@soundcu.com',
    'auto-confirm@amazon.com',
    'shipment-tracking@amazon.com',
  ];

  Future<String?> readGmailAddress() => _storage.read(key: _keyGmailAddress);
  Future<void> writeGmailAddress(String value) =>
      _storage.write(key: _keyGmailAddress, value: value);

  Future<String?> readAppPassword() => _storage.read(key: _keyGmailAppPassword);
  Future<void> writeAppPassword(String value) =>
      _storage.write(key: _keyGmailAppPassword, value: value);

  /// Issuer sender addresses whose emails Rook should archive. Kept empty until
  /// the user adds real senders, so the sync never pulls in unrelated mail.
  Future<List<String>> readSenders() async {
    final raw = await _storage.read(key: _keySenders);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> writeSenders(List<String> senders) =>
      _storage.write(key: _keySenders, value: jsonEncode(senders));

  Future<DateTime?> readLastSynced() async {
    final raw = await _storage.read(key: _keyLastSynced);
    if (raw == null) return null;
    final ms = int.tryParse(raw);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> writeLastSynced(DateTime when) => _storage.write(
      key: _keyLastSynced, value: when.millisecondsSinceEpoch.toString());
}
