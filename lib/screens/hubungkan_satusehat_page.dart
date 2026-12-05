import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/satusehat_service.dart';

class HubungkanSatusehatPage extends StatefulWidget {
  final String? Function()? getCurrentUserId;
  final Future<void> Function(String uid, Map<String, dynamic> data)?
  saveUserConnection;

  const HubungkanSatusehatPage({
    super.key,
    this.getCurrentUserId,
    this.saveUserConnection,
  });

  @override
  State<HubungkanSatusehatPage> createState() => _HubungkanSatusehatPageState();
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
  String? _errorWilayah;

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

  String _pesanErrorSingkat(Object e, String konteks) {
    if (e is SatuSehatException) {
      debugPrint(
        '[SATUSEHAT][UI] $konteks category=${e.category.name} '
        'status=${e.statusCode} issues=${e.issueDetails.length}',
      );
      return e.message;
    }
    debugPrint('[SATUSEHAT][UI] $konteks unexpected=${e.runtimeType}');
    return 'Terjadi kesalahan saat memproses permintaan. Silakan coba lagi.';
  }

  Future<void> _muatProvinsi() async {
    if (mounted) {
      setState(() {
        _loadingWilayah = true;
        _errorWilayah = null;
      });
    }

    try {
      final data = await SatuSehatService.getProvinsi();
      if (!mounted) return;
      setState(() {
        _provinsiList = data;
      });
    } catch (e) {
      if (!mounted) return;
      final pesan = _pesanErrorSingkat(e, 'muat provinsi');
      setState(() {
        _errorWilayah = pesan;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(pesan)));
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
      _errorWilayah = null;
    });

