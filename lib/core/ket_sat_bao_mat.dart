import 'moi_truong.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class KetSatBaoMat {
  static const FlutterSecureStorage _kho = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static String _key(String key) => '${laBanTest ? duAnTest : duAnChinh}_$key';

  static Future<void> luu(String key, String value) =>
      _kho.write(key: _key(key), value: value);

  static Future<String?> doc(String key) => _kho.read(key: _key(key));

  static Future<void> xoa(String key) => _kho.delete(key: _key(key));
}
