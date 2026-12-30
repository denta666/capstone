import 'dart:async';
import 'package:flutter/material.dart';
import 'app.dart';
import 'data/product_repository.dart';
import 'features/account/auth_controller.dart';
import 'data/guide_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Muat katalog dan pulihkan login (kalau ada) di latar belakang.
  ProductRepository.instance.load();
  AuthController.instance.restoreSession();
  unawaited(GuideRepository.instance.load());
  runApp(const EcoHomeApp());
}