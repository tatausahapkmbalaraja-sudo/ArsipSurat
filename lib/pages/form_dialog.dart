import 'package:flutter/material.dart';
import '../config.dart';
import '../klasifikasi.dart';
import '../models/surat.dart';
import '../pegawai.dart';
import '../services.dart';
import '../ui.dart';
import 'combo_field.dart';
import 'klasifikasi_field.dart';

/// Hasil: null jika dibatalkan; jika disimpan, daftar nilai baru yang masuk ke data referensi.
Future<List<String>?> bukaFormSurat(BuildContext context, {Surat? surat}) => showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FormSuratDialog(surat: surat),
    );

class FormSuratDialog extends StatefulWidget {
  final Surat? surat;

  /// Pegawai yang menginput (alur tanpa login). Null untuk edit oleh admin.
  final Pengisi? pengisi;
  const FormSuratDialog({super.key, this.surat, this.pengisi});
  @override
  State<FormSuratDialog> createState() => _FormSuratDialogState();
}

class _FormSuratDialogState extends State<FormSuratDialog> {
  final _key = GlobalKey<FormState>();
  final _sifat = TextEditingController();
  final _klas = TextEditingController();
  final _perihal = TextEditingController();
  final _ditujukan = TextEditingController();
  final _pengelola = TextEditingController();
  List<Map<String, dynamic>> _sifatList = [], _pengList = [];
  String? _nomorLabel;
  DateTime? _tgl, _diteruskan;
  bool _loading = true, _saving = false;
  String? _error;
  String? _kunciNomor; // kode|tanggal terakhir yang nomornya sudah ditanyakan
  int _permintaanNomor = 0; // penanda agar jawaban lama tidak menimpa jawaban baru

  bool get _edit => widget.surat != null;

  @override
  void initState() {
    super.initState();
    _klas.addListener(_kodeBerubah);
    _init();
  }

  @override
  void dispose() {
    _klas.removeListener(_kodeBerubah);
    for (final c in [_sifat, _klas, _perihal, _ditujukan, _pengelola]) {
      c.dispose();
    }
    super.dispose();
  }

  void _kodeBerubah() {
    if (_edit || _loading) return;
    _segarkanNomor();
  }

  /// Nomor surat bergantung pada kode klasifikasi persis (mis. 400.7.1) dan tahun tanggal surat.
  /// Dihitung ulang bila kode atau tahun berubah; ini hanya perkiraan,
  /// angka final ditentukan database saat disimpan.
  Future<void> _segarkanNomor() async {
    final kode = _klas.text.trim();
    final tgl = _tgl;
    if (tgl == null || KlasifikasiData.cari(kode) == null) {
      // kode belum sah atau tanggal kosong: nomor belum bisa diperkirakan
      _kunciNomor = null;
      _permintaanNomor++;
      if (_nomorLabel != null && mounted) setState(() => _nomorLabel = null);
      return;
    }
    final kunci = '$kode|${tgl.year}';
    if (kunci == _kunciNomor) return;
    _kunciNomor = kunci;
    final id = ++_permintaanNomor;
    try {
      final n = await SuratService.nomorBerikutnya(tgl, kode);
      if (mounted && id == _permintaanNomor) setState(() => _nomorLabel = n);
    } catch (_) {
      _kunciNomor = null;
      if (mounted && id == _permintaanNomor) setState(() => _nomorLabel = null);
    }
  }

