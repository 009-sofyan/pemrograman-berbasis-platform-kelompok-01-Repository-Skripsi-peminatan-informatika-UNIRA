import 'package:flutter/material.dart';

import '../pages/profile_page.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/format.dart';

const Color warnaBg = Color(0xFF0C0E20);
const Color warnaCard = Color(0xFF14162B);
const Color warnaBorder = Color(0xFF30334A);
const Color warnaPrimary = Color(0xFF8054ED);
const Color warnaAccent = Color(0xFFB39AFF);
const Color warnaSa = Color(0xFF48D5EF);
const Color warnaMuted = Color(0xFFA5A8C5);

String labelRole(String role) {
  switch (role) {
    case 'mahasiswa':
      return 'Mahasiswa';
    case 'kaprodi':
      return 'Kaprodi';
    case 'tendik':
      return 'Tendik';
    default:
      return role.isEmpty ? '-' : role;
  }
}

String labelStatusSkripsi(String status) {
  switch (status) {
    case 'disetujui':
      return 'Disetujui';
    case 'diajukan':
      return 'Diajukan';
    case 'ditolak':
      return 'Ditolak';
    case 'draft':
      return 'Draft';
    default:
      return status.isEmpty ? '-' : status;
  }
}

Color warnaStatusSkripsi(String status) {
  switch (status) {
    case 'disetujui':
      return const Color(0xFF4ADE80);
    case 'diajukan':
      return const Color(0xFF60A5FA);
    case 'ditolak':
      return const Color(0xFFF87171);
    case 'draft':
      return warnaAccent;
    default:
      return warnaMuted;
  }
}

Color warnaStatusAkun(String status) {
  switch (status) {
    case 'ACTIVE':
      return const Color(0xFF4ADE80);
    case 'PENDING_VERIFICATION':
      return const Color(0xFFFBBF24);
    case 'REJECTED':
      return const Color(0xFFF87171);
    default:
      return warnaMuted;
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color = warnaCard,
    this.borderColor = warnaBorder,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: borderColor),
    );

    if (onTap == null) {
      return Container(
        width: double.infinity,
        padding: padding,
        decoration: decoration,
        child: child,
      );
    }

    // Memakai Ink (bukan Container) supaya ripple/highlight tetap terlihat
    // di atas warna kartu saat ditekan.
    return Material(
      color: Colors.transparent,
      child: Ink(
        width: double.infinity,
        decoration: decoration,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: warnaPrimary.withValues(alpha: 0.22),
          highlightColor: Colors.white.withValues(alpha: 0.05),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: warnaMuted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final lebar = constraints.maxWidth;
        final kolom = lebar >= 640 ? 4 : (lebar >= 340 ? 2 : 1);
        const jarak = 12.0;
        final lebarItem = (lebar - jarak * (kolom - 1)) / kolom;

        return Wrap(
          spacing: jarak,
          runSpacing: jarak,
          children: children
              .map((child) => SizedBox(width: lebarItem, child: child))
              .toList(),
        );
      },
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = warnaAccent,
    this.caption,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const Spacer(),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right, color: warnaMuted, size: 16),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              color: warnaMuted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 3),
            Text(
              caption!,
              style: TextStyle(
                color: accent,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 13),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class SimatLinkBadge extends StatelessWidget {
  const SimatLinkBadge({
    super.key,
    required this.linked,
    this.identitySource = 'local',
    this.mode,
  });

  final bool linked;

  /// `simat` bila identitas tampilan berasal dari snapshot SIMAT yang sah.
  final String identitySource;

  /// Mode koneksi SIMAT dari konfigurasi backend (`mock` atau `http`).
  final String? mode;

  @override
  Widget build(BuildContext context) {
    if (linked) {
      // Mode mock tidak boleh memakai label terverifikasi resmi.
      if (mode == 'mock') {
        return const StatusBadge(
          label: 'Mode Simulasi',
          icon: Icons.science_outlined,
          color: Color(0xFFFBBF24),
        );
      }
      if (identitySource == 'simat') {
        if (mode == 'http') {
          return const StatusBadge(
            label: 'Terverifikasi SIMAT UNIRA',
            icon: Icons.verified_outlined,
            color: Color(0xFFF5C518),
          );
        }
        return const StatusBadge(
          label: 'Identitas SIMAT',
          icon: Icons.verified_user_outlined,
          color: Color(0xFF94A3B8),
        );
      }
      return const StatusBadge(
        label: 'Tertaut SIMAT',
        icon: Icons.link,
        color: Color(0xFF60A5FA),
      );
    }
    return const StatusBadge(label: 'Akun Lokal', color: warnaMuted);
  }
}

class ProfilAvatar extends StatelessWidget {
  const ProfilAvatar({
    super.key,
    required this.nama,
    this.fotoUrl,
    this.radius = 22,
    this.accent = warnaAccent,
  });

  final String nama;
  final String? fotoUrl;
  final double radius;
  final Color accent;

  Widget _fallback() {
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      child: Text(
        inisialDari(nama),
        style: TextStyle(
          color: accent,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.65,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = ApiService.assetUrl(fotoUrl);

    if (url.isEmpty) return _fallback();

    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _fallback();
        },
      ),
    );
  }
}

