import 'package:flutter/material.dart';

import '../utils/pdf_helper.dart';
import 'dashboard_ui.dart';

/// Sepasang tombol konsisten untuk membuka dan mengunduh PDF skripsi.
class PdfActionButtons extends StatelessWidget {
  const PdfActionButtons({
    super.key,
    required this.skripsiId,
    required this.judul,
    this.publicUrl,
    this.stack = false,
  });

  final int skripsiId;
  final String judul;
  final String? publicUrl;

  /// Bila `true`, tombol disusun vertikal dengan lebar penuh.
  final bool stack;

  @override
  Widget build(BuildContext context) {
    final buka = OutlinedButton.icon(
      onPressed: () => bukaPdfTerautentikasi(
        context,
        skripsiId: skripsiId,
        judul: judul,
        urlPublik: publicUrl,
      ),
      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
      label: const Text('Buka PDF'),
      style: OutlinedButton.styleFrom(
        foregroundColor: warnaAccent,
        side: const BorderSide(color: warnaBorder),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );

    final unduh = FilledButton.icon(
      onPressed: () => unduhPdfSkripsi(
        context,
        skripsiId: skripsiId,
        judul: judul,
        urlPublik: publicUrl,
      ),
      icon: const Icon(Icons.download_outlined, size: 18),
      label: const Text('Unduh PDF'),
      style: FilledButton.styleFrom(
        backgroundColor: warnaPrimary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );

    if (stack) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          buka,
          const SizedBox(height: 8),
          unduh,
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: buka),
        const SizedBox(width: 10),
        Expanded(child: unduh),
      ],
    );
  }
}
