import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../pages/pdf_viewer_page.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/pdf_service.dart';
import '../widgets/dashboard_ui.dart';

/// Membuka PDF skripsi di penampil dalam aplikasi.
Future<void> bukaPdfSkripsi(
  BuildContext context, {
  required Skripsi skripsi,
}) {
  return bukaPdfTerautentikasi(
    context,
    skripsiId: skripsi.id,
    judul: skripsi.judul,
    urlPublik: ApiService.pdfUrl(skripsi),
  );
}

/// Membuka PDF berdasarkan ID. Token sesi dipakai bila tersedia sehingga
/// backend tetap membatasi akses draft dan pengajuan sesuai role.
Future<void> bukaPdfTerautentikasi(
  BuildContext context, {
  required int skripsiId,
  String? judul,
  String? namaFile,
  String? urlPublik,
}) async {
  final judulAman = (judul ?? namaFile ?? 'Skripsi').trim();
  final token = AuthService.instance.token;
  final punyaToken = token != null && token.isNotEmpty;
  final url = (urlPublik ?? '').trim();

  if (!punyaToken && url.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Berkas PDF tidak tersedia untuk dibuka.'),
      ),
    );
    return;
  }

  final namaBerkas = PdfService.namaBerkasAman(judulAman, skripsiId);

  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PdfViewerPage(
        skripsiId: skripsiId,
        judul: judulAman,
        namaBerkas: namaBerkas,
        publicUrl: url.isEmpty ? null : url,
      ),
    ),
  );
}

/// Mengunduh PDF langsung ke folder Downloads dengan dialog progres.
Future<void> unduhPdfSkripsi(
  BuildContext context, {
  required int skripsiId,
  required String judul,
  String? urlPublik,
}) async {
  if (!_sedangMengunduh.add(skripsiId)) return;

  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final progres = ValueNotifier<double?>(null);

  showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (context) {
      return PopScope(
        canPop: false,
        child: _DialogUnduhPdf(judul: judul, progres: progres),
      );
    },
  );

  // Pastikan dialog sudah terpasang sebelum unduhan (yang bisa gagal cepat)
  // mencoba menutupnya.
  await WidgetsBinding.instance.endOfFrame;

  try {
    final bytes = await PdfService.muatBerkas(
      skripsiId: skripsiId,
      publicUrl: urlPublik,
      onProgress: (nilai) => progres.value = nilai,
    );
    final nama = PdfService.namaBerkasAman(judul, skripsiId);

    await PdfService.simpanKeDownloads(namaBerkas: nama, bytes: bytes);

    _tutupDialog(navigator);
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'PDF berhasil disimpan ke folder Downloads sebagai $nama.pdf.',
          ),
          backgroundColor: const Color(0xFF2E9E6B),
        ),
      );
    }
  } catch (error) {
    _tutupDialog(navigator);
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_pesanError(error)),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    }
  } finally {
    _sedangMengunduh.remove(skripsiId);
  }
}

final Set<int> _sedangMengunduh = <int>{};

void _tutupDialog(NavigatorState navigator) {
  if (!navigator.mounted) return;
  // Dialog unduhan bersifat non-dismissible dan selalu menjadi route teratas,
  // sehingga aman menutup lewat navigator yang sama.
  navigator.pop();
}

String _pesanError(Object error) {
  if (error is PdfBerkasException) return error.message;
  if (error is ApiException) return error.message;
  return ApiService.pesanRamah(error);
}

class _DialogUnduhPdf extends StatelessWidget {
  const _DialogUnduhPdf({required this.judul, required this.progres});

  final String judul;
  final ValueNotifier<double?> progres;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: warnaCard,
      title: const Text('Mengunduh PDF'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            judul,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: warnaMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<double?>(
            valueListenable: progres,
            builder: (context, nilai, _) {
              final persen = nilai == null ? null : (nilai * 100).round();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: nilai,
                    minHeight: 6,
                    backgroundColor: warnaBorder,
                    color: warnaAccent,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    persen == null
                        ? 'Menghubungi server...'
                        : 'Mengunduh $persen%',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          const Text(
            'PDF akan disimpan ke folder Downloads.',
            style: TextStyle(color: warnaMuted, fontSize: 11, height: 1.4),
          ),
        ],
      ),
    );
  }
}
