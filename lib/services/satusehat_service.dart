import 'dart:convert';
import 'package:http/http.dart' as http;

class SatuSehatService {
  // ============================================================
  // CONFIG SANDBOX
  // Isi 3 nilai ini dari dashboard backend.satusehat.kemkes.go.id
  // ============================================================
  static const String baseUrl = 'https://api-satusehat-dev.kemkes.go.id';
  static const String clientId = 'IG6zwais6MwuzipDuOlYR4iftR0AsxMR1QTWdEv1BXURFcmU';
  static const String clientSecret = 'kRvnQpejEBsfAmb1LuBleMbbAyC6F49XQAdbVyBn2Wt8EexSAoTgp4ycXU5iH1FS';
  static const String organizationId = '0a0425b4-82d5-42f2-9355-bc42067f4bd4';

  // Token di-cache (berlaku ±1 jam) → auto refresh kalau sudah expired
  static String? _token;
  static DateTime? _expiredAt;

  /// 1. Ambil access token (OAuth2 client_credentials)
  static Future<String> _getToken() async {
    if (_token != null &&
        _expiredAt != null &&
        DateTime.now().isBefore(_expiredAt!)) {
      return _token!;
    }

    final basic = base64.encode(utf8.encode('$clientId:$clientSecret'));

    final res = await http.post(
      Uri.parse('$baseUrl/oauth2/v1/accesstoken?grant_type=client_credentials'),
      headers: {
        'Authorization': 'Basic $basic',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
    );

    if (res.statusCode != 200) {
      throw Exception('Gagal ambil token: ${res.statusCode}\n${res.body}');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    _token = data['access_token'] as String;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
    // buffer 60 detik biar tidak kena expire di tengah proses
    _expiredAt = DateTime.now().add(Duration(seconds: expiresIn - 60));
    return _token!;
  }

  /// 2. Cek NIK sudah terdaftar atau belum.
  /// Return IHS number kalau sudah ada, null kalau belum.
  static Future<String?> cekIhsByNik(String nik) async {
    final token = await _getToken();

    final res = await http.get(
      Uri.parse(
        '$baseUrl/fhir-r4/v1/Patient'
        '?identifier=https://fhir.kemkes.go.id/id/nik|$nik',
      ),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (res.statusCode != 200) {
      throw Exception('Gagal cek NIK: ${res.statusCode}\n${res.body}');
    }

    final bundle = jsonDecode(res.body) as Map<String, dynamic>;
    final total = (bundle['total'] as num?)?.toInt() ?? 0;
    if (total == 0) return null; // total: 0 = belum terdaftar

    final entry = bundle['entry'] as List?;
    if (entry == null || entry.isEmpty) return null;
    return entry[0]['resource']['id'] as String; // ← IHS number
  }

  /// 3. Daftarkan pasien baru ke SATUSEHAT → return IHS number
  static Future<String> daftarkanPasien({
    required String nik,
    required String namaLengkap,
    required String gender,        // 'male' / 'female'
    required String tanggalLahir,  // 'YYYY-MM-DD'
    required String alamat,
    required String kota,
    required String provinsi,
    required String kodePos,
    required String statusPernikahan, // 'S' / 'M' / 'D'
    String? noHp,
  }) async {
    final token = await _getToken();

    // Konvensi FHIR: kata terakhir = family, sisanya = given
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

    final body = {
      "resourceType": "Patient",
      "meta": {
        "profile": ["https://fhir.kemkes.go.id/r4/StructureDefinition/Patient"]
      },
      "identifier": [
        {
          "use": "official",
          "system": "https://fhir.kemkes.go.id/id/nik",
          "value": nik,
        }
      ],
      "name": [
        {
          "use": "official",
          "text": namaLengkap,
          "family": family,
          "given": given,
        }
      ],
      if (noHp != null && noHp.isNotEmpty)
        "telecom": [
          {"system": "phone", "value": noHp, "use": "mobile"}
        ],
      "gender": gender,
      "birthDate": tanggalLahir,
      "address": [
        {
          "use": "home",
          "line": [alamat],
          "city": kota,
          "state": provinsi,
          "postalCode": kodePos,
          "country": "ID",
        }
      ],
      "maritalStatus": {
        "coding": [
          {
            "system": "http://terminology.hl7.org/CodeSystem/v3-MaritalStatus",
            "code": statusPernikahan,
          }
        ],
      },
      "multipleBirthBoolean": false,
      "managingOrganization": {
        "reference": "Organization/$organizationId",
      },
    };

    final res = await http.post(
      Uri.parse('$baseUrl/fhir-r4/v1/Patient'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );

    if (res.statusCode == 201) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return data['id'] as String; // ← INI IHS NUMBER
    }

    throw Exception('Gagal daftarkan pasien (${res.statusCode}):\n${res.body}');
  }
}