import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../account/auth_controller.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  static AppNotification fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'].toString(),
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      isRead: json['isRead'] == true,
      createdAt: DateTime.parse(json['createdAt'].toString()).toLocal(),
    );
  }
}

class NotificationController extends ChangeNotifier {
  NotificationController._() {
    AuthController.instance.addListener(_onAuthChanged);
  }

  static final NotificationController instance = NotificationController._();

  final List<AppNotification> _items = [];
  Timer? _timer;
  int _unread = 0;

  List<AppNotification> get items => List.unmodifiable(_items);
  int get unread => _unread;

  void _onAuthChanged() {
    if (AuthController.instance.isLoggedIn) {
      unawaited(load());
      _timer ??= Timer.periodic(const Duration(seconds: 60), (_) => unawaited(load()));
    } else {
      _timer?.cancel();
      _timer = null;
      _items.clear();
      _unread = 0;
      notifyListeners();
    }
  }

  Future<void> load() async {
    if (!AuthController.instance.isLoggedIn) return;
    try {
      final data = await ApiClient.instance.send('GET', '/notifications');
      if (data is! Map) return;
      final list = data['items'];
      _items
        ..clear()
        ..addAll([
          if (list is List)
            for (final item in list)
              if (item is Map)
                AppNotification.fromJson(Map<String, dynamic>.from(item)),
        ]);
      _unread = data['unread'] is num ? (data['unread'] as num).toInt() : _items.where((e) => !e.isRead).length;
      notifyListeners();
    } on ApiException {
      // Cache notifikasi tetap tampil jika server tidak tersedia.
    }
  }

  Future<void> markRead(String id) async {
    try {
      final data = await ApiClient.instance.send('POST', '/notifications/$id/read');
      if (data is Map) {
        final list = data['items'];
        _items
          ..clear()
          ..addAll([
            if (list is List)
              for (final item in list)
                if (item is Map)
                  AppNotification.fromJson(Map<String, dynamic>.from(item)),
          ]);
        _unread = data['unread'] is num ? (data['unread'] as num).toInt() : 0;
        notifyListeners();
      }
    } on ApiException {
      // Abaikan kegagalan pembaruan status baca.
    }
  }

  Future<void> markAllRead() async {
    try {
      await ApiClient.instance.send('POST', '/notifications/read-all');
      for (var i = 0; i < _items.length; i++) {
        final item = _items[i];
        _items[i] = AppNotification(
          id: item.id,
          type: item.type,
          title: item.title,
          body: item.body,
          isRead: true,
          createdAt: item.createdAt,
        );
      }
      _unread = 0;
      notifyListeners();
    } on ApiException {
      // Abaikan kegagalan pembaruan status baca.
    }
  }
}
