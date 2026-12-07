import 'package:flutter/material.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pdf_action_buttons.dart';
import 'pengajuan_form_page.dart';

/// Halaman status pengajuan skripsi milik mahasiswa yang sedang login.
class SkripsiSayaPage extends StatefulWidget {
  const SkripsiSayaPage({super.key});

  @override
  State<SkripsiSayaPage> createState() => _SkripsiSayaPageState();
}

class _SkripsiSayaPageState extends State<SkripsiSayaPage> {
  bool isLoading = true;
  bool mengajukan = false;
  String? errorMessage;
  Skripsi? skripsi;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    final auth = AuthService.instance;

    if (!auth.isLoggedIn) {
      setState(() {
        isLoading = false;
        errorMessage = 'Sesi kamu sudah berakhir. Silakan masuk kembali.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final data = await ApiService.getMySkripsi(token: auth.token!);

      if (!mounted) return;

      setState(() {
        skripsi = data;
        isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      await auth.logout();

      if (!mounted) return;

      setState(() {
        errorMessage = e.message;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e is ApiException ? e.message : ApiService.pesanRamah(e);
        isLoading = false;
      });
    }
  }

  Future<void> bukaForm({Skripsi? data}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PengajuanFormPage(skripsi: data ?? skripsi),
      ),
    );
    if (mounted) await muat();
  }

  Future<void> ajukan() async {
    final token = AuthService.instance.token;
    final data = skripsi;
    if (token == null || data == null || mengajukan) return;

    final yakin = await konfirmasiAksi(
      context,
      title: 'Ajukan skripsi?',
      message: 'Pengajuan akan dikirim ke Kaprodi untuk diverifikasi.',
      confirmLabel: 'Ya, ajukan',
    );
    if (!yakin || !mounted) return;

    setState(() => mengajukan = true);
    try {
      await ApiService.submitSkripsi(id: data.id, token: token);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Skripsi berhasil diajukan untuk verifikasi.'),
          backgroundColor: Colors.green,
        ),
      );
      await muat();
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is ApiException ? e.message : ApiService.pesanRamah(e)),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    } finally {
      if (mounted) setState(() => mengajukan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Skripsi Saya'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: isLoading ? null : muat,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            if (isLoading)
              const LoadingState(label: 'Memuat pengajuan...')
            else if (errorMessage != null)
              ErrorState(message: errorMessage!, onRetry: muat)
            else if (skripsi == null)
              EmptyState(
                title: 'Belum ada pengajuan skripsi',
                message: 'Buat pengajuan, unggah PDF, lalu ajukan untuk '
                    'verifikasi Kaprodi.',
                icon: Icons.assignment_outlined,
                actionLabel: 'Buat Pengajuan',
                onAction: () => bukaForm(data: null),
              )
            else
              _kartuPengajuan(skripsi!),
          ],
        ),
      ),
    );
  }

  Widget _kartuPengajuan(Skripsi s) {
    final pdfTersedia = (s.fileUrl ?? '').isNotEmpty;
    final cover = ApiService.assetUrl(s.coverUrl);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StatusSkripsiBadge(status: s.status),
            const Spacer(),
            Text(
              'Diperbarui ${formatTanggal(s.updatedAt ?? s.createdAt)}',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          s.judul,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.bold,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            s.namaMahasiswa,
            if (s.nim != null) 'NIM ${s.nim}',
          ].where((item) => item.trim().isNotEmpty).join(' • '),
          style: const TextStyle(color: warnaMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        if (cover.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              cover,
              height: 220,
              width: double.infinity,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const SizedBox(
                  height: 220,
                  child: Center(child: CircularProgressIndicator()),
                );
              },
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 16),
        ],
        AppCard(
          child: Column(
            children: [
              InfoRow(
                icon: Icons.person_outline,
                label: 'Nama Mahasiswa',
                value: s.namaMahasiswa,
              ),
              if (s.nim != null)
                InfoRow(
                  icon: Icons.badge_outlined,
                  label: 'NIM',
                  value: s.nim!,
                ),
              InfoRow(
                icon: Icons.school_outlined,
                label: 'Program Studi',
                value: s.programStudi,
              ),
              InfoRow(
                icon: Icons.category_outlined,
                label: 'Peminatan',
                value:
                    s.peminatan.isEmpty ? 'Belum memilih' : s.peminatan,
              ),
              InfoRow(
                icon: Icons.calendar_today_outlined,
                label: 'Tahun',
                value: s.tahun.toString(),
              ),
              if (s.submittedAt != null)
                InfoRow(
                  icon: Icons.send_outlined,
                  label: 'Diajukan',
                  value: formatTanggalWaktu(s.submittedAt),
                ),
              if (s.reviewerName != null)
                InfoRow(
                  icon: Icons.verified_user_outlined,
                  label: 'Diverifikasi oleh',
                  value: s.reviewerName!,
                ),
              if (s.reviewedAt != null)
                InfoRow(
                  icon: Icons.event_available_outlined,
                  label: 'Tanggal keputusan',
                  value: formatTanggalWaktu(s.reviewedAt),
                ),
              if (s.pdfFileName != null || s.pdfSize != null)
                InfoRow(
                  icon: Icons.picture_as_pdf_outlined,
                  label: 'Berkas PDF',
                  value: [
                    if (s.pdfFileName != null) s.pdfFileName!,
                    if (s.pdfSize != null) formatUkuran(s.pdfSize),
                  ].join(' • '),
                ),
            ],
          ),
        ),
        if ((s.abstrak).trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionTitle(title: 'Abstrak'),
          AppCard(
            child: Text(
              s.abstrak,
              style: const TextStyle(
                color: warnaMuted,
                height: 1.6,
                fontSize: 13,
              ),
            ),
          ),
        ],
        if ((s.rejectReason ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          AppCard(
            color: const Color(0xFF2A1A22),
            borderColor: const Color(0xFF6B3340),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Alasan penolakan',
                  style: TextStyle(
                    color: Color(0xFFFFA0A0),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.rejectReason!,
                  style: const TextStyle(
                    color: Color(0xFFFFC9C9),
                    height: 1.5,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (pdfTersedia)
          PdfActionButtons(
            skripsiId: s.id,
            judul: s.judul,
            publicUrl: ApiService.pdfUrl(s),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: () => bukaForm(),
            style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
            icon: Icon(s.status == 'draft' || s.status == 'ditolak'
                ? Icons.edit_outlined
                : Icons.visibility_outlined),
            label: Text(
              s.status == 'draft'
                  ? 'Kelola Draft'
                  : s.status == 'ditolak'
                      ? 'Perbaiki & Ajukan Revisi'
                      : 'Lihat Detail Pengajuan',
            ),
          ),
        ),
        if (s.status == 'draft' && pdfTersedia) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: mengajukan ? null : ajukan,
              icon: mengajukan
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined),
              label: Text(mengajukan ? 'Mengajukan...' : 'Ajukan Skripsi'),
            ),
          ),
        ],
        if (s.status == 'draft' && !pdfTersedia) ...[
          const SizedBox(height: 10),
          const InfoBanner(
            text: 'Unggah PDF terlebih dahulu agar pengajuan dapat dikirim '
                'ke Kaprodi.',
            icon: Icons.info_outline,
          ),
        ],
        if (s.status == 'diajukan') ...[
          const SizedBox(height: 10),
          const InfoBanner(
            text: 'Pengajuan sedang menunggu verifikasi Kaprodi.',
            icon: Icons.hourglass_top_outlined,
            color: Color(0xFF60A5FA),
          ),
        ],
        if (s.status == 'disetujui') ...[
          const SizedBox(height: 10),
          const InfoBanner(
            text: 'Skripsi sudah disetujui dan tampil di katalog publik.',
            icon: Icons.verified_outlined,
            color: Color(0xFF4ADE80),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
