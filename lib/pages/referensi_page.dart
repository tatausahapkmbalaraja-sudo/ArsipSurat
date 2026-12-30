import 'package:flutter/material.dart';
import '../api.dart';
import '../config.dart';
import '../klasifikasi.dart';
import '../services.dart';
import '../ui.dart';
import 'pegawai_panel.dart';

/// Data referensi: Sifat Naskah, Pengelola, Kode Klasifikasi, dan Pegawai yang dipakai pada form surat.
/// Satu kartu dengan empat tab, daftar berbentuk tabel yang sejajar.
class ReferensiPage extends StatefulWidget {
  const ReferensiPage({super.key});
  @override
  State<ReferensiPage> createState() => _ReferensiPageState();
}

class _ReferensiPageState extends State<ReferensiPage> {
  List<Map<String, dynamic>> _sifat = [], _peng = [], _klas = [];
  final _cari = TextEditingController();
  int _tab = 0; // 0 = Sifat Naskah, 1 = Pengelola, 2 = Kode Klasifikasi, 3 = Pegawai
  final _pegKey = GlobalKey<PegawaiPanelState>();
  int _jumlahPeg = 0;
  bool _loading = true;
  bool _klasSiap = true; // false bila tabel klasifikasi belum dibuat/diisi di MySQL
  String? _error;

  /// Daftar klasifikasi panjang (ribuan baris), jadi ditampilkan bertahap.
  static const _langkah = 100;
  int _tampil = _langkah;

  bool get _sifatAktif => _tab == 0;
  bool get _klasAktif => _tab == 2;
  bool get _pegawaiAktif => _tab == 3;
  bool get _punyaKode => _tab != 1; // tab yang kolom pertamanya berupa kode
  String get _tabel => _sifatAktif ? 'sifat_naskah' : 'pengelola';
  String get _namaJenis => const ['Sifat Naskah', 'Pengelola', 'Kode Klasifikasi', 'Pegawai'][_tab];

