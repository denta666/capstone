import 'package:flutter/material.dart';
import 'app.dart';
import 'data/product_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Muat katalog dari server di latar belakang.
  ProductRepository.instance.load();
  runApp(const EcoHomeApp());
}