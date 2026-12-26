import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';

/// Form rekening bank penjual untuk pencairan dana.
class BankAccountScreen extends StatefulWidget {
  const BankAccountScreen({super.key});

  @override
  State<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends State<BankAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bank = TextEditingController();
  final _number = TextEditingController();
  final _name = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bank.dispose();
    _number.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await ApiClient.instance.send('GET', '/seller/bank-account');
      if (r is Map) {
        _bank.text = '${r['bankName'] ?? ''}';
        _number.text = '${r['accountNumber'] ?? ''}';
        _name.text = '${r['accountName'] ?? ''}';
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ApiClient.instance.send('PUT', '/seller/bank-account', body: {
        'bankName': _bank.text.trim(),
        'accountNumber': _number.text.trim(),
        'accountName': _name.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Rekening disimpan.')));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rekening pencairan')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!,
                        style: const TextStyle(color: AppColors.danger)),
                  ),
                const AppCard(
                  child: Text(
                    'Hasil penjualan ditransfer admin ke rekening ini. '
                    'Pastikan nama pemilik rekening sesuai dan nomor benar — '
                    'salah nomor bisa membuat transfer gagal.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(height: 16),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _bank,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Nama bank / e-wallet',
                          hintText: 'Contoh: BCA, BRI, DANA',
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.length < 2) return 'Isi nama bank';
                          if (t.length > 40) return 'Terlalu panjang';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _number,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Nomor rekening',
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (!RegExp(r'^[0-9]{5,20}$').hasMatch(t)) {
                            return 'Hanya angka, 5–20 digit';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama pemilik rekening',
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.length < 2) return 'Isi nama pemilik';
                          if (t.length > 100) return 'Terlalu panjang';
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? 'Menyimpan…' : 'Simpan rekening'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}