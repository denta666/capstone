import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../models/guide.dart';
import 'guide_data.dart';

class GuideRepository extends ChangeNotifier {
  GuideRepository._();

  static final GuideRepository instance = GuideRepository._();

  List<Guide> _guides = GuideData.all;
  bool _loaded = false;

  List<Guide> get all => List.unmodifiable(_guides);
  bool get loaded => _loaded;

  IconData _icon(String name) {
    const icons = <String, IconData>{
      'grass': Icons.grass_rounded,
      'search': Icons.search_rounded,
      'inventory': Icons.inventory_2_rounded,
      'cut': Icons.content_cut_rounded,
      'layers': Icons.layers_rounded,
      'monitor': Icons.monitor_heart_rounded,
      'autorenew': Icons.autorenew_rounded,
      'fact_check': Icons.fact_check_rounded,
      'package': Icons.inventory_rounded,
    };
    return icons[name] ?? Icons.grass_rounded;
  }

  Guide _fromJson(Map<String, dynamic> json) {
    final steps = <GuideStep>[];
    if (json['steps'] is List) {
      for (final rawStep in json['steps'] as List) {
        if (rawStep is! Map) continue;
        final step = Map<String, dynamic>.from(rawStep);
        steps.add(GuideStep(
          title: (step['title'] ?? '').toString(),
          description: (step['description'] ?? '').toString(),
          icon: _icon((step['icon'] ?? '').toString()),
          checklist: [
            if (step['checklist'] is List)
              for (final item in step['checklist'] as List) item.toString(),
          ],
          tips: [
            if (step['tips'] is List)
              for (final item in step['tips'] as List) item.toString(),
          ],
          warning: step['warning']?.toString(),
        ));
      }
    }
    return Guide(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      difficulty: (json['difficulty'] ?? '').toString(),
      duration: (json['duration'] ?? '').toString(),
      icon: _icon((json['icon'] ?? '').toString()),
      tools: [
        if (json['tools'] is List)
          for (final item in json['tools'] as List) item.toString(),
      ],
      steps: steps,
    );
  }

  Future<void> load() async {
    try {
      final data = await ApiClient.instance.send('GET', '/guides');
      if (data is! List) return;
      final remote = [
        for (final raw in data)
          if (raw is Map) _fromJson(Map<String, dynamic>.from(raw)),
      ];
      if (remote.isEmpty) return;
      _guides = remote;
      _loaded = true;
      notifyListeners();
    } on ApiException {
      // Konten lokal tetap dipakai sebagai fallback offline.
      _loaded = true;
      notifyListeners();
    }
  }
}
