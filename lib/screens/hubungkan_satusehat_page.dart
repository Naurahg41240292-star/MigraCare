import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/satusehat_service.dart';

class HubungkanSatusehatPage extends StatefulWidget {
  const HubungkanSatusehatPage({super.key});

  @override
  State<HubungkanSatusehatPage> createState() =>
      _HubungkanSatusehatPageState();
}

class _HubungkanSatusehatPageState extends State<HubungkanSatusehatPage> {
  final _formKey = GlobalKey<FormState>();

  final _nikC = TextEditingController();
  final _namaC = TextEditingController();
  final _alamatC = TextEditingController();
  final _kodePosC = TextEditingController();
  final _rtC = TextEditingController();
  final _rwC = TextEditingController();
  final _noHpC = TextEditingController();

  DateTime? _tglLahir;

  String _gender = 'female';
  String _marital = 'S';

  bool _loading = false;
  bool _loadingWilayah = false;

  List<Map<String, String>> _provinsiList = [];
  List<Map<String, String>> _kabupatenList = [];
  List<Map<String, String>> _kecamatanList = [];
  List<Map<String, String>> _kelurahanList = [];

  String? _kodeProvinsi;
  String? _kodeKabupaten;
  String? _kodeKecamatan;
  String? _kodeKelurahan;

  @override
  void initState() {
    super.initState();
    _muatProvinsi();
  }

  @override
  void dispose() {
    _nikC.dispose();
    _namaC.dispose();
    _alamatC.dispose();
    _kodePosC.dispose();
    _rtC.dispose();
    _rwC.dispose();
    _noHpC.dispose();
    super.dispose();
  }

  // ============================================================
  // MEMUAT MASTER WILAYAH
  // ============================================================

  Future<void> _muatProvinsi() async {
    if (mounted) {
      setState(() => _loadingWilayah = true);
    }

    try {
      final data = await SatuSehatService.getProvinsi();
      if (!mounted) return;
      setState(() {
        _provinsiList = data;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat provinsi: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingWilayah = false);
      }
    }
  }

