// Detektor kompos: mengirim foto ke BACKEND (POST /photo-check), yang meneruskannya
// ke layanan model (model-api) lalu membalas hasilnya. Satu kode untuk web, Windows, Android.
// Alamat backend diatur di ApiConfig (core/api/api_client.dart).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../core/api/api_client.dart';
import 'kompos_check.dart';

export 'kompos_check.dart';

class KomposDetector {
  KomposDetector._();
  static final KomposDetector instance = KomposDetector._();

  /// Mengembalikan null kalau pemeriksaan tidak bisa dilakukan (backend atau
  /// server model mati, tidak ada internet, foto rusak). Pemanggil menganggap
  /// null sebagai "lolos", supaya seller tidak terhalang.
  Future<KomposCheck?> check(XFile file) async {
    try {
      final bytes = await file.readAsBytes();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.base}/photo-check'),
      )..files.add(http.MultipartFile.fromBytes('file', bytes,
          filename: file.name.isEmpty ? 'foto.jpg' : file.name));
      final streamed = await request.send().timeout(const Duration(seconds: 15));
      final response = await http.Response.fromStream(streamed);
      // NestJS membalas 201 untuk POST.
      if (response.statusCode != 200 && response.statusCode != 201) {
        debugPrint('KomposDetector: backend membalas ${response.statusCode}');
        return null;
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return KomposCheck((json['score'] as num).toDouble());
    } catch (e) {
      debugPrint('KomposDetector gagal: $e');
      return null;
    }
  }
}