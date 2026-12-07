
import 'package:flutter/material.dart';
import 'pages/home_page.dart';
import 'pages/katalog_page.dart';
import 'pages/login_page.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.instance.load();
  runApp(const RepositoryApp());
}

class RepositoryApp extends StatelessWidget {
  const RepositoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Repository Skripsi FT UNIRA',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0C0E20),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8054ED),
          brightness: Brightness.dark,
        ),
      ),
      home: const MainPage(),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int selectedIndex = 0;

  void pindahHalaman(int index) {
    setState(() {
      selectedIndex = index;
    });
  }

  /// Dashboard mahasiswa membuka katalog sebagai halaman baru agar ada
  /// tombol kembali dan tombol back Android berfungsi. Tab Katalog pada
  /// bottom navigation tetap tersedia seperti biasa.
  void bukaKatalogDariDashboard() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const KatalogScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF14162B),
        surfaceTintColor: Colors.transparent,
        title: const Row(
          children: [
            Icon(
              Icons.school_outlined,
              color: Color(0xFFB39AFF),
              size: 32,
            ),
            SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REPOSITORY SKRIPSI',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Peminatan Informatika UNIRA',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFFA5A8C5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),

      body: SafeArea(
        child: IndexedStack(
          index: selectedIndex,
          children: [
            HomePage(
              onKatalog: () => pindahHalaman(1),
              onLogin: () => pindahHalaman(2),
            ),
            const KatalogPage(),
            LoginPage(onKatalog: bukaKatalogDariDashboard),
          ],
        ),
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: pindahHalaman,
        backgroundColor: const Color(0xFF14162B),
        indicatorColor: const Color(0xFF49358A),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Katalog',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Akun',
          ),
        ],
      ),
    );
  }
}
