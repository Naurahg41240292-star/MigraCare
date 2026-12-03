import 'dart:convert';
import 'package:http/http.dart' as http;

class SatuSehatService {
  // ============================================================
  // CONFIG SATUSEHAT SANDBOX
  // ============================================================

  static const String authUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1';

  static const String baseUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1';

  static const String masterDataUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/masterdata/v2';

  // Kredensial dibaca dari --dart-define agar tidak ditulis di source.
  // Catatan: ini tetap bukan penyimpanan rahasia yang aman untuk APK.
  // Untuk aplikasi yang dibagikan, pindahkan autentikasi ke backend.
  static const String clientId =
      String.fromEnvironment('SATUSEHAT_CLIENT_ID');
  static const String clientSecret =
      String.fromEnvironment('SATUSEHAT_CLIENT_SECRET');

  static const String organizationId =
      '0a0425b4-82d5-42f2-9355-bc42067f4bd4';

  // ============================================================
  // TOKEN CACHE
  // ============================================================

  static String? _token;
  static DateTime? _expiredAt;
  static Future<String>? _tokenRequest;

  static final http.Client _client = http.Client();

  // ============================================================
  // HELPER
  // ============================================================

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static void _validasiKonfigurasi() {
    if (clientId.trim().isEmpty || clientSecret.trim().isEmpty) {
      throw Exception(
        'Kredensial SATUSEHAT belum diberikan. Jalankan aplikasi '
        'dengan --dart-define=SATUSEHAT_CLIENT_ID dan '
        '--dart-define=SATUSEHAT_CLIENT_SECRET.',
      );
    }
  }

  static String _validasiRtRw(String value, String label) {
    final angka = value.trim();

    if (!RegExp(r'^\d{1,3}$').hasMatch(angka)) {
      throw Exception('$label harus berupa angka yang valid.');
    }

    return angka;
  }

  // ============================================================
  // 1. MENGAMBIL ACCESS TOKEN
  // ============================================================

  static Future<String> _getToken() async {
    if (_token != null &&
        _expiredAt != null &&
        DateTime.now().isBefore(_expiredAt!)) {
      return _token!;
    }

    if (_tokenRequest != null) {
      return _tokenRequest!;
    }

    final request = _requestNewToken();
    _tokenRequest = request;

    try {
      return await request;
    } finally {
      _tokenRequest = null;
    }
  }

