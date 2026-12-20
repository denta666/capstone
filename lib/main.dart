import 'package:flutter/material.dart';
import 'app.dart';
import 'data/product_repository.dart';
import 'features/account/auth_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Muat katalog dan pulihkan login (kalau ada) di latar belakang.
  ProductRepository.instance.load();
  AuthController.instance.restoreSession();
  runApp(const EcoHomeApp());
}