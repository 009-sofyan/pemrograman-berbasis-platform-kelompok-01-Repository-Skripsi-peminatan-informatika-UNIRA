import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';

import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/dialog_keputusan.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pdf_action_buttons.dart';

class PengajuanFormPage extends StatefulWidget {
  const PengajuanFormPage({super.key, this.skripsi});

  /// `null` berarti membuat pengajuan baru.
  final Skripsi? skripsi;

  @override
  State<PengajuanFormPage> createState() => _PengajuanFormPageState();
}

class _PengajuanFormPageState extends State<PengajuanFormPage> {
  static const maxPdf = 10 * 1024 * 1024;
  static const maxCover = 2 * 1024 * 1024;

  final formKey = GlobalKey<FormState>();
  late final TextEditingController judulController;
  late final TextEditingController abstrakController;
  late final TextEditingController tahunController;

  int? id;
  late String status;
  String? fileUrl;
  String? coverUrl;
  String? pdfName;
  int? pdfSize;

  PlatformFile? pdfBaru;
  PlatformFile? coverBaru;

  bool menyimpan = false;
  bool mengunggahPdf = false;
  bool mengunggahCover = false;
  bool menghapusCover = false;
  bool menghapus = false;
  double progresPdf = 0;
  double progresCover = 0;

  int get tahunSekarang => DateTime.now().year;

  bool get bisaEdit =>
      id == null || status == 'draft' || status == 'ditolak';

  bool get sedangSibuk =>
      menyimpan || mengunggahPdf || mengunggahCover || menghapusCover || menghapus;

  @override
  void initState() {
    super.initState();
    final s = widget.skripsi;
    judulController = TextEditingController(text: s?.judul ?? '');
    abstrakController = TextEditingController(text: s?.abstrak ?? '');
    tahunController = TextEditingController(
      text: (s?.tahun ?? tahunSekarang).toString(),
    );
    id = s?.id;
    status = s?.status.isNotEmpty == true ? s!.status : 'baru';
    fileUrl = s?.fileUrl;
    coverUrl = s?.coverUrl;
    pdfName = s?.pdfFileName;
    pdfSize = s?.pdfSize;
  }

  @override
  void dispose() {
    judulController.dispose();
    abstrakController.dispose();
    tahunController.dispose();
    super.dispose();
  }

  String _pesan(Object e) =>
      e is ApiException ? e.message : ApiService.pesanRamah(e);

