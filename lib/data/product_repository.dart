import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../core/api/api_client.dart';
import '../features/account/auth_controller.dart';
import '../models/product.dart';
import 'dummy_data.dart';

/// Katalog produk dari backend (GET /products). Penjual mengelola produknya
/// lewat /seller/products. Data contoh (DummyData) hanya tampil sementara
/// kalau server belum terjangkau; begitu server menjawab, diganti data server.
class ProductRepository extends ChangeNotifier {
  ProductRepository._() {
    _products.addAll(DummyData.products);
    // Muat ulang saat pengguna masuk/keluar (penjual melihat produk miliknya).
    AuthController.instance.addListener(_onAuthChanged);
  }

  static final ProductRepository instance = ProductRepository._();

  final List<Product> _products = [];
  String? _lastEmail;

  void _onAuthChanged() {
    final email = AuthController.instance.current?.email;
    if (email == _lastEmail) return;
    _lastEmail = email;
    unawaited(load());
  }

  // ======================= Baca =======================

  List<Product> get visible =>
      _products.where((product) => product.isListed).toList(growable: false);

  List<Product> get featured => visible.take(6).toList(growable: false);

  List<Product> ownedBy(String email) => _products
      .where((product) => product.ownerEmail == email)
      .toList(growable: false);

  Product? byId(String id) {
    for (final product in _products) {
      if (product.id == id) return product;
    }
    return null;
  }

  String get currentSellerEmail =>
      AuthController.instance.current?.email ?? '';

  // ======================= Server =======================

  static int _i(dynamic v) => v is num ? v.toInt() : int.parse(v.toString());
  static double _d(dynamic v) =>
      v is num ? v.toDouble() : double.parse(v.toString());

  static Product _fromJson(Map<String, dynamic> j) {
    final category = (j['category'] ?? 'Kompos').toString();
    final icon = DummyData.categories
        .firstWhere(
          (c) => c.name == category,
          orElse: () => DummyData.categories.first,
        )
        .icon;
    final raw = j['imageUrl']?.toString();
    final image = (raw == null || raw.isEmpty)
        ? null
        : (raw.startsWith('http') ? raw : '${ApiConfig.host}$raw');
    return Product(
      id: j['id'].toString(),
      name: j['name'].toString(),
      category: category,
      price: _i(j['price']),
      unit: (j['unit'] ?? '').toString(),
      rating: _d(j['rating'] ?? 0),
      reviews: _i(j['reviews'] ?? 0),
      stock: _i(j['stock']),
      seller: (j['seller'] ?? '').toString(),
      location: (j['location'] ?? '').toString(),
      description: (j['description'] ?? '').toString(),
      icon: icon,
      imagePath: image,
      ownerEmail: j['ownerEmail']?.toString(),
      isActive: j['isActive'] != false,
    );
  }

  /// Memuat katalog dari server (produk publik + produk milik penjual).
  Future<void> load() async {
    try {
      final pub = await ApiClient.instance.send('GET', '/products?limit=100');
      final list = pub is Map ? pub['items'] : pub;
      final byId = <String, Product>{
        for (final j in (list as List))
          j['id'].toString(): _fromJson(j as Map<String, dynamic>),
      };
      if (AuthController.instance.isSeller) {
        final own = await ApiClient.instance.send('GET', '/seller/products');
        final ownList = own is Map ? own['items'] : own;
        for (final j in (ownList as List)) {
          final p = _fromJson(j as Map<String, dynamic>);
          byId[p.id] = p;
        }
      }
      _products
        ..clear()
        ..addAll(byId.values);
      notifyListeners();
    } on ApiException {
      // Tetap pakai data yang sedang tampil kalau server tidak terjangkau.
    }
  }

  Future<String?> _uploadLocal(String path) async {
    final file = XFile(path);
    final bytes = await file.readAsBytes();
    final name = file.name.isEmpty ? 'foto.jpg' : file.name;
    return ApiClient.instance.uploadImage(bytes, name);
  }

  Map<String, dynamic> _body(Product p) => {
        'name': p.name,
        'category': p.category,
        'price': p.price,
        'unit': p.unit,
        'stock': p.stock,
        'location': p.location,
        'description': p.description,
      };

  void _upsert(Product p) {
    final i = _products.indexWhere((x) => x.id == p.id);
    if (i < 0) {
      _products.add(p);
    } else {
      _products[i] = p;
    }
    notifyListeners();
  }

  /// Menambah produk milik penjual. [localImage] = path foto yang baru dipilih
  /// (diunggah dulu). Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> create(Product p, {String? localImage}) async {
    try {
      final body = _body(p);
      if (localImage != null) body['imageUrl'] = await _uploadLocal(localImage);
      final d = await ApiClient.instance.send('POST', '/seller/products', body: body);
      _upsert(_fromJson(d as Map<String, dynamic>));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Mengubah produk. [localImage] = foto baru; [clearImage] = hapus foto.
  /// Tanpa keduanya, foto lama tidak diubah.
  Future<String?> edit(
    Product p, {
    String? localImage,
    bool clearImage = false,
  }) async {
    try {
      final body = _body(p)..['isActive'] = p.isActive;
      if (localImage != null) {
        body['imageUrl'] = await _uploadLocal(localImage);
      } else if (clearImage) {
        body['imageUrl'] = null;
      }
      final d = await ApiClient.instance
          .send('PATCH', '/seller/products/${p.id}', body: body);
      _upsert(_fromJson(d as Map<String, dynamic>));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> setActive(Product p, bool active) async {
    try {
      final d = await ApiClient.instance.send(
        'PATCH',
        '/seller/products/${p.id}/active',
        body: {'isActive': active},
      );
      _upsert(_fromJson(d as Map<String, dynamic>));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> delete(String id) async {
    try {
      await ApiClient.instance.send('DELETE', '/seller/products/$id');
      _products.removeWhere((product) => product.id == id);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Perubahan lokal saja (dipakai ulasan, yang masih lokal).
  void update(Product p) => _upsert(p);

  // ======================= Stok lokal =======================

  /// Menambah (delta positif) atau mengurangi (delta negatif) stok yang
  /// tampil di aplikasi (setelah checkout / pembatalan). Angka resminya
  /// tetap di server dan dimuat ulang oleh [load].
  void adjustStock(String? id, int delta) {
    if (id == null) return;
    final product = byId(id);
    if (product == null) return;
    final next = product.stock + delta;
    _upsert(product.copyWith(stock: next < 0 ? 0 : next));
  }
}