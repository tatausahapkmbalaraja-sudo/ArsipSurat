import 'api.dart';

/// Pegawai yang sedang menginput surat (dipilih di halaman Identitas).
class Pengisi {
  final int id;
  final String nama;
  final bool asn;
  final String? jabatan;
  const Pengisi({required this.id, required this.nama, required this.asn, this.jabatan});

  String get keterangan => asn ? 'ASN' : 'Non-ASN';

  factory Pengisi.dariMap(Map<String, dynamic> m, {required bool asn}) => Pengisi(
        id: m['id'] as int,
        nama: ((m['nama'] ?? '') as String).trim(),
        asn: asn,
        jabatan: (m['jabatan'] as String?)?.trim(),
      );
}

/// Pencarian pegawai lewat fungsi database, supaya daftar lengkap (beserta NIP) tidak terbuka.
class PegawaiService {
  /// Pengisi terakhir yang dipilih pada sesi ini (hanya di memori).
  static Pengisi? saatIni;

  /// Cari pegawai ASN berdasarkan NIP (18 digit). Null bila tidak ditemukan.
  static Future<Pengisi?> cekNip(String nip) async {
    final digit = nip.replaceAll(RegExp(r'\D'), '');
    if (digit.length != 18) return null;
    final row = await api.get('/pegawai/cek-nip', query: {'nip': digit});
    if (row == null) return null;
    return Pengisi.dariMap(Map<String, dynamic>.from(row as Map), asn: true);
  }

  /// Saran nama pegawai non-ASN dari beberapa huruf yang diketik (minimal 2 huruf).
  static Future<List<Pengisi>> cariNonAsn(String q) async {
    final t = q.trim();
    if (t.length < 2) return [];
    final rows = await api.get('/pegawai/cari-nonasn', query: {'q': t}) as List;
    return [
      for (final r in rows) Pengisi.dariMap(Map<String, dynamic>.from(r as Map), asn: false),
    ];
  }
}