  Future<void> _pilihProvinsi(String? kode) async {
    if (kode == null) return;

    setState(() {
      _kodeProvinsi = kode;
      _kodeKabupaten = null;
      _kodeKecamatan = null;
      _kodeKelurahan = null;
      _kabupatenList = [];
      _kecamatanList = [];
      _kelurahanList = [];
      _loadingWilayah = true;
    });

    try {
      final data = await SatuSehatService.getKabupaten(kode);
      if (!mounted) return;
      setState(() => _kabupatenList = data);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat kabupaten/kota: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingWilayah = false);
    }
  }

  Future<void> _pilihKabupaten(String? kode) async {
    if (kode == null) return;

    setState(() {
      _kodeKabupaten = kode;
      _kodeKecamatan = null;
      _kodeKelurahan = null;
      _kecamatanList = [];
      _kelurahanList = [];
      _loadingWilayah = true;
    });

    try {
      final data = await SatuSehatService.getKecamatan(kode);
      if (!mounted) return;
      setState(() => _kecamatanList = data);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat kecamatan: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingWilayah = false);
    }
  }

  Future<void> _pilihKecamatan(String? kode) async {
    if (kode == null) return;

    setState(() {
      _kodeKecamatan = kode;
      _kodeKelurahan = null;
      _kelurahanList = [];
      _loadingWilayah = true;
    });

    try {
      final data = await SatuSehatService.getKelurahan(kode);
      if (!mounted) return;
      setState(() => _kelurahanList = data);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat desa/kelurahan: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingWilayah = false);
    }
  }

  // ============================================================
  // HELPER FORM
  // ============================================================

  Future<void> _pilihTanggal() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
    );

    if (d != null && mounted) {
      setState(() => _tglLahir = d);
    }
  }

  String _formatTanggal(DateTime d) {
    return '${d.year}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Widget _field(
    TextEditingController controller,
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
        controller: controller,
        keyboardType: keyboard,
        inputFormatters: formatters,
        maxLength: maxLen,
        enabled: !_loading,
        validator: validator ??
            (wajib
                ? (v) {
                    if (v == null || v.trim().isEmpty) {
                      return '$label wajib diisi';
                    }
                    return null;
                  }
                : null),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
      ),
    );
  }

  Widget _dropdownWilayah({
    required String label,
    required List<Map<String, String>> items,
    required String? value,
    required ValueChanged<String?>? onChanged,
  }) {
    final tersedia = items.any((item) => item['code'] == value);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        value: tersedia ? value : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        hint: Text('Pilih $label'),
        items: items
            .where((item) =>
                (item['code'] ?? '').isNotEmpty &&
                (item['name'] ?? '').isNotEmpty)
            .map(
              (item) => DropdownMenuItem<String>(
                value: item['code'],
                child: Text(
                  item['name']!,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        onChanged: _loading || _loadingWilayah ? null : onChanged,
        validator: (v) =>
            v == null || v.isEmpty ? '$label wajib dipilih' : null,
      ),
    );
  }

  // ============================================================
  // HUBUNGKAN DENGAN SATUSEHAT
  // ============================================================

  Future<void> _hubungkan() async {
    if (_loading) return;

    if (!_formKey.currentState!.validate()) return;

    if (_tglLahir == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih tanggal lahir terlebih dahulu'),
        ),
      );
      return;
    }

    if (_kodeProvinsi == null ||
        _kodeKabupaten == null ||
        _kodeKecamatan == null ||
        _kodeKelurahan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih provinsi sampai desa/kelurahan terlebih dahulu'),
        ),
      );
      return;
    }

    setState(() => _loading = true);

    try {
      final nik = _nikC.text.trim();
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Silakan login terlebih dahulu.');
      }

      String? ihs = await SatuSehatService.cekIhsByNik(nik);

      if (ihs == null) {
        final namaProvinsi = _provinsiList
            .firstWhere((e) => e['code'] == _kodeProvinsi)['name']!;
        final namaKabupaten = _kabupatenList
            .firstWhere((e) => e['code'] == _kodeKabupaten)['name']!;

        ihs = await SatuSehatService.daftarkanPasien(
          nik: nik,
          namaLengkap: _namaC.text.trim(),
          gender: _gender,
          tanggalLahir: _formatTanggal(_tglLahir!),
          alamat: _alamatC.text.trim(),
          kota: namaKabupaten,
          provinsi: namaProvinsi,
          kodePos: _kodePosC.text.trim(),
          statusPernikahan: _marital,
          kodeProvinsi: _kodeProvinsi!,
          kodeKabupaten: _kodeKabupaten!,
          kodeKecamatan: _kodeKecamatan!,
          kodeKelurahan: _kodeKelurahan!,
          rt: _rtC.text.trim(),
          rw: _rwC.text.trim(),
          noHp: _noHpC.text.trim(),
        );
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        'satusehatId': ihs,
        'nik': nik,
        'satusehatConnected': true,
        'satusehatConnectedAt': FieldValue.serverTimestamp(),
        'satusehatAddress': {
          'provinceCode': _kodeProvinsi,
          'cityCode': _kodeKabupaten,
          'districtCode': _kodeKecamatan,
          'villageCode': _kodeKelurahan,
          'rt': _rtC.text.trim(),
          'rw': _rwC.text.trim(),
        },
      }, SetOptions(merge: true));

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Berhasil!'),
            content: Text(
              'Akun MigraCare berhasil terhubung '
              'dengan SATUSEHAT.\n\n'
              'IHS Number:\n$ihs',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );

      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ============================================================
  // TAMPILAN HALAMAN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hubungkan SATUSEHAT'),
      ),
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
                'Isi data PERSIS sesuai KTP. '
                'Pilih wilayah sesuai alamat pada KTP. '
                'Kode administratif akan diisi otomatis.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

            _field(
              _nikC,
              'NIK (16 digit)',
              keyboard: TextInputType.number,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              maxLen: 16,
              validator: (v) {
                if (v == null || !RegExp(r'^\d{16}$').hasMatch(v)) {
                  return 'NIK harus 16 digit angka';
                }
                return null;
              },
            ),

            _field(_namaC, 'Nama lengkap sesuai KTP'),

            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(
                onPressed: _loading ? null : _pilihTanggal,
                child: Text(
                  _tglLahir == null
                      ? 'Pilih tanggal lahir'
                      : 'Tanggal lahir: ${_formatTanggal(_tglLahir!)}',
                ),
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
                  DropdownMenuItem(
                    value: 'female',
                    child: Text('Perempuan'),
                  ),
                  DropdownMenuItem(
                    value: 'male',
                    child: Text('Laki-laki'),
                  ),
                ],
                onChanged: _loading
                    ? null
                    : (v) {
                        if (v != null) setState(() => _gender = v);
                      },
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
                  DropdownMenuItem(
                    value: 'S',
                    child: Text('Belum menikah'),
                  ),
                  DropdownMenuItem(
                    value: 'M',
                    child: Text('Menikah'),
                  ),
                  DropdownMenuItem(
                    value: 'D',
                    child: Text('Cerai'),
                  ),
                  DropdownMenuItem(
                    value: 'U',
                    child: Text('Tidak diketahui'),
                  ),
                ],
                onChanged: _loading
                    ? null
                    : (v) {
                        if (v != null) setState(() => _marital = v);
                      },
              ),
            ),

            _field(_alamatC, 'Nama jalan / alamat lengkap'),

            _dropdownWilayah(
              label: 'Provinsi',
              items: _provinsiList,
              value: _kodeProvinsi,
              onChanged: _pilihProvinsi,
            ),

            _dropdownWilayah(
              label: 'Kabupaten/Kota',
              items: _kabupatenList,
              value: _kodeKabupaten,
              onChanged: _kodeProvinsi == null ? null : _pilihKabupaten,
            ),

            _dropdownWilayah(
              label: 'Kecamatan',
              items: _kecamatanList,
              value: _kodeKecamatan,
              onChanged:
                  _kodeKabupaten == null ? null : _pilihKecamatan,
            ),

            _dropdownWilayah(
              label: 'Desa/Kelurahan',
              items: _kelurahanList,
              value: _kodeKelurahan,
              onChanged: _kodeKecamatan == null
                  ? null
                  : (v) {
                      setState(() => _kodeKelurahan = v);
                    },
            ),

            if (_loadingWilayah)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),

            _field(
              _rtC,
              'RT',
              keyboard: TextInputType.number,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              maxLen: 3,
            ),

            _field(
              _rwC,
              'RW',
              keyboard: TextInputType.number,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              maxLen: 3,
            ),

            _field(
              _kodePosC,
              'Kode pos',
              keyboard: TextInputType.number,
              formatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              maxLen: 5,
              validator: (v) {
                if (v == null || !RegExp(r'^\d{5}$').hasMatch(v)) {
                  return 'Kode pos harus 5 digit';
                }
                return null;
              },
            ),

            _field(
              _noHpC,
              'No. HP (opsional)',
              keyboard: TextInputType.phone,
              wajib: false,
            ),

            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: (_loading || _loadingWilayah)
                    ? null
                    : _hubungkan,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Hubungkan',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
