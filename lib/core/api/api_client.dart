import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Alamat backend.
///   - Chrome / Windows       : http://localhost:3100/api/v1 (otomatis)
///   - Android emulator       : http://10.0.2.2:3100/api/v1 (otomatis)
///   - HP asli (satu Wi-Fi)   : flutter run --dart-define=API_BASE=http://IP_LAPTOP:3100/api/v1
class ApiConfig {
  ApiConfig._();

  static const _fromEnv = String.fromEnvironment('API_BASE');

  static String get base {
    if (_fromEnv.isNotEmpty) return _fromEnv;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3100/api/v1';
    }
    return 'http://localhost:3100/api/v1';
  }

  /// Alamat server tanpa /api/v1, untuk foto di /uploads.
  static String get host => base.replaceFirst(RegExp(r'/api/v1/?$'), '');
}

/// Error dari server. [message] sudah berbahasa Indonesia, aman ditampilkan.
class ApiException implements Exception {
  ApiException(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

/// Klien HTTP dengan token login. Access token hanya di memori; refresh token
/// disimpan di penyimpanan aman perangkat supaya pengguna tetap masuk setelah
/// aplikasi ditutup. Kalau access token kedaluwarsa (401), klien otomatis
/// memperbaruinya dengan refresh token, lalu mengulang permintaan.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  String? _access;
  String? _refresh;
  Future<bool>? _refreshing;

  bool get hasToken => _access != null;

  static const _refreshKey = 'eh_refresh_token';
  static const _storage = FlutterSecureStorage();

  void setTokens(String access, String refresh) {
    _access = access;
    _refresh = refresh;
    unawaited(_save(refresh));
  }

  void clear() {
    _access = null;
    _refresh = null;
    unawaited(_save(null));
  }

  Future<void> _save(String? refresh) async {
    try {
      if (refresh == null) {
        await _storage.delete(key: _refreshKey);
      } else {
        await _storage.write(key: _refreshKey, value: refresh);
      }
    } catch (_) {
      // Penyimpanan tidak tersedia: pengguna cukup masuk lagi nanti.
    }
  }

  /// Memulihkan sesi dari refresh token yang tersimpan. True kalau berhasil.
  Future<bool> restore() async {
    try {
      final saved = await _storage.read(key: _refreshKey);
      if (saved == null || saved.isEmpty) return false;
      _refresh = saved;
      return await _refreshTokens();
    } catch (_) {
      return false;
    }
  }

  /// Mengembalikan hasil JSON (Map / List / null). Melempar [ApiException]
  /// kalau server menolak atau tidak terjangkau.
  Future<dynamic> send(
    String method,
    String path, {
    Object? body,
    bool retry = true,
  }) async {
    final req = http.Request(method, Uri.parse('${ApiConfig.base}$path'));
    req.headers['Content-Type'] = 'application/json';
    req.headers['Accept'] = 'application/json';
    if (_access != null) req.headers['Authorization'] = 'Bearer $_access';
    if (body != null) req.body = jsonEncode(body);

    http.Response res;
    try {
      res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 20)),
      );
    } on TimeoutException {
      throw ApiException(0, 'Server tidak merespons. Coba lagi.');
    } catch (_) {
      throw ApiException(
        0,
        'Tidak bisa terhubung ke server. Pastikan backend menyala.',
      );
    }

    if (res.statusCode == 401 &&
        retry &&
        _refresh != null &&
        await _refreshTokens()) {
      return send(method, path, body: body, retry: false);
    }

    dynamic data;
    if (res.body.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        data = null;
      }
    }

    if (res.statusCode >= 400) {
      final m = data is Map ? data['message'] : null;
      final text = m is List ? m.join('\n') : (m ?? 'Terjadi kesalahan');
      throw ApiException(res.statusCode, text.toString());
    }
    return data;
  }

  /// Mengunggah foto (JPG/PNG/WebP, maks 5 MB) ke POST /uploads/images.
  /// Mengembalikan path-nya, mis. "/uploads/abc.jpg".
  Future<String> uploadImage(
    List<int> bytes,
    String filename, {
    bool retry = true,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.base}/uploads/images'),
    );
    if (_access != null) req.headers['Authorization'] = 'Bearer $_access';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));

    http.Response res;
    try {
      res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 30)),
      );
    } on TimeoutException {
      throw ApiException(0, 'Unggah foto terlalu lama. Coba lagi.');
    } catch (_) {
      throw ApiException(
        0,
        'Tidak bisa terhubung ke server. Pastikan backend menyala.',
      );
    }

    if (res.statusCode == 401 &&
        retry &&
        _refresh != null &&
        await _refreshTokens()) {
      return uploadImage(bytes, filename, retry: false);
    }

    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode >= 400 || data is! Map || data['url'] == null) {
      final m = data is Map ? data['message'] : null;
      throw ApiException(res.statusCode, (m ?? 'Gagal mengunggah foto').toString());
    }
    return data['url'].toString();
  }

  Future<bool> _refreshTokens() {
    final active = _refreshing;
    if (active != null) return active;
    final pending = _performRefresh();
    _refreshing = pending;
    return pending.whenComplete(() {
      if (identical(_refreshing, pending)) _refreshing = null;
    });
  }

  Future<bool> _performRefresh() async {
    final usedRefresh = _refresh;
    if (usedRefresh == null) return false;
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.base}/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': usedRefresh}),
      );
      if (res.statusCode != 200 && res.statusCode != 201) {
        if (_refresh == usedRefresh) clear();
        return false;
      }
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      if (_refresh != usedRefresh) return false;
      setTokens(d['accessToken'] as String, d['refreshToken'] as String);
      return true;
    } catch (_) {
      return false;
    }
  }
}