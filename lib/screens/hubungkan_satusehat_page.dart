import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/satusehat_service.dart';

class HubungkanSatusehatPage extends StatefulWidget {
  const HubungkanSatusehatPage({super.key});

  @override
  State<HubungkanSatusehatPage> createState() => _HubungkanSatusehatPageState();
}

class _HubungkanSatusehatPageState extends State<HubungkanSatusehatPage> {
  final _formKey = GlobalKey<FormState>();
  final _nikC = TextEditingController();
  final _namaC = TextEditingController();
  final _alamatC = TextEditingController();
  final _kotaC = TextEditingController();
  final _provinsiC = TextEditingController();
  final _kodePosC = TextEditingController();
  final _noHpC = TextEditingController();

  DateTime? _tglLahir;
  String _gender = 'female';
  String _marital = 'S';
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_nikC, _namaC, _alamatC, _kotaC, _provinsiC, _kodePosC, _noHpC]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pilihTanggal() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _tglLahir = d);
  }

  String _formatTanggal(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    int? maxLen,
    bool wajib = true,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        controller: c,
        keyboardType: keyboard,
        inputFormatters: formatters,
        maxLength: maxLen,
        validator: validator ??
            (wajib
                ? (v) => (v == null || v.trim().isEmpty) ? '$label wajib diisi' : null
                : null),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
      ),
    );
  }

  Future<void> _hubungkan() async {
    if (!_formKey.currentState!.validate()) return;
    if (_tglLahir == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih tanggal lahir dulu')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final nik = _nikC.text.trim();

      // 1) Cek dulu: NIK ini sudah punya IHS atau belum
      String? ihs = await SatuSehatService.cekIhsByNik(nik);

      // 2) Belum terdaftar → daftarkan pasien baru
      if (ihs == null) {
        ihs = await SatuSehatService.daftarkanPasien(
          nik: nik,
          namaLengkap: _namaC.text.trim(),
          gender: _gender,
          tanggalLahir: _formatTanggal(_tglLahir!),
          alamat: _alamatC.text.trim(),
          kota: _kotaC.text.trim(),
          provinsi: _provinsiC.text.trim(),
          kodePos: _kodePosC.text.trim(),
          statusPernikahan: _marital,
          noHp: _noHpC.text.trim(),
        );
      }

      // 3) Simpan IHS + NIK ke Firestore
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'satusehatId': ihs, 'nik': nik});

      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Berhasil!'),
          content: Text(
            'Akun migracare terhubung dengan SATUSEHAT.\n\nIHS Number:\n$ihs',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hubungkan SATUSEHAT')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Isi data PERSIS sesuai KTP. SATUSEHAT akan mencocokkan '
                'data ini dengan Dukcapil.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            _field(
              _nikC,
              'NIK (16 digit)',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              maxLen: 16,
              validator: (v) =>
                  (v == null || v.length != 16) ? 'NIK harus 16 digit angka' : null,
            ),
            _field(_namaC, 'Nama lengkap sesuai KTP'),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(
                onPressed: _pilihTanggal,
                child: Text(_tglLahir == null
                    ? 'Pilih tanggal lahir'
                    : 'Tanggal lahir: ${_formatTanggal(_tglLahir!)}'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropdownButtonFormField<String>(
                value: _gender,
                decoration: const InputDecoration(
                  labelText: 'Jenis kelamin',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'female', child: Text('Perempuan')),
                  DropdownMenuItem(value: 'male', child: Text('Laki-laki')),
                ],
                onChanged: (v) => setState(() => _gender = v!),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropdownButtonFormField<String>(
                value: _marital,
                decoration: const InputDecoration(
                  labelText: 'Status pernikahan',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'S', child: Text('Belum menikah')),
                  DropdownMenuItem(value: 'M', child: Text('Menikah')),
                  DropdownMenuItem(value: 'D', child: Text('Cerai')),
                ],
                onChanged: (v) => setState(() => _marital = v!),
              ),
            ),
            _field(_alamatC, 'Alamat sesuai KTP (jalan, RT/RW, kelurahan)'),
            _field(_kotaC, 'Kota/Kabupaten'),
            _field(_provinsiC, 'Provinsi'),
            _field(_kodePosC, 'Kode pos', keyboard: TextInputType.number),
            _field(_noHpC, 'No. HP (opsional)', keyboard: TextInputType.phone, wajib: false),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _loading ? null : _hubungkan,
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Hubungkan'),
            ),
          ],
        ),
      ),
    );
  }
}