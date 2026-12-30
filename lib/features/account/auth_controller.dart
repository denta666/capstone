import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api/api_client.dart';
import '../../models/seller_application.dart';
import '../../models/user_account.dart';
import '../cart/cart_controller.dart';
import '../production/learning_progress.dart';
import '../reviews/review_controller.dart';
import 'order_controller.dart';

/// Autentikasi dan pengajuan penjual lewat backend.
/// Kata sandi tidak disimpan di aplikasi.
class AuthController extends ChangeNotifier {
  AuthController._();

  static final AuthController instance = AuthController._();

  UserAccount? _current;
  SellerApplication? _application;

  UserAccount? get current => _current;
  bool get isLoggedIn => _current != null;
  bool get isSeller => _current?.role == UserRole.penjual;

  /// Pengajuan penjual milik akun yang sedang masuk (null kalau belum ada).
  SellerApplication? applicationOf(String email) =>
      _current?.email == email ? _application : null;

  // ======================= Konversi =======================

  static UserAccount _userFromJson(Map<String, dynamic> u) {
    // Role "admin" hanya dipakai di panel web, jadi di aplikasi dianggap pembeli.
    final role = u['role'] == 'penjual' ? UserRole.penjual : UserRole.pembeli;
    return UserAccount(
      name: (u['name'] ?? '').toString(),
      email: (u['email'] ?? '').toString(),
      role: role,
      phone: (u['phone'] ?? '').toString(),
      address: (u['address'] ?? '').toString(),
    );
  }

  static SellerApplication _applicationFromJson(Map<String, dynamic> j) {
    // Jenis penjual disimpan di awal deskripsi: "<jenis>. <deskripsi>".
    var type = SellerType.rumahan;
    var desc = (j['description'] ?? '').toString();
    for (final t in SellerType.values) {
      if (desc.startsWith('${t.label}. ')) {
        type = t;
        desc = desc.substring(t.label.length + 2);
        break;
      }
    }
    return SellerApplication(
      email: (j['email'] ?? '').toString(),
      storeName: (j['storeName'] ?? '').toString(),
      productTypes: [for (final t in (j['productTypes'] as List)) t.toString()],
      source: (j['source'] ?? '').toString(),
      city: (j['city'] ?? '').toString(),
      address: (j['address'] ?? '').toString(),
      phone: (j['phone'] ?? '').toString(),
      description: desc,
      submittedAt: DateTime.parse(j['submittedAt'].toString()).toLocal(),
      status: ApplicationStatus.values.byName(j['status'].toString()),
      rejectionNote: j['rejectionNote']?.toString(),
      sellerType: type,
    );
  }

  // ======================= Sesi =======================

  void _startSession(Map<String, dynamic> d) {
    ApiClient.instance.setTokens(
      d['accessToken'] as String,
      d['refreshToken'] as String,
    );
    _current = _userFromJson(d['user'] as Map<String, dynamic>);
    _application = null;
    notifyListeners();
    unawaited(OrderController.instance.load());
    unawaited(LearningProgress.instance.load());
    unawaited(_loadApplication());
  }

