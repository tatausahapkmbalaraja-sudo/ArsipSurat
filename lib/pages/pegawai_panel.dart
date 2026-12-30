import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart';
import '../config.dart';
import '../ui.dart';

/// Tab "Pegawai" di Data Referensi (khusus admin): tambah, ubah, nonaktifkan, dan hapus pegawai.
/// Data ini yang dipakai pegawai saat mengisi identitas (NIP untuk ASN, nama untuk non-ASN).
class PegawaiPanel extends StatefulWidget {
  final bool sempit;

  /// Dipanggil setelah daftar dimuat, untuk menampilkan jumlah pegawai di label tab.
  final ValueChanged<int> onJumlah;
  const PegawaiPanel({super.key, required this.sempit, required this.onJumlah});

  @override
  State<PegawaiPanel> createState() => PegawaiPanelState();
}

class PegawaiPanelState extends State<PegawaiPanel> {
  List<Map<String, dynamic>> _data = [];
  final _cari = TextEditingController();
  String? _jenis; // null = semua jenis
  bool? _aktif; // null = semua status
  bool _loading = true;
  String? _error;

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
      final rows = await api.get('/pegawai') as List;
      _data = [for (final r in rows) Map<String, dynamic>.from(r)];
      if (mounted) widget.onJumlah(_data.length);
    } catch (e) {
      _error = 'Gagal memuat data pegawai: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> get _tampil {
    final q = _cari.text.trim().toLowerCase();
    return _data.where((m) {
      if (_jenis != null && m['jenis'] != _jenis) return false;
      if (_aktif != null && (m['aktif'] == true) != _aktif) return false;
      if (q.isEmpty) return true;
      return '${m['nama'] ?? ''} ${m['nip'] ?? ''} ${m['jabatan'] ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();
  }

  void _pesan(String teks) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(teks)));

  /// Dipanggil tombol "Tambah Pegawai" di judul halaman.
  Future<void> tambah() => _buka();

  Future<void> _buka({Map<String, dynamic>? data}) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FormPegawaiDialog(data: data),
    );
    if (ok == true) {
      _pesan('Data pegawai disimpan');
      await _muat();
    }
  }

  Future<void> _ubahStatus(Map<String, dynamic> m) async {
    final baru = m['aktif'] != true;
    try {
      await api.patch('/pegawai/${m['id']}', {'aktif': baru});
      _pesan(baru ? 'Pegawai diaktifkan' : 'Pegawai dinonaktifkan');
      await _muat();
    } catch (e) {
      _pesan('Gagal mengubah status: $e');
    }
  }

  Future<void> _hapus(Map<String, dynamic> m) async {
    final nama = (m['nama'] ?? '').toString();
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus pegawai?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
        content: Text('"$nama" akan dihapus dari daftar pegawai. Surat yang pernah diinputnya '
            'tetap aman dan namanya tetap tercatat. Bila hanya pindah atau berhenti, '
            'lebih baik gunakan Nonaktifkan.'),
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
      await api.delete('/pegawai/${m['id']}');
      _pesan('Pegawai dihapus');
      await _muat();
    } catch (e) {
      _pesan('Gagal menghapus: $e');
    }
  }

  // ---------------------------------------------------------------- tampilan

  Widget _filter() {
    final sempit = widget.sempit;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
      child: Wrap(spacing: 12, runSpacing: 12, children: [
        SizedBox(
          width: sempit ? double.infinity : 300,
          child: TextField(
            controller: _cari,
            onChanged: (_) => setState(() {}),
            decoration: dekorIsian('Cari nama, NIP, atau jabatan',
                awal: const Icon(Icons.search, size: 20, color: kAbu)),
          ),
        ),
        SizedBox(
          width: sempit ? double.infinity : 170,
          child: DropdownButtonFormField<String?>(
            value: _jenis,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Jenis'),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('Semua jenis')),
              DropdownMenuItem<String?>(value: 'ASN', child: Text('ASN')),
              DropdownMenuItem<String?>(value: 'NonASN', child: Text('Non-ASN')),
            ],
            onChanged: (v) => setState(() => _jenis = v),
          ),
        ),
        SizedBox(
          width: sempit ? double.infinity : 170,
          child: DropdownButtonFormField<bool?>(
            value: _aktif,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Status'),
            items: const [
              DropdownMenuItem<bool?>(value: null, child: Text('Semua status')),
              DropdownMenuItem<bool?>(value: true, child: Text('Aktif')),
              DropdownMenuItem<bool?>(value: false, child: Text('Nonaktif')),
            ],
            onChanged: (v) => setState(() => _aktif = v),
          ),
        ),
      ]),
    );
  }

  Widget _chip(String teks, Color latar, Color huruf) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(999)),
        child: Text(teks,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: huruf)),
      );

  Widget _baris(int no, Map<String, dynamic> m) {
    final sempit = widget.sempit;
    final aktif = m['aktif'] == true;
    final asn = m['jenis'] == 'ASN';
    final jabatan = (m['jabatan'] ?? '').toString().trim();
    final nip = (m['nip'] ?? '').toString();
    final sub = [
      if (sempit) (asn ? 'ASN' : 'Non-ASN'),
      if (sempit && nip.isNotEmpty) nip,
      if (jabatan.isNotEmpty) jabatan,
      if (sempit && !aktif) 'Nonaktif',
    ].join(' · ');
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [
          if (!sempit)
            SizedBox(
              width: 44,
              child: Text('$no',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600, color: kAbu)),
            ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((m['nama'] ?? '').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: aktif ? kTeks : kAbu)),
                if (sub.isNotEmpty)
                  Text(sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: kAbu)),
              ]),
            ),
          ),
          if (!sempit) ...[
            SizedBox(
              width: 100,
              child: Align(
                alignment: Alignment.centerLeft,
                child: asn
                    ? _chip('ASN', kNetral, kBiruTua)
                    : _chip('Non-ASN', const Color(0xFFFFF3E0), const Color(0xFF8A4B00)),
              ),
            ),
            SizedBox(
              width: 170,
              child: Text(nip.isEmpty ? '-' : nip,
                  style: const TextStyle(fontSize: 13.5, color: kTeks)),
            ),
            SizedBox(
              width: 100,
              child: Align(
                alignment: Alignment.centerLeft,
                child: aktif
                    ? _chip('Aktif', const Color(0xFFE3F4E8), const Color(0xFF1B5E32))
                    : _chip('Nonaktif', const Color(0xFFEDEFF3), kAbu),
              ),
            ),
          ],
          SizedBox(
            width: 132,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                tooltip: 'Ubah',
                visualDensity: VisualDensity.compact,
                onPressed: () => _buka(data: m),
                icon: const Icon(Icons.edit_outlined, size: 20, color: kSlate),
              ),
              IconButton(
                tooltip: aktif ? 'Nonaktifkan' : 'Aktifkan',
                visualDensity: VisualDensity.compact,
                onPressed: () => _ubahStatus(m),
                icon: Icon(aktif ? Icons.person_off_outlined : Icons.person_add_alt_1_outlined,
                    size: 20, color: kSlate),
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

  @override
  Widget build(BuildContext context) {
    const gayaHead = TextStyle(
        fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: kAbu);
    final sempit = widget.sempit;
    Widget isi;
    if (_loading) {
      isi = const Padding(
        padding: EdgeInsets.symmetric(vertical: 72),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_error != null) {
      isi = Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Text(_error!, style: const TextStyle(color: kMerah)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _muat, child: const Text('Coba lagi')),
        ]),
      );
    } else {
      final data = _tampil;
      if (data.isEmpty) {
        isi = Padding(
          padding: const EdgeInsets.all(48),
          child: Center(
            child: Text(
                _data.isEmpty
                    ? 'Belum ada pegawai. Klik "Tambah Pegawai" untuk memulai.'
                    : 'Tidak ada pegawai yang cocok dengan filter.',
                style: const TextStyle(color: kAbu)),
          ),
        );
      } else {
        final aktifJumlah = data.where((m) => m['aktif'] == true).length;
        isi = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(children: [
              if (!sempit) const SizedBox(width: 44, child: Text('NO.', style: gayaHead)),
              const Expanded(flex: 3, child: Text('NAMA', style: gayaHead)),
              if (!sempit) ...const [
                SizedBox(width: 100, child: Text('JENIS', style: gayaHead)),
                SizedBox(width: 170, child: Text('NIP', style: gayaHead)),
                SizedBox(width: 100, child: Text('STATUS', style: gayaHead)),
              ],
              const SizedBox(
                  width: 132,
                  child: Text('AKSI', textAlign: TextAlign.right, style: gayaHead)),
            ]),
          ),
          const Divider(),
          for (var i = 0; i < data.length; i++) ...[
            if (i > 0) const Divider(),
            _baris(i + 1, data[i]),
          ],
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Text(
              data.length < _data.length
                  ? '${data.length} dari ${_data.length} pegawai ($aktifJumlah aktif)'
                  : '${data.length} pegawai ($aktifJumlah aktif)',
              style: const TextStyle(fontSize: 12.5, color: kAbu),
            ),
          ),
        ]);
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _filter(),
      const Divider(),
      isi,
    ]);
  }
}

