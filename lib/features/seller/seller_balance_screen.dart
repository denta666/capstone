import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/id_format.dart';
import '../../core/widgets/app_card.dart';
import 'bank_account_screen.dart';

/// Saldo penjual + riwayat pencairan. Pencairan dilakukan manual oleh admin.
class SellerBalanceScreen extends StatefulWidget {
  const SellerBalanceScreen({super.key});

  @override
  State<SellerBalanceScreen> createState() => _SellerBalanceScreenState();
}

class _SellerBalanceScreenState extends State<SellerBalanceScreen> {
  Map<String, dynamic>? _sum;
  List<Map<String, dynamic>> _history = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _n(String k) => ((_sum?[k]) as num? ?? 0).toInt();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ApiClient.instance.send('GET', '/seller/balance');
      final h = await ApiClient.instance.send('GET', '/seller/payouts');
      _sum = Map<String, dynamic>.from(s as Map);
      _history = [
        for (final e in (h as List)) Map<String, dynamic>.from(e as Map),
      ];
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _openBank() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const BankAccountScreen()));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saldo & pencairan')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _sum == null
            ? ListView(children: const [
                SizedBox(height: 200),
                Center(child: CircularProgressIndicator()),
              ])
            : _error != null && _sum == null
                ? ListView(padding: const EdgeInsets.all(24), children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    Center(
                      child: OutlinedButton(
                          onPressed: _load, child: const Text('Coba lagi')),
                    ),
                  ])
                : _content(),
      ),
    );
  }

  Widget _content() {
    final hasBank = _sum?['hasBank'] == true;
    final commission = _n('commissionPercent');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Saldo bisa dicairkan',
                  style: TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Text(
                formatRupiah(_n('available')),
                style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary),
              ),
              const Divider(height: 24),
              _row('Masih ditahan (${_n('holdDays')} hari setelah Selesai)',
                  formatRupiah(_n('pending'))),
              const SizedBox(height: 6),
              _row('Sudah dicairkan', formatRupiah(_n('paidOut'))),
              const SizedBox(height: 6),
              _row('Total pendapatan bersih', formatRupiah(_n('totalEarned'))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Row(
            children: [
              Icon(
                hasBank
                    ? Icons.account_balance_outlined
                    : Icons.warning_amber_rounded,
                color: hasBank ? AppColors.primary : AppColors.warning,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  hasBank
                      ? 'Rekening pencairan sudah diisi.'
                      : 'Isi rekening dulu supaya admin bisa mentransfer.',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: _openBank,
                child: Text(hasBank ? 'Ubah' : 'Isi'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Pencairan dilakukan manual oleh admin (kira-kira sekali seminggu). '
          'Saldo dihitung dari pesanan pembayaran online (non-COD) yang sudah '
          'berstatus Selesai dan melewati masa tahan. '
          'Minimum pencairan ${formatRupiah(_n('minAmount'))}'
          '${commission > 0 ? ', komisi platform $commission%' : ''}. '
          'Ongkir ikut dihitung ke saldo kamu.',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        const Text('Riwayat pencairan',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (_history.isEmpty)
          const AppCard(
            child: Text('Belum ada pencairan.',
                style: TextStyle(color: AppColors.textSecondary)),
          )
        else
          for (final p in _history)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatRupiah((p['amount'] as num).toInt()),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${p['bankName']} ${p['accountNumber']}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary),
                          ),
                          if ((p['reference'] ?? '').toString().isNotEmpty)
                            Text('Ref: ${p['reference']}',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                    Text(
                      formatTanggal(
                          DateTime.parse('${p['createdAt']}').toLocal()),
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _row(String l, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(l,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ),
          Text(v,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      );
}