  /// Dipanggil sekali saat aplikasi dibuka: masuk otomatis kalau pengguna
  /// sebelumnya sudah login dan belum keluar.
  Future<void> restoreSession() async {
    if (_current != null) return;
    if (!await ApiClient.instance.restore()) return;
    try {
      final me = await ApiClient.instance.send('GET', '/auth/me');
      _current = _userFromJson(me as Map<String, dynamic>);
      _application = null;
      notifyListeners();
      unawaited(OrderController.instance.load());
      unawaited(LearningProgress.instance.load());
      unawaited(_loadApplication());
    } on ApiException catch (e) {
      // Akun dihapus atau token tidak berlaku lagi: bersihkan sesi tersimpan.
      if (e.status == 401 || e.status == 403) ApiClient.instance.clear();
    }
  }

  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> login(String email, String password) async {
    try {
      final d = await ApiClient.instance.send(
        'POST',
        '/auth/login',
        body: {'email': email.trim().toLowerCase(), 'password': password},
      );
      _startSession(d as Map<String, dynamic>);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Semua akun baru adalah Pembeli. Untuk menjadi penjual, pengguna harus
  /// mengajukan lewat formulir (lihat [submitSellerApplication]).
  /// Mengembalikan pesan error, atau null kalau berhasil (langsung masuk).
  Future<String?> register({
    required String name,
    required String email,
    required String password,
    String phone = '',
  }) async {
    try {
      final d = await ApiClient.instance.send(
        'POST',
        '/auth/register',
        body: {
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          if (phone.trim().isNotEmpty) 'phone': phone.trim(),
        },
      );
      _startSession(d as Map<String, dynamic>);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Mengirim permintaan tautan atur ulang kata sandi ke server.
  /// Mengembalikan pesan error, atau null kalau permintaan berhasil diterima.
  Future<String?> forgotPassword(String email) async {
    try {
      await ApiClient.instance.send(
        'POST',
        '/auth/forgot-password',
        body: {'email': email.trim().toLowerCase()},
      );
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Menghapus akun di server (DELETE /account) setelah memastikan kata sandi.
  /// Mengembalikan pesan error, atau null kalau berhasil (otomatis keluar).
  Future<String?> deleteAccount(String password) async {
    try {
      await ApiClient.instance.send(
        'DELETE',
        '/account',
        body: {'password': password},
      );
      logout(revokeRemote: false);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  void logout({bool revokeRemote = true}) {
    if (revokeRemote && ApiClient.instance.hasToken) {
      unawaited(_revokeSession());
    }
    // Keranjang, pesanan, progres belajar, dan status ulasan dibersihkan saat keluar.
    CartController.instance.clear();
    OrderController.instance.clear();
    LearningProgress.instance.clear();
    ReviewController.instance.clearSession();
    ApiClient.instance.clear();
    _current = null;
    _application = null;
    notifyListeners();
  }

  Future<void> _revokeSession() async {
    try {
      await ApiClient.instance.send('POST', '/auth/logout', retry: false);
    } on ApiException catch (e) {
      debugPrint('Gagal mencabut sesi di server saat logout: ${e.message}');
    }
  }

  /// Memperbarui profil di server. Mengembalikan pesan error, atau null bila berhasil.
  Future<String?> updateProfile({
    required String name,
    required String phone,
    required String address,
  }) async {
    final prev = _current;
    if (prev == null) return 'Masuk dulu untuk mengubah profil';
    final nextName = name.trim();
    final nextPhone = phone.trim();
    final nextAddress = address.trim();
    _current = prev.copyWith(
      name: nextName,
      phone: nextPhone,
      address: nextAddress,
    );
    notifyListeners();
    try {
      await ApiClient.instance.send(
        'PATCH',
        '/auth/me',
        body: {
          'name': nextName,
          if (nextPhone.isNotEmpty) 'phone': nextPhone,
          'address': nextAddress,
        },
      );
      return null;
    } on ApiException catch (e) {
      _current = prev;
      notifyListeners();
      return e.message;
    }
  }

  // ======================= Pengajuan penjual =======================

  Future<void> _loadApplication() async {
    if (_current == null) return;
    try {
      final d = await ApiClient.instance.send('GET', '/seller-applications/me');
      _application =
          d is Map<String, dynamic> ? _applicationFromJson(d) : null;
      notifyListeners();
    } on ApiException {
      // Biarkan status terakhir.
    }
  }

  /// Memeriksa status pengajuan dan peran akun ke server. Dipanggil saat
  /// layar pengajuan dibuka, atau saat pengguna menekan "Periksa status".
  Future<void> refreshStatus() async {
    if (_current == null) return;
    try {
      final me = await ApiClient.instance.send('GET', '/auth/me');
      if (me is Map<String, dynamic>) {
        final u = me['user'] is Map<String, dynamic>
            ? me['user'] as Map<String, dynamic>
            : me;
        _current = _userFromJson(u);
        notifyListeners();
      }
    } on ApiException {
      // Lanjutkan memeriksa pengajuan.
    }
    await _loadApplication();
  }

  /// Mengirim pengajuan menjadi penjual / mitra ke server. Foto yang dipilih
  /// diunggah dulu dan tautannya ditaruh di akhir deskripsi untuk admin.
  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> submitSellerApplication(SellerApplication a) async {
    final cur = _current;
    if (cur == null) return 'Masuk dulu untuk mengajukan';
    if (cur.role == UserRole.penjual) {
      return 'Akunmu sudah terdaftar sebagai penjual';
    }
    try {
      final urls = <String>[];
      for (final path in a.photoPaths) {
        final file = XFile(path);
        final name = file.name.isEmpty ? 'foto.jpg' : file.name;
        final url = await ApiClient.instance
            .uploadImage(await file.readAsBytes(), name);
        urls.add('${ApiConfig.host}$url');
      }
      final tail = urls.isEmpty ? '' : '\nFoto: ${urls.join(' ')}';
      var head = '${a.sellerType.label}. ${a.description}';
      final room = 1000 - tail.length;
      if (head.length > room) head = head.substring(0, room);

      final d = await ApiClient.instance.send(
        'POST',
        '/seller-applications',
        body: {
          'storeName': a.storeName,
          'productTypes': a.productTypes,
          'source': a.source,
          'city': a.city,
          'address': a.address,
          'phone': a.phone,
          'description': '$head$tail',
        },
      );
      _application = _applicationFromJson(d as Map<String, dynamic>);
      if (cur.phone.isEmpty) _current = cur.copyWith(phone: a.phone);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}