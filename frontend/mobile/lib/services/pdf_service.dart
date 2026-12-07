import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'api_service.dart';
import 'auth_service.dart';

/// Kesalahan yang sudah berupa pesan siap tampil untuk fitur PDF.
class PdfBerkasException implements Exception {
  PdfBerkasException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Pemuat dan penyimpan PDF yang dipakai bersama oleh dashboard, katalog,
/// halaman pengajuan, dan penampil PDF di dalam aplikasi.
class PdfService {
  PdfService._();

  /// Mengunduh berkas PDF sekali dengan progres 0.0 sampai 1.0.
  ///
  /// Saat pengguna sudah masuk, token dipakai agar backend tetap membatasi
  /// akses draft/pengajuan. Pengguna publik hanya boleh memakai URL unduhan
  /// publik untuk skripsi yang sudah disetujui.
  static Future<Uint8List> muatBerkas({
    required int skripsiId,
    String? publicUrl,
    ValueChanged<double>? onProgress,
  }) {
    return ApiService.downloadSkripsiPdf(
      id: skripsiId,
      token: AuthService.instance.token,
      publicUrl: publicUrl,
      onProgress: onProgress,
    );
  }

  /// Nama berkas yang aman dan mudah dikenali, dibuat dari judul skripsi.
  /// Nilai yang dikembalikan belum termasuk ekstensi `.pdf`.
  static String namaBerkasAman(String? judul, int skripsiId) {
    final slug = (judul ?? '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    final dasar = slug.isEmpty ? 'skripsi-$skripsiId' : slug;
    if (dasar.length <= 80) return dasar;

    return dasar
        .substring(0, 76)
        .replaceAll(RegExp(r'-+$'), '');
  }

  /// Menyimpan PDF ke folder Downloads.
  ///
  /// Android 10+ memakai MediaStore tanpa izin tambahan. Android 9 ke bawah
  /// memakai penyimpanan bersama sehingga izin WRITE_EXTERNAL_STORAGE diminta
  /// hanya ketika plugin melaporkan izin tersebut belum diberikan.
  static Future<void> simpanKeDownloads({
    required String namaBerkas,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) {
      throw PdfBerkasException(
        'Berkas PDF kosong sehingga tidak dapat disimpan.',
      );
    }

    final nama = namaBerkas.replaceFirst(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    final aman = nama.trim().isEmpty ? 'skripsi' : nama.trim();

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // iOS tidak memiliki folder Downloads bersama; simpan ke dokumen
      // aplikasi agar tetap bisa dibuka lewat Files.
      final lokasi = await FileSaver.instance.saveFile(
        name: aman,
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (lokasi.trim().isEmpty) {
        throw PdfBerkasException('PDF tidak dapat disimpan ke perangkat.');
      }
      return;
    }

    Future<void> simpan() async {
      final lokasi = await FileSaver.instance.saveToDownloads(
        name: aman,
        bytes: bytes,
        fileExtension: 'pdf',
        mimeType: MimeType.pdf,
      );
      if (lokasi == null || lokasi.trim().isEmpty) {
        throw PdfBerkasException(
          'PDF tidak dapat disimpan ke folder Downloads.',
        );
      }
    }

    try {
      await simpan();
    } on PlatformException catch (error) {
      if (error.code != 'PermissionDenied') rethrow;

      final status = await Permission.storage.request();
      if (!status.isGranted) {
        throw PdfBerkasException(
          'Izin penyimpanan diperlukan untuk menyimpan PDF ke folder '
          'Downloads pada versi Android ini.',
        );
      }
      await simpan();
    } on MissingPluginException {
      throw PdfBerkasException(
        'Penyimpanan ke folder Downloads tidak tersedia di perangkat ini.',
      );
    }
  }
}
