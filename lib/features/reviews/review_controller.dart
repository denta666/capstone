import 'package:flutter/foundation.dart';
import '../../data/product_repository.dart';
import '../../models/product_review.dart';

/// Menyimpan ulasan produk (di memori, hilang saat aplikasi ditutup).
/// Setiap ulasan baru ikut memperbarui rating rata-rata produk.
class ReviewController extends ChangeNotifier {
  ReviewController._();
  static final ReviewController instance = ReviewController._();

  final List<ProductReview> _all = [];

  /// Ulasan satu produk, terbaru di atas.
  List<ProductReview> forProduct(String productId) {
    final list = _all.where((r) => r.productId == productId).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  bool hasReviewed(String orderId, String productId) =>
      _all.any((r) => r.orderId == orderId && r.productId == productId);

  /// Mengembalikan pesan error, atau null kalau berhasil.
  String? add(ProductReview review) {
    if (review.stars < 1 || review.stars > 5) return 'Pilih jumlah bintang';
    if (hasReviewed(review.orderId, review.productId)) {
      return 'Produk ini sudah kamu ulas';
    }
    _all.add(review);

    // Rata-rata berbobot: nilai lama dihitung dari jumlah ulasan lama.
    final repo = ProductRepository.instance;
    final p = repo.byId(review.productId);
    if (p != null) {
      final n = p.reviews + 1;
      final avg = (p.rating * p.reviews + review.stars) / n;
      repo.update(p.copyWith(rating: avg, reviews: n));
    }
    notifyListeners();
    return null;
  }
}