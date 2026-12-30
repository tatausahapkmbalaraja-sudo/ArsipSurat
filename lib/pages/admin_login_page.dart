import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

/// Masuk khusus admin (akun dibuat dari server). Tidak ada pendaftaran.
class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});
  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final _key = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _loading = false, _lihat = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _masuk() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await api.signInWithPassword(email: _email.text.trim(), password: _sandi.text);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal masuk: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _wajib(String? v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Masuk Admin')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kGaris),
                ),
                child: Form(
                  key: _key,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Halaman Admin',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kTeks)),
                    const SizedBox(height: 4),
                    const Text('Untuk mengubah atau menghapus surat dan mengelola data referensi.',
                        style: TextStyle(fontSize: 13, color: kAbu)),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email admin'),
                      validator: _wajib,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _sandi,
                      obscureText: !_lihat,
                      onFieldSubmitted: (_) => _masuk(),
                      decoration: InputDecoration(
                        labelText: 'Kata sandi',
                        suffixIcon: IconButton(
                          tooltip: _lihat ? 'Sembunyikan' : 'Tampilkan',
                          onPressed: () => setState(() => _lihat = !_lihat),
                          icon: Icon(_lihat ? Icons.visibility_off : Icons.visibility, size: 20),
                        ),
                      ),
                      validator: _wajib,
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!, style: const TextStyle(color: kMerah, fontSize: 13)),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _masuk,
                      child: Text(_loading ? 'Memproses...' : 'Masuk'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}