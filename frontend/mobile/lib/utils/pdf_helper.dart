import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Membuka berkas PDF di aplikasi/browser bawaan perangkat.
Future<void> bukaPdf(BuildContext context, String url) async {
  if (url.isEmpty) return;

  final messenger = ScaffoldMessenger.of(context);

  try {
    final berhasil = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );

    if (!berhasil) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Berkas PDF tidak dapat dibuka.'),
        ),
      );
    }
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Berkas PDF tidak dapat dibuka.'),
      ),
    );
  }
}
