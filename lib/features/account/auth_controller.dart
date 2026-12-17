import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../models/seller_application.dart';
import '../../models/user_account.dart';
import '../cart/cart_controller.dart';
import 'order_controller.dart';

/// Autentikasi lewat backend (POST /auth/login, /auth/register).
/// Kata sandi tidak disimpan di aplikasi.
///
/// Pengajuan penjual masih lokal (belum tersambung ke server).
class AuthController extends ChangeNotifier {
  AuthController._();

  static final AuthController instance = AuthController._();

  // Akun contoh yang dibuat backend saat SEED_DEMO_DATA=true.
  static const demoBuyerEmail = 'demo@ecohome.id';
  static const demoBuyerPassword = 'demo1234';
  static const demoSellerEmail = 'mitra@ecohome.id';
  static const demoSellerPassword = 'mitra1234';

  final Map<String, SellerApplication> _applications = {};
  UserAccount? _current;

  UserAccount? get current => _current;
  bool get isLoggedIn => _current != null;
  bool get isSeller => _current?.role == UserRole.penjual;

  SellerApplication? applicationOf(String email) => _applications[email];

  static UserAccount _fromJson(Map<String, dynamic> u) {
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

  void _startSession(Map<String, dynamic> d) {
    ApiClient.instance.setTokens(
      d['accessToken'] as String,
      d['refreshToken'] as String,
    );
    _current = _fromJson(d['user'] as Map<String, dynamic>);
    notifyListeners();
    unawaited(OrderController.instance.load());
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

  void logout() {
    // Keranjang dan pesanan hanya untuk pengguna yang login.
    CartController.instance.clear();
    OrderController.instance.clear();
    ApiClient.instance.clear();
    _current = null;
    notifyListeners();
  }

  void updateProfile({
    required String name,
    required String phone,
    required String address,
  }) {
    final cur = _current;
    if (cur == null) return;
    _current = cur.copyWith(
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
    );
    notifyListeners();
    // Simpan ke server di latar belakang. Kalau gagal, perubahan tetap
    // terlihat di aplikasi sampai pengguna keluar.
    unawaited(
      ApiClient.instance
          .send(
            'PATCH',
            '/auth/me',
            body: {
              'name': name.trim(),
              if (phone.trim().isNotEmpty) 'phone': phone.trim(),
              'address': address.trim(),
            },
          )
          .then<void>((_) {}, onError: (_) {}),
    );
  }

  /// Mengirim pengajuan menjadi penjual / mitra (masih lokal).
  /// Mengembalikan pesan error, atau null kalau berhasil.
  String? submitSellerApplication(SellerApplication application) {
    final cur = _current;
    if (cur == null) return 'Masuk dulu untuk mengajukan';
    if (cur.role == UserRole.penjual) {
      return 'Akunmu sudah terdaftar sebagai penjual';
    }
    final existing = _applications[cur.email];
    if (existing != null && existing.status == ApplicationStatus.menunggu) {
      return 'Pengajuanmu masih menunggu verifikasi';
    }

    _applications[cur.email] = application;

    // Lengkapi nomor HP di profil kalau masih kosong.
    if (cur.phone.isEmpty) {
      _current = cur.copyWith(phone: application.phone);
    }
    notifyListeners();
    return null;
  }

  /// HANYA UNTUK DEMO: menggantikan admin yang memverifikasi pengajuan.
  /// Masih lokal: belum mengubah peran di server.
  void demoDecideApplication(String email, {required bool approve}) {
    final a = _applications[email];
    if (a == null) return;

    if (approve) {
      _applications[email] = a.copyWith(status: ApplicationStatus.disetujui);
      if (_current?.email == email) {
        _current = _current!.copyWith(role: UserRole.penjual);
      }
    } else {
      _applications[email] = a.copyWith(
        status: ApplicationStatus.ditolak,
        rejectionNote:
            'Contoh alasan (simulasi): informasi usaha belum memenuhi syarat. Lengkapi lalu ajukan kembali.',
      );
    }
    notifyListeners();
  }
}