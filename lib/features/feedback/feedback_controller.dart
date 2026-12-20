import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../models/app_feedback.dart';
import '../account/auth_controller.dart';

/// Feedback aplikasi, dikirim ke server (POST /feedback, GET /feedback/mine).
class FeedbackController extends ChangeNotifier {
  FeedbackController._() {
    AuthController.instance.addListener(_onAuthChanged);
  }

  static final FeedbackController instance = FeedbackController._();

  final List<AppFeedback> _items = [];
  String? _sessionEmail;

  void _onAuthChanged() {
    final email = AuthController.instance.current?.email;
    if (email == _sessionEmail) return;
    _sessionEmail = email;
    _items.clear();
    notifyListeners();
    if (email != null) unawaited(load());
  }

  static FeedbackCategory _category(String v) =>
      FeedbackCategory.values.firstWhere(
        (c) => c.name == v,
        orElse: () => FeedbackCategory.lainnya,
      );

  static AppFeedback _fromJson(Map<String, dynamic> j) => AppFeedback(
        id: j['id'].toString(),
        email: (j['email'] ?? '').toString(),
        rating: (j['rating'] as num).toInt(),
        category: _category(j['category'].toString()),
        message: j['message'].toString(),
        createdAt: DateTime.parse(j['createdAt'].toString()).toLocal(),
      );

  /// Feedback milik [email], yang terbaru di urutan pertama.
  List<AppFeedback> mine(String email) {
    final list = _items.where((item) => item.email == email).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> load() async {
    if (!AuthController.instance.isLoggedIn) return;
    try {
      final d = await ApiClient.instance.send('GET', '/feedback/mine');
      final list = d is Map ? d['items'] : d;
      _items
        ..clear()
        ..addAll([
          for (final j in (list as List)) _fromJson(j as Map<String, dynamic>),
        ]);
      notifyListeners();
    } on ApiException {
      // Riwayat lama tetap tampil.
    }
  }

  /// [screenshotBytes] opsional; diunggah dulu lalu tautannya ikut dikirim.
  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> submit({
    required int rating,
    required FeedbackCategory category,
    required String message,
    List<int>? screenshotBytes,
    String screenshotName = 'screenshot.jpg',
  }) async {
    try {
      String? url;
      if (screenshotBytes != null) {
        url = await ApiClient.instance
            .uploadImage(screenshotBytes, screenshotName);
      }
      final d = await ApiClient.instance.send(
        'POST',
        '/feedback',
        body: {
          'rating': rating,
          'category': category.name,
          'message': message,
          'screenshotUrl': url,
        },
      );
      _items.add(_fromJson(d as Map<String, dynamic>));
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}