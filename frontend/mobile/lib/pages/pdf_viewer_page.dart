import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../services/api_service.dart';
import '../services/pdf_service.dart';
import '../widgets/dashboard_ui.dart';

/// Penampil PDF di dalam aplikasi, lengkap dengan navigasi halaman, zoom,
/// dan unduhan ke folder Downloads.
class PdfViewerPage extends StatefulWidget {
  const PdfViewerPage({
    super.key,
    required this.skripsiId,
    required this.judul,
    required this.namaBerkas,
    this.publicUrl,
  });

  final int skripsiId;
  final String judul;

  /// Nama berkas tanpa ekstensi `.pdf`.
  final String namaBerkas;
  final String? publicUrl;

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  final PdfViewerController _controller = PdfViewerController();
  final ValueNotifier<int> _halaman = ValueNotifier<int>(1);
  final ValueNotifier<int> _totalHalaman = ValueNotifier<int>(0);

  Uint8List? _bytes;
  Object? _error;
  double? _progresMuat;
  Future<Uint8List>? _permintaanMuat;

  bool _mengunduh = false;
  bool _sudahDisimpan = false;
  double? _progresUnduh;

  @override
  void initState() {
    super.initState();
    _mulaiMuat();
  }

  @override
  void dispose() {
    _halaman.dispose();
    _totalHalaman.dispose();
    super.dispose();
  }

  Future<void> _mulaiMuat() async {
    try {
      await _muatBerkas();
    } catch (_) {
      // Pesan kegagalan sudah disimpan di state dan ditampilkan di layar.
    }
  }

  Future<Uint8List> _muatBerkas() async {
    final sedangBerjalan = _permintaanMuat;
    if (sedangBerjalan != null) return sedangBerjalan;

    final permintaan = _lakukanMuat();
    _permintaanMuat = permintaan;

    try {
      return await permintaan;
    } catch (_) {
      if (identical(_permintaanMuat, permintaan)) {
        _permintaanMuat = null;
      }
      rethrow;
    }
  }

  Future<Uint8List> _lakukanMuat() async {
    try {
      final bytes = await PdfService.muatBerkas(
        skripsiId: widget.skripsiId,
        publicUrl: widget.publicUrl,
        onProgress: (nilai) {
          if (!mounted) return;
          setState(() {
            _progresMuat = nilai;
            if (_mengunduh) _progresUnduh = nilai;
          });
        },
      );

      if (mounted) {
        setState(() {
          _bytes = bytes;
          _error = null;
          _progresMuat = 1;
        });
      }
      return bytes;
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
        });
      }
      rethrow;
    }
  }

  void _cobaLagi() {
    setState(() {
      _bytes = null;
      _error = null;
      _progresMuat = null;
    });
    _mulaiMuat();
  }

  Future<void> _unduh() async {
    if (_mengunduh || _sudahDisimpan) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _mengunduh = true;
      _progresUnduh = null;
    });

    try {
      final bytes = _bytes ?? await _muatBerkas();

      if (!mounted) return;

      setState(() => _progresUnduh = 1);
      await PdfService.simpanKeDownloads(
        namaBerkas: widget.namaBerkas,
        bytes: bytes,
      );

      if (!mounted) return;

      setState(() {
        _mengunduh = false;
        _sudahDisimpan = true;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'PDF berhasil disimpan ke folder Downloads '
            'sebagai ${widget.namaBerkas}.pdf.',
          ),
          backgroundColor: const Color(0xFF2E9E6B),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      setState(() => _mengunduh = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(_pesanError(error)),
          backgroundColor: const Color(0xFFB34040),
        ),
      );
    }
  }

  String _pesanError(Object error) {
    if (error is PdfBerkasException) return error.message;
    if (error is ApiException) return error.message;
    return ApiService.pesanRamah(error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Kembali ke halaman sebelumnya',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PDF Skripsi',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.namaBerkas}.pdf',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _sudahDisimpan ? 'PDF sudah diunduh' : 'Unduh PDF',
            onPressed: _mengunduh || _sudahDisimpan ? null : _unduh,
            icon: _mengunduh
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _sudahDisimpan
                        ? Icons.download_done
                        : Icons.download_outlined,
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_mengunduh)
            LinearProgressIndicator(
              value: _progresUnduh,
              minHeight: 3,
              backgroundColor: warnaBorder,
              color: warnaAccent,
            ),
          Expanded(child: _bangunIsi()),
        ],
      ),
    );
  }

  Widget _bangunIsi() {
    final bytes = _bytes;

    if (bytes == null && _error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ErrorState(
            message: _pesanError(_error!),
            onRetry: _cobaLagi,
          ),
        ),
      );
    }

    if (bytes == null) {
      final persen = _progresMuat == null
          ? null
          : (_progresMuat! * 100).round();

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 18),
              const Text(
                'Memuat PDF...',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 220,
                child: LinearProgressIndicator(
                  value: _progresMuat,
                  minHeight: 5,
                  backgroundColor: warnaBorder,
                  color: warnaAccent,
                ),
              ),
              if (persen != null) ...[
                const SizedBox(height: 8),
                Text(
                  '$persen%',
                  style: const TextStyle(color: warnaMuted, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: PdfViewer.data(
            bytes,
            sourceName: '${widget.namaBerkas}.pdf',
            controller: _controller,
            params: PdfViewerParams(
              backgroundColor: warnaBg,
              margin: 12,
              onViewerReady: (document, controller) {
                _totalHalaman.value = document.pages.length;
                _halaman.value = controller.pageNumber ?? 1;
              },
              onPageChanged: (halaman) {
                if (halaman != null) _halaman.value = halaman;
              },
              loadingBannerBuilder: (context, bytesDownloaded, totalBytes) {
                return const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Menyiapkan tampilan PDF...',
                        style: TextStyle(color: warnaMuted),
                      ),
                    ],
                  ),
                );
              },
              errorBannerBuilder: (
                context,
                error,
                stackTrace,
                documentRef,
              ) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Color(0xFFF87171),
                          size: 42,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Berkas PDF tidak dapat ditampilkan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Periksa berkasnya atau unduh lalu buka dengan '
                          'aplikasi PDF lain.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: warnaMuted, height: 1.5),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _cobaLagi,
                          child: const Text('Muat ulang'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: warnaCard.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: warnaBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _tombolKontrol(
                      icon: Icons.remove,
                      tooltip: 'Perkecil',
                      onPressed: () {
                        if (_controller.isReady) _controller.zoomDown();
                      },
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: _halaman,
                      builder: (context, halaman, _) {
                        return ValueListenableBuilder<int>(
                          valueListenable: _totalHalaman,
                          builder: (context, total, _) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                total > 0
                                    ? 'Halaman $halaman / $total'
                                    : 'Halaman $halaman',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    _tombolKontrol(
                      icon: Icons.add,
                      tooltip: 'Perbesar',
                      onPressed: () {
                        if (_controller.isReady) _controller.zoomUp();
                      },
                    ),
                    const SizedBox(width: 2),
                    _tombolKontrol(
                      icon: Icons.fit_screen_outlined,
                      tooltip: 'Sesuaikan halaman',
                      onPressed: () async {
                        if (!_controller.isReady) return;
                        final matrix = _controller.calcMatrixForFit(
                          pageNumber: _controller.pageNumber ?? 1,
                        );
                        if (matrix != null) {
                          await _controller.goTo(matrix);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tombolKontrol({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      icon: Icon(icon, color: warnaAccent, size: 19),
    );
  }
}
