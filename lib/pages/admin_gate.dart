import 'package:flutter/material.dart';
import '../api.dart';
import 'admin_login_page.dart';
import 'shell.dart';

/// Pintu ke area admin: belum masuk -> halaman masuk, sudah masuk -> menu admin (Shell).
class AdminGate extends StatelessWidget {
  const AdminGate({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
        stream: api.onAuthChange,
        builder: (context, _) =>
            api.isAuthenticated ? const Shell() : const AdminLoginPage(),
      );
}