  static Future<String> _requestNewToken() async {
    _validasiKonfigurasi();

    final url = Uri.parse(
      '$authUrl/accesstoken?grant_type=client_credentials',
    );

    try {
      final res = await _client
          .post(
            url,
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
            },
            body: {
              'client_id': clientId,
              'client_secret': clientSecret,
            },
          )
          .timeout(const Duration(seconds: 30));

      if (res.statusCode != 200) {
        throw Exception(
          'Gagal mengambil token (${res.statusCode}): ${res.body}',
        );
      }

      final dynamic decoded = jsonDecode(res.body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Format respons token tidak valid.');
      }

      final accessToken = decoded['access_token']?.toString();

      if (accessToken == null || accessToken.isEmpty) {
        throw Exception('Access token tidak ditemukan.');
      }

      final expiresIn = _parseInt(decoded['expires_in']) ?? 3600;

      if (expiresIn <= 0) {
        throw Exception('Masa berlaku token tidak valid.');
      }

      final safeExpiry = expiresIn > 60 ? expiresIn - 60 : expiresIn;

      _token = accessToken;
      _expiredAt = DateTime.now().add(
        Duration(seconds: safeExpiry),
      );

      return accessToken;
    } catch (e) {
      _token = null;
      _expiredAt = null;
      rethrow;
    }
  }

  // ============================================================
  // 2. MASTER WILAYAH SATUSEHAT V2
  // ============================================================

  /// Mengambil seluruh halaman master wilayah.
  /// Filter induk:
  /// cities        -> province_codes
  /// districts     -> city_codes
  /// sub-districts -> district_codes
  static Future<List<Map<String, String>>> _ambilWilayah({
    required String endpoint,
    String? parameterInduk,
    String? kodeInduk,
  }) async {
    final token = await _getToken();
    final hasil = <Map<String, String>>[];

    var currentPage = 1;
    String? nextCursor;

    // Mencegah pengulangan halaman bila server mengembalikan cursor sama.
    final cursorYangSudahDipakai = <String>{};

    while (true) {
      final query = <String, String>{
        'current_page': currentPage.toString(),
        if (parameterInduk != null &&
            kodeInduk != null &&
            kodeInduk.trim().isNotEmpty)
          parameterInduk: kodeInduk.trim(),
        if (nextCursor != null) 'next': nextCursor,
      };

      final uri = Uri.parse('$masterDataUrl/$endpoint')
          .replace(queryParameters: query);

      final response = await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception(
          'Gagal mengambil wilayah $endpoint '
          '(${response.statusCode}): ${response.body}',
        );
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        throw Exception(
          'Respons $endpoint bukan JSON yang valid: ${response.body}',
        );
      }

      if (decoded is! Map) {
        throw Exception(
          'Format respons $endpoint tidak sesuai. '
          'Respons: ${response.body}',
        );
      }

      // Respons sukses SATUSEHAT V2 memiliki data berupa List.
      // Jika data null/tidak ada, tampilkan pesan API agar penyebabnya jelas.
      final dynamic data = decoded['data'];

      if (data is! List) {
        final pesan = decoded['message']?.toString() ??
            decoded['text']?.toString() ??
            'properti data bukan List atau bernilai null';

        throw Exception(
          'Data wilayah $endpoint tidak tersedia. '
          'Pesan API: $pesan. Respons: ${response.body}',
        );
      }

      for (final item in data) {
        if (item is Map) {
          final code = item['code']?.toString() ?? '';
          final name = item['name']?.toString() ?? '';

          if (code.isNotEmpty && name.isNotEmpty) {
            hasil.add({
              'code': code,
              'name': name,
              'parent_code': item['parent_code']?.toString() ?? '',
            });
          }
        }
      }

      final dynamic meta = decoded['meta'];
      final dynamic cursors = meta is Map ? meta['cursors'] : null;
      final String? cursorBerikutnya =
          cursors is Map ? cursors['next']?.toString() : null;

      if (cursorBerikutnya == null || cursorBerikutnya.isEmpty) {
        break;
      }

      if (!cursorYangSudahDipakai.add(cursorBerikutnya)) {
        throw Exception(
          'Pagination $endpoint terhenti karena cursor berulang.',
        );
      }

      nextCursor = cursorBerikutnya;
      currentPage++;

      if (currentPage > 10000) {
        throw Exception('Batas halaman master wilayah tercapai.');
      }
    }

    return hasil;
  }

  static Future<List<Map<String, String>>> getProvinsi() {
    return _ambilWilayah(endpoint: 'provinces');
  }

  static Future<List<Map<String, String>>> getKabupaten(
    String kodeProvinsi,
  ) {
    return _ambilWilayah(
      endpoint: 'cities',
      parameterInduk: 'province_codes',
      kodeInduk: kodeProvinsi,
    );
  }

  static Future<List<Map<String, String>>> getKecamatan(
    String kodeKabupaten,
  ) {
    return _ambilWilayah(
      endpoint: 'districts',
      parameterInduk: 'city_codes',
      kodeInduk: kodeKabupaten,
    );
  }

  static Future<List<Map<String, String>>> getKelurahan(
    String kodeKecamatan,
  ) {
    return _ambilWilayah(
      endpoint: 'sub-districts',
      parameterInduk: 'district_codes',
      kodeInduk: kodeKecamatan,
    );
  }

  // ============================================================
  // 3. CEK NIK PASIEN
  // ============================================================

  static Future<String?> cekIhsByNik(String nik) async {
    if (!RegExp(r'^\d{16}$').hasMatch(nik)) {
      throw Exception('NIK harus terdiri dari 16 digit angka.');
    }

    final token = await _getToken();

    final url = Uri.parse('$baseUrl/Patient').replace(
      queryParameters: {
        'identifier': 'https://fhir.kemkes.go.id/id/nik|$nik',
      },
    );

    final res = await _client
        .get(
          url,
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/fhir+json',
          },
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode != 200) {
      throw Exception(
        'Gagal cek NIK (${res.statusCode}): ${res.body}',
      );
    }

    final dynamic decoded = jsonDecode(res.body);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Format respons pencarian Patient tidak valid.');
    }

    final total = _parseInt(decoded['total']) ?? 0;
    if (total == 0) return null;

    final entry = decoded['entry'];
    if (entry is! List || entry.isEmpty) return null;

    final firstEntry = entry.first;
    if (firstEntry is! Map) return null;

    final resource = firstEntry['resource'];
    if (resource is! Map) return null;

    final ihsNumber = resource['id']?.toString();

    if (ihsNumber == null || ihsNumber.isEmpty) {
      return null;
    }

    return ihsNumber;
  }

  // ============================================================
  // 4. DAFTARKAN PASIEN BARU
  // ============================================================

  static Future<String> daftarkanPasien({
    required String nik,
    required String namaLengkap,
    required String gender,
    required String tanggalLahir,
    required String alamat,
    required String kota,
    required String provinsi,
    required String kodePos,
    required String statusPernikahan,
    required String kodeProvinsi,
    required String kodeKabupaten,
    required String kodeKecamatan,
    required String kodeKelurahan,
    required String rt,
    required String rw,
    String? noHp,
  }) async {
    if (!RegExp(r'^\d{16}$').hasMatch(nik)) {
      throw Exception('NIK harus terdiri dari 16 digit angka.');
    }

    if (namaLengkap.trim().isEmpty) {
      throw Exception('Nama lengkap tidak boleh kosong.');
    }

    if (alamat.trim().isEmpty) {
      throw Exception('Alamat tidak boleh kosong.');
    }

    if (!['male', 'female'].contains(gender)) {
      throw Exception('Jenis kelamin tidak valid.');
    }

    if (!['S', 'M', 'D', 'U'].contains(statusPernikahan)) {
      throw Exception('Status pernikahan tidak valid.');
    }

    if ([
      kodeProvinsi,
      kodeKabupaten,
      kodeKecamatan,
      kodeKelurahan,
    ].any((e) => e.trim().isEmpty)) {
      throw Exception('Kode administratif belum lengkap.');
    }

    final rtValue = _validasiRtRw(rt, 'RT');
    final rwValue = _validasiRtRw(rw, 'RW');

    final token = await _getToken();

    final kata = namaLengkap.trim().split(RegExp(r'\s+'));

    final String family;
    final List<String> given;

    if (kata.length == 1) {
      family = kata[0];
      given = [kata[0]];
    } else {
      family = kata.last;
      given = kata.sublist(0, kata.length - 1);
    }

    final Map<String, dynamic> body = {
      'resourceType': 'Patient',
      'meta': {
        'profile': [
          'https://fhir.kemkes.go.id/r4/StructureDefinition/Patient',
        ],
      },
      'identifier': [
        {
          'use': 'official',
          'system': 'https://fhir.kemkes.go.id/id/nik',
          'value': nik,
        },
      ],
      'name': [
        {
          'use': 'official',
          'text': namaLengkap.trim(),
          'family': family,
          'given': given,
        },
      ],
      if (noHp != null && noHp.trim().isNotEmpty)
        'telecom': [
          {
            'system': 'phone',
            'value': noHp.trim(),
            'use': 'mobile',
          },
        ],
      'gender': gender,
      'birthDate': tanggalLahir,
      'address': [
        {
          'use': 'home',
          'line': [alamat.trim()],
          'city': kota.trim(),
          'postalCode': kodePos.trim(),
          'country': 'ID',
          'extension': [
            {
              'url':
                  'https://fhir.kemkes.go.id/r4/StructureDefinition/administrativeCode',
              'extension': [
                {'url': 'province', 'valueCode': kodeProvinsi},
                {'url': 'city', 'valueCode': kodeKabupaten},
                {'url': 'district', 'valueCode': kodeKecamatan},
                {'url': 'village', 'valueCode': kodeKelurahan},
                {'url': 'rt', 'valueCode': rtValue},
                {'url': 'rw', 'valueCode': rwValue},
              ],
            },
          ],
        },
      ],
      'maritalStatus': {
        'coding': [
          {
            'system':
                'http://terminology.hl7.org/CodeSystem/v3-MaritalStatus',
            'code': statusPernikahan,
          },
        ],
      },
      'multipleBirthBoolean': false,
      'managingOrganization': {
        'reference': 'Organization/$organizationId',
      },
    };

    // Jangan mencetak data pasien/NIK ke log aplikasi.
    final res = await _client
        .post(
          Uri.parse('$baseUrl/Patient'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/fhir+json',
            'Accept': 'application/fhir+json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode == 201) {
      final dynamic decoded = jsonDecode(res.body);

      if (decoded is! Map<String, dynamic>) {
        throw Exception('Format respons pendaftaran tidak valid.');
      }

      final ihsNumber = decoded['id']?.toString();

      if (ihsNumber == null || ihsNumber.isEmpty) {
        throw Exception('IHS Number tidak ditemukan.');
      }

      return ihsNumber;
    }

    throw Exception(
      'Gagal daftarkan pasien (${res.statusCode}): ${res.body}',
    );
  }

  // ============================================================
  // 5. RESET TOKEN
  // ============================================================

  static void resetToken() {
    _token = null;
    _expiredAt = null;
    _tokenRequest = null;
  }
}
