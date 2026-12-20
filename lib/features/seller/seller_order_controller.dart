import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../data/product_repository.dart';
import '../../models/seller_order.dart';
import '../account/auth_controller.dart';
import '../account/order_controller.dart';

/// Pesanan masuk untuk penjual, diambil dari server (GET /seller/orders).
/// Perubahan status dikirim ke server (PATCH /seller/orders/:id/status);
/// server yang mengatur urutan status, stok, dan status pesanan pembeli.
class SellerOrderController extends ChangeNotifier {
  SellerOrderController._() {
    AuthController.instance.addListener(_onAuthChanged);
  }

  static final SellerOrderController instance = SellerOrderController._();

  final List<SellerOrder> _orders = [];
  bool _loading = false;
  String? _sessionKey;

  bool get loading => _loading;

  void _onAuthChanged() {
    final user = AuthController.instance.current;
    final key = user == null ? null : '${user.email}|${user.role.name}';
    if (key == _sessionKey) return;
    _sessionKey = key;
    if (AuthController.instance.isSeller) {
      unawaited(load());
    } else if (_orders.isNotEmpty) {
      _orders.clear();
      notifyListeners();
    }
  }

  static int _i(dynamic v) => v is num ? v.toInt() : int.parse(v.toString());

  static SellerOrder _fromJson(Map<String, dynamic> j) => SellerOrder(
        id: j['id'].toString(),
        sellerEmail: (j['sellerEmail'] ?? '').toString(),
        buyerName: (j['buyerName'] ?? 'Pembeli').toString(),
        buyerCity: (j['buyerCity'] ?? '').toString(),
        date: DateTime.parse(j['date'].toString()).toLocal(),
        shipping: _i(j['shipping']),
        status: SellerOrderStatus.values.byName(j['status'].toString()),
        lines: [
          for (final l in (j['lines'] as List))
            SellerOrderLine(
              name: l['name'].toString(),
              unit: (l['unit'] ?? '').toString(),
              qty: _i(l['qty']),
              price: _i(l['price']),
            ),
        ],
      );

  /// Semua pesanan milik penjual yang sedang masuk, terbaru di atas.
  /// Parameter [email] dipertahankan supaya layar lama tetap kompatibel;
  /// server sudah membatasi data hanya untuk penjual yang login.
  List<SellerOrder> forSeller([String? email]) {
    final result = List<SellerOrder>.from(_orders);
    result.sort((a, b) => b.date.compareTo(a.date));
    return result;
  }

  SellerOrder? byId(String id) {
    for (final order in _orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  Future<void> load() async {
    if (!AuthController.instance.isSeller) return;
    _loading = true;
    notifyListeners();
    try {
      final d = await ApiClient.instance.send('GET', '/seller/orders');
      final list = d is Map ? d['items'] : d;
      _orders
        ..clear()
        ..addAll([
          for (final j in (list as List)) _fromJson(j as Map<String, dynamic>),
        ]);
    } on ApiException {
      // Data lama tetap tampil kalau server tidak terjangkau.
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> updateStatus(String id, SellerOrderStatus status) async {
    try {
      final d = await ApiClient.instance.send(
        'PATCH',
        '/seller/orders/$id/status',
        body: {'status': status.name},
      );
      final updated = _fromJson(d as Map<String, dynamic>);
      final i = _orders.indexWhere((o) => o.id == id);
      if (i >= 0) {
        _orders[i] = updated;
      } else {
        _orders.add(updated);
      }
      notifyListeners();
      // Stok (kalau dibatalkan) dan status pesanan pembeli berubah di server.
      unawaited(ProductRepository.instance.load());
      unawaited(OrderController.instance.load());
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}