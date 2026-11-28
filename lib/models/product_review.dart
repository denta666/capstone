/// Ulasan pembeli untuk satu produk dari satu pesanan.
class ProductReview {
  const ProductReview({
    required this.id,
    required this.productId,
    required this.orderId,
    required this.userEmail,
    required this.userName,
    required this.stars,
    required this.comment,
    required this.date,
  });

  final String id;
  final String productId;
  final String orderId;
  final String userEmail;
  final String userName;
  final int stars; // 1..5
  final String comment; // boleh kosong
  final DateTime date;
}