  List<Map<String, dynamic>> get _daftar {
    final sumber = _klasAktif ? _klas : (_sifatAktif ? _sifat : _peng);
    final q = _cari.text.trim().toLowerCase();
    if (q.isEmpty) return sumber;
    return sumber
        .where((m) => '${m['kode'] ?? ''} ${m['nama'] ?? ''}'.toLowerCase().contains(q))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final hasil = await Future.wait([
        RefService.list('sifat_naskah'),
        RefService.list('pengelola'),
      ]);
      _sifat = hasil[0];
      _peng = hasil[1];
      await KlasifikasiData.muatUlang();
      _klasSiap = KlasifikasiData.dariDatabase;
      _klas = _klasSiap
          ? [for (final k in KlasifikasiData.semua) {'id': k.id, 'kode': k.kode, 'nama': k.nama}]
          : [];
    } catch (e) {
      _error = 'Gagal memuat data: $e';
    }
    try {
      _jumlahPeg = ((await api.get('/pegawai/jumlah') as Map)['jumlah'] as num).toInt();
    } catch (_) {
      // jumlah pegawai hanya hiasan di label tab
    }
    if (mounted) setState(() => _loading = false);
  }

  void _pesan(String teks) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));

  Future<void> _buka({Map<String, dynamic>? data}) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _klasAktif ? _FormKlasDialog(data: data) : _FormRefDialog(tabel: _tabel, data: data),
    );
    if (ok == true) {
      _pesan('Data disimpan');
      await _muat();
    }
  }

  Future<void> _hapus(Map<String, dynamic> m) async {
    final nama = _klasAktif
        ? '${m['kode']} - ${m['nama']}'
        : (_sifatAktif ? RefService.label('sifat_naskah', m) : (m['nama'] ?? '').toString());
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus data?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
        content: Text(_klasAktif
            ? '"$nama" akan dihapus dari daftar. Surat yang sudah memakai kode ini tetap aman, '
                'tetapi kode ini tidak muncul lagi di saran saat membuat surat.'
            : '"$nama" akan dihapus dari daftar referensi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kMerah),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ya != true) return;
    try {
      if (_klasAktif) {
        await KlasifikasiData.hapus(m['id'] as int);
      } else {
        await RefService.hapus(_tabel, m['id'] as int);
      }
      _pesan('Data dihapus');
      await _muat();
    } on ApiException catch (e) {
      _pesan(e.code == 'FOREIGN_KEY'
          ? 'Tidak bisa dihapus karena masih dipakai oleh surat.'
          : 'Gagal menghapus: ${e.message}');
    } catch (e) {
      _pesan('Gagal menghapus: $e');
    }
  }

  // ---------------------------------------------------------------- tampilan

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final pad = box.maxWidth >= 700 ? 32.0 : 16.0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, 24, pad, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _judul(),
            const SizedBox(height: 20),
            _kartu(box.maxWidth - pad * 2),
          ]),
        );
      });

  Widget _judul() => Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Data Referensi',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: kTeks, letterSpacing: -0.4)),
            SizedBox(height: 6),
            Text('Kelola pilihan Sifat Naskah, Pengelola, Kode Klasifikasi, dan data Pegawai yang dipakai pada form surat.',
                style: TextStyle(fontSize: 13, color: kAbu)),
          ]),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: (_loading || (_klasAktif && !_klasSiap))
                ? null
                : () {
                    if (_pegawaiAktif) {
                      _pegKey.currentState?.tambah();
                    } else {
                      _buka();
                    }
                  },
            icon: const Icon(Icons.add, size: 18),
            label: Text('Tambah $_namaJenis'),
          ),
        ],
      );

  Widget _kartu(double lebar) {
    final sempit = lebar < 520;
    return Panel(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _tabs(sempit ? lebar - 40 : null),
                if (!_pegawaiAktif)
                  SizedBox(
                  width: sempit ? double.infinity : 300,
                  child: TextField(
                    controller: _cari,
                    onChanged: (_) => setState(() => _tampil = _langkah),
                    decoration: dekorIsian(
                      _klasAktif
                          ? 'Cari kode atau nama klasifikasi'
                          : (_sifatAktif ? 'Cari sifat naskah' : 'Cari pengelola'),
                      awal: const Icon(Icons.search, size: 20, color: kAbu),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          _pegawaiAktif
              ? PegawaiPanel(
                  key: _pegKey,
                  sempit: sempit,
                  onJumlah: (n) {
                    if (mounted && n != _jumlahPeg) setState(() => _jumlahPeg = n);
                  },
                )
              : _isi(sempit),
        ]),
      ),
    );
  }

  Widget _tabs(double? lebarMaks) {
    final isi = Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: kNetral, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _tabItem('Sifat Naskah', Icons.label_outline, 0, _sifat.length),
          const SizedBox(width: 4),
          _tabItem('Pengelola', Icons.people_outline, 1, _peng.length),
          const SizedBox(width: 4),
          _tabItem('Kode Klasifikasi', Icons.account_tree_outlined, 2, _klas.length),
          const SizedBox(width: 4),
          _tabItem('Pegawai', Icons.badge_outlined, 3, _jumlahPeg),
        ]),
      );
    if (lebarMaks == null) return isi;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: lebarMaks),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: isi),
    );
  }

  Widget _tabItem(String teks, IconData ikon, int i, int jumlah) {
    final ya = _tab == i;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() {
          _tab = i;
          _tampil = _langkah;
          _cari.clear();
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: ya ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: ya
                ? const [BoxShadow(color: Color(0x140B2545), blurRadius: 6, offset: Offset(0, 1))]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ikon, size: 17, color: ya ? kBiru : kAbu),
            const SizedBox(width: 8),
            Text(teks,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: ya ? FontWeight.w700 : FontWeight.w600,
                    color: ya ? kTeks : kAbu)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: ya ? kNetral : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$jumlah',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: ya ? kBiruTua : kAbu)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _isi(bool sempit) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 72),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _kosong(Icons.error_outline, _error!,
          aksi: OutlinedButton(onPressed: _muat, child: const Text('Coba lagi')));
    }
    if (_klasAktif && !_klasSiap) {
      return _kosong(
        Icons.storage_outlined,
        KlasifikasiData.galat != null
            ? 'Gagal membaca tabel klasifikasi dari database:\n${KlasifikasiData.galat}\n\n'
                'Sementara itu form surat memakai daftar bawaan.'
            : 'Tabel kode klasifikasi belum ada atau masih kosong di database. Jalankan '
                'server/schema.sql lalu isi data klasifikasi di database MySQL. '
                'Sementara itu form surat memakai daftar bawaan.',
        aksi: OutlinedButton(onPressed: _muat, child: const Text('Muat ulang')),
      );
    }
    final data = _daftar;
    if (data.isEmpty) {
      final mencari = _cari.text.trim().isNotEmpty;
      return _kosong(
        Icons.inbox_outlined,
        mencari
            ? 'Tidak ada data yang cocok dengan pencarian.'
            : 'Belum ada ${_namaJenis.toLowerCase()}.',
        aksi: mencari
            ? null
            : FilledButton.icon(
                onPressed: () => _buka(),
                icon: const Icon(Icons.add, size: 18),
                label: Text('Tambah ${_namaJenis.toLowerCase()}'),
              ),
      );
    }
    final tampil = _klasAktif && data.length > _tampil ? data.sublist(0, _tampil) : data;
    final kolomA = _klasAktif ? (sempit ? 112.0 : 150.0) : (sempit ? 64.0 : 110.0);
    const kolomAksi = 96.0;
    const gayaHead = TextStyle(
        fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: kAbu);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: const Color(0xFFF8FAFC),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(children: [
          SizedBox(width: kolomA, child: Text(_punyaKode ? 'KODE' : 'NO.', style: gayaHead)),
          Expanded(child: Text(_tab == 1 ? 'NAMA PENGELOLA' : 'NAMA', style: gayaHead)),
          const SizedBox(
            width: kolomAksi,
            child: Text('AKSI', textAlign: TextAlign.right, style: gayaHead),
          ),
        ]),
      ),
      const Divider(),
      for (var i = 0; i < tampil.length; i++) ...[
        if (i > 0) const Divider(),
        _baris(i + 1, tampil[i], kolomA, kolomAksi),
      ],
      const Divider(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(children: [
          Expanded(
            child: Text(
              tampil.length < data.length
                  ? 'Menampilkan ${tampil.length} dari ${data.length} data'
                  : '${data.length} data',
              style: const TextStyle(fontSize: 12.5, color: kAbu),
            ),
          ),
          if (tampil.length < data.length)
            OutlinedButton(
              onPressed: () => setState(() => _tampil += _langkah),
              child: const Text('Tampilkan lebih banyak'),
            ),
        ]),
      ),
    ]);
  }

  Widget _baris(int no, Map<String, dynamic> m, double kolomA, double kolomAksi) {
    final nama = (m['nama'] ?? '').toString().trim();
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [
          SizedBox(
            width: kolomA,
            child: _punyaKode
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: kolomA - 12),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                          color: kNetral, borderRadius: BorderRadius.circular(8)),
                      child: Text('${m['kode'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800, color: kBiruTua)),
                    ),
                  )
                : Text('$no',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600, color: kAbu)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: nama.isEmpty
                  ? const Text('Tanpa nama',
                      style: TextStyle(
                          fontSize: 14, fontStyle: FontStyle.italic, color: kAbu))
                  : Text(nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600, color: kTeks)),
            ),
          ),
          SizedBox(
            width: kolomAksi,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                tooltip: 'Ubah',
                visualDensity: VisualDensity.compact,
                onPressed: () => _buka(data: m),
                icon: const Icon(Icons.edit_outlined, size: 20, color: kSlate),
              ),
              IconButton(
                tooltip: 'Hapus',
                visualDensity: VisualDensity.compact,
                onPressed: () => _hapus(m),
                icon: const Icon(Icons.delete_outline, size: 20, color: kMerah),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _kosong(IconData ikon, String teks, {Widget? aksi}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
        child: Column(children: [
          Icon(ikon, size: 44, color: const Color(0xFF9AAEC7)),
          const SizedBox(height: 12),
          Text(teks, textAlign: TextAlign.center, style: const TextStyle(color: kAbu)),
          if (aksi != null) ...[const SizedBox(height: 16), aksi],
        ]),
      );
}

