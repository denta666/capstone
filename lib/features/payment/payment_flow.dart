import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/order_record.dart';
import '../account/order_controller.dart';
import 'payment_service.dart';

/// Menjalankan alur pembayaran satu pesanan:
///  1. minta sesi ke backend,
///  2. buka halaman Midtrans Snap (di browser) dan tunggu pembeli selesai,
///  3. tarik status terbaru dari server (yang menanyakannya ke Midtrans).
/// Status tidak pernah diputuskan oleh aplikasi sendiri.
/// Memakai NavigatorState dan ScaffoldMessengerState (bukan BuildContext)
/// supaya tetap aman dipakai setelah layar pemanggilnya berubah.
Future<void> payOrder({
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required OrderRecord order,
}) async {
  void say(String text) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  PaymentSession session;
  try {
    session = await PaymentConfig.service.createSession(order);
  } on ApiException catch (e) {
    say(e.message);
    await OrderController.instance.load();
    return;
  } catch (_) {
    say('Gagal membuat sesi pembayaran. Coba lagi dari Riwayat transaksi.');
    return;
  }
  if (!navigator.mounted) return;

  try {
    final url = session.redirectUrl;
    if (url == null || url.isEmpty) {
      say('Layanan pembayaran belum siap. Coba lagi nanti.');
      return;
    }
    {
      final opened = await _openSnap(url);
      if (!opened) {
        say('Tidak bisa membuka halaman pembayaran. Coba lagi dari Riwayat transaksi.');
        return;
      }
      if (!navigator.mounted) return;
      final paid = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => _PaymentWaitScreen(order: order, url: url),
        ),
      );
      if (paid != true) {
        say('Pembayaran belum selesai. Lanjutkan dari Akun > Riwayat transaksi.');
        return;
      }
      await OrderController.instance.syncPayment(order.id);
    }
  } on ApiException catch (e) {
    say(e.message);
    return;
  }

  final latest = OrderController.instance.byId(order.id);
  switch (latest?.status) {
    case OrderStatus.diproses:
    case OrderStatus.dikirim:
    case OrderStatus.selesai:
      say('Pembayaran berhasil. Pesanan diproses.');
    case OrderStatus.dibatalkan:
      say('Pembayaran tidak berhasil atau kedaluwarsa. Pesanan dibatalkan.');
    case OrderStatus.menungguPembayaran:
    case null:
      say('Pembayaran belum diterima. Selesaikan pembayaran, lalu cek lagi di Riwayat transaksi.');
  }
}

Future<bool> _openSnap(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Layar tunggu: halaman Midtrans dibuka di browser, pembeli kembali ke sini
/// setelah selesai membayar. Saat aplikasi dibuka kembali, status dicek
/// otomatis ke server; tombol "Saya sudah bayar" tetap ada sebagai cadangan.
/// Mengembalikan true kalau pembayaran sudah dicek atau pembeli menekan tombol.
class _PaymentWaitScreen extends StatefulWidget {
  const _PaymentWaitScreen({required this.order, required this.url});

  final OrderRecord order;
  final String url;

  @override
  State<_PaymentWaitScreen> createState() => _PaymentWaitScreenState();
}

class _PaymentWaitScreenState extends State<_PaymentWaitScreen>
    with WidgetsBindingObserver {
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _autoCheck();
  }

  Future<void> _autoCheck() async {
    if (_checking) return;
    _checking = true;
    try {
      final latest = await OrderController.instance.syncPayment(widget.order.id);
      if (!mounted) return;
      if (latest.status != OrderStatus.menungguPembayaran) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      // Belum ada kabar: pembeli bisa menekan tombol secara manual.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pembayaran'),
        leading: IconButton(
          tooltip: 'Tutup',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Icon(Icons.open_in_new_rounded, size: 48, color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            order.id,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            formatRupiah(order.total),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Halaman pembayaran Midtrans dibuka di browser. Selesaikan pembayaran di sana, lalu kembali ke sini. Status akan dicek otomatis.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            label: 'Saya sudah bayar',
            icon: Icons.check_circle_outline_rounded,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            label: 'Buka halaman pembayaran lagi',
            icon: Icons.open_in_new_rounded,
            outlined: true,
            onPressed: () => _openSnap(widget.url),
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            label: 'Bayar nanti',
            outlined: true,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}