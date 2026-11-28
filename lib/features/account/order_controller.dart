import 'package:flutter/foundation.dart';
import '../../data/product_repository.dart';
import '../../models/order_record.dart';
import '../../models/seller_order.dart';
import '../seller/seller_order_controller.dart';
import 'auth_controller.dart';

/// Riwayat pesanan lokal (di memori). Dua pesanan awal hanyalah CONTOH demo
/// untuk akun pembeli demo.
class OrderController extends ChangeNotifier {
  OrderController._() {
    _orders.addAll([
      OrderRecord(
        id: 'EH-CONTOH-01',
        ownerEmail: AuthController.demoBuyerEmail,
        date: DateTime(2026, 10, 18),
        shipping: 10000,
        status: OrderStatus.selesai,
        lines: const [
          OrderLine(
            productId: 'p1',
            name: 'Kompos Organik Premium',
            unit: 'karung 5 kg',
            qty: 2,
            price: 45000,
          ),
        ],
      ),
      OrderRecord(
        id: 'EH-CONTOH-02',
        ownerEmail: AuthController.demoBuyerEmail,
        date: DateTime(2026, 10, 27),
        shipping: 10000,
        status: OrderStatus.dikirim,
        lines: const [
          OrderLine(
            productId: 'p2',
            name: 'Kompos Granul Siap Pakai',
            unit: 'kemasan 1 kg',
            qty: 1,
            price: 32000,
          ),
          OrderLine(
            productId: 'p5',
            name: 'Pupuk Organik Cair (POC)',
            unit: 'botol 1 L',
            qty: 1,
            price: 25000,
          ),
        ],
      ),
    ]);
  }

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

  String newId() => 'EH-${DateTime.now().millisecondsSinceEpoch}';

  /// Menyimpan pesanan baru dari checkout.
  /// - Stok produk langsung dikurangi (dipesan). Dikembalikan lagi kalau
  ///   pembayaran gagal atau penjual membatalkan.
  /// - Pesanan yang sudah berstatus Diproses (COD) langsung masuk ke penjual.
  ///   Pesanan menunggu pembayaran baru masuk ke penjual setelah dibayar.
  void add(OrderRecord order) {
    _orders.add(order);
    for (final line in order.lines) {
      ProductRepository.instance.adjustStock(line.productId, -line.qty);
    }
    notifyListeners();
    if (order.status == OrderStatus.diproses) {
      SellerOrderController.instance.createFromBuyerOrder(order);
    }
  }

  void updateStatus(String id, OrderStatus status) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i < 0) return;
    final old = _orders[i];
    if (old.status == status) return;

    _orders[i] = old.copyWith(status: status);

    // Pembayaran gagal: kembalikan stok yang tadi dipesan.
    if (status == OrderStatus.dibatalkan &&
        old.status == OrderStatus.menungguPembayaran) {
      for (final line in old.lines) {
        ProductRepository.instance.adjustStock(line.productId, line.qty);
      }
    }

    notifyListeners();

    // Sudah dibayar: pesanan masuk ke penjual.
    if (old.status == OrderStatus.menungguPembayaran &&
        status == OrderStatus.diproses) {
      SellerOrderController.instance.createFromBuyerOrder(_orders[i]);
    }
  }

  /// Dipanggil saat penjual mengubah status pesanannya. Status pesanan
  /// pembeli mengikuti gabungan status pesanan dari semua penjualnya.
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