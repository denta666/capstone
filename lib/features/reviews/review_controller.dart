import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../data/product_repository.dart';
import '../../models/product_review.dart';

/// Ulasan produk dari server (GET/POST /products/:id/reviews).
/// Server memeriksa pesanan selesai, mencegah ulasan ganda, dan memperbarui
/// rating rata-rata produk.
class ReviewController extends ChangeNotifier {
  ReviewController._();
  static final ReviewController instance = ReviewController._();

  final Map<String, List<ProductReview>> _byProduct = {};
  final Set<String> _requested = {};
  final Set<String> _reviewed = {}; // "orderId|productId" dari sesi ini

  static ProductReview _fromJson(Map<String, dynamic> j) => ProductReview(
        id: j['id'].toString(),
        productId: j['productId'].toString(),
        orderId: (j['orderId'] ?? '').toString(),
        userEmail: '',
        userName: (j['authorName'] ?? 'Pengguna').toString(),
        stars: (j['rating'] as num).toInt(),
        comment: (j['comment'] ?? '').toString(),
        date: DateTime.parse(j['date'].toString()).toLocal(),
      );

  /// Ulasan satu produk, terbaru di atas. Pertama kali dipanggil untuk
  /// sebuah produk, daftar diambil dari server di latar belakang.
  List<ProductReview> forProduct(String productId) {
    if (_requested.add(productId)) unawaited(load(productId));
    final list = [...(_byProduct[productId] ?? const <ProductReview>[])]
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> load(String productId) async {
    try {
      final d = await ApiClient.instance
          .send('GET', '/products/$productId/reviews');
      final list = d is Map ? d['items'] : d;
      _byProduct[productId] = [
        for (final j in (list as List)) _fromJson(j as Map<String, dynamic>),
      ];
      notifyListeners();
    } on ApiException {
      _requested.remove(productId); // coba lagi nanti
    }
  }

  bool hasReviewed(String orderId, String productId) =>
      _reviewed.contains('$orderId|$productId');

  /// Bersihkan penanda ulasan sesi pengguna saat keluar akun.
  void clearSession() {
    _reviewed.clear();
    notifyListeners();
  }

  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> add(ProductReview review) async {
    if (review.stars < 1 || review.stars > 5) return 'Pilih jumlah bintang';
    try {
      final d = await ApiClient.instance.send(
        'POST',
        '/products/${review.productId}/reviews',
        body: {
          'orderId': review.orderId,
          'rating': review.stars,
          if (review.comment.isNotEmpty) 'comment': review.comment,
        },
      );
      _reviewed.add('${review.orderId}|${review.productId}');
      final saved = _fromJson(d as Map<String, dynamic>);
      _byProduct.putIfAbsent(review.productId, () => []).add(saved);
      notifyListeners();
      unawaited(ProductRepository.instance.load()); // rating baru
      return null;
    } on ApiException catch (e) {
      if (e.status == 409) {
        _reviewed.add('${review.orderId}|${review.productId}');
        notifyListeners();
      }
      return e.message;
    }
  }
}