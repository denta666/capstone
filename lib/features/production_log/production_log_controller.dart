import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../models/production_record.dart';
import '../account/auth_controller.dart';

/// Catatan produksi milik pengguna yang login, disimpan di server
/// (GET/POST/PATCH/DELETE /production-logs).
class ProductionLogController extends ChangeNotifier {
  ProductionLogController._() {
    AuthController.instance.addListener(_onAuthChanged);
    _onAuthChanged(); // sudah login sebelum controller dibuat
  }
  static final ProductionLogController instance = ProductionLogController._();

  final List<ProductionRecord> _items = [];
  String? _sessionKey;

  void _onAuthChanged() {
    final user = AuthController.instance.current;
    final key = (user != null && AuthController.instance.isSeller)
        ? '${user.email}|${user.role.name}'
        : null;
    if (key == _sessionKey) return;
    _sessionKey = key;
    if (key == null) {
      _items.clear();
      notifyListeners();
    } else {
      unawaited(load());
    }
  }

  static double _d(dynamic v) =>
      v is num ? v.toDouble() : double.parse(v.toString());

  static ProductionRecord _fromJson(Map<String, dynamic> j) {
    final y = j['yieldKg'];
    return ProductionRecord(
      id: j['id'].toString(),
      type: ProductionType.kompos,
      startDate: DateTime.parse(j['startDate'].toString().substring(0, 10)),
      material: j['material'].toString(),
      inputKg: _d(j['inputKg']),
      cost: _d(j['cost']).round(),
      notes: (j['notes'] ?? '').toString(),
      hasPhoto: j['hasPhoto'] == true,
      yieldKg: y == null ? null : _d(y),
      status: ProductionStatus.values.byName(j['status'].toString()),
    );
  }

  static String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> _body(ProductionRecord r) => {
        'type': 'kompos',
        'startDate': _dateOnly(r.startDate),
        'material': r.material,
        'inputKg': r.inputKg,
        'cost': r.cost,
        'notes': r.notes,
        'yieldKg': r.yieldKg,
        'status': r.status.name,
      };

  /// Terbaru di atas.
  List<ProductionRecord> get items {
    final list = [..._items];
    list.sort((a, b) => b.startDate.compareTo(a.startDate));
    return list;
  }

  int countOf(ProductionStatus s) => _items.where((e) => e.status == s).length;

  double get totalInputKg => _items.fold(0.0, (sum, e) => sum + e.inputKg);

  double get totalYieldKg => _items
      .where((e) => e.status == ProductionStatus.selesai)
      .fold(0.0, (sum, e) => sum + (e.yieldKg ?? 0));

  Future<void> load() async {
    if (!AuthController.instance.isSeller) return;
    try {
      final d = await ApiClient.instance.send('GET', '/production-logs');
      final list = d is Map ? d['items'] : d;
      _items
        ..clear()
        ..addAll([
          for (final j in (list as List)) _fromJson(j as Map<String, dynamic>),
        ]);
      notifyListeners();
    } on ApiException {
      // Data lama tetap tampil kalau server tidak terjangkau.
    }
  }

  /// Tambah baru ([isNew] true) atau perbarui. Mengembalikan pesan error,
  /// atau null kalau berhasil.
  Future<String?> save(ProductionRecord r, {required bool isNew}) async {
    try {
      final d = await ApiClient.instance.send(
        isNew ? 'POST' : 'PATCH',
        isNew ? '/production-logs' : '/production-logs/${r.id}',
        body: _body(r),
      );
      final saved = _fromJson(d as Map<String, dynamic>);
      final i = _items.indexWhere((e) => e.id == saved.id);
      if (i >= 0) {
        _items[i] = saved;
      } else {
        _items.add(saved);
      }
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> remove(String id) async {
    try {
      await ApiClient.instance.send('DELETE', '/production-logs/$id');
      _items.removeWhere((e) => e.id == id);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}