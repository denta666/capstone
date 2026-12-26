import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../core/api/api_client.dart';
import '../../models/guide.dart';

/// Progres belajar per pengguna, disinkronkan ke server (GET/PUT /learning-progress).
/// Tetap berjalan secara lokal bila pengguna belum login atau server tidak terjangkau.
class LearningProgress extends ChangeNotifier {
  LearningProgress._();
  static final LearningProgress instance = LearningProgress._();

  final Set<String> _checked = {};
  String? lastGuideId;

  String _key(Guide g, int step, int item) => '${g.id}:$step:$item';

  bool isChecked(Guide g, int step, int item) =>
      _checked.contains(_key(g, step, item));

  void clear() {
    _checked.clear();
    lastGuideId = null;
    notifyListeners();
  }

  Future<void> load() async {
    if (!ApiClient.instance.hasToken) return;
    try {
      final d = await ApiClient.instance.send('GET', '/learning-progress');
      if (d is! Map<String, dynamic>) return;
      final list = d['checked'];
      _checked.clear();
      if (list is List) {
        for (final item in list) {
          if (item is Map && item['key'] != null) {
            _checked.add(item['key'].toString());
          } else if (item is Map &&
              item['guideId'] != null &&
              item['step'] != null &&
              item['item'] != null) {
            _checked.add('${item['guideId']}:${item['step']}:${item['item']}');
          }
        }
      }
      lastGuideId = d['lastGuideId']?.toString();
      notifyListeners();
    } on ApiException {
      // Tetap gunakan progres lokal bila server tidak terjangkau.
    }
  }

  Future<void> _sync({
    required String guideId,
    required int step,
    required List<int> items,
    required bool checked,
  }) async {
    if (!ApiClient.instance.hasToken || items.isEmpty) return;
    try {
      await ApiClient.instance.send(
        'PUT',
        '/learning-progress',
        body: {
          'guideId': guideId,
          'step': step,
          'items': items,
          'checked': checked,
        },
      );
    } on ApiException {
      // Biarkan perubahan lokal tetap tampil agar UX tidak terputus.
    }
  }

  void toggle(Guide g, int step, int item) {
    final k = _key(g, step, item);
    final added = _checked.add(k);
    if (!added) _checked.remove(k);
    lastGuideId = g.id;
    notifyListeners();
    unawaited(_sync(guideId: g.id, step: step, items: [item], checked: added));
  }

  void completeStep(Guide g, int step) {
    final items = <int>[];
    for (var i = 0; i < g.steps[step].checklist.length; i++) {
      _checked.add(_key(g, step, i));
      items.add(i);
    }
    lastGuideId = g.id;
    notifyListeners();
    unawaited(_sync(guideId: g.id, step: step, items: items, checked: true));
  }

  int checkedInStep(Guide g, int step) {
    var n = 0;
    for (var i = 0; i < g.steps[step].checklist.length; i++) {
      if (isChecked(g, step, i)) n++;
    }
    return n;
  }

  bool isStepDone(Guide g, int step) =>
      checkedInStep(g, step) == g.steps[step].checklist.length;

  int stepsDone(Guide g) {
    var n = 0;
    for (var i = 0; i < g.steps.length; i++) {
      if (isStepDone(g, i)) n++;
    }
    return n;
  }

  int _totalItems(Guide g) =>
      g.steps.fold(0, (sum, s) => sum + s.checklist.length);

  int _checkedTotal(Guide g) {
    var n = 0;
    for (var i = 0; i < g.steps.length; i++) {
      n += checkedInStep(g, i);
    }
    return n;
  }

  /// 0.0 - 1.0, dihitung dari jumlah checklist yang dicentang.
  double progress(Guide g) {
    final total = _totalItems(g);
    return total == 0 ? 0 : _checkedTotal(g) / total;
  }

  bool started(Guide g) => _checkedTotal(g) > 0;
  bool isFinished(Guide g) => stepsDone(g) == g.steps.length;

  /// Tahap pertama yang belum selesai (atau tahap terakhir kalau semua selesai).
  int nextStepIndex(Guide g) {
    for (var i = 0; i < g.steps.length; i++) {
      if (!isStepDone(g, i)) return i;
    }
    return g.steps.length - 1;
  }
}