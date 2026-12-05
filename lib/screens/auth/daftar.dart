import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../lengkapi_profil.dart';

/// ==========================================================================
///  MIGRACARE — Halaman Buat Akun (Registrasi)
///  File: lib/screens/daftar.dart
/// ==========================================================================

abstract class _Dr {
  static const Color bg = Color(0xFFFAF4EA);
  static const Color button = Color(0xFFD69348);
  static const Color textDark = Color(0xFF33261A);
  static const Color textGrey = Color(0xFF9C948A);
  static const Color outline = Color(0xFFE5DCCB);
}

class DaftarPage extends StatefulWidget {
  const DaftarPage({super.key});

  @override
  State<DaftarPage> createState() => _DaftarPageState();
}

class _DaftarPageState extends State<DaftarPage> {
  final _formKey = GlobalKey<FormState>();
  final _namaC = TextEditingController();
  final _usernameC = TextEditingController();
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();
  final _konfirmasiC = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureKonfirmasi = true;
  bool _setuju = false;
  bool _loading = false;

  @override
  void dispose() {
    _namaC.dispose();
    _usernameC.dispose();
    _emailC.dispose();
    _passwordC.dispose();
    _konfirmasiC.dispose();
    super.dispose();
  }

  // ---------------- VALIDASI ----------------
  String? _validasiNama(String? v) {
    if (v == null || v.trim().isEmpty) return 'Nama lengkap wajib diisi';
    if (v.trim().length < 3) return 'Nama minimal 3 karakter';
    return null;
  }

  String? _validasiUsername(String? v) {
    if (v == null || v.trim().isEmpty) return 'Username wajib diisi';
    if (v.trim().contains(' ')) return 'Username tidak boleh mengandung spasi';
    if (v.trim().length < 4) return 'Username minimal 4 karakter';
    return null;
  }

  String? _validasiEmail(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email wajib diisi';
    final pattern = RegExp(r'^[\w\.\-+]+@([\w\-]+\.)+[\w\-]{2,}$');
    if (!pattern.hasMatch(v.trim())) return 'Format email tidak valid';
    return null;
  }

  String? _validasiPassword(String? v) {
    if (v == null || v.isEmpty) return 'Password wajib diisi';
    if (v.length < 6) return 'Password minimal 6 karakter';
    return null;
  }

  String? _validasiKonfirmasi(String? v) {
    if (v == null || v.isEmpty) return 'Konfirmasi password wajib diisi';
    if (v != _passwordC.text) return 'Konfirmasi password tidak sama';
    return null;
  }

  String _pesanError(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'Email sudah terdaftar. Silakan masuk';
      case 'invalid-email':
        return 'Format email tidak valid';
      case 'weak-password':
        return 'Password terlalu lemah, minimal 6 karakter';
      case 'network-request-failed':
        return 'Tidak ada koneksi internet';
      default:
        return 'Gagal mendaftar ($code)';
    }
  }

  void _showSnack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(m),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _Dr.textDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
  }

  // ---------------- DAFTAR ----------------
  Future<void> _daftar() async {
    if (!_setuju) {
      _showSnack('Centang "Saya menyetujui syarat dan ketentuan" dulu ya.');
      return;
    }
    if (!_formKey.currentState!.validate()) {
      _showSnack('Periksa kembali data yang diisi.');
      return;
    }

    setState(() => _loading = true);
    try {
      final email = _emailC.text.trim();
      final password = _passwordC.text;

      // 1. Buat akun Firebase Auth
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;

      // 2. Simpan profil awal + ROLE ke Firestore
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'role': 'pasien', // default semua pendaftar
        'akun': {
          'namaLengkap': _namaC.text.trim(),
          'username': _usernameC.text.trim(),
          'email': email,
          'dibuatPada': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));

      if (!mounted) return;

      // 3. Dialog sukses
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFFDF3D7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Color(0xFFC99A2C),
                  size: 32,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Akun Berhasil Dibuat!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _Dr.textDark,
                ),
              ),
            ],
          ),
          content: const Text(
            'Selamat bergabung di MigraCare. Lengkapi profil Anda untuk memulai.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.5, color: _Dr.textGrey),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            SizedBox(
              width: 160,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _Dr.button,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Lanjutkan',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );

      if (!mounted) return;

      // 4. Lanjut onboarding
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LengkapiProfilPage()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) _showSnack(_pesanError(e.code));
    } catch (e) {
      if (mounted) _showSnack('ERROR: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Dr.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: _Dr.textDark,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Buat Akun MigraCare',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _Dr.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Isi data di bawah ini untuk membuat akun baru',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: _Dr.textDark,
                  ),
                ),
                const SizedBox(height: 28),

                _label('Nama Lengkap'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _namaC,
                  textCapitalization: TextCapitalization.words,
                  validator: _validasiNama,
                  style: const TextStyle(fontSize: 13, color: _Dr.textDark),
                  decoration: _inputDecoration('Masukkan nama lengkap'),
                ),
                const SizedBox(height: 18),

                _label('Username'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _usernameC,
                  validator: _validasiUsername,
                  style: const TextStyle(fontSize: 13, color: _Dr.textDark),
                  decoration: _inputDecoration('Masukkan username'),
                ),
                const SizedBox(height: 18),

                _label('Email'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailC,
                  keyboardType: TextInputType.emailAddress,
                  validator: _validasiEmail,
                  style: const TextStyle(fontSize: 13, color: _Dr.textDark),
                  decoration: _inputDecoration('Masukkan email'),
                ),
                const SizedBox(height: 18),

                _label('Password'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _passwordC,
                  obscureText: _obscurePassword,
                  validator: _validasiPassword,
                  style: const TextStyle(fontSize: 13, color: _Dr.textDark),
                  decoration: _inputDecoration('Buat password').copyWith(
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: _Dr.textGrey,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                _label('Konfirmasi Password'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _konfirmasiC,
                  obscureText: _obscureKonfirmasi,
                  validator: _validasiKonfirmasi,
                  style: const TextStyle(fontSize: 13, color: _Dr.textDark),
                  decoration: _inputDecoration('Konfirmasi password').copyWith(
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => _obscureKonfirmasi = !_obscureKonfirmasi,
                      ),
                      icon: Icon(
                        _obscureKonfirmasi
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: _Dr.textGrey,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    SizedBox(
                      height: 24,
                      width: 24,
                      child: Checkbox(
                        value: _setuju,
                        onChanged: (v) => setState(() => _setuju = v ?? false),
                        activeColor: _Dr.button,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        side: const BorderSide(color: _Dr.outline, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Saya menyetujui syarat dan ketentuan',
                        style: TextStyle(fontSize: 12.5, color: _Dr.textDark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _daftar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _Dr.button,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _Dr.button.withValues(
                        alpha: 0.6,
                      ),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Daftar',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String teks) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      teks,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: _Dr.textDark,
      ),
    ),
  );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13, color: _Dr.textGrey),
    errorStyle: const TextStyle(fontSize: 11, color: Color(0xFFC0392B)),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _Dr.outline),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _Dr.button, width: 1.4),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFC0392B), width: 1.4),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFC0392B)),
    ),
  );
}
