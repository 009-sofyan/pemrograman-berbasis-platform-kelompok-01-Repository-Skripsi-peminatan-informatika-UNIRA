import 'package:flutter/material.dart';

import '../models/mahasiswa.dart';
import '../models/skripsi.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/format.dart';
import '../widgets/dashboard_ui.dart';
import '../widgets/pdf_action_buttons.dart';
import 'detail_page.dart';

class MahasiswaListPage extends StatefulWidget {
  const MahasiswaListPage({super.key});

  @override
  State<MahasiswaListPage> createState() => _MahasiswaListPageState();
}

class _MahasiswaListPageState extends State<MahasiswaListPage>
    with SingleTickerProviderStateMixin {
  static const _statusDokumen = ['draft', 'diajukan', 'disetujui', 'ditolak'];

  late final TabController _tabController;
  final cariControllerMahasiswa = TextEditingController();
  final cariControllerDokumen = TextEditingController();

  List<MahasiswaData> semua = [];
  List<Skripsi> dokumen = [];
  bool isLoading = true;
  bool memuatDokumen = true;
  String? errorMessage;
  String? errorDokumen;
  String pencarian = '';
  String filter = 'semua';
  String angkatanFilter = 'semua';
  String pencarianDokumen = '';
  String statusDokumen = '';
  String angkatanFilterDokumen = 'semua';
  int? busyId;
  static const pageSize = 10;
  int halamanMahasiswa = 1;
  int halamanDokumen = 1;
  String? simatMode;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    muat();
  }

  @override
  void dispose() {
    _tabController.dispose();
    cariControllerMahasiswa.dispose();
    cariControllerDokumen.dispose();
    super.dispose();
  }

  void _snack(String pesan, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: error ? const Color(0xFFB34040) : Colors.green,
      ),
    );
  }

  Future<void> muat() async {
    await Future.wait([muatMahasiswa(), muatDokumen(), muatSimatMode()]);
  }

  Future<void> muatSimatMode() async {
    try {
      final config = await ApiService.getSimatConfig();
      if (!mounted) return;
      final mode = config['mode']?.toString();
      if (mode != null && mode.isNotEmpty) {
        setState(() {
          simatMode = mode;
        });
      }
    } catch (_) {
      // Mode SIMAT hanya petunjuk label; kegagalan konfigurasi tidak boleh
      // menggagalkan pemuatan data mahasiswa.
    }
  }

  Future<void> muatMahasiswa() async {
    final token = AuthService.instance.token;
    if (token == null) {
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
      final hasil = await ApiService.getMahasiswaList(token: token);
      if (!mounted) return;
      setState(() {
        semua = hasil;
        isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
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

  Future<void> muatDokumen() async {
    final token = AuthService.instance.token;
    if (token == null) {
      setState(() {
        memuatDokumen = false;
        errorDokumen = 'Sesi kamu sudah berakhir. Silakan masuk kembali.';
      });
      return;
    }

    setState(() {
      memuatDokumen = true;
      errorDokumen = null;
    });

    try {
      final hasil = await ApiService.getSkripsiList(token: token);
      if (!mounted) return;
      setState(() {
        dokumen = hasil;
        memuatDokumen = false;
      });
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      setState(() {
        errorDokumen = e.message;
        memuatDokumen = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorDokumen = e is ApiException ? e.message : ApiService.pesanRamah(e);
        memuatDokumen = false;
      });
    }
  }

  List<String> get daftarAngkatan {
    final nilai = <String>{
      ...semua.map((item) => item.angkatan),
      ...dokumen.map((item) => _angkatanDariNim(item.nim)),
    };
    return nilai.where((a) => a.isNotEmpty && a != '-').toList()
      ..sort((a, b) => b.compareTo(a));
  }

  String _angkatanDariNim(String? nim) {
    final value = (nim ?? '').trim();
    final penuh = RegExp(r'^(20\d{2})').firstMatch(value);
    if (penuh != null) return penuh.group(1)!;
    final pendek = RegExp(r'^(\d{2})').firstMatch(value);
    if (pendek != null) return '20${pendek.group(1)!}';
    return '';
  }

  int get _totalBi =>
      semua.where((item) => item.peminatan == 'Business Intelligence').length;
  int get _totalSa =>
      semua.where((item) => item.peminatan == 'Smart Agriculture').length;
  int get _totalKosong =>
      semua.where((item) => item.peminatan == null).length;
  int get _totalLain => semua.length - _totalBi - _totalSa - _totalKosong;

  int _jumlahStatus(String status) =>
      dokumen.where((item) => item.status == status).length;

  String _persen(int nilai, int total) => total <= 0
      ? 'Belum ada pemetaan'
      : '${((nilai / total) * 100).round()}% dari mahasiswa';

  int _halamanAktif(int halaman, int total) {
    final jumlah = (total / pageSize).ceil();
    if (jumlah < 1) return 1;
    return halaman.clamp(1, jumlah);
  }

  List<T> _potong<T>(List<T> items, int halaman) {
    final mulai = (halaman - 1) * pageSize;
    if (mulai >= items.length) return const [];
    final akhir = mulai + pageSize < items.length
        ? mulai + pageSize
        : items.length;
    return items.sublist(mulai, akhir);
  }

  Widget _pager({
    required int total,
    required int halaman,
    required String label,
    required ValueChanged<int> onChanged,
  }) {
    final jumlahHalaman = (total / pageSize).ceil();
    if (jumlahHalaman <= 1) return const SizedBox.shrink();
    final aktif = halaman.clamp(1, jumlahHalaman);
    final akhir = aktif * pageSize < total ? aktif * pageSize : total;

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${(aktif - 1) * pageSize + 1}-$akhir dari $total $label',
              style: const TextStyle(color: warnaMuted, fontSize: 11),
            ),
          ),
          IconButton(
            tooltip: 'Halaman sebelumnya',
            onPressed: aktif > 1 ? () => onChanged(aktif - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            '$aktif / $jumlahHalaman',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          IconButton(
            tooltip: 'Halaman berikutnya',
            onPressed:
                aktif < jumlahHalaman ? () => onChanged(aktif + 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  List<Skripsi> get daftarDokumen {
    final kata = pencarianDokumen.trim().toLowerCase();
    return dokumen.where((item) {
      if (angkatanFilterDokumen != 'semua' &&
          _angkatanDariNim(item.nim) != angkatanFilterDokumen) {
        return false;
      }
      if (statusDokumen.isNotEmpty && item.status != statusDokumen) {
        return false;
      }
      if (kata.isEmpty) return true;
      return item.judul.toLowerCase().contains(kata) ||
          (item.nim ?? '').toLowerCase().contains(kata) ||
          item.namaMahasiswa.toLowerCase().contains(kata);
    }).toList();
  }

  List<MahasiswaData> get daftar {
    final kata = pencarian.trim().toLowerCase();
    return semua.where((item) {
      if (angkatanFilter != 'semua' && item.angkatan != angkatanFilter) {
        return false;
      }
      if (filter == 'bi' && item.peminatan != 'Business Intelligence') {
        return false;
      }
      if (filter == 'sa' && item.peminatan != 'Smart Agriculture') {
        return false;
      }
      if (filter == 'belum' && item.peminatan != null) return false;
      if (filter == 'lainnya' &&
          (item.peminatan == null ||
              item.peminatan == 'Business Intelligence' ||
              item.peminatan == 'Smart Agriculture')) {
        return false;
      }
      if (kata.isEmpty) return true;
      return item.nama.toLowerCase().contains(kata) ||
          item.nim.toLowerCase().contains(kata) ||
          item.email.toLowerCase().contains(kata) ||
          item.programStudi.toLowerCase().contains(kata) ||
          item.localNama.toLowerCase().contains(kata) ||
          item.localNim.toLowerCase().contains(kata) ||
          item.localEmail.toLowerCase().contains(kata) ||
          item.localProgramStudi.toLowerCase().contains(kata);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: warnaBg,
      appBar: AppBar(
        backgroundColor: warnaCard,
        foregroundColor: Colors.white,
        title: const Text('Data Mahasiswa'),
        actions: [
          IconButton(
            tooltip: 'Tambah mahasiswa',
            onPressed: (isLoading && memuatDokumen) ? null : () => _bukaForm(),
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: (isLoading && memuatDokumen) ? null : muat,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: warnaAccent,
          labelColor: Colors.white,
          unselectedLabelColor: warnaMuted,
          tabs: [
            Tab(text: 'Data (${semua.length})'),
            Tab(text: 'Dokumen (${dokumen.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _tabMahasiswa(),
          _tabDokumen(),
        ],
      ),
    );
  }

  Widget _tabMahasiswa() {
    final hasil = daftar;
    final aktif = _halamanAktif(halamanMahasiswa, hasil.length);
    final tampil = _potong(hasil, aktif);

    return RefreshIndicator(
      onRefresh: muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          if (isLoading)
            const LoadingState(label: 'Memuat data mahasiswa...')
          else if (errorMessage != null)
            ErrorState(message: errorMessage!, onRetry: muatMahasiswa)
          else ...[
            StatGrid(
              children: [
                StatTile(
                  label: 'Total mahasiswa',
                  value: '${semua.length}',
                  icon: Icons.groups_outlined,
                  accent: warnaAccent,
                  caption: 'Terdaftar di sistem',
                ),
                StatTile(
                  label: 'Business Intelligence',
                  value: '$_totalBi',
                  icon: Icons.psychology_outlined,
                  accent: warnaAccent,
                  caption: _persen(_totalBi, semua.length),
                ),
                StatTile(
                  label: 'Smart Agriculture',
                  value: '$_totalSa',
                  icon: Icons.agriculture_outlined,
                  accent: warnaSa,
                  caption: _persen(_totalSa, semua.length),
                ),
                StatTile(
                  label: 'Belum memilih',
                  value: '${_totalKosong + _totalLain}',
                  icon: Icons.person_off_outlined,
                  accent: const Color(0xFFFBBF24),
                  caption: '$_totalLain peminatan lain',
                ),
              ],
            ),
            const SizedBox(height: 20),
            _kotakCari(
              hint: 'Cari nama, NIM, email, atau prodi...',
              controller: cariControllerMahasiswa,
              onChanged: (value) => setState(() {
                pencarian = value;
                halamanMahasiswa = 1;
              }),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip('Semua', 'semua', count: semua.length),
                _chip('BI', 'bi', count: _totalBi),
                _chip('SA', 'sa', count: _totalSa),
                _chip('Belum memilih', 'belum', count: _totalKosong),
                _chip('Lainnya', 'lainnya', count: _totalLain),
              ],
            ),
            const SizedBox(height: 12),
            _dropdownAngkatan(
              key: ValueKey('angkatan-mahasiswa-$angkatanFilter'),
              value: angkatanFilter,
              onChanged: (value) => setState(() {
                angkatanFilter = value;
                halamanMahasiswa = 1;
              }),
            ),
            const SizedBox(height: 16),
            Text(
              '${hasil.length} mahasiswa ditampilkan',
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (hasil.isEmpty)
              const EmptyState(
                title: 'Mahasiswa tidak ditemukan',
                message: 'Coba ubah kata kunci atau filter peminatan.',
                icon: Icons.search_off_outlined,
              )
            else
              ...tampil.map(_kartuMahasiswa),
            _pager(
              total: hasil.length,
              halaman: aktif,
              label: 'mahasiswa',
              onChanged: (nilai) => setState(() => halamanMahasiswa = nilai),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tabDokumen() {
    final hasil = daftarDokumen;
    final aktif = _halamanAktif(halamanDokumen, hasil.length);
    final tampil = _potong(hasil, aktif);

    return RefreshIndicator(
      onRefresh: muat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          if (memuatDokumen)
            const LoadingState(label: 'Memuat dokumen repository...')
          else if (errorDokumen != null)
            ErrorState(message: errorDokumen!, onRetry: muatDokumen)
          else ...[
            StatGrid(
              children: [
                StatTile(
                  label: 'Total dokumen',
                  value: '${dokumen.length}',
                  icon: Icons.library_books_outlined,
                  accent: warnaAccent,
                  caption: 'Seluruh repository',
                ),
                StatTile(
                  label: 'Menunggu',
                  value: '${_jumlahStatus('diajukan')}',
                  icon: Icons.pending_actions_outlined,
                  accent: const Color(0xFFFBBF24),
                  caption: 'Diajukan mahasiswa',
                ),
                StatTile(
                  label: 'Disetujui',
                  value: '${_jumlahStatus('disetujui')}',
                  icon: Icons.verified_outlined,
                  accent: const Color(0xFF4ADE80),
                  caption: 'Lolos verifikasi',
                ),
                StatTile(
                  label: 'Ditolak',
                  value: '${_jumlahStatus('ditolak')}',
                  icon: Icons.cancel_outlined,
                  accent: const Color(0xFFF87171),
                  caption: 'Perlu perbaikan',
                ),
              ],
            ),
            const SizedBox(height: 20),
            _kotakCari(
              hint: 'Cari judul, nama, atau NIM...',
              controller: cariControllerDokumen,
              onChanged: (value) => setState(() {
                pencarianDokumen = value;
                halamanDokumen = 1;
              }),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chipDokumen('Semua status', ''),
                ..._statusDokumen.map(
                  (item) => _chipDokumen(
                    item == 'diajukan' ? 'Menunggu' : labelStatusSkripsi(item),
                    item,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _dropdownAngkatan(
              key: ValueKey('angkatan-dokumen-$angkatanFilterDokumen'),
              value: angkatanFilterDokumen,
              onChanged: (value) => setState(() {
                angkatanFilterDokumen = value;
                halamanDokumen = 1;
              }),
            ),
            const SizedBox(height: 16),
            Text(
              '${hasil.length} dokumen ditampilkan',
              style: const TextStyle(color: warnaMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (hasil.isEmpty)
              const EmptyState(
                title: 'Dokumen tidak ditemukan',
                message: 'Coba ubah kata kunci, status, atau angkatan.',
                icon: Icons.search_off_outlined,
              )
            else
              ...tampil.map(_kartuDokumen),
            _pager(
              total: hasil.length,
              halaman: aktif,
              label: 'dokumen',
              onChanged: (nilai) => setState(() => halamanDokumen = nilai),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kotakCari({
    required String hint,
    required ValueChanged<String> onChanged,
    TextEditingController? controller,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: const Color(0xFF171A30),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Widget _dropdownAngkatan({
    required Key key,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      key: key,
      initialValue: daftarAngkatan.contains(value) ? value : 'semua',
      isExpanded: true,
      dropdownColor: warnaCard,
      decoration: InputDecoration(
        labelText: 'Filter angkatan',
        filled: true,
        fillColor: const Color(0xFF171A30),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: [
        const DropdownMenuItem(
          value: 'semua',
          child: Text('Semua angkatan'),
        ),
        ...daftarAngkatan.map(
          (angkatan) => DropdownMenuItem(
            value: angkatan,
            child: Text('Angkatan $angkatan'),
          ),
        ),
      ],
      onChanged: (value) => onChanged(value ?? 'semua'),
    );
  }

  Widget _chip(String label, String value, {int? count}) {
    return ChoiceChip(
      label: Text(count == null ? label : '$label ($count)'),
      selected: filter == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => setState(() {
        filter = value;
        halamanMahasiswa = 1;
      }),
    );
  }

  Widget _chipDokumen(String label, String value) {
    final jumlah = value.isEmpty ? dokumen.length : _jumlahStatus(value);
    return ChoiceChip(
      label: Text('$label ($jumlah)'),
      selected: statusDokumen == value,
      selectedColor: const Color(0xFF49358A),
      backgroundColor: const Color(0xFF171A30),
      onSelected: (_) => setState(() {
        statusDokumen = value;
        halamanDokumen = 1;
      }),
    );
  }

  Widget _kartuDokumen(Skripsi item) {
    final punyaPdf = (item.fileUrl ?? '').isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusSkripsiBadge(status: item.status),
                const Spacer(),
                Text(
                  '${item.tahun}',
                  style: const TextStyle(color: warnaMuted, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _bukaDetailDokumen(item),
              child: Text(
                item.judul,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              [
                item.namaMahasiswa,
                if ((item.nim ?? '').isNotEmpty) 'NIM ${item.nim}',
                item.peminatan,
                formatTanggal(item.createdAt),
              ].where((teks) => teks.trim().isNotEmpty).join(' • '),
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 12,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            if (punyaPdf)
              PdfActionButtons(
                skripsiId: item.id,
                judul: item.judul,
                publicUrl: ApiService.pdfUrl(item),
              )
            else
              const InfoBanner(
                text: 'Pengajuan belum memiliki berkas PDF.',
                icon: Icons.error_outline,
                color: Color(0xFFFBBF24),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _periksaDokumen(item),
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Periksa'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _bukaDetailDokumen(item),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Detail'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _bukaDetailDokumen(Skripsi item) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => DetailPage(skripsi: item)),
    );
  }

  void _periksaDokumen(Skripsi item) {
    final nama = item.namaMahasiswa.isNotEmpty
        ? item.namaMahasiswa
        : 'NIM ${item.nim ?? '-'}';
    final punyaPdf = (item.fileUrl ?? '').isNotEmpty;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: warnaCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: warnaBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Periksa Dokumen Skripsi',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Ringkasan kelengkapan dokumen sebelum diteruskan ke Kaprodi.',
                style: TextStyle(
                  color: warnaMuted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  StatusSkripsiBadge(status: item.status),
                  const SizedBox(width: 8),
                  StatusBadge(
                    label: item.peminatan.isEmpty
                        ? 'Belum memilih'
                        : item.peminatan,
                    color: item.peminatan == 'Smart Agriculture'
                        ? warnaSa
                        : item.peminatan == 'Business Intelligence'
                            ? warnaAccent
                            : const Color(0xFFFBBF24),
                  ),
                  const Spacer(),
                  Text(
                    'ID #${item.id} • ${item.tahun}',
                    style: const TextStyle(color: warnaMuted, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                item.judul,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$nama • NIM ${item.nim ?? '-'} • ${item.programStudi}',
                style: const TextStyle(color: warnaMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              InfoRow(
                icon: Icons.calendar_month_outlined,
                label: 'Diajukan',
                value: formatTanggal(item.createdAt),
              ),
              InfoRow(
                icon: Icons.picture_as_pdf_outlined,
                label: 'Berkas PDF',
                value: punyaPdf ? 'Tersedia' : 'Belum diunggah',
                valueColor: punyaPdf
                    ? const Color(0xFF4ADE80)
                    : const Color(0xFFFBBF24),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF171A30),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: warnaBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ABSTRAK',
                      style: TextStyle(
                        color: warnaMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.abstrak.trim().isEmpty
                          ? 'Abstrak belum diisi oleh mahasiswa.'
                          : item.abstrak,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: warnaMuted,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              InfoBanner(
                text: punyaPdf
                    ? 'Dokumen PDF tersedia dan dapat diperiksa sebelum '
                        'diteruskan ke Kaprodi.'
                    : 'Pengajuan belum memiliki berkas PDF. Ingatkan mahasiswa '
                        'untuk melengkapinya sebelum diverifikasi.',
                icon: punyaPdf
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                color: punyaPdf
                    ? const Color(0xFF4ADE80)
                    : const Color(0xFFFBBF24),
              ),
              const SizedBox(height: 12),
              const Text(
                'Tendik dapat memeriksa kelengkapan dokumen. Keputusan setujui '
                'atau tolak tetap dilakukan oleh Kaprodi melalui halaman '
                'Verifikasi Skripsi.',
                style: TextStyle(
                  color: warnaMuted,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
              if (punyaPdf) ...[
                const SizedBox(height: 12),
                PdfActionButtons(
                  skripsiId: item.id,
                  judul: item.judul,
                  publicUrl: ApiService.pdfUrl(item),
                  stack: true,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Tutup'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _bukaDetailDokumen(item);
                      },
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Lihat detail'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kartuMahasiswa(MahasiswaData item) {
    final warna = item.peminatan == 'Smart Agriculture'
        ? warnaSa
        : item.peminatan == 'Business Intelligence'
        ? warnaAccent
        : const Color(0xFFFBBF24);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: () => _bukaDetail(item),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfilAvatar(
              nama: item.nama,
              fotoUrl: item.fotoUrl,
              radius: 22,
              accent: warna,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.nim} • ${item.programStudi}',
                    style: const TextStyle(color: warnaMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: warnaMuted, fontSize: 11),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusBadge(label: item.peminatanLabel, color: warna),
                      SimatLinkBadge(
                        linked: item.simatLinked,
                        identitySource: item.identitySource,
                        mode: simatMode,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: warnaMuted),
          ],
        ),
      ),
    );
  }

  void _bukaDetail(MahasiswaData item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: warnaCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: warnaBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ProfilAvatar(
                    nama: item.nama,
                    fotoUrl: item.fotoUrl,
                    radius: 28,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.nama,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.email,
                          style: const TextStyle(color: warnaMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SimatLinkBadge(
                linked: item.simatLinked,
                identitySource: item.identitySource,
                mode: simatMode,
              ),
              const SizedBox(height: 18),
              InfoRow(
                icon: Icons.badge_outlined,
                label: 'NIM',
                value: item.nim,
              ),
              InfoRow(
                icon: Icons.school_outlined,
                label: 'Program Studi',
                value: item.programStudi,
              ),
              InfoRow(
                icon: Icons.category_outlined,
                label: 'Peminatan',
                value: item.peminatanLabel,
                valueColor: item.peminatan == null ? warnaMuted : warnaAccent,
              ),
              InfoRow(
                icon: Icons.calendar_month_outlined,
                label: 'Angkatan',
                value: item.angkatan,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _bukaForm(item: item);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _hapus(item);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFA0A0),
                        side: const BorderSide(color: Color(0xFF6B3A4A)),
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Hapus'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _bukaForm({MahasiswaData? item}) async {
    final tersimpan = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: warnaCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _FormMahasiswaSheet(item: item),
      ),
    );

    if (tersimpan == true && mounted) {
      await muat();
    }
  }

  Future<void> _hapus(MahasiswaData item) async {
    if (busyId != null) return;

    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: warnaCard,
        title: const Text('Hapus data mahasiswa?'),
        content: Text(
          'Data akademik ${item.nama} (${item.nim}) akan dihapus. '
          'Akun pengguna tetap ada, tetapi mahasiswa perlu data akademik '
          'untuk mengajukan skripsi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB34040),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (yakin != true || !mounted) return;

    final token = AuthService.instance.token;
    if (token == null) {
      _snack('Sesi kamu sudah berakhir. Silakan masuk kembali.', error: true);
      return;
    }

    setState(() => busyId = item.id);
    try {
      await ApiService.deleteMahasiswa(id: item.id, token: token);
      if (!mounted) return;
      _snack('Data mahasiswa ${item.nama} berhasil dihapus.');
      await muat();
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      _snack(e.message, error: true);
    } catch (e) {
      _snack(
        e is ApiException ? e.message : ApiService.pesanRamah(e),
        error: true,
      );
    } finally {
      if (mounted) setState(() => busyId = null);
    }
  }
}

/// Form tambah/edit data akademik mahasiswa.
class _FormMahasiswaSheet extends StatefulWidget {
  const _FormMahasiswaSheet({this.item});

  final MahasiswaData? item;

  @override
  State<_FormMahasiswaSheet> createState() => _FormMahasiswaSheetState();
}

class _FormMahasiswaSheetState extends State<_FormMahasiswaSheet> {
  late final TextEditingController _nama;
  late final TextEditingController _email;
  late final TextEditingController _nim;
  late final TextEditingController _programStudi;

  String? _peminatan;
  bool _menyimpan = false;
  String? _error;

  bool get _edit => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nama = TextEditingController(text: item?.localNama ?? '');
    _email = TextEditingController(text: item?.localEmail ?? '');
    _nim = TextEditingController(text: item?.localNim ?? '');
    _programStudi = TextEditingController(
      text: item?.localProgramStudi ?? 'Informatika',
    );
    _peminatan = item?.peminatan;
  }

  @override
  void dispose() {
    _nama.dispose();
    _email.dispose();
    _nim.dispose();
    _programStudi.dispose();
    super.dispose();
  }

  String? _validasi() {
    if (_edit && _nama.text.trim().isEmpty) return 'Nama wajib diisi.';
    final email = _email.text.trim();
    if (email.isEmpty) return 'Email wajib diisi.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Format email tidak valid.';
    }
    if (!RegExp(r'^\d{5,20}$').hasMatch(_nim.text.trim())) {
      return 'NIM harus terdiri dari 5-20 digit angka.';
    }
    if (_programStudi.text.trim().length < 2) {
      return 'Program studi wajib diisi.';
    }
    return null;
  }

  Future<void> _simpan() async {
    if (_menyimpan) return;

    final pesan = _validasi();
    if (pesan != null) {
      setState(() => _error = pesan);
      return;
    }

    final token = AuthService.instance.token;
    if (token == null) {
      setState(
        () => _error = 'Sesi kamu sudah berakhir. Silakan masuk kembali.',
      );
      return;
    }

    setState(() {
      _menyimpan = true;
      _error = null;
    });

    try {
      if (_edit) {
        await ApiService.updateMahasiswa(
          id: widget.item!.id,
          token: token,
          nama: _nama.text.trim(),
          email: _email.text.trim().toLowerCase(),
          nim: _nim.text.trim(),
          programStudi: _programStudi.text.trim(),
          peminatan: _peminatan,
        );
      } else {
        await ApiService.createMahasiswa(
          token: token,
          email: _email.text.trim().toLowerCase(),
          nim: _nim.text.trim(),
          programStudi: _programStudi.text.trim(),
        );
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } on UnauthorizedException catch (e) {
      await AuthService.instance.logout();
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _menyimpan = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : ApiService.pesanRamah(e);
        _menyimpan = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final legacy =
        _peminatan != null &&
            _peminatan != 'Business Intelligence' &&
            _peminatan != 'Smart Agriculture'
        ? _peminatan
        : null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: warnaBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _edit ? 'Edit data mahasiswa' : 'Tambah data mahasiswa',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _edit
                  ? 'Perbarui data akademik dan peminatan mahasiswa.'
                  : 'Hubungkan akun mahasiswa yang sudah terdaftar dengan '
                        'NIM dan program studi.',
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x33B34040),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x66B34040)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFFB3B3),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_edit && widget.item!.hasVerifiedSimatIdentity) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF171A30),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: warnaBorder),
                ),
                child: const Text(
                  'Nama, email, NIM, dan program studi SIMAT yang terverifikasi '
                  'ditampilkan di daftar. Formulir ini mengubah data akun lokal '
                  'untuk login dan administrasi tanpa menimpa identitas SIMAT.',
                  style: TextStyle(
                    color: warnaMuted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_edit)
              _field(
                controller: _nama,
                label: 'Nama lengkap (akun lokal)',
                icon: Icons.person_outline,
                maxLength: 100,
              ),
            _field(
              controller: _email,
              label: 'Email akun mahasiswa',
              hint: _edit
                  ? 'Email juga digunakan untuk login mahasiswa.'
                  : 'Gunakan email yang sama dengan saat registrasi akun.',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            Row(
              children: [
                Expanded(
                  child: _field(
                    controller: _nim,
                    label: 'NIM',
                    hint: '24520017',
                    icon: Icons.badge_outlined,
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _field(
                    controller: _programStudi,
                    label: 'Program studi',
                    hint: 'Informatika',
                    icon: Icons.school_outlined,
                  ),
                ),
              ],
            ),
            if (_edit)
              DropdownButtonFormField<String>(
                initialValue: _peminatan ?? '',
                isExpanded: true,
                dropdownColor: warnaCard,
                decoration: InputDecoration(
                  labelText: 'Peminatan',
                  filled: true,
                  fillColor: const Color(0xFF171A30),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Belum memilih'),
                  ),
                  const DropdownMenuItem(
                    value: 'Business Intelligence',
                    child: Text('Business Intelligence'),
                  ),
                  const DropdownMenuItem(
                    value: 'Smart Agriculture',
                    child: Text('Smart Agriculture'),
                  ),
                  if (legacy != null)
                    DropdownMenuItem(
                      value: legacy,
                      child: Text('$legacy (data lama)'),
                    ),
                ],
                onChanged: _menyimpan
                    ? null
                    : (value) => setState(
                        () => _peminatan = (value == null || value.isEmpty)
                            ? null
                            : value,
                      ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF171A30),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: warnaBorder),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PEMINATAN AWAL',
                      style: TextStyle(
                        color: warnaMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Belum memilih',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Mahasiswa memilih Business Intelligence atau Smart '
                      'Agriculture sendiri melalui halaman Profil.',
                      style: TextStyle(
                        color: warnaMuted,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _menyimpan
                        ? null
                        : () => Navigator.pop(context, false),
                    child: const Text('Batal'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _menyimpan ? null : _simpan,
                    style: FilledButton.styleFrom(
                      backgroundColor: warnaPrimary,
                    ),
                    child: _menyimpan
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(_edit ? 'Simpan perubahan' : 'Tambah mahasiswa'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        enabled: !_menyimpan,
        keyboardType: keyboardType,
        maxLength: maxLength,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          prefixIcon: Icon(icon, size: 20),
          filled: true,
          fillColor: const Color(0xFF171A30),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
