import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class KetSatBaoMat {
  static const FlutterSecureStorage _kho = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static Future<void> luu(String key, String value) =>
      _kho.write(key: key, value: value);

  static Future<String?> doc(String key) => _kho.read(key: key);

  static Future<void> xoa(String key) => _kho.delete(key: key);
}

