import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/registration.dart';
import '../widgets/dashboard_ui.dart';

Future<bool> konfirmasiAksi(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Ya, lanjutkan',
  bool danger = false,
}) async {
  final hasil = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: warnaCard,
      title: Text(title),
      content: Text(
        message,
        style: const TextStyle(color: warnaMuted, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor:
                danger ? const Color(0xFFE05252) : warnaPrimary,
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );

  return hasil ?? false;
}

/// Mengembalikan `confirmed = false` bila dialog dibatalkan.
Future<({bool confirmed, String alasan})> dialogTolakSkripsi(
  BuildContext context, {
  required String judul,
}) async {
  final hasil = await showDialog<({bool confirmed, String alasan})>(
    context: context,
    builder: (context) => _DialogTolakSkripsi(judul: judul),
  );

  return hasil ?? (confirmed: false, alasan: '');
}

Future<({bool confirmed, String nim, String programStudi})>
    dialogSetujuiRegistrasi(
  BuildContext context, {
  required RegistrationItem item,
}) async {
  final hasil =
      await showDialog<({bool confirmed, String nim, String programStudi})>(
    context: context,
    builder: (context) => _DialogSetujuiRegistrasi(item: item),
  );

  return hasil ?? (confirmed: false, nim: '', programStudi: '');
}

Future<({bool confirmed, String alasan})> dialogTolakRegistrasi(
  BuildContext context, {
  required RegistrationItem item,
}) async {
  final hasil = await showDialog<({bool confirmed, String alasan})>(
    context: context,
    builder: (context) => _DialogTolakRegistrasi(item: item),
  );

  return hasil ?? (confirmed: false, alasan: '');
}

class _DialogTolakSkripsi extends StatefulWidget {
  const _DialogTolakSkripsi({required this.judul});

  final String judul;

  @override
  State<_DialogTolakSkripsi> createState() => _DialogTolakSkripsiState();
}

class _DialogTolakSkripsiState extends State<_DialogTolakSkripsi> {
  final controller = TextEditingController();
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _kirim() {
    final alasan = controller.text.trim();
    if (alasan.isNotEmpty && alasan.length < 3) {
      setState(() => error = 'Alasan minimal 3 karakter atau kosongkan.');
      return;
    }
    if (alasan.length > 500) {
      setState(() => error = 'Alasan maksimal 500 karakter.');
      return;
    }
    Navigator.pop(context, (confirmed: true, alasan: alasan));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: warnaCard,
      title: const Text('Tolak pengajuan skripsi'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.judul,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Mahasiswa akan melihat alasan ini pada status pengajuannya. '
              'Kolom alasan boleh dikosongkan, tetapi sangat dianjurkan diisi.',
              style: TextStyle(color: warnaMuted, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: 'Alasan penolakan (opsional)',
                hintText: 'Contoh: perbaiki rumusan masalah dan metodologi.',
                errorText: error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.pop(context, (confirmed: false, alasan: '')),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _kirim,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE05252),
          ),
          child: const Text('Tolak pengajuan'),
        ),
      ],
    );
  }
}

class _DialogSetujuiRegistrasi extends StatefulWidget {
  const _DialogSetujuiRegistrasi({required this.item});

  final RegistrationItem item;

  @override
  State<_DialogSetujuiRegistrasi> createState() =>
      _DialogSetujuiRegistrasiState();
}

class _DialogSetujuiRegistrasiState extends State<_DialogSetujuiRegistrasi> {
  late final TextEditingController nimController;
  late final TextEditingController prodiController;
  String? nimError;
  String? prodiError;

  @override
  void initState() {
    super.initState();
    nimController = TextEditingController(text: widget.item.nimClaim ?? '');
    prodiController = TextEditingController(
      text: widget.item.programStudiClaim == null ||
              widget.item.programStudiClaim!.trim().isEmpty
          ? 'Informatika'
          : widget.item.programStudiClaim!,
    );
  }

  @override
  void dispose() {
    nimController.dispose();
    prodiController.dispose();
    super.dispose();
  }

  void _kirim() {
    final nim = nimController.text.trim();
    final prodi = prodiController.text.trim();
    final nimValid = RegExp(r'^\d{5,20}$').hasMatch(nim);
    final prodiValid = prodi.length >= 2 && prodi.length <= 100;

    setState(() {
      nimError = nimValid ? null : 'NIM harus 5-20 digit angka.';
      prodiError = prodiValid ? null : 'Program studi wajib diisi (2-100).';
    });

    if (!nimValid || !prodiValid) return;

    Navigator.pop(
      context,
      (confirmed: true, nim: nim, programStudi: prodi),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: warnaCard,
      title: const Text('Setujui pendaftaran'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.item.nama}\n${widget.item.email}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              const InfoBanner(
                text: 'Data di bawah akan menjadi NIM dan program studi resmi '
                    'mahasiswa. Pastikan sudah sesuai data akademik.',
                icon: Icons.warning_amber_outlined,
                color: Color(0xFFFBBF24),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nimController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 20,
                decoration: InputDecoration(
                  labelText: 'NIM',
                  hintText: 'Contoh: 2024520053',
                  errorText: nimError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: prodiController,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: 'Program studi',
                  errorText: prodiError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            (confirmed: false, nim: '', programStudi: ''),
          ),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _kirim,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF2E9E6B),
          ),
          child: const Text('Setujui'),
        ),
      ],
    );
  }
}

class _DialogTolakRegistrasi extends StatefulWidget {
  const _DialogTolakRegistrasi({required this.item});

  final RegistrationItem item;

  @override
  State<_DialogTolakRegistrasi> createState() => _DialogTolakRegistrasiState();
}

class _DialogTolakRegistrasiState extends State<_DialogTolakRegistrasi> {
  final controller = TextEditingController();
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _kirim() {
    final alasan = controller.text.trim();
    if (alasan.length < 3) {
      setState(() => error = 'Alasan wajib diisi minimal 3 karakter.');
      return;
    }
    if (alasan.length > 500) {
      setState(() => error = 'Alasan maksimal 500 karakter.');
      return;
    }
    Navigator.pop(context, (confirmed: true, alasan: alasan));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: warnaCard,
      title: const Text('Tolak pendaftaran'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Akun ${widget.item.nama} tidak akan diaktifkan.',
              style: const TextStyle(color: warnaMuted, height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: 'Alasan penolakan',
                hintText: 'Contoh: data NIM tidak sesuai dengan prodi.',
                errorText: error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.pop(context, (confirmed: false, alasan: '')),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _kirim,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE05252),
          ),
          child: const Text('Tolak'),
        ),
      ],
    );
  }
}
