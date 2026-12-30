import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'api.dart';

/// Satu baris kode klasifikasi arsip, misalnya "400.7.1" - "Pelayanan Kesehatan ...".
class Klasifikasi {
  final int? id; // id di database; null bila dibaca dari berkas cadangan (assets)
  final String kode, nama;
  final int urutan; // posisi pada daftar yang sudah diurutkan menurut hierarki kode
  final int kedalaman; // jumlah titik pada kode: "400" = 0, "400.7" = 1, "400.7.1" = 2
  final String _kodeKecil, _namaKecil;

  Klasifikasi(this.kode, this.nama, this.urutan, {this.id})
      : kedalaman = '.'.allMatches(kode).length,
        _kodeKecil = kode.toLowerCase(),
        _namaKecil = nama.toLowerCase();
}

/// Daftar kode klasifikasi (000 sampai 900.1.15.4).
/// Sumber utama: tabel `klasifikasi` di MySQL (bisa ditambah dari halaman Data Referensi).
/// Bila tabel belum dibuat atau masih kosong, dipakai berkas cadangan assets/klasifikasi.json.
class KlasifikasiData {
  static List<Klasifikasi> _semua = const [];
  static Map<String, Klasifikasi> _peta = const {};
  static Future<void>? _pemuat;
  static bool _dariDatabase = false;
  static String? _galat;

  /// Seluruh kode, urut menurut hierarki.
  static List<Klasifikasi> get semua => _semua;

  /// True bila daftar dibaca dari database (jadi bisa diubah dari aplikasi).
  static bool get dariDatabase => _dariDatabase;

  /// Pesan error terakhir saat membaca tabel klasifikasi (null bila tidak ada).
  static String? get galat => _galat;

  /// Aman dipanggil berkali-kali; daftar hanya dibaca sekali.
  static Future<void> muat() => _pemuat ??= _baca();

  /// Baca ulang dari database, dipakai setelah ada kode yang ditambah, diubah, atau dihapus.
  static Future<void> muatUlang() {
    _pemuat = null;
    return muat();
  }

  /// "400.7.1" dibandingkan angka per angka: 400.7.2 sebelum 400.7.10.
  static int _bandingKode(String a, String b) {
    final x = a.split('.'), y = b.split('.');
    for (var i = 0; i < x.length && i < y.length; i++) {
      final p = int.tryParse(x[i]), q = int.tryParse(y[i]);
      final c = (p != null && q != null) ? p.compareTo(q) : x[i].compareTo(y[i]);
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  static Future<void> _baca() async {
    var mentah = <({int? id, String kode, String nama})>[];
    var dbAda = false;
    _galat = null;
    try {
      final rows = await api.get('/referensi/klasifikasi') as List;
      for (final row in rows) {
        final r = Map<String, dynamic>.from(row as Map);
        final kode = ((r['kode'] ?? '') as String).trim();
        if (kode.isEmpty) continue;
        mentah.add((
          id: r['id'] as int,
          kode: kode,
          nama: ((r['nama'] ?? '') as String).trim(),
        ));
      }
      dbAda = mentah.isNotEmpty;
    } catch (e) {
      // tabel belum dibuat / gagal diakses: pakai berkas cadangan
      _galat = e.toString();
      mentah = [];
    }

    if (!dbAda) {
      final teks = await rootBundle.loadString('assets/klasifikasi.json');
      final list = jsonDecode(teks) as List;
      mentah = [
        for (final e in list) (id: null, kode: (e[0] as String).trim(), nama: (e[1] as String).trim()),
      ];
    }

    mentah.sort((a, b) => _bandingKode(a.kode, b.kode));
    final hasil = <Klasifikasi>[
      for (var i = 0; i < mentah.length; i++)
        Klasifikasi(mentah[i].kode, mentah[i].nama, i, id: mentah[i].id),
    ];
    _semua = hasil;
    _peta = {for (final k in hasil) k.kode: k};
    _dariDatabase = dbAda;
  }

  // ------------------------------------------------------------- kelola data

  static final _format = RegExp(r'^\d+(\.\d+)*$');

  /// Kode harus berupa angka dipisah titik, contoh: 400.7.1
  static bool formatKodeBenar(String kode) => _format.hasMatch(kode.trim());

  static Future<void> tambah(String kode, String nama) async {
    await api.post('/referensi/klasifikasi', {'kode': kode.trim(), 'nama': nama.trim()});
    await muatUlang();
  }

  /// Hanya nama yang bisa diubah; kode dikunci supaya surat lama tidak tertinggal.
  static Future<void> ubahNama(int id, String nama) async {
    await api.patch('/referensi/klasifikasi/$id', {'nama': nama.trim()});
    await muatUlang();
  }

  static Future<void> hapus(int id) async {
    await api.delete('/referensi/klasifikasi/$id');
    await muatUlang();
  }

  // ---------------------------------------------------------------- pencarian

  /// Cari persis berdasarkan kode; null bila tidak ada di daftar.
  static Klasifikasi? cari(String kode) => _peta[kode.trim()];

  static final _mirip = RegExp(r'^[0-9.]+$');

  /// Saran untuk teks yang diketik.
  /// - Kosong: sepuluh golongan utama (000, 100, ... 900).
  /// - Hanya angka/titik (mis. "400" atau "400.7"): kode yang diawali teks itu, kode induk lebih dulu.
  /// - Selain itu (mis. "perjalanan dinas"): kata-kata itu dicari pada nama dan kode.
  static List<Klasifikasi> saring(String teks, {int batas = 50}) {
    final q = teks.trim().toLowerCase();
    if (q.isEmpty) return _semua.where((k) => k.kedalaman == 0).toList();

    List<Klasifikasi> hasil;
    if (_mirip.hasMatch(q)) {
      hasil = _semua.where((k) => k._kodeKecil.startsWith(q)).toList();
      if (hasil.isEmpty) hasil = _semua.where((k) => k._kodeKecil.contains(q)).toList();
      // kode induk (lebih pendek) tampil lebih dulu; sama panjang tetap urut daftar asli
      hasil.sort((a, b) {
        final c = a.kedalaman.compareTo(b.kedalaman);
        return c != 0 ? c : a.urutan.compareTo(b.urutan);
      });
    } else {
      final kata = q.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
      hasil = _semua
          .where((k) => kata.every((w) => k._namaKecil.contains(w) || k._kodeKecil.contains(w)))
          .toList();
    }
    return hasil.length > batas ? hasil.sublist(0, batas) : hasil;
  }
}