    try {
      final data = await SatuSehatService.getKabupaten(kode);
      if (!mounted) return;
      setState(() => _kabupatenList = data);
    } catch (e) {
      if (!mounted) return;
      final pesan = _pesanErrorSingkat(e, 'muat kabupaten');
      setState(() {
        _errorWilayah = pesan;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(pesan)));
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
      _errorWilayah = null;
    });

    try {
      final data = await SatuSehatService.getKecamatan(kode);
      if (!mounted) return;
      setState(() => _kecamatanList = data);
    } catch (e) {
      if (!mounted) return;
      final pesan = _pesanErrorSingkat(e, 'muat kecamatan');
      setState(() {
        _errorWilayah = pesan;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(pesan)));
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
      _errorWilayah = null;
    });

    try {
      final data = await SatuSehatService.getKelurahan(kode);
      if (!mounted) return;
      setState(() => _kelurahanList = data);
    } catch (e) {
      if (!mounted) return;
      final pesan = _pesanErrorSingkat(e, 'muat kelurahan');
      setState(() {
        _errorWilayah = pesan;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(pesan)));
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
        validator:
            validator ??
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
    final nilaiTerpilih = tersedia ? value : null;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey(
          'wilayah-$label-${nilaiTerpilih ?? "none"}-${items.length}',
        ),
        initialValue: nilaiTerpilih,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        hint: Text('Pilih $label'),
        items: items
            .where(
              (item) =>
                  (item['code'] ?? '').isNotEmpty &&
                  (item['name'] ?? '').isNotEmpty,
            )
            .map(
              (item) => DropdownMenuItem<String>(
                value: item['code'],
                child: Text(item['name']!, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: _loading || _loadingWilayah ? null : onChanged,
        validator: (v) =>
            v == null || v.isEmpty ? '$label wajib dipilih' : null,
      ),
    );
  }

  String _cariNamaWilayah(List<Map<String, String>> list, String? kode) {
    if (kode == null) return '';
    for (final item in list) {
      if (item['code'] == kode) {
        return item['name'] ?? '';
      }
    }
    return '';
  }

  String _judulErrorKategori(SatuSehatErrorCategory category) {
    switch (category) {
      case SatuSehatErrorCategory.fhirFormatError:
        return 'Format Data Tidak Sesuai';
      case SatuSehatErrorCategory.administrativeCodeError:
        return 'Kendala Data Wilayah Alamat';
      case SatuSehatErrorCategory.credentialsOrPermission:
        return 'Izin Layanan SATUSEHAT Bermasalah';
      case SatuSehatErrorCategory.networkError:
        return 'Koneksi Bermasalah';
      case SatuSehatErrorCategory.serverError:
        return 'Layanan SATUSEHAT Sedang Gangguan';
      case SatuSehatErrorCategory.patientAlreadyRegistered:
        return 'Pasien Sudah Terdaftar';
      case SatuSehatErrorCategory.validationError:
        return 'Data Identitas Belum Sesuai';
    }
  }

  IconData _ikonErrorKategori(SatuSehatErrorCategory category) {
    switch (category) {
      case SatuSehatErrorCategory.fhirFormatError:
        return Icons.data_object_outlined;
      case SatuSehatErrorCategory.administrativeCodeError:
        return Icons.edit_location_alt_outlined;
      case SatuSehatErrorCategory.credentialsOrPermission:
        return Icons.lock_outline;
      case SatuSehatErrorCategory.networkError:
        return Icons.wifi_off_outlined;
      case SatuSehatErrorCategory.serverError:
        return Icons.cloud_off_outlined;
      case SatuSehatErrorCategory.patientAlreadyRegistered:
        return Icons.person_outline;
      case SatuSehatErrorCategory.validationError:
        return Icons.error_outline;
    }
  }

  Future<void> _tampilkanDialogErrorSatusehat(SatuSehatException e) async {
    debugPrint(
      '[SATUSEHAT][UI] error category=${e.category.name} '
      'status=${e.statusCode} bugAdminCode=${e.isAdministrativeCodeServerBug} '
      'issues=${e.issueDetails.join(" | ")}',
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: Icon(
            _ikonErrorKategori(e.category),
            color: Colors.red.shade700,
            size: 32,
          ),
          title: Text(_judulErrorKategori(e.category)),
          content: SingleChildScrollView(child: Text(e.message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _tampilkanDialogSukses(SatuSehatResult result) async {
    final parsial = result.tanpaKodeWilayah;
    final pesanUtama = result.sudahTerdaftarSebelumnya
        ? 'NIK Anda sudah terdaftar di SATUSEHAT dan berhasil dihubungkan '
              'dengan akun MigraCare.'
        : parsial
        ? 'Akun MigraCare berhasil terhubung dengan SATUSEHAT, tetapi '
              'kode wilayah alamat belum dapat disimpan lengkap karena '
              'kendala validasi pada server uji coba.'
        : 'Akun MigraCare berhasil terhubung dengan SATUSEHAT.';

    if (parsial) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Terhubung ke SATUSEHAT, tetapi kode wilayah alamat belum lengkap.',
          ),
          backgroundColor: Colors.amber.shade800,
          duration: const Duration(seconds: 4),
        ),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: Icon(
            parsial ? Icons.warning_amber_rounded : Icons.check_circle_outline,
            color: parsial ? Colors.amber.shade800 : Colors.green.shade700,
            size: 34,
          ),
          title: Text(
            parsial ? 'Berhasil Terhubung (Perlu Perhatian)' : 'Berhasil!',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (parsial)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade700),
                  ),
                  child: Text(
                    'Data alamat belum tersimpan lengkap (tanpa kode wilayah).',
                    style: TextStyle(
                      color: Colors.amber.shade900,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              Text('$pesanUtama\n\nIHS Number:\n${result.ihsNumber}'),
            ],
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
  }

  // ============================================================
  // HUBUNGKAN DENGAN SATUSEHAT
  // ============================================================

  String? _ambilUserId() {
    if (widget.getCurrentUserId != null) {
      return widget.getCurrentUserId!();
    }
    return FirebaseAuth.instance.currentUser?.uid;
  }

  Future<void> _simpanKoneksi(String uid, Map<String, dynamic> data) async {
    if (widget.saveUserConnection != null) {
      await widget.saveUserConnection!(uid, data);
      return;
    }
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(data, SetOptions(merge: true));
  }

  Future<void> _hubungkan() async {
    if (_loading) return;

    if (!_formKey.currentState!.validate()) return;

    if (_tglLahir == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih tanggal lahir terlebih dahulu')),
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
      final uid = _ambilUserId();

      if (uid == null || uid.isEmpty) {
        throw const SatuSehatException(
          'Sesi akun tidak ditemukan. Silakan masuk kembali terlebih dahulu.',
          category: SatuSehatErrorCategory.credentialsOrPermission,
        );
      }

      final existingIhs = await SatuSehatService.cekIhsByNik(nik);
      final SatuSehatResult result;

      if (existingIhs != null) {
        result = SatuSehatResult(
          ihsNumber: existingIhs,
          sudahTerdaftarSebelumnya: true,
        );
      } else {
        final namaProvinsi = _cariNamaWilayah(_provinsiList, _kodeProvinsi);
        final namaKabupaten = _cariNamaWilayah(_kabupatenList, _kodeKabupaten);

        result = await SatuSehatService.daftarkanPasien(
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

      await _simpanKoneksi(uid, {
        'satusehatId': result.ihsNumber,
        'nik': nik,
        'satusehatConnected': true,
        'satusehatPartialAddress': result.tanpaKodeWilayah,
        'satusehatConnectedAt': FieldValue.serverTimestamp(),
        'satusehatAddress': {
          'provinceCode': _kodeProvinsi,
          'cityCode': _kodeKabupaten,
          'districtCode': _kodeKecamatan,
          'villageCode': _kodeKelurahan,
          'rt': _rtC.text.trim(),
          'rw': _rwC.text.trim(),
        },
      });

      if (!mounted) return;
      setState(() => _loading = false);

      await _tampilkanDialogSukses(result);

      if (mounted) Navigator.pop(context);
    } on SatuSehatException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      await _tampilkanDialogErrorSatusehat(e);
    } catch (e) {
      debugPrint('[SATUSEHAT][UI] gagal simpan/koneksi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _loading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gagal menyimpan status koneksi SATUSEHAT. Silakan coba lagi.',
          ),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  // ============================================================
  // TAMPILAN HALAMAN
  // ============================================================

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
              formatters: [FilteringTextInputFormatter.digitsOnly],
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
                initialValue: _gender,
                decoration: const InputDecoration(
                  labelText: 'Jenis kelamin',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'female', child: Text('Perempuan')),
                  DropdownMenuItem(value: 'male', child: Text('Laki-laki')),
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
                initialValue: _marital,
                decoration: const InputDecoration(
                  labelText: 'Status pernikahan',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'S', child: Text('Belum menikah')),
                  DropdownMenuItem(value: 'M', child: Text('Menikah')),
                  DropdownMenuItem(value: 'D', child: Text('Cerai')),
                  DropdownMenuItem(value: 'U', child: Text('Tidak diketahui')),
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
              onChanged: _kodeKabupaten == null ? null : _pilihKecamatan,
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

            if (_errorWilayah != null && !_loadingWilayah)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _errorWilayah!,
                          style: TextStyle(
                            color: Colors.red.shade900,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          if (_provinsiList.isEmpty) {
                            _muatProvinsi();
                          } else if (_kodeProvinsi != null &&
                              _kabupatenList.isEmpty) {
                            _pilihProvinsi(_kodeProvinsi);
                          } else if (_kodeKabupaten != null &&
                              _kecamatanList.isEmpty) {
                            _pilihKabupaten(_kodeKabupaten);
                          } else if (_kodeKecamatan != null &&
                              _kelurahanList.isEmpty) {
                            _pilihKecamatan(_kodeKecamatan);
                          } else {
                            _muatProvinsi();
                          }
                        },
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),

            _field(
              _rtC,
              'RT',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              maxLen: 3,
            ),

            _field(
              _rwC,
              'RW',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              maxLen: 3,
            ),

            _field(
              _kodePosC,
              'Kode pos',
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly],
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
                onPressed: (_loading || _loadingWilayah) ? null : _hubungkan,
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
