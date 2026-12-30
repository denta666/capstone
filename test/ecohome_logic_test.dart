import 'dart:convert';

import 'package:ecohome/data/product_repository.dart';
import 'package:ecohome/features/cart/cart_controller.dart';
import 'package:ecohome/features/reviews/review_controller.dart';
import 'package:ecohome/models/product.dart';
import 'package:ecohome/models/product_review.dart';
import 'package:ecohome/models/production_record.dart';
import 'package:ecohome/models/seller_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ecohome/data/guide_data.dart';

/// Produk contoh untuk tes. Katalog asli datang dari server, jadi tes
/// memasukkan produknya sendiri lewat ProductRepository.update.
Product _product(String id, {int stock = 10, int price = 45000}) => Product(
      id: id,
      name: 'Kompos $id',
      category: 'Kompos',
      price: price,
      unit: 'karung 5 kg',
      rating: 4.0,
      reviews: 2,
      stock: stock,
      seller: 'Toko Uji',
      location: 'Tegal',
      description: 'Produk untuk tes',
      icon: Icons.grass_rounded,
    );

ProductReview _review(String orderId, String productId, int stars) =>
    ProductReview(
      id: '$orderId-$productId',
      productId: productId,
      orderId: orderId,
      userEmail: 'a@b.c',
      userName: 'Ayu',
      stars: stars,
      comment: 'Bagus',
      date: DateTime(2026, 1, 1),
    );