/// Dialog tambah / ubah satu pegawai.
class _FormPegawaiDialog extends StatefulWidget {
  final Map<String, dynamic>? data;
  const _FormPegawaiDialog({this.data});
  @override
  State<_FormPegawaiDialog> createState() => _FormPegawaiDialogState();
}

class _FormPegawaiDialogState extends State<_FormPegawaiDialog> {
  final _key = GlobalKey<FormState>();
  late bool _asn = widget.data == null ? true : widget.data!['jenis'] == 'ASN';
  late final _nip = TextEditingController(text: (widget.data?['nip'] ?? '').toString());
  late final _nama = TextEditingController(text: (widget.data?['nama'] ?? '').toString());
  late final _jabatan = TextEditingController(text: (widget.data?['jabatan'] ?? '').toString());
  bool _saving = false;
  String? _error;

  bool get _edit => widget.data != null;

  @override
  void dispose() {
    _nip.dispose();
    _nama.dispose();
    _jabatan.dispose();
    super.dispose();
  }

  Widget _label(String teks, {bool wajib = true}) => Text.rich(TextSpan(text: teks, children: [
        if (wajib)
          const TextSpan(
              text: ' *', style: TextStyle(color: kMerah, fontWeight: FontWeight.w700)),
      ]));

  Future<void> _simpan() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final jabatan = _jabatan.text.trim();
    final payload = {
      'jenis': _asn ? 'ASN' : 'NonASN',
      'nip': _asn ? _nip.text.trim() : null,
      'nama': _nama.text.trim(),
      'jabatan': jabatan.isEmpty ? null : jabatan,
    };
    try {
      if (_edit) {
        await api.patch('/pegawai/${widget.data!['id']}', payload);
      } else {
        await api.post('/pegawai', payload);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.code == 'DUPLICATE'
              ? 'NIP ini sudah terdaftar pada pegawai lain.'
              : 'Gagal menyimpan: ${e.message}';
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
        title: Text(_edit ? 'Ubah Pegawai' : 'Tambah Pegawai',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
        content: SizedBox(
          width: 440,
          child: Form(
            key: _key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerLeft, child: _label('Jenis pegawai')),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('ASN')),
                      ButtonSegment(value: false, label: Text('Non-ASN')),
                    ],
                    selected: {_asn},
                    onSelectionChanged: (s) => setState(() => _asn = s.first),
                  ),
                  const SizedBox(height: 16),
                  if (_asn) ...[
                    TextFormField(
                      controller: _nip,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(18),
                      ],
                      decoration: InputDecoration(label: _label('NIP'), helperText: '18 digit'),
                      validator: (v) => (v ?? '').trim().length == 18 ? null : 'NIP harus 18 digit',
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    controller: _nama,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(label: _label('Nama lengkap (beserta gelar)')),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _jabatan,
                    decoration: InputDecoration(label: _label('Jabatan', wajib: false)),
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