  void _snack(String pesan, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: error ? const Color(0xFFB34040) : Colors.green,
      ),
    );
  }

  Future<void> _tanganiUnauthorized(UnauthorizedException e) async {
    await AuthService.instance.logout();
    if (!mounted) return;
    _snack(e.message, error: true);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> simpan() async {
    if (!bisaEdit || sedangSibuk) return;
    if (!(formKey.currentState?.validate() ?? false)) return;

    final token = AuthService.instance.token;
    if (token == null) {
      _snack('Sesi kamu sudah berakhir. Silakan masuk kembali.', error: true);
      return;
    }

    final judul = judulController.text.trim();
    final abstrak = abstrakController.text.trim();
    final tahun = int.parse(tahunController.text.trim());

    setState(() => menyimpan = true);
    try {
      if (id == null) {
        final baru = await ApiService.createSkripsi(
          token: token,
          judul: judul,
          abstrak: abstrak,
          tahun: tahun,
        );
        if (!mounted) return;
        setState(() {
          id = baru;
          status = 'draft';
        });

        if (pdfBaru != null) await unggahPdf(diam: true);
        if (coverBaru != null) await unggahCover(diam: true);
        _snack('Draft pengajuan berhasil disimpan.');
      } else if (status == 'ditolak') {
        if (pdfBaru != null) await unggahPdf(diam: true);
        if (fileUrl == null) {
          _snack('Unggah PDF terlebih dahulu sebelum mengirim revisi.',
              error: true);
          return;
        }
        await ApiService.reviseSkripsi(
          id: id!,
          token: token,
          judul: judul,
          abstrak: abstrak,
          tahun: tahun,
        );
        if (!mounted) return;
        setState(() => status = 'diajukan');
        _snack('Revisi berhasil diajukan untuk verifikasi.');
      } else {
        await ApiService.updateSkripsi(
          id: id!,
          token: token,
          judul: judul,
          abstrak: abstrak,
          tahun: tahun,
        );
        if (pdfBaru != null) await unggahPdf(diam: true);
        if (coverBaru != null) await unggahCover(diam: true);
        _snack('Perubahan pengajuan berhasil disimpan.');
      }
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menyimpan = false);
    }
  }

  Future<void> ajukan() async {
    if (id == null || sedangSibuk) return;
    final token = AuthService.instance.token;
    if (token == null) {
      _snack('Sesi kamu sudah berakhir. Silakan masuk kembali.', error: true);
      return;
    }

    if (pdfBaru != null) await unggahPdf(diam: true);
    if (!mounted) return;
    if (fileUrl == null) {
      _snack('Unggah PDF terlebih dahulu sebelum mengajukan skripsi.',
          error: true);
      return;
    }

    final yakin = await konfirmasiAksi(
      context,
      title: 'Ajukan skripsi?',
      message: 'Pengajuan akan dikirim ke Kaprodi untuk diverifikasi. '
          'Pastikan judul, abstrak, dan PDF sudah benar.',
      confirmLabel: 'Ya, ajukan',
    );
    if (!yakin || !mounted) return;

    setState(() => menyimpan = true);
    try {
      await ApiService.submitSkripsi(id: id!, token: token);
      if (!mounted) return;
      setState(() => status = 'diajukan');
      _snack('Skripsi berhasil diajukan untuk verifikasi.');
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menyimpan = false);
    }
  }

  Future<void> hapus() async {
    if (id == null || sedangSibuk) return;
    final token = AuthService.instance.token;
    if (token == null) return;

    final yakin = await konfirmasiAksi(
      context,
      title: 'Hapus pengajuan?',
      message: 'Draft beserta berkas yang sudah diunggah akan dihapus permanen.',
      confirmLabel: 'Ya, hapus',
      danger: true,
    );
    if (!yakin || !mounted) return;

    setState(() => menghapus = true);
    try {
      await ApiService.deleteSkripsi(id: id!, token: token);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menghapus = false);
    }
  }

  Future<void> pilihPdf() async {
    if (!bisaEdit || sedangSibuk) return;

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (file == null) return;

    if (file.path == null) {
      _snack('Berkas tidak dapat diakses dari perangkat.', error: true);
      return;
    }
    if (!file.name.toLowerCase().endsWith('.pdf')) {
      _snack('Berkas harus berformat PDF.', error: true);
      return;
    }

    final ukuran = await file.length();
    if (ukuran == null) {
      _snack('Ukuran berkas tidak dapat dibaca.', error: true);
      return;
    }
    if (ukuran <= 0) {
      _snack('Berkas kosong tidak dapat diunggah.', error: true);
      return;
    }
    if (ukuran > maxPdf) {
      _snack('Ukuran PDF maksimal 10 MB.', error: true);
      return;
    }

    if (!mounted) return;
    setState(() {
      pdfBaru = file;
      pdfName = file.name;
      pdfSize = ukuran;
    });
  }

  Future<bool> unggahPdf({bool diam = false}) async {
    final file = pdfBaru;
    final token = AuthService.instance.token;
    if (file == null || file.path == null) {
      if (!diam) _snack('Pilih berkas PDF terlebih dahulu.', error: true);
      return false;
    }
    if (id == null) {
      if (!diam) {
        _snack('Simpan draft terlebih dahulu sebelum mengunggah PDF.',
            error: true);
      }
      return false;
    }
    if (token == null) {
      if (!diam) _snack('Sesi kamu sudah berakhir.', error: true);
      return false;
    }

    setState(() {
      mengunggahPdf = true;
      progresPdf = 0;
    });

    try {
      final url = await ApiService.uploadSkripsiPdf(
        id: id!,
        token: token,
        filePath: file.path!,
        fileName: file.name,
        onProgress: (value) {
          if (mounted) setState(() => progresPdf = value);
        },
      );
      if (!mounted) return true;
      setState(() {
        fileUrl = url ?? '/api/skripsi/$id/download';
        pdfName = file.name;
        pdfBaru = null;
        progresPdf = 1;
      });
      if (!diam) _snack('PDF berhasil diunggah.');
      return true;
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
      return false;
    } catch (e) {
      _snack(_pesan(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => mengunggahPdf = false);
    }
  }

  Future<void> pilihCover() async {
    if (!bisaEdit || sedangSibuk) return;

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return;

    if (file.path == null) {
      _snack('Berkas tidak dapat diakses dari perangkat.', error: true);
      return;
    }
    if (_mediaType(file.name) == null) {
      _snack('Sampul harus berupa JPG, PNG, atau WEBP.', error: true);
      return;
    }

    final ukuran = await file.length();
    if (ukuran == null) {
      _snack('Ukuran berkas tidak dapat dibaca.', error: true);
      return;
    }
    if (ukuran <= 0) {
      _snack('Berkas kosong tidak dapat diunggah.', error: true);
      return;
    }
    if (ukuran > maxCover) {
      _snack('Ukuran sampul maksimal 2 MB.', error: true);
      return;
    }

    if (!mounted) return;
    setState(() => coverBaru = file);
  }

  MediaType? _mediaType(String name) {
    final ext = name.toLowerCase().split('.').last;
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return MediaType('image', 'jpeg');
      case 'png':
        return MediaType('image', 'png');
      case 'webp':
        return MediaType('image', 'webp');
      default:
        return null;
    }
  }

  Future<bool> unggahCover({bool diam = false}) async {
    final file = coverBaru;
    final token = AuthService.instance.token;
    final tipe = file == null ? null : _mediaType(file.name);
    if (file == null || file.path == null || tipe == null) {
      if (!diam) _snack('Pilih berkas sampul terlebih dahulu.', error: true);
      return false;
    }
    if (id == null) {
      if (!diam) {
        _snack('Simpan draft terlebih dahulu sebelum mengunggah sampul.',
            error: true);
      }
      return false;
    }
    if (token == null) {
      if (!diam) _snack('Sesi kamu sudah berakhir.', error: true);
      return false;
    }

    setState(() {
      mengunggahCover = true;
      progresCover = 0;
    });

    try {
      final url = await ApiService.uploadSkripsiCover(
        id: id!,
        token: token,
        filePath: file.path!,
        fileName: file.name,
        contentType: tipe,
        onProgress: (value) {
          if (mounted) setState(() => progresCover = value);
        },
      );
      if (!mounted) return true;
      setState(() {
        coverUrl = url;
        coverBaru = null;
        progresCover = 1;
      });
      if (!diam) _snack('Sampul berhasil diunggah.');
      return true;
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
      return false;
    } catch (e) {
      _snack(_pesan(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => mengunggahCover = false);
    }
  }

  Future<void> hapusCover() async {
    if (id == null || sedangSibuk) return;
    final token = AuthService.instance.token;
    if (token == null) return;

    final yakin = await konfirmasiAksi(
      context,
      title: 'Hapus sampul?',
      message: 'Sampul skripsi akan dihapus dari pengajuan.',
      confirmLabel: 'Ya, hapus',
      danger: true,
    );
    if (!yakin || !mounted) return;

    setState(() => menghapusCover = true);
    try {
      await ApiService.removeSkripsiCover(id: id!, token: token);
      if (!mounted) return;
      setState(() {
        coverUrl = null;
        coverBaru = null;
      });
      _snack('Sampul berhasil dihapus.');
    } on UnauthorizedException catch (e) {
      await _tanganiUnauthorized(e);
    } catch (e) {
      _snack(_pesan(e), error: true);
    } finally {
      if (mounted) setState(() => menghapusCover = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: Text(_judulHalaman()),
      ),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (status == 'ditolak')
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: InfoBanner(
                  text: 'Pengajuan ini ditolak. Perbaiki data dan unggah PDF '
                      'terbaru, lalu kirim revisi untuk ditinjau ulang.',
                  icon: Icons.edit_note_outlined,
                  color: Color(0xFFF87171),
                ),
              ),
            if (status == 'diajukan')
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: InfoBanner(
                  text: 'Pengajuan sedang menunggu verifikasi Kaprodi. '
                      'Data tidak dapat diubah sampai ada keputusan.',
                  icon: Icons.hourglass_top_outlined,
                  color: Color(0xFF60A5FA),
                ),
              ),
            if (status == 'disetujui')
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: InfoBanner(
                  text: 'Skripsi sudah disetujui dan tampil di katalog publik.',
                  icon: Icons.verified_outlined,
                  color: Color(0xFF4ADE80),
                ),
              ),
            TextFormField(
              controller: judulController,
              enabled: bisaEdit && !sedangSibuk,
              maxLength: 255,
              maxLines: 3,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Judul skripsi',
                hintText: 'Minimal 5 karakter',
                alignLabelWithHint: true,
                filled: true,
                fillColor: const Color(0xFF171A30),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              validator: (value) {
                final teks = value?.trim() ?? '';
                if (teks.length < 5) return 'Judul minimal 5 karakter.';
                if (teks.length > 255) return 'Judul maksimal 255 karakter.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: abstrakController,
              enabled: bisaEdit && !sedangSibuk,
              maxLength: 3000,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: 'Abstrak (opsional)',
                hintText: 'Ringkasan singkat penelitian',
                alignLabelWithHint: true,
                filled: true,
                fillColor: const Color(0xFF171A30),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              validator: (value) {
                if ((value ?? '').trim().length > 3000) {
                  return 'Abstrak maksimal 3000 karakter.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: tahunController,
              enabled: bisaEdit && !sedangSibuk,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Tahun skripsi',
                helperText: 'Antara 1900 dan $tahunSekarang',
                filled: true,
                fillColor: const Color(0xFF171A30),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              validator: (value) {
                final tahun = int.tryParse(value?.trim() ?? '');
                if (tahun == null) return 'Tahun wajib berupa angka.';
                if (tahun < 1900 || tahun > tahunSekarang) {
                  return 'Tahun harus antara 1900 dan $tahunSekarang.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            _kartuPdf(),
            const SizedBox(height: 16),
            _kartuCover(),
            const SizedBox(height: 24),
            if (bisaEdit) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: sedangSibuk ? null : simpan,
                  style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
                  icon: menyimpan
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(id == null
                          ? Icons.save_outlined
                          : status == 'ditolak'
                              ? Icons.send_outlined
                              : Icons.save_as_outlined),
                  label: Text(
                    menyimpan
                        ? 'Menyimpan...'
                        : id == null
                            ? 'Simpan Draft'
                            : status == 'ditolak'
                                ? 'Kirim Revisi'
                                : 'Simpan Perubahan',
                  ),
                ),
              ),
              if (id != null && status == 'draft') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: sedangSibuk ? null : ajukan,
                    icon: const Icon(Icons.send_outlined),
                    label: const Text('Ajukan Skripsi'),
                  ),
                ),
              ],
              if (id != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: sedangSibuk ? null : hapus,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFF87171),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(menghapus ? 'Menghapus...' : 'Hapus Pengajuan'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _judulHalaman() {
    if (id == null) return 'Buat Pengajuan';
    if (status == 'ditolak') return 'Perbaiki Pengajuan';
    if (status == 'draft') return 'Kelola Draft';
    return 'Detail Pengajuan';
  }

  Widget _kartuPdf() {
    final punyaFile = fileUrl != null;
    final persen = (progresPdf * 100).round();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: warnaAccent),
              SizedBox(width: 10),
              Text(
                'Berkas PDF Skripsi',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            punyaFile
                ? 'PDF sudah tersimpan di server.'
                : pdfBaru != null
                    ? 'PDF dipilih dan siap diunggah.'
                    : 'PDF wajib diunggah sebelum pengajuan dikirim.',
            style: const TextStyle(color: warnaMuted, fontSize: 12, height: 1.5),
          ),
          if (pdfName != null) ...[
            const SizedBox(height: 8),
            Text(
              '$pdfName${pdfSize != null ? ' • ${formatUkuran(pdfSize)}' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
          if (mengunggahPdf) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progresPdf),
            const SizedBox(height: 4),
            Text(
              'Mengunggah $persen%',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ],
          if (bisaEdit) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: sedangSibuk ? null : pilihPdf,
                    icon: const Icon(Icons.attach_file, size: 18),
                    label: Text(punyaFile || pdfBaru != null
                        ? 'Ganti PDF'
                        : 'Pilih PDF'),
                  ),
                ),
                if (pdfBaru != null && id != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: sedangSibuk ? null : () => unggahPdf(),
                      style: FilledButton.styleFrom(
                        backgroundColor: warnaPrimary,
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: const Text('Unggah'),
                    ),
                  ),
                ],
              ],
            ),
            if (pdfBaru != null && id == null) ...[
              const SizedBox(height: 10),
              const InfoBanner(
                text: 'PDF akan diunggah otomatis setelah draft disimpan.',
                icon: Icons.info_outline,
              ),
            ],
          ],
          if (punyaFile && id != null) ...[
            const SizedBox(height: 12),
            PdfActionButtons(
              skripsiId: id!,
              judul: judulController.text.trim().isEmpty
                  ? 'Skripsi'
                  : judulController.text.trim(),
              publicUrl: fileUrl,
            ),
          ],
        ],
      ),
    );
  }

  Widget _kartuCover() {
    final persen = (progresCover * 100).round();
    final fileLokal = coverBaru?.path;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.image_outlined, color: warnaSa),
              SizedBox(width: 10),
              Text(
                'Sampul Skripsi',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Opsional. JPG, PNG, atau WEBP maksimal 2 MB.',
            style: TextStyle(color: warnaMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _previewCover(fileLokal),
          ),
          if (mengunggahCover) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(value: progresCover),
            const SizedBox(height: 4),
            Text(
              'Mengunggah $persen%',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ],
          if (bisaEdit) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: sedangSibuk ? null : pilihCover,
                    icon: const Icon(Icons.attach_file, size: 18),
                    label: Text(coverUrl != null || coverBaru != null
                        ? 'Ganti Sampul'
                        : 'Pilih Sampul'),
                  ),
                ),
                if (coverBaru != null && id != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: sedangSibuk ? null : () => unggahCover(),
                      style: FilledButton.styleFrom(
                        backgroundColor: warnaPrimary,
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: const Text('Unggah'),
                    ),
                  ),
                ],
              ],
            ),
            if (coverUrl != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: sedangSibuk ? null : hapusCover,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFF87171),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: Text(
                    menghapusCover ? 'Menghapus...' : 'Hapus sampul',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _previewCover(String? fileLokal) {
    if (fileLokal != null) {
      return Image.file(
        File(fileLokal),
        height: 200,
        width: double.infinity,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _placeholderCover(),
      );
    }

    final jaringan = ApiService.assetUrl(coverUrl);
    if (jaringan.isNotEmpty) {
      return Image.network(
        jaringan,
        height: 200,
        width: double.infinity,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          );
        },
        errorBuilder: (_, _, _) => _placeholderCover(),
      );
    }

    return _placeholderCover();
  }

  Widget _placeholderCover() {
    return Container(
      height: 200,
      width: double.infinity,
      color: const Color(0xFF20233D),
      child: const Icon(
        Icons.image_outlined,
        size: 54,
        color: warnaMuted,
      ),
    );
  }
}