/// Server palsu untuk ulasan: satu ulasan per (pesanan, produk).
http.Client _fakeServer({bool offline = false}) {
  final stored = <Map<String, dynamic>>[];
  return MockClient((request) async {
    if (offline) throw http.ClientException('offline');
    final path = request.url.path;
    final json = {'content-type': 'application/json'};

    if (request.method == 'POST' && path.endsWith('/reviews')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final productId = path.split('/')[path.split('/').length - 2];
      final dup = stored.any(
        (r) => r['orderId'] == body['orderId'] && r['productId'] == productId,
      );
      if (dup) {
        return http.Response(
          jsonEncode({'message': 'Kamu sudah mengulas produk ini'}),
          409,
          headers: json,
        );
      }
      final review = {
        'id': 'rv-${stored.length + 1}',
        'productId': productId,
        'orderId': body['orderId'],
        'authorName': 'Ayu P.',
        'rating': body['rating'],
        'comment': body['comment'] ?? '',
        'date': '2026-01-01T00:00:00.000Z',
      };
      stored.add(review);
      return http.Response(jsonEncode(review), 201, headers: json);
    }
    if (request.method == 'GET' && path.endsWith('/reviews')) {
      return http.Response(jsonEncode(stored), 200, headers: json);
    }
    // Permintaan lain (mis. muat ulang katalog): daftar kosong.
    return http.Response('[]', 200, headers: json);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Panduan produksi', () {
    test('panduan lokal tersedia sebagai fallback', () {
      expect(GuideData.all, isNotEmpty);
      expect(GuideData.compost.steps, isNotEmpty);
      expect(GuideData.compost.steps.first.checklist, isNotEmpty);
    });
  });

  group('Stok produk', () {
    test('adjustStock mengurangi dan menambah', () {
      final repo = ProductRepository.instance;
      repo.update(_product('t-stok-1', stock: 10));
      repo.adjustStock('t-stok-1', -3);
      expect(repo.byId('t-stok-1')!.stock, 7);
      repo.adjustStock('t-stok-1', 3);
      expect(repo.byId('t-stok-1')!.stock, 10);
    });

    test('stok tidak pernah di bawah 0', () {
      final repo = ProductRepository.instance;
      repo.update(_product('t-stok-2', stock: 5));
      repo.adjustStock('t-stok-2', -100000);
      expect(repo.byId('t-stok-2')!.stock, 0);
    });

    test('id null atau tidak dikenal diabaikan', () {
      final repo = ProductRepository.instance;
      repo.adjustStock(null, -1);
      repo.adjustStock('tidak-ada', -1);
      expect(repo.byId('tidak-ada'), isNull);
    });

    test('produk stok 0 atau nonaktif tidak tampil di marketplace', () {
      final repo = ProductRepository.instance;
      repo.update(_product('t-tampil', stock: 4));
      expect(repo.visible.any((p) => p.id == 't-tampil'), isTrue);

      repo.adjustStock('t-tampil', -4);
      expect(repo.visible.any((p) => p.id == 't-tampil'), isFalse);

      repo.update(_product('t-nonaktif').copyWith(isActive: false));
      expect(repo.visible.any((p) => p.id == 't-nonaktif'), isFalse);
    });
  });

  group('Keranjang', () {
    setUp(() => CartController.instance.clear());

    test('subtotal sama dengan harga x jumlah', () {
      final p = _product('t-cart-1', price: 30000);
      CartController.instance.add(p, qty: 2);
      expect(CartController.instance.subtotal, 60000);
      expect(CartController.instance.totalItems, 2);
    });

    test('jumlah dibatasi stok', () {
      final p = _product('t-cart-2', stock: 3);
      final ok = CartController.instance.add(p, qty: 5);
      expect(ok, isFalse);
      expect(CartController.instance.totalItems, 3);
    });

    test('produk stok 0 tidak bisa ditambahkan', () {
      final p = _product('t-cart-3', stock: 0);
      expect(CartController.instance.add(p), isFalse);
      expect(CartController.instance.isEmpty, isTrue);
    });

    test('decrement sampai 0 menghapus baris', () {
      final p = _product('t-cart-4');
      CartController.instance.add(p);
      CartController.instance.decrement(p.id);
      expect(CartController.instance.isEmpty, isTrue);
    });

    test('clear mengosongkan keranjang', () {
      CartController.instance.add(_product('t-cart-5'));
      CartController.instance.clear();
      expect(CartController.instance.isEmpty, isTrue);
    });
  });

  group('Ulasan (lewat server palsu)', () {
    test('bintang di luar 1 sampai 5 ditolak tanpa menghubungi server',
        () async {
      final server = _fakeServer(offline: true);
      await http.runWithClient(() async {
        expect(
          await ReviewController.instance.add(_review('o-0', 'pr-0', 0)),
          isNotNull,
        );
        expect(
          await ReviewController.instance.add(_review('o-0', 'pr-0', 6)),
          isNotNull,
        );
      }, () => server);
    });

    test('ulasan berhasil tersimpan dan tampil di daftar produk', () async {
      final server = _fakeServer();
      await http.runWithClient(() async {
        final err =
            await ReviewController.instance.add(_review('o-1', 'pr-1', 5));
        expect(err, isNull);
        expect(ReviewController.instance.hasReviewed('o-1', 'pr-1'), isTrue);
        final list = ReviewController.instance.forProduct('pr-1');
        expect(list.length, 1);
        expect(list.first.stars, 5);
      }, () => server);
    });

    test('ulasan ganda untuk pesanan dan produk yang sama ditolak', () async {
      final server = _fakeServer();
      await http.runWithClient(() async {
        await ReviewController.instance.add(_review('o-2', 'pr-2', 4));
        final err =
            await ReviewController.instance.add(_review('o-2', 'pr-2', 3));
        expect(err, contains('sudah mengulas'));
        expect(ReviewController.instance.hasReviewed('o-2', 'pr-2'), isTrue);
      }, () => server);
    });

    test('server mati menghasilkan pesan error yang ramah', () async {
      final server = _fakeServer(offline: true);
      await http.runWithClient(() async {
        final err =
            await ReviewController.instance.add(_review('o-3', 'pr-3', 5));
        expect(err, contains('Tidak bisa terhubung'));
        expect(ReviewController.instance.hasReviewed('o-3', 'pr-3'), isFalse);
      }, () => server);
    });
  });

  group('Catatan produksi', () {
    ProductionRecord rec({double input = 20, double? yieldKg, int cost = 15000}) =>
        ProductionRecord(
          id: 'r1',
          type: ProductionType.kompos,
          startDate: DateTime(2026, 1, 1),
          material: 'Sisa sayur',
          inputKg: input,
          cost: cost,
          notes: '',
          hasPhoto: false,
          yieldKg: yieldKg,
          status: ProductionStatus.selesai,
        );

    test('efisiensi = hasil dibagi bahan masuk (persen)', () {
      expect(rec(input: 20, yieldKg: 8).efficiency, closeTo(40, 1e-9));
    });

    test('biaya per kg = biaya dibagi hasil, dibulatkan', () {
      expect(rec(yieldKg: 8, cost: 15000).costPerKg, 1875);
    });

    test('tanpa hasil, efisiensi dan biaya per kg kosong', () {
      expect(rec().efficiency, isNull);
      expect(rec().costPerKg, isNull);
    });

    test('hasil 0 tidak menyebabkan pembagian dengan nol', () {
      expect(rec(yieldKg: 0).costPerKg, isNull);
    });
  });

  group('Pesanan penjual', () {
    SellerOrder order(SellerOrderStatus status) => SellerOrder(
          id: 'EH-1',
          sellerEmail: 's@x.id',
          buyerName: 'Ayu',
          buyerCity: 'Tegal',
          date: DateTime(2026, 1, 1),
          shipping: 10000,
          status: status,
          lines: const [
            SellerOrderLine(name: 'A', unit: 'kg', qty: 2, price: 45000),
            SellerOrderLine(name: 'B', unit: 'kg', qty: 1, price: 30000),
          ],
        );

    test('subtotal, total, dan jumlah barang', () {
      final o = order(SellerOrderStatus.baru);
      expect(o.subtotal, 120000);
      expect(o.total, 130000);
      expect(o.itemCount, 3);
    });

    test('hanya Selesai dan Dibatalkan yang berstatus akhir', () {
      expect(SellerOrderStatus.selesai.isFinal, isTrue);
      expect(SellerOrderStatus.dibatalkan.isFinal, isTrue);
      expect(SellerOrderStatus.baru.isFinal, isFalse);
      expect(SellerOrderStatus.dikirim.isFinal, isFalse);
    });
  });
}