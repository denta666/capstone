import 'package:flutter/material.dart';
import '../models/product.dart';

/// Daftar kategori produk (dipakai form penjual, marketplace, dan beranda).
/// Produk sendiri berasal dari server.
class DummyData {
  DummyData._();

  static const List<ProductCategory> categories = [
    ProductCategory(name: 'Kompos', icon: Icons.grass_rounded),
  ];
}