/// Dialog tambah / ubah satu data referensi.
class _FormRefDialog extends StatefulWidget {
  final String tabel;
  final Map<String, dynamic>? data;
  const _FormRefDialog({required this.tabel, this.data});
  @override
  State<_FormRefDialog> createState() => _FormRefDialogState();
}

class _FormRefDialogState extends State<_FormRefDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _kode =
      TextEditingController(text: (widget.data?['kode'] ?? '').toString());
  late final TextEditingController _nama =
      TextEditingController(text: (widget.data?['nama'] ?? '').toString());
  bool _saving = false;
  String? _error;

  bool get _edit => widget.data != null;
  bool get _sifat => widget.tabel == 'sifat_naskah';

  @override
  void dispose() {
    _kode.dispose();
    _nama.dispose();
    super.dispose();
  }

  String? _wajib(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  Future<void> _simpan() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final nilai = _sifat
          ? {'kode': _kode.text.trim(), 'nama': _nama.text.trim()}
          : {'nama': _nama.text.trim()};
      if (_edit) {
        await RefService.ubah(widget.tabel, widget.data!['id'] as int, nilai);
      } else {
        await RefService.tambah(widget.tabel, nilai);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.code == 'DUPLICATE' ? 'Data ini sudah ada.' : 'Gagal menyimpan: ${e.message}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Gagal menyimpan: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final judul = _sifat ? 'Sifat Naskah' : 'Pengelola';
    return AlertDialog(
      title: Text(_edit ? 'Ubah $judul' : 'Tambah $judul',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_sifat) ...[
                TextFormField(
                  controller: _kode,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Kode', helperText: 'Kode singkat yang tampil di daftar surat'),
                  validator: _wajib,
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _nama,
                autofocus: !_sifat,
                decoration: InputDecoration(
                    labelText: _sifat ? 'Nama (opsional)' : 'Nama Pengelola'),
                validator: _sifat ? null : _wajib,
                onFieldSubmitted: (_) {
                  if (!_saving) _simpan();
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: const TextStyle(color: kMerah, fontSize: 12.5)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _simpan,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }
}

/// Dialog tambah / ubah satu kode klasifikasi. Saat ubah, hanya nama yang boleh diganti
/// (kode dikunci karena surat lama menyimpan kodenya sebagai teks).
class _FormKlasDialog extends StatefulWidget {
  final Map<String, dynamic>? data;
  const _FormKlasDialog({this.data});
  @override
  State<_FormKlasDialog> createState() => _FormKlasDialogState();
}

class _FormKlasDialogState extends State<_FormKlasDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _kode =
      TextEditingController(text: (widget.data?['kode'] ?? '').toString());
  late final TextEditingController _nama =
      TextEditingController(text: (widget.data?['nama'] ?? '').toString());
  bool _saving = false;
  String? _error;

  bool get _edit => widget.data != null;

  @override
  void dispose() {
    _kode.dispose();
    _nama.dispose();
    super.dispose();
  }

  String? _cekKode(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Wajib diisi';
    if (!KlasifikasiData.formatKodeBenar(t)) return 'Gunakan angka dipisah titik, contoh: 400.7.1';
    if (KlasifikasiData.cari(t) != null) return 'Kode ini sudah ada';
    return null;
  }

  String? _wajib(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  Future<void> _simpan() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_edit) {
        await KlasifikasiData.ubahNama(widget.data!['id'] as int, _nama.text);
      } else {
        await KlasifikasiData.tambah(_kode.text, _nama.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.code == 'DUPLICATE' ? 'Kode ini sudah ada.' : 'Gagal menyimpan: ${e.message}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Gagal menyimpan: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_edit ? 'Ubah Kode Klasifikasi' : 'Tambah Kode Klasifikasi',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
        content: SizedBox(
          width: 440,
          child: Form(
            key: _key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _kode,
                  enabled: !_edit,
                  autofocus: !_edit,
                  decoration: InputDecoration(
                    labelText: 'Kode',
                    helperText: _edit
                        ? 'Kode tidak bisa diubah. Hapus lalu tambah baru bila salah.'
                        : 'Contoh: 400.7.1. Nomor surat dihitung per kode ini.',
                    helperMaxLines: 2,
                  ),
                  validator: _edit ? null : _cekKode,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nama,
                  autofocus: _edit,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Nama klasifikasi'),
                  validator: _wajib,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: const TextStyle(color: kMerah, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _saving ? null : _simpan,
            child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
          ),
        ],
      );
}