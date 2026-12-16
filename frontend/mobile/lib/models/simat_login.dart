/// Hasil login SIMAT UNIRA dari backend Repository.
///
/// Backend tidak pernah mengirim password atau token SIMAT ke aplikasi.
/// Respons sukses hanya berisi JWT Repository beserta profil pengguna.
enum SimatLoginStatus {
  /// Identitas terverifikasi dan sesi Repository boleh dibuat.
  active,

  /// Akun SIMAT valid, tetapi masih menunggu verifikasi Tendik.
  pending,

  /// Kredensial SIMAT diterima, tetapi profil belum dapat diverifikasi.
  unverified,

  /// Perlu peninjauan Tendik (mis. email/NIM sudah terhubung akun lain).
  review,
}

class SimatLoginResult {
  const SimatLoginResult({
    required this.status,
    this.token,
    this.user,
    this.message = '',
  });

  final SimatLoginStatus status;
  final String? token;
  final Map<String, dynamic>? user;
  final String message;

  bool get isActive => status == SimatLoginStatus.active;

  factory SimatLoginResult.active({
    required String token,
    required Map<String, dynamic> user,
  }) {
    return SimatLoginResult(
      status: SimatLoginStatus.active,
      token: token,
      user: user,
      message: 'Login SIMAT berhasil',
    );
  }

  factory SimatLoginResult.pending(String message) {
    return SimatLoginResult(
      status: SimatLoginStatus.pending,
      message: message.isEmpty
          ? 'Identitas SIMAT terverifikasi. Akun kamu menunggu verifikasi '
                'Tendik sebelum dapat digunakan.'
          : message,
    );
  }

  factory SimatLoginResult.unverified(String message) {
    return SimatLoginResult(
      status: SimatLoginStatus.unverified,
      message: message.isEmpty
          ? 'Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat '
                'diverifikasi.'
          : message,
    );
  }

  factory SimatLoginResult.review(String message) {
    return SimatLoginResult(
      status: SimatLoginStatus.review,
      message: message.isEmpty
          ? 'Akun ini perlu ditinjau Tendik sebelum dapat digunakan.'
          : message,
    );
  }
}
