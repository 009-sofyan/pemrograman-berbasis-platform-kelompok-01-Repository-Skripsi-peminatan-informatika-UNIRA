import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../widgets/dashboard_ui.dart';
import 'kaprodi_dashboard.dart';
import 'mahasiswa_dashboard.dart';
import 'tendik_dashboard.dart';

/// Menampilkan dashboard sesuai peran akun yang sedang login.
class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.auth,
    required this.onLogout,
    this.onKatalog,
  });

  final AuthService auth;
  final Future<void> Function() onLogout;
  final VoidCallback? onKatalog;

  @override
  Widget build(BuildContext context) {
    switch (auth.role) {
      case 'mahasiswa':
        return MahasiswaDashboard(
          auth: auth,
          onLogout: onLogout,
          onKatalog: onKatalog,
        );
      case 'kaprodi':
        return KaprodiDashboard(auth: auth, onLogout: onLogout);
      case 'tendik':
        return TendikDashboard(auth: auth, onLogout: onLogout);
      default:
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ProfilHeader(auth: auth, onLogout: onLogout),
            const SizedBox(height: 20),
            const InfoBanner(
              text: 'Peran akun tidak dikenali. Silakan keluar lalu masuk '
                  'kembali dengan peran yang benar.',
              icon: Icons.warning_amber_outlined,
              color: Color(0xFFFBBF24),
            ),
          ],
        );
    }
  }
}
