import '../../core/api/api_client.dart';
import '../../models/order_record.dart';

/// Hasil pembayaran, mengikuti status transaksi di Midtrans:
/// settlement = berhasil, pending = menunggu, deny = ditolak,
/// cancel = dibatalkan, expire = kedaluwarsa.
enum PaymentResult { settlement, pending, denied, cancelled, expired }

class PaymentSession {
  const PaymentSession({
    required this.orderId,
    required this.token,
    this.redirectUrl,
    this.provider = 'midtrans',
  });

  final String orderId;

  /// Snap token dari backend.
  final String token;

  /// URL halaman pembayaran Midtrans Snap. Null kalau server memakai mode
  /// simulasi (PAYMENT_PROVIDER=mock).
  final String? redirectUrl;

  /// 'midtrans' atau 'mock'.
  final String provider;
}

/// Kontrak layanan pembayaran. Aplikasi hanya bergantung pada kelas ini.
///
/// Server Key Midtrans TIDAK ada di aplikasi: backend yang memanggil Snap API,
/// menerima webhook, dan menentukan status akhir pesanan.
abstract class PaymentService {
  Future<PaymentSession> createSession(OrderRecord order);
}

/// Membuat sesi pembayaran lewat backend (POST /orders/:id/payment).
/// Aman dipanggil berulang: selama belum dibayar, server mengembalikan
/// sesi yang sama.
class RemotePaymentService implements PaymentService {
  @override
  Future<PaymentSession> createSession(OrderRecord order) async {
    final d = await ApiClient.instance.send('POST', '/orders/${order.id}/payment')
        as Map<String, dynamic>;
    return PaymentSession(
      orderId: d['orderId'].toString(),
      token: d['token'].toString(),
      redirectUrl: d['redirectUrl']?.toString(),
      provider: (d['provider'] ?? 'midtrans').toString(),
    );
  }
}

class PaymentConfig {
  PaymentConfig._();

  static PaymentService service = RemotePaymentService();
}