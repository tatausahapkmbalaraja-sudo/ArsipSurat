import 'package:flutter/material.dart';
import '../api.dart';
import '../config.dart';
import '../ui.dart';
import 'home_page.dart';
import 'referensi_page.dart';

/// Kerangka aplikasi: menu samping + isi halaman.
/// Di layar sempit (HP) menu samping berubah menjadi laci yang dibuka dari tombol di kiri atas.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _menu = 0; // 0 = Surat Keluar, 1 = Data Referensi
  int _versi = 0;

  void _pilih(int i) {
    if (i == _menu) return;
    setState(() {
      _menu = i;
      // kembali ke daftar surat: muat ulang agar pilihan pengelola terbaru ikut tampil
      if (i == 0) _versi++;
    });
  }

  Widget _isi() =>
      _menu == 0 ? HomePage(key: ValueKey('home$_versi')) : const ReferensiPage();

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.of(context).size.width >= 900;
    if (lebar) {
      return Scaffold(
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Sidebar(aktif: _menu, pilih: _pilih),
          Expanded(child: _isi()),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: kNavy,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Arsip Surat Keluar',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
      ),
      drawer: Drawer(
        width: 256,
        backgroundColor: kNavy,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: _Sidebar(
            aktif: _menu,
            pilih: (i) {
              Navigator.pop(context);
              _pilih(i);
            },
          ),
        ),
      ),
      body: _isi(),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final int aktif;
  final ValueChanged<int> pilih;
  const _Sidebar({required this.aktif, required this.pilih});

  static const _putih70 = Color(0xB3FFFFFF);
  static const _putih45 = Color(0x73FFFFFF);
  static const _putih12 = Color(0x1FFFFFFF);

  Widget _item(String teks, IconData ikon, int i) {
    final ya = aktif == i;
    return Material(
      color: ya ? _putih12 : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: const Color(0x14FFFFFF),
        splashColor: const Color(0x1AFFFFFF),
        onTap: () => pilih(i),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(children: [
            Container(
              width: 3,
              height: 18,
              decoration: BoxDecoration(
                color: ya ? kAksenTerang : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Icon(ikon, size: 21, color: ya ? Colors.white : _putih70),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                teks,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: ya ? FontWeight.w700 : FontWeight.w500,
                  color: ya ? Colors.white : _putih70,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = api.currentUser;
    final email = user?['email']?.toString() ?? '';
    final nama = (user?['nama'] ?? email).toString();
    final inisial = nama.isEmpty ? '?' : nama.substring(0, 1).toUpperCase();
    return Container(
      width: 256,
      color: kNavy,
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 28),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.markunread_mailbox_outlined, color: kNavy, size: 23),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Arsip Surat Keluar',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 2),
                Text(AppConfig.namaPuskesmas,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: _putih70)),
              ]),
            ),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 0, 0, 10),
          child: Text('MENU',
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: _putih45)),
        ),
        _item('Surat Keluar', Icons.outbox_outlined, 0),
        const SizedBox(height: 4),
        _item('Data Referensi', Icons.folder_open_outlined, 1),
        const Spacer(),
        const Divider(color: _putih12),
        Padding(
          padding: const EdgeInsets.only(top: 12, left: 4),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white,
              child: Text(inisial,
                  style: const TextStyle(color: kNavy, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nama,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                TextButton.icon(
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    api.signOut();
                    nav.popUntil((r) => r.isFirst); // kembali ke beranda
                  },
                  icon: const Icon(Icons.logout, size: 15),
                  label: const Text('Keluar'),
                  style: TextButton.styleFrom(
                    foregroundColor: kAksenTerang,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: Alignment.centerLeft,
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}