class StatusSkripsiBadge extends StatelessWidget {
  const StatusSkripsiBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return StatusBadge(
      label: labelStatusSkripsi(status).toUpperCase(),
      color: warnaStatusSkripsi(status),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    this.onRetry,
    this.icon = Icons.cloud_off_outlined,
  });

  final String message;
  final VoidCallback? onRetry;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          Icon(icon, color: warnaMuted, size: 36),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: warnaMuted, height: 1.5),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Coba Lagi')),
          ],
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          Icon(icon, color: warnaAccent, size: 40),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: warnaMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label = 'Memuat data...'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(color: warnaMuted, fontSize: 13)),
        ],
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.color = warnaAccent,
  });

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color.withValues(alpha: 0.95),
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: warnaAccent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: warnaMuted, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor ?? Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MiniProgress extends StatelessWidget {
  const MiniProgress({
    super.key,
    required this.label,
    required this.value,
    required this.total,
    required this.color,
    this.onTap,
  });

  final String label;
  final int value;
  final int total;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final rasio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);

    final isi = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: warnaMuted, fontSize: 12),
              ),
            ),
            Text(
              '$value',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right, color: warnaMuted, size: 15),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: rasio,
            minHeight: 6,
            backgroundColor: const Color(0xFF20233D),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: onTap == null
          ? isi
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(10),
                child: Padding(padding: const EdgeInsets.all(4), child: isi),
              ),
            ),
    );
  }
}

class ProfilHeader extends StatelessWidget {
  const ProfilHeader({super.key, required this.auth, required this.onLogout});

  final AuthService auth;
  final Future<void> Function() onLogout;

  Future<void> _konfirmasiKeluar(BuildContext context) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: warnaCard,
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu perlu masuk kembali untuk mengakses dashboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: warnaPrimary),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (yakin == true) await onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = ApiService.assetUrl(auth.avatarUrl);
    final nama = auth.nama.isEmpty ? 'Pengguna' : auth.nama;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2A1D55), Color(0xFF12384A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF3C3F5C)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 27,
            backgroundColor: const Color(0xFF49358A),
            backgroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
            child: avatar.isEmpty
                ? Text(
                    inisialDari(nama),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  auth.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: warnaMuted, fontSize: 12),
                ),
                const SizedBox(height: 7),
                StatusBadge(
                  label: labelRole(auth.role).toUpperCase(),
                  color: warnaAccent,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Buka profil',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) =>
                    ProfilePage(auth: auth, onLogout: onLogout),
              ),
            ),
            icon: const Icon(Icons.person_outline, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: () => _konfirmasiKeluar(context),
            icon: const Icon(Icons.logout, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
