import 'package:intl/intl.dart';

class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api',
  );
  static const namaPuskesmas = '[PUSKESMAS BALARAJA]';
}

const namaBulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

String fmtTanggal(DateTime? d) => d == null ? '' : DateFormat('dd-MM-yyyy').format(d);
String isoTanggal(DateTime d) => DateFormat('yyyy-MM-dd').format(d);