  Future<void> _init() async {
    try {
      await KlasifikasiData.muat();
      _sifatList = await RefService.list('sifat_naskah');
      _pengList = await RefService.list('pengelola');
      final s = widget.surat;
      if (s != null) {
        _sifat.text = _sifatList
                .where((e) => e['kode'] == s.sifat)
                .map((e) => RefService.label('sifat_naskah', e))
                .firstOrNull ??
            s.sifat;
        _klas.text = s.klasifikasi;
        _perihal.text = s.perihal;
        _ditujukan.text = s.ditujukan;
        _pengelola.text = s.pengelola;
        _tgl = s.tanggalSurat;
        _diteruskan = s.tanggalDiteruskan;
        _nomorLabel = s.nomorLabel;
      } else {
        _tgl = DateTime.now();
        _nomorLabel = null; // terisi setelah kode klasifikasi dipilih
      }
    } catch (e) {
      _error = 'Gagal memuat data: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pilihTanggal(bool utama) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (utama ? _tgl : _diteruskan) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() => utama ? _tgl = d : _diteruskan = d);
    if (utama && !_edit) _segarkanNomor();
  }

  Future<void> _simpan() async {
    if (!_key.currentState!.validate()) return;
    if (_edit && _tgl!.year != widget.surat!.tahun) {
      setState(() => _error =
          'Tahun tanggal surat tidak boleh diubah (nomor urut terikat tahun ${widget.surat!.tahun}).');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final sifatId = RefService.idDariDaftar('sifat_naskah', _sifatList, _sifat.text);
      final pengId = RefService.idDariDaftar('pengelola', _pengList, _pengelola.text);
      if (sifatId == null || pengId == null) {
        setState(() => _error = 'Sifat naskah atau pengelola tidak ada di daftar. '
            'Pilih dari daftar; nilai baru ditambahkan oleh admin.');
        return;
      }
      await SuratService.simpan({
        'sifat_id': sifatId,
        'kode_klasifikasi': _klas.text.trim(),
        'tanggal_surat': isoTanggal(_tgl!),
        'perihal': _perihal.text.trim(),
        'ditujukan': _ditujukan.text.trim(),
        'pengelola_id': pengId,
        'tanggal_diteruskan': _diteruskan == null ? null : isoTanggal(_diteruskan!),
        if (!_edit && widget.pengisi != null) 'pengisi_id': widget.pengisi!.id,
      }, id: widget.surat?.id);
      if (mounted) Navigator.pop(context, <String>[]);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal menyimpan: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Dekorasi seragam: setiap kolom menyediakan satu baris keterangan (kosong bila tidak perlu)
  /// supaya tinggi semua kolom sama dan susunannya sejajar.
  Widget _label(String teks, bool wajib) => Text.rich(TextSpan(text: teks, children: [
        if (wajib)
          const TextSpan(
              text: ' *', style: TextStyle(color: kMerah, fontWeight: FontWeight.w700)),
      ]));

  InputDecoration _dekor(
    String label, {
    String? bantuan,
    String? petunjuk,
    Widget? akhir,
    bool terkunci = false,
    bool wajib = false,
  }) =>
      InputDecoration(
        label: _label(label, wajib),
        hintText: petunjuk,
        helperText: bantuan ?? ' ',
        helperMaxLines: 1,
        helperStyle: const TextStyle(fontSize: 11.5, color: kAbu),
        suffixIcon: akhir,
        filled: true,
        fillColor: terkunci ? kNetral : Colors.white,
      );

  Widget _nomor(String label, {String? bantuan}) => TextFormField(
        key: ValueKey('$label-$_nomorLabel'),
        readOnly: true,
        initialValue: _nomorLabel ?? '-',
        decoration: _dekor(label, bantuan: bantuan, terkunci: true),
      );

  Widget _tanggal(String label, DateTime? nilai, bool utama, {String? bantuan}) => TextFormField(
        key: ValueKey('$label-$nilai'),
        readOnly: true,
        initialValue: fmtTanggal(nilai),
        onTap: () => _pilihTanggal(utama),
        decoration: _dekor(
          label,
          petunjuk: 'dd-mm-yyyy',
          wajib: utama,
          bantuan: bantuan,
          akhir: const Icon(Icons.calendar_today, size: 20),
        ),
        validator: (_) => utama && nilai == null ? 'Wajib diisi' : null,
      );

  Widget _teks(String label, TextEditingController c, {bool wajib = true}) => TextFormField(
        controller: c,
        decoration: _dekor(label, wajib: wajib, bantuan: wajib ? null : 'Boleh dikosongkan'),
        validator: wajib ? _wajib : null,
      );

  String? _wajib(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
        child: _loading
            ? const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()))
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 12, 16),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: kBiruMuda, borderRadius: BorderRadius.circular(12)),
                      child: Icon(_edit ? Icons.edit_note : Icons.note_add_outlined, color: kBiru),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_edit ? 'Edit Surat Keluar' : 'Tambah Surat Keluar',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800, color: kTeks)),
                        const SizedBox(height: 2),
                        Text(
                          _edit
                              ? 'Ubah data surat yang sudah tersimpan'
                              : (widget.pengisi == null
                                  ? 'Isi data surat. Nomor dibuat otomatis saat disimpan.'
                                  : 'Pengisi: ${widget.pengisi!.nama} (${widget.pengisi!.keterangan}). '
                                      'Nomor dibuat otomatis saat disimpan.'),
                          style: const TextStyle(fontSize: 12.5, color: kAbu),
                        ),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: kAbu),
                    ),
                  ]),
                ),
                const Divider(),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                    child: Form(
                      key: _key,
                      child: LayoutBuilder(builder: (context, box) {
                        final dua = box.maxWidth >= 600;
                        // Satu baris = dua kolom sama lebar, sejajar di bagian atas.
                        Widget baris(List<Widget> anak) {
                          if (!dua) {
                            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              for (var i = 0; i < anak.length; i++) ...[
                                if (i > 0) const SizedBox(height: 14),
                                anak[i],
                              ],
                            ]);
                          }
                          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: anak[0]),
                            const SizedBox(width: 16),
                            Expanded(child: anak.length > 1 ? anak[1] : const SizedBox.shrink()),
                          ]);
                        }

                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          baris([
                            KlasifikasiField(controller: _klas, kodeAwal: widget.surat?.klasifikasi),
                            ComboField(
                              label: 'Sifat Naskah',
                              controller: _sifat,
                              options: _sifatList
                                  .map((e) => RefService.label('sifat_naskah', e))
                                  .toList(),
                            ),
                          ]),
                          const SizedBox(height: 14),
                          baris([
                            _tanggal('Tanggal Surat', _tgl, true),
                            _teks('Perihal Surat', _perihal),
                          ]),
                          const SizedBox(height: 14),
                          baris([
                            _nomor('Nomor Urut (otomatis)',
                                bantuan: _edit
                                    ? null
                                    : (_nomorLabel == null
                                        ? 'Pilih kode klasifikasi dulu'
                                        : 'Urutan untuk kode ${_klas.text.trim().split('.').first}, final saat disimpan')),
                            _nomor('Nomor Surat (otomatis)', bantuan: 'Sama dengan nomor urut'),
                          ]),
                          const SizedBox(height: 14),
                          baris([
                            _teks('Ditujukan', _ditujukan, wajib: false),
                            ComboField(
                              label: 'Pengelola',
                              controller: _pengelola,
                              options: _pengList
                                  .map((e) => RefService.label('pengelola', e))
                                  .toList(),
                            ),
                          ]),
                          const SizedBox(height: 14),
                          baris([
                            _tanggal('Tanggal Diteruskan', _diteruskan, false,
                                bantuan: 'Boleh dikosongkan'),
                          ]),
                        ]);
                      }),
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                    child: Text(_error!, style: const TextStyle(color: kMerah)),
                  ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: '*',
                              style: TextStyle(color: kMerah, fontWeight: FontWeight.w700)),
                          TextSpan(text: ' wajib diisi'),
                        ]),
                        style: TextStyle(fontSize: 12.5, color: kAbu),
                      ),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Batal'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _saving ? null : _simpan,
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(_saving ? 'Menyimpan...' : 'Simpan'),
                    ),
                  ]),
                ),
              ]),
      ),
    );
  }
}