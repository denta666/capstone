import 'package:flutter/foundation.dart';
import '../../data/product_repository.dart';
import '../../models/order_record.dart';
import '../../models/seller_order.dart';
import '../account/auth_controller.dart';
import '../account/order_controller.dart';

class SellerOrderController extends ChangeNotifier {
  SellerOrderController._() {
    final today = DateTime.now();
    _orders.addAll([
      SellerOrder(
        id: 'EH-MITRA-001',
        sellerEmail: AuthController.demoSellerEmail,
        buyerName: 'Ayu Pratiwi',
        buyerCity: 'Kota Bandung',
        date: today.subtract(const Duration(days: 1)),
        shipping: 10000,
        status: SellerOrderStatus.baru,
        lines: const [
          SellerOrderLine(
            name: 'Kompos Organik Premium',
            unit: 'karung 5 kg',
            qty: 2,
            price: 45000,
          ),
        ],
      ),
      SellerOrder(
        id: 'EH-MITRA-002',
        sellerEmail: AuthController.demoSellerEmail,
        buyerName: 'Rizky Maulana',
        buyerCity: 'Kab. Tegal',
        date: today.subtract(const Duration(days: 3)),
        shipping: 12000,
        status: SellerOrderStatus.selesai,
        lines: const [
          SellerOrderLine(
            name: 'Kompos Granul Siap Pakai',
            unit: 'kemasan 1 kg',
            qty: 2,
            price: 32000,
          ),
        ],
      ),
    ]);
  }

  static final SellerOrderController instance = SellerOrderController._();

  final List<SellerOrder> _orders = [];
  final Map<String, String> _buyerOrderIdsBySellerOrderId = {};
  final Map<String, List<String>> _productIdsBySellerOrderId = {};

  List<SellerOrder> forSeller(String email) {
    final result = _orders.where((order) => order.sellerEmail == email).toList();
    result.sort((a, b) => b.date.compareTo(a.date));
    return result;
  }

  SellerOrder? byId(String id) {
    for (final order in _orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  /// Pesanan penjual yang berasal dari satu pesanan pembeli.
  List<SellerOrder> forBuyerOrder(String buyerOrderId) => _orders
      .where((order) =>
        _buyerOrderIdsBySellerOrderId[order.id] == buyerOrderId)
      .toList(growable: false);

  /// Memecah pesanan pembeli per penjual lalu memasukkannya sebagai pesanan
  /// baru. Produk contoh tanpa pemilik dialihkan ke akun mitra demo supaya
  /// alur demo tetap bisa dicoba sampai selesai.
  void createFromBuyerOrder(OrderRecord order) {
    if (forBuyerOrder(order.id).isNotEmpty) return; // jangan dobel

    final groups = <String, List<OrderLine>>{};
    for (final line in order.lines) {
      final product = ProductRepository.instance.byId(line.productId);
      final seller = product?.ownerEmail ?? AuthController.demoSellerEmail;
      groups.putIfAbsent(seller, () => []).add(line);
    }

    final address = order.address;
    final buyerCity = (address == null || address.city.isEmpty)
        ? 'Ambil sendiri'
        : address.city;

    var index = 0;
    groups.forEach((seller, lines) {
      index++;
      final sellerOrderId =
          groups.length == 1 ? order.id : '${order.id}-$index';
      _orders.add(
        SellerOrder(
          id: sellerOrderId,
          sellerEmail: seller,
          buyerName: address?.recipient ?? 'Pembeli',
          buyerCity: buyerCity,
          date: order.date,
          // Ongkir hanya dicatat sekali (di pesanan penjual pertama).
          shipping: index == 1 ? order.shipping : 0,
          status: SellerOrderStatus.baru,
          lines: [
            for (final l in lines)
              SellerOrderLine(
                name: l.name,
                unit: l.unit,
                qty: l.qty,
                price: l.price,
              ),
          ],
        ),
      );
      _buyerOrderIdsBySellerOrderId[sellerOrderId] = order.id;
      _productIdsBySellerOrderId[sellerOrderId] =
          lines.map((line) => line.productId).toList(growable: false);
    });
    notifyListeners();
  }

  void updateStatus(String id, SellerOrderStatus status) {
    final index = _orders.indexWhere((order) => order.id == id);
    if (index < 0) return;
    final old = _orders[index];
    if (old.status == status) return;

    _orders[index] = old.copyWith(status: status);

    // Pesanan dibatalkan penjual: stok dikembalikan.
    if (status == SellerOrderStatus.dibatalkan) {
      final productIds = _productIdsBySellerOrderId[old.id] ?? const [];
      for (var i = 0; i < old.lines.length && i < productIds.length; i++) {
        ProductRepository.instance
            .adjustStock(productIds[i], old.lines[i].qty);
      }
    }

    notifyListeners();

    final buyerOrderId = _buyerOrderIdsBySellerOrderId[old.id];
    if (buyerOrderId != null) {
      OrderController.instance.syncFromSeller(buyerOrderId);
    }
  }
}