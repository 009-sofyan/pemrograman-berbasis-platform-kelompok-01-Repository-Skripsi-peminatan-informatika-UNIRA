import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import 'dashboard_ui.dart';
import 'pdf_action_buttons.dart';

class PengajuanCard extends StatelessWidget {
  const PengajuanCard({
    super.key,
    required this.skripsi,
    this.showActions = false,
    this.busy = false,
    this.onSetujui,
    this.onTolak,
  });

  final Skripsi skripsi;
  final bool showActions;
  final bool busy;
  final VoidCallback? onSetujui;
  final VoidCallback? onTolak;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusSkripsiBadge(status: skripsi.status),
                const Spacer(),
                Text(
                  formatTanggal(skripsi.submittedAt ?? skripsi.createdAt),
                  style: const TextStyle(color: warnaMuted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              skripsi.judul,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            _barisInfo(Icons.person_outline, skripsi.namaMahasiswa),
            if (skripsi.nim != null)
              _barisInfo(Icons.badge_outlined, 'NIM ${skripsi.nim}'),
            _barisInfo(
              Icons.school_outlined,
              [
                if (skripsi.programStudi.isNotEmpty) skripsi.programStudi,
                if (skripsi.peminatan.isNotEmpty) skripsi.peminatan,
                if (skripsi.tahun > 0) skripsi.tahun.toString(),
              ].join(' • '),
            ),
            const SizedBox(height: 10),
            if ((skripsi.fileUrl ?? '').isNotEmpty)
              PdfActionButtons(
                skripsiId: skripsi.id,
                judul: skripsi.judul,
                publicUrl: ApiService.pdfUrl(skripsi),
              )
            else
              const InfoBanner(
                text: 'PDF belum diunggah.',
                icon: Icons.error_outline,
                color: Color(0xFFFBBF24),
              ),
            if (showActions) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: busy || onSetujui == null ? null : onSetujui,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2E9E6B),
                    ),
                    child: const Text('Setujui'),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: busy || onTolak == null ? null : onTolak,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF87171),
                      side: const BorderSide(color: Color(0xFF6B3340)),
                    ),
                    child: const Text('Tolak'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _barisInfo(IconData icon, String text) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: warnaMuted, size: 15),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RiwayatPengajuanCard extends StatelessWidget {
  const RiwayatPengajuanCard({super.key, required this.skripsi});

  final Skripsi skripsi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusSkripsiBadge(status: skripsi.status),
                const Spacer(),
                Text(
                  formatTanggal(skripsi.reviewedAt ?? skripsi.submittedAt),
                  style: const TextStyle(color: warnaMuted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              skripsi.judul,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              [
                skripsi.namaMahasiswa,
                if (skripsi.nim != null) 'NIM ${skripsi.nim}',
                skripsi.peminatan,
                if (skripsi.tahun > 0) skripsi.tahun.toString(),
              ].where((item) => item.trim().isNotEmpty).join(' • '),
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 12,
                height: 1.45,
              ),
            ),
            if (skripsi.reviewerName != null) ...[
              const SizedBox(height: 8),
              Text(
                'Ditinjau oleh ${skripsi.reviewerName}',
                style: const TextStyle(color: warnaAccent, fontSize: 11),
              ),
            ],
            if ((skripsi.rejectReason ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF48252F),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  skripsi.rejectReason!,
                  style: const TextStyle(
                    color: Color(0xFFFFC9C9),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
