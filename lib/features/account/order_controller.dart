import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../data/product_repository.dart';
import '../../models/order_record.dart';
import '../../models/seller_order.dart';
import '../seller/seller_order_controller.dart';
import 'auth_controller.dart';

/// Riwayat pesanan dari backend (GET /orders). Status pesanan SELALU
/// berasal dari server, termasuk hasil pembayaran Midtrans.
class OrderController extends ChangeNotifier {
  OrderController._();

  static final OrderController instance = OrderController._();

  final List<OrderRecord> _orders = [];

  /// Terbaru di atas.
  List<OrderRecord> forUser(String email) {
    final list = _orders.where((o) => o.ownerEmail == email).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  OrderRecord? byId(String id) {
    for (final o in _orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  void clear() {
    _orders.clear();
    notifyListeners();
  }

  static int _i(dynamic v) => v is num ? v.toInt() : int.parse(v.toString());

  static OrderRecord fromJson(Map<String, dynamic> j) {
    final a = j['address'];
    final email = (j['ownerEmail'] ?? AuthController.instance.current?.email ?? '')
        .toString();
    return OrderRecord(
      id: j['id'].toString(),
      ownerEmail: email,
      date: DateTime.parse(j['date'].toString()).toLocal(),
      lines: [
        for (final l in (j['lines'] as List))
          OrderLine(
            productId: (l['productId'] ?? '').toString(),
            name: l['name'].toString(),
            unit: (l['unit'] ?? '').toString(),
            qty: _i(l['qty']),
            price: _i(l['price']),
          ),
      ],
      shipping: _i(j['shipping']),
      status: OrderStatus.values.byName(j['status'].toString()),
      address: a is Map
          ? ShippingAddress(
              recipient: (a['recipient'] ?? '').toString(),
              phone: (a['phone'] ?? '').toString(),
              address: (a['address'] ?? '').toString(),
              city: (a['city'] ?? '').toString(),
            )
          : null,
      courier: j['courier']?.toString(),
      method: j['method'] == null
          ? null
          : PaymentMethod.values.byName(j['method'].toString()),
      note: j['note']?.toString(),
    );
  }

  /// Memuat ulang riwayat pesanan dari server.
  Future<void> load() async {
    if (!AuthController.instance.isLoggedIn) return;
    try {
      final d = await ApiClient.instance.send('GET', '/orders');
      final list = d is Map ? d['items'] : d;
      final fresh = [
        for (final j in (list as List)) fromJson(j as Map<String, dynamic>),
      ];
      for (final o in fresh) {
        _apply(o);
      }
      notifyListeners();
    } on ApiException {
      // Riwayat lama tetap ditampilkan kalau server tidak terjangkau.
    }
  }

  /// Checkout: server menghitung harga dan ongkir sendiri, lalu mengembalikan
  /// pesanan. Melempar [ApiException] (mis. stok habis) dengan pesan Indonesia.
  Future<OrderRecord> place({
    required List<({String productId, int qty})> items,
    required String courier,
    required PaymentMethod method,
    required String recipient,
    required String phone,
    String address = '',
    String city = '',
    String? note,
  }) async {
    final d = await ApiClient.instance.send(
      'POST',
      '/orders',
      body: {
        'items': [
          for (final i in items) {'productId': i.productId, 'qty': i.qty},
        ],
        'courier': courier,
        'method': method.name,
        'recipient': recipient,
        'phone': phone,
        if (address.isNotEmpty) 'address': address,
        if (city.isNotEmpty) 'city': city,
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
    final order = fromJson(d as Map<String, dynamic>);
    _apply(order, isNew: true);
    notifyListeners();
    return order;
  }

  /// Tarik status pembayaran terbaru dari Midtrans lewat server.
  Future<OrderRecord> syncPayment(String orderId) async {
    final d = await ApiClient.instance.send('POST', '/orders/$orderId/payment/sync');
    final order = fromJson(d as Map<String, dynamic>);
    _apply(order);
    notifyListeners();
    return order;
  }

  /// Menyimpan data dari server dan menjalankan efek samping lokal saat
  /// status berubah (katalog dan dashboard penjual masih lokal).
  void _apply(OrderRecord next, {bool isNew = false}) {
    final i = _orders.indexWhere((o) => o.id == next.id);
    if (i < 0) {
      _orders.add(next);
      if (isNew) {
        for (final line in next.lines) {
          ProductRepository.instance.adjustStock(line.productId, -line.qty);
        }
        if (next.status == OrderStatus.diproses) {
          SellerOrderController.instance.createFromBuyerOrder(next);
        }
      }
      return;
    }
    final old = _orders[i];
    if (old.status == next.status) return;
    _orders[i] = next;

    if (old.status == OrderStatus.menungguPembayaran &&
        next.status == OrderStatus.dibatalkan) {
      for (final line in old.lines) {
        ProductRepository.instance.adjustStock(line.productId, line.qty);
      }
    }
    if (old.status == OrderStatus.menungguPembayaran &&
        next.status == OrderStatus.diproses) {
      SellerOrderController.instance.createFromBuyerOrder(next);
    }
  }

  /// Dipanggil saat penjual (lokal) mengubah status pesanannya. Status
  /// pesanan pembeli mengikuti gabungan status pesanan dari semua penjualnya.
  void syncFromSeller(String buyerOrderId) {
    final i = _orders.indexWhere((o) => o.id == buyerOrderId);
    if (i < 0) return;
    final sellerOrders =
        SellerOrderController.instance.forBuyerOrder(buyerOrderId);
    if (sellerOrders.isEmpty) return;

    final active = sellerOrders
        .where((o) => o.status != SellerOrderStatus.dibatalkan)
        .toList();

    final OrderStatus next;
    if (active.isEmpty) {
      next = OrderStatus.dibatalkan;
    } else if (active.every((o) => o.status == SellerOrderStatus.selesai)) {
      next = OrderStatus.selesai;
    } else if (active.every((o) =>
        o.status == SellerOrderStatus.dikirim ||
        o.status == SellerOrderStatus.selesai)) {
      next = OrderStatus.dikirim;
    } else {
      next = OrderStatus.diproses;
    }

    if (_orders[i].status == next) return;
    _orders[i] = _orders[i].copyWith(status: next);
    notifyListeners();
  }
}