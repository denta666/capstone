import 'package:flutter_test/flutter_test.dart';
import 'package:ecohome/data/product_repository.dart';
import 'package:ecohome/features/cart/cart_controller.dart';
import 'package:ecohome/features/reviews/review_controller.dart';
import 'package:ecohome/models/product_review.dart';

ProductReview _review(String orderId, String productId, int stars) =>
    ProductReview(
      id: '$orderId-$productId',
      productId: productId,
      orderId: orderId,
      userEmail: 'a@b.c',
      userName: 'Ayu',
      stars: stars,
      comment: '',
      date: DateTime(2026, 1, 1),
    );

void main() {
  group('Stok', () {
    test('adjustStock mengurangi dan menambah', () {
      final repo = ProductRepository.instance;
      final before = repo.byId('p2')!.stock;
      repo.adjustStock('p2', -3);
      expect(repo.byId('p2')!.stock, before - 3);
      repo.adjustStock('p2', 3);
      expect(repo.byId('p2')!.stock, before);
    });

    test('stok tidak pernah di bawah 0', () {
      final repo = ProductRepository.instance;
      repo.adjustStock('p2', -100000);
      expect(repo.byId('p2')!.stock, 0);
    });

    test('id null atau tidak dikenal diabaikan', () {
      final repo = ProductRepository.instance;
      repo.adjustStock(null, -1);
      repo.adjustStock('tidak-ada', -1);
    });
  });

  group('Keranjang', () {
    setUp(() => CartController.instance.clear());

    test('subtotal sama dengan harga x jumlah', () {
      final p = ProductRepository.instance.byId('p1')!;
      CartController.instance.add(p, qty: 2);
      expect(CartController.instance.subtotal, p.price * 2);
      expect(CartController.instance.totalItems, 2);
    });

    test('clear mengosongkan keranjang', () {
      final p = ProductRepository.instance.byId('p1')!;
      CartController.instance.add(p);
      CartController.instance.clear();
      expect(CartController.instance.isEmpty, isTrue);
    });
  });

  group('Ulasan', () {
    test('ulasan baru memperbarui rating rata-rata dan jumlah', () {
      final repo = ProductRepository.instance;
      final p = repo.byId('p1')!;
      final expected = (p.rating * p.reviews + 5) / (p.reviews + 1);

      final err = ReviewController.instance.add(_review('o-1', 'p1', 5));

      expect(err, isNull);
      final after = repo.byId('p1')!;
      expect(after.reviews, p.reviews + 1);
      expect(after.rating, closeTo(expected, 1e-9));
    });

    test('ulasan ganda untuk pesanan dan produk yang sama ditolak', () {
      ReviewController.instance.add(_review('o-2', 'p1', 4));
      final err = ReviewController.instance.add(_review('o-2', 'p1', 3));
      expect(err, isNotNull);
      expect(ReviewController.instance.hasReviewed('o-2', 'p1'), isTrue);
    });

    test('bintang di luar 1 sampai 5 ditolak', () {
      expect(ReviewController.instance.add(_review('o-3', 'p1', 0)), isNotNull);
      expect(ReviewController.instance.add(_review('o-3', 'p1', 6)), isNotNull);
    });

    test('forProduct hanya memuat ulasan produk itu', () {
      ReviewController.instance.add(_review('o-4', 'p5', 5));
      final list = ReviewController.instance.forProduct('p5');
      expect(list.every((r) => r.productId == 'p5'), isTrue);
    });
  });
}