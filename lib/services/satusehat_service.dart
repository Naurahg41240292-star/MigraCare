import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

enum SatuSehatErrorCategory {
  fhirFormatError,
  administrativeCodeError,
  credentialsOrPermission,
  networkError,
  serverError,
  patientAlreadyRegistered,
  validationError,
}

class SatuSehatResult {
  final String ihsNumber;
  final bool tanpaKodeWilayah;
  final bool sudahTerdaftarSebelumnya;

  const SatuSehatResult({
    required this.ihsNumber,
    this.tanpaKodeWilayah = false,
    this.sudahTerdaftarSebelumnya = false,
  });
}

class SatuSehatException implements Exception {
  final String message;
  final int? statusCode;
  final List<String> issueDetails;
  final bool isAdministrativeCodeServerBug;
  final SatuSehatErrorCategory category;

  const SatuSehatException(
    this.message, {
    this.statusCode,
    this.issueDetails = const [],
    this.isAdministrativeCodeServerBug = false,
    this.category = SatuSehatErrorCategory.validationError,
  });

  @override
  String toString() => message;
}

class SatuSehatService {
  // ============================================================
  // CONFIG SATUSEHAT (STAGING / PRODUCTION)
  // ============================================================

  static const String _stagingAuthUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1';
  static const String _stagingBaseUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1';
  static const String _stagingMasterDataUrl =
      'https://api-satusehat-stg.dto.kemkes.go.id/masterdata/v2';

  static const String _productionAuthUrl =
      'https://api-satusehat.kemkes.go.id/oauth2/v1';
  static const String _productionBaseUrl =
      'https://api-satusehat.kemkes.go.id/fhir-r4/v1';
  static const String _productionMasterDataUrl =
      'https://api-satusehat.kemkes.go.id/masterdata/v2';

  static const String _envClientId = String.fromEnvironment(
    'SATUSEHAT_CLIENT_ID',
  );
  static const String _envClientSecret = String.fromEnvironment(
    'SATUSEHAT_CLIENT_SECRET',
  );
  static const String _envOrganizationId = String.fromEnvironment(
    'SATUSEHAT_ORG_ID',
  );
  static const String _envCredentialMode = String.fromEnvironment(
    'SATUSEHAT_CREDENTIAL_ENV',
  );
  static const String _envStagingClientIdRef = String.fromEnvironment(
    'SATUSEHAT_STAGING_CLIENT_ID',
  );
  static const String _envStagingOrgIdRef = String.fromEnvironment(
    'SATUSEHAT_STAGING_ORG_ID',
  );

  // Field override untuk mode mock server (demo tugas)
  static bool? _testProductionOverride;
  static String? _testAuthUrlOverride;
  static String? _testBaseUrlOverride;
  static String? _testMasterDataUrlOverride;
  static String? _testClientIdOverride;
  static String? _testClientSecretOverride;
  static String? _testOrganizationIdOverride;
  static bool _testUsingStagingCredential = false;

  static bool get isProduction =>
      _testProductionOverride ??
      const bool.fromEnvironment('SATUSEHAT_PRODUCTION', defaultValue: false);

  static String get authUrl =>
      _testAuthUrlOverride ??
      (isProduction ? _productionAuthUrl : _stagingAuthUrl);

  static String get baseUrl =>
      _testBaseUrlOverride ??
      (isProduction ? _productionBaseUrl : _stagingBaseUrl);

  static String get masterDataUrl =>
      _testMasterDataUrlOverride ??
      (isProduction ? _productionMasterDataUrl : _stagingMasterDataUrl);

  static String get clientId => _testClientIdOverride ?? _envClientId;

  static String get clientSecret =>
      _testClientSecretOverride ?? _envClientSecret;

  static String get organizationId =>
      _testOrganizationIdOverride ?? _envOrganizationId;

  static const Map<String, String> _maritalDisplayMap = {
    'S': 'Never Married',
    'M': 'Married',
    'D': 'Divorced',
    'U': 'Unmarried',
  };

  // ============================================================
  // TOKEN CACHE & TEST HOOKS
  // ============================================================

  static String? _token;
  static DateTime? _expiredAt;
  static Future<String>? _tokenRequest;

  static const Duration _connectTimeout = Duration(seconds: 8);
  static const Duration _idleTimeout = Duration(seconds: 15);
  static const Duration _readTimeout = Duration(seconds: 15);
  static const Duration _writeTimeout = Duration(seconds: 25);

  static http.Client? _testClient;
  static http.Client? _defaultClient;
  static final Map<String, List<Map<String, String>>> _wilayahCache = {};
  static final Map<String, Future<List<Map<String, String>>>> _wilayahInFlight =
      {};

  static http.Client get _client {
    final testClient = _testClient;
    if (testClient != null) return testClient;
    return _defaultClient ??= _buatIoClient();
  }

  static http.Client _buatIoClient() {
    final ioHttp = HttpClient()
      ..connectionTimeout = _connectTimeout
      ..idleTimeout = _idleTimeout;
    return IOClient(ioHttp);
  }

  static void _resetDefaultClient() {
    if (_testClient != null) return;
    _defaultClient?.close();
    _defaultClient = null;
  }

  @visibleForTesting
  static void setHttpClientForTest(http.Client? client) {
    _testClient = client;
    if (client == null) {
      _resetDefaultClient();
    }
  }

  @visibleForTesting
  static void setConfigForTest({
    bool? production,
    String? clientId,
    String? clientSecret,
    String? organizationId,
    bool isStagingCredential = false,
  }) {
    _testAuthUrlOverride = null;
    _testBaseUrlOverride = null;
    _testMasterDataUrlOverride = null;
    _testProductionOverride = production;
    _testClientIdOverride = clientId;
    _testClientSecretOverride = clientSecret;
    _testOrganizationIdOverride = organizationId;
    _testUsingStagingCredential = isStagingCredential;
    resetToken();
    clearWilayahCache();
  }

  static void clearWilayahCache() {
    _wilayahCache.clear();
    _wilayahInFlight.clear();
  }

  /// Aktifkan mode mock server untuk demo tugas. Semua request akan
  /// diarahkan ke mock server lokal yang meniru SatuSehat (FHIR R4 +
  /// masterdata wilayah). Tidak butuh kredensial real.
  ///
  /// [baseUrl] default: http://10.0.2.2:3000/api/satusehat
  ///   - 10.0.2.2 = alias PC dari Android emulator
  ///   - Untuk device fisik, ganti ke IP LAN PC-mu, mis: http://192.168.1.10:3000/api/satusehat
  static void useMockServer({
    String baseUrl = 'http://10.0.2.2:3000/api/satusehat',
    String clientId = 'MIGRACARE-DEMO-CLIENT-001',
    String clientSecret = 'MIGRACARE-DEMO-SECRET-001',
    String organizationId = 'MIGRACARE-ORG-001',
  }) {
    _testAuthUrlOverride = baseUrl;
    _testBaseUrlOverride = '$baseUrl/fhir';
    _testMasterDataUrlOverride = '$baseUrl/masterdata/v2';
    _testClientIdOverride = clientId;
    _testClientSecretOverride = clientSecret;
    _testOrganizationIdOverride = organizationId;
    _testProductionOverride = false;
    _testUsingStagingCredential = false;
    resetToken();
    clearWilayahCache();
    debugPrint('[SATUSEHAT] Mode MOCK SERVER aktif: $baseUrl');
  }

  /// Nonaktifkan mode mock, kembali ke konfigurasi real SatuSehat.
  static void disableMockServer() {
    _testAuthUrlOverride = null;
    _testBaseUrlOverride = null;
    _testMasterDataUrlOverride = null;
    _testClientIdOverride = null;
    _testClientSecretOverride = null;
    _testOrganizationIdOverride = null;
    _testProductionOverride = null;
    _testUsingStagingCredential = false;
    resetToken();
    clearWilayahCache();
    debugPrint('[SATUSEHAT] Mode MOCK SERVER dinonaktifkan');
  }

  // ============================================================
  // HELPER & DIAGNOSTIC LOGGING
  // ============================================================

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static String _sanitasiDetailLog(String detail) {
    return detail
        .replaceAll(RegExp(r'\b\d{16}\b'), '[NIK_MASKED]')
        .replaceAll(
          RegExp(r'Bearer\s+\S+', caseSensitive: false),
          'Bearer [MASKED]',
        );
  }

  /// Logging diagnostik aman: tidak pernah mencetak secret, token, atau PII.
  static void _logDiagnostik(String tahap, {int? statusCode, String? detail}) {
    final env = isProduction ? 'production' : 'staging';
    final statusPart = statusCode != null ? ' status=$statusCode' : '';
    final detailPart = detail != null && detail.isNotEmpty
        ? ' detail=${_sanitasiDetailLog(detail)}'
        : '';
    debugPrint('[SATUSEHAT][$env] $tahap$statusPart$detailPart');
  }

  static void _validasiKonfigurasi() {
    final cid = clientId.trim();
    final csec = clientSecret.trim();
    final orgId = organizationId.trim();

    if (cid.isEmpty || csec.isEmpty) {
      _logDiagnostik('Konfigurasi kredensial belum diisi via --dart-define');
      throw const SatuSehatException(
        'Aplikasi belum memiliki izin akses ke layanan SATUSEHAT. '
        'Silakan hubungi administrator aplikasi.',
        category: SatuSehatErrorCategory.credentialsOrPermission,
      );
    }

    if (isProduction) {
      final memakaiKredensialStaging =
          _testUsingStagingCredential ||
          _envCredentialMode.trim().toLowerCase() == 'staging' ||
          (_envStagingClientIdRef.isNotEmpty &&
              cid == _envStagingClientIdRef.trim()) ||
          (_envStagingOrgIdRef.isNotEmpty &&
              orgId.isNotEmpty &&
              orgId == _envStagingOrgIdRef.trim());

      if (memakaiKredensialStaging) {
        _logDiagnostik('Kredensial Staging ditolak pada endpoint Production');
        throw const SatuSehatException(
          'Konfigurasi akses SATUSEHAT tidak sesuai untuk layanan aktif. '
          'Silakan hubungi administrator aplikasi.',
          category: SatuSehatErrorCategory.credentialsOrPermission,
        );
      }
    }
  }

  // ============================================================
  // [FIX] _validasiRtRw: wajib zero-pad ke 3 digit sesuai standar SATUSEHAT
  // "8"  -> "008"
  // "08" -> "008"
  // "12" -> "012"
  // Beberapa validator staging menolak RT/RW yang bukan 3 digit (Rule 10621/10622)
  // ============================================================
  static String _validasiRtRw(String value, String label) {
    final angka = value.trim();

    if (!RegExp(r'^\d{1,3}$').hasMatch(angka)) {
      throw SatuSehatException(
        '$label harus berupa angka 1-3 digit.',
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    // Pad ke 3 digit dengan leading zero. Wajib sesuai format master Kemendagri.
    return angka.padLeft(3, '0');
  }

  static List<String> _ekstrakOperationOutcomeCodes(String body) {
    final codes = <String>[];
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> &&
          decoded['resourceType'] == 'OperationOutcome') {
        final issues = decoded['issue'];
        if (issues is List) {
          for (final issue in issues) {
            if (issue is Map) {
              final code = issue['code']?.toString().trim().toLowerCase();
              if (code != null && code.isNotEmpty) {
                codes.add(code);
              }
            }
          }
        }
      }
    } catch (_) {
      // Abaikan bila body bukan OperationOutcome JSON.
    }
    return codes;
  }

  static List<String> _ekstrakOperationOutcomeIssues(String body) {
    final detailList = <String>[];
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> &&
          decoded['resourceType'] == 'OperationOutcome') {
        final issues = decoded['issue'];
        if (issues is List) {
          for (final issue in issues) {
            if (issue is Map) {
              final details = issue['details'];
              final detailsText = details is Map
                  ? details['text']?.toString().trim()
                  : null;
              final diagnostics = issue['diagnostics']?.toString().trim();
              final text = (detailsText != null && detailsText.isNotEmpty)
                  ? detailsText
                  : diagnostics;
              if (text != null && text.isNotEmpty) {
                detailList.add(text);
              }
            }
          }
        }
      } else if (decoded is Map) {
        final fault = decoded['fault'];
        final pesan =
            decoded['error_description']?.toString().trim() ??
            decoded['message']?.toString().trim() ??
            (fault is Map ? fault['faultstring']?.toString().trim() : null);
        if (pesan != null && pesan.isNotEmpty) {
          detailList.add(pesan);
        }
      }
    } catch (_) {
      // Abaikan bila body bukan JSON yang dapat diparse.
    }
    return detailList;
  }

  /// Mendeteksi penolakan extension administrativeCode (Rule 10621..10624).
  static bool _kenaRule10621(String body) {
    return _ekstrakOperationOutcomeIssues(body).any((t) {
      final pesan = t.toLowerCase();
      final rule = RegExp(
        r'RuleNumber:\s*1062[1-4]',
        caseSensitive: false,
      ).hasMatch(t);

      return rule &&
          (pesan.contains('invalid extension url') ||
              pesan.contains('element not found: patient.address'));
    });
  }

  static bool _isAccessOrPermissionIssue(
    int statusCode,
    List<String> issueCodes,
    List<String> detailList,
  ) {
    if (statusCode == 401 || statusCode == 403) return true;
    if (issueCodes.any(
      (c) => c == 'access' || c == 'security' || c == 'login',
    )) {
      return true;
    }
    return detailList.any((d) {
      final lower = d.toLowerCase();
      return lower.contains('not allowed for current access class') ||
          lower.contains('rule number: 20004') ||
          lower.contains('unauthorized') ||
          lower.contains('forbidden');
    });
  }

  static bool _isAdministrativeCodeIssue(List<String> detailList) {
    return detailList.any((d) {
      final lower = d.toLowerCase();
      return lower.contains('administrativecode') ||
          lower.contains('invalid extension url') ||
          lower.contains('patient.address') ||
          lower.contains('exturl:') ||
          lower.contains('rulenumber: 10621') ||
          lower.contains('rulenumber: 10622') ||
          lower.contains('rulenumber: 10623') ||
          lower.contains('rulenumber: 10624');
    });
  }

  static SatuSehatException _buatExceptionDariResponse({
    required String konteks,
    required int statusCode,
    required String body,
  }) {
    final detailList = _ekstrakOperationOutcomeIssues(body);
    final issueCodes = _ekstrakOperationOutcomeCodes(body);
    final kenaRule10621 = _kenaRule10621(body);

    _logDiagnostik(
      '$konteks gagal',
      statusCode: statusCode,
      detail: detailList.isNotEmpty
          ? detailList.join(' | ')
          : 'non-OperationOutcome',
    );

    if (_isAccessOrPermissionIssue(statusCode, issueCodes, detailList)) {
      return SatuSehatException(
        'Akses ke layanan SATUSEHAT ditolak atau izin fitur belum aktif. '
        'Silakan hubungi administrator aplikasi.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.credentialsOrPermission,
      );
    }

    if (kenaRule10621) {
      if (!isProduction) {
        return SatuSehatException(
          'Server uji coba SATUSEHAT sedang mengalami kendala validasi '
          'alamat. Silakan coba lagi nanti atau hubungi tim dukungan aplikasi.',
          statusCode: statusCode,
          issueDetails: detailList,
          isAdministrativeCodeServerBug: true,
          category: SatuSehatErrorCategory.administrativeCodeError,
        );
      }
      return SatuSehatException(
        'Kode wilayah atau alamat RT/RW tidak diterima oleh SATUSEHAT. '
        'Periksa kembali pilihan wilayah, RT, dan RW sesuai KTP Anda.',
        statusCode: statusCode,
        issueDetails: detailList,
        isAdministrativeCodeServerBug: true,
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    if (_isAdministrativeCodeIssue(detailList)) {
      return SatuSehatException(
        'Kode wilayah administratif atau alamat RT/RW belum sesuai. '
        'Periksa kembali pilihan wilayah dan alamat sesuai KTP Anda.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    if (issueCodes.contains('duplicate')) {
      return SatuSehatException(
        'Data pasien dengan NIK ini sudah terdaftar di SATUSEHAT.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.patientAlreadyRegistered,
      );
    }

    if (issueCodes.any((c) => c == 'structure' || c == 'required')) {
      return SatuSehatException(
        'Format data pendaftaran pasien tidak sesuai standar SATUSEHAT. '
        'Silakan periksa kelengkapan data lalu coba lagi.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.fhirFormatError,
      );
    }

    if (statusCode >= 500) {
      return SatuSehatException(
        'Server SATUSEHAT sedang mengalami gangguan sementara. '
        'Silakan coba beberapa saat lagi.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.serverError,
      );
    }

    if (statusCode == 400 || statusCode == 422) {
      return SatuSehatException(
        'Data pendaftaran belum sesuai dengan catatan KTP. '
        'Periksa kembali NIK, nama, tanggal lahir, dan alamat Anda.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (statusCode == 404) {
      return SatuSehatException(
        'Layanan SATUSEHAT yang dituju tidak ditemukan. '
        'Silakan coba lagi nanti atau hubungi tim dukungan.',
        statusCode: statusCode,
        issueDetails: detailList,
        category: SatuSehatErrorCategory.serverError,
      );
    }

    return SatuSehatException(
      'Terjadi kendala saat memproses permintaan SATUSEHAT. '
      'Silakan coba beberapa saat lagi.',
      statusCode: statusCode,
      issueDetails: detailList,
      category: SatuSehatErrorCategory.serverError,
    );
  }

  static bool _isDnsFailure(SocketException e) {
    final msg = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    return msg.contains('failed host lookup') ||
        msg.contains('no address associated') ||
        msg.contains('eai_nodata') ||
        msg.contains('eai_noname') ||
        msg.contains('name or service not known');
  }

  static Future<http.Response> _jalankanHttp(
    String tahap,
    Future<http.Response> Function() eksekusi, {
    bool retryOnNetworkFailure = false,
    Duration? timeout,
  }) async {
    final batasWaktu = timeout ?? _readTimeout;
    final maxAttempts = retryOnNetworkFailure ? 2 : 1;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await eksekusi().timeout(batasWaktu);
      } on TimeoutException {
        _logDiagnostik(
          '$tahap timeout (percobaan $attempt/$maxAttempts) host=${Uri.tryParse(baseUrl)?.host ?? "-"}',
        );
        _resetDefaultClient();
        if (attempt < maxAttempts) continue;
        throw const SatuSehatException(
          'Koneksi ke layanan SATUSEHAT terlalu lama. '
          'Periksa koneksi internet Anda lalu coba lagi.',
          category: SatuSehatErrorCategory.networkError,
        );
      } on SocketException catch (e) {
        final isDns = _isDnsFailure(e);
        _logDiagnostik(
          '$tahap socket exception (percobaan $attempt/$maxAttempts) '
          'dns=$isDns host=${Uri.tryParse(baseUrl)?.host ?? "-"} '
          'err=${e.osError?.errorCode ?? e.message}',
        );
        _resetDefaultClient();
        // Kegagalan DNS perangkat tidak perlu di-retry lama-lama di loop yang sama.
        if (!isDns && attempt < maxAttempts) continue;
        throw SatuSehatException(
          isDns
              ? 'Perangkat tidak dapat menemukan server SATUSEHAT (DNS tidak tersedia). '
                    'Periksa Wi-Fi/Data Seluler atau pengaturan Private DNS lalu coba lagi.'
              : 'Tidak dapat terhubung ke layanan SATUSEHAT. '
                    'Periksa koneksi internet Anda lalu coba lagi.',
          category: SatuSehatErrorCategory.networkError,
        );
      } on http.ClientException catch (e) {
        _logDiagnostik(
          '$tahap client exception (percobaan $attempt/$maxAttempts): ${e.message}',
        );
        _resetDefaultClient();
        if (attempt < maxAttempts) continue;
        throw const SatuSehatException(
          'Tidak dapat terhubung ke layanan SATUSEHAT. '
          'Periksa koneksi internet Anda lalu coba lagi.',
          category: SatuSehatErrorCategory.networkError,
        );
      }
    }

    throw const SatuSehatException(
      'Tidak dapat terhubung ke layanan SATUSEHAT.',
      category: SatuSehatErrorCategory.networkError,
    );
  }

  static Future<http.Response> _sendWithAuthRetry(
    String tahap,
    Future<http.Response> Function(String token) request, {
    bool retryOnNetworkFailure = true,
    Duration? timeout,
  }) async {
    var token = await _getToken();
    var response = await _jalankanHttp(
      tahap,
      () => request(token),
      retryOnNetworkFailure: retryOnNetworkFailure,
      timeout: timeout,
    );

    if (response.statusCode == 401) {
      _logDiagnostik('$tahap mendapat 401, mencoba refresh token');
      resetToken();
      token = await _getToken();
      response = await _jalankanHttp(
        '$tahap (retry)',
        () => request(token),
        retryOnNetworkFailure: retryOnNetworkFailure,
        timeout: timeout,
      );
    }

    return response;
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

    final url = Uri.parse('$authUrl/accesstoken?grant_type=client_credentials');

    try {
      _logDiagnostik('POST oauth2 accesstoken');
      final res = await _jalankanHttp(
        'OAuth2 accesstoken',
        () => _client.post(
          url,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: {'client_id': clientId, 'client_secret': clientSecret},
        ),
        retryOnNetworkFailure: true,
      );

      if (res.statusCode != 200) {
        throw _buatExceptionDariResponse(
          konteks: 'Gagal autentikasi SATUSEHAT',
          statusCode: res.statusCode,
          body: res.body,
        );
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(res.body);
      } on FormatException {
        _logDiagnostik('Respons OAuth2 bukan JSON valid');
        throw const SatuSehatException(
          'Layanan autentikasi SATUSEHAT mengembalikan respons tidak valid.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      if (decoded is! Map<String, dynamic>) {
        throw const SatuSehatException(
          'Layanan autentikasi SATUSEHAT mengembalikan format tidak sesuai.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      final accessToken = decoded['access_token']?.toString();

      if (accessToken == null || accessToken.isEmpty) {
        throw const SatuSehatException(
          'Akses ke layanan SATUSEHAT gagal diverifikasi.',
          category: SatuSehatErrorCategory.credentialsOrPermission,
        );
      }

      final expiresIn = _parseInt(decoded['expires_in']) ?? 3600;

      if (expiresIn <= 0) {
        throw const SatuSehatException(
          'Sesi autentikasi SATUSEHAT tidak valid.',
          category: SatuSehatErrorCategory.credentialsOrPermission,
        );
      }

      final safeExpiry = expiresIn > 60 ? expiresIn - 60 : expiresIn;

      _token = accessToken;
      _expiredAt = DateTime.now().add(Duration(seconds: safeExpiry));

      _logDiagnostik('OAuth2 token diperoleh', statusCode: 200);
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
    final envKey = isProduction ? 'prod' : 'stg';
    final cacheKey = '$envKey|$endpoint|${kodeInduk?.trim() ?? ''}';

    final cached = _wilayahCache[cacheKey];
    if (cached != null) {
      return cached
          .map((item) => Map<String, String>.from(item))
          .toList(growable: false);
    }

    final inFlight = _wilayahInFlight[cacheKey];
    if (inFlight != null) {
      return inFlight;
    }

    final future =
        _ambilWilayahDariServer(
          endpoint: endpoint,
          parameterInduk: parameterInduk,
          kodeInduk: kodeInduk,
        ).then((hasil) {
          _wilayahCache[cacheKey] = hasil
              .map((item) => Map<String, String>.from(item))
              .toList(growable: false);
          return hasil;
        });

    _wilayahInFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      _wilayahInFlight.remove(cacheKey);
    }
  }

  static Future<List<Map<String, String>>> _ambilWilayahDariServer({
    required String endpoint,
    String? parameterInduk,
    String? kodeInduk,
  }) async {
    final hasil = <Map<String, String>>[];
    final kodeSudahAda = <String>{};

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
        'next': ?nextCursor,
      };

      final uri = Uri.parse('$masterDataUrl/$endpoint')
          .replace(queryParameters: query);

      final response = await _sendWithAuthRetry(
        'GET masterdata/$endpoint',
        (token) => _client.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      if (response.statusCode != 200) {
        throw _buatExceptionDariResponse(
          konteks: 'Gagal mengambil wilayah $endpoint',
          statusCode: response.statusCode,
          body: response.body,
        );
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        _logDiagnostik('Respons masterdata/$endpoint bukan JSON valid');
        throw const SatuSehatException(
          'Daftar wilayah dari layanan SATUSEHAT tidak dapat dibaca.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      if (decoded is! Map) {
        throw const SatuSehatException(
          'Format daftar wilayah dari layanan SATUSEHAT tidak sesuai.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      if (decoded['error'] == true) {
        final pesan =
            decoded['message']?.toString() ??
            decoded['text']?.toString() ??
            'terjadi kesalahan pada API SATUSEHAT';
        _logDiagnostik('masterdata/$endpoint error=true', detail: pesan);
        throw const SatuSehatException(
          'Gagal memuat daftar wilayah dari SATUSEHAT. Silakan coba lagi.',
          category: SatuSehatErrorCategory.serverError,
        );
      }

      // SATUSEHAT Masterdata V2 mengembalikan data: null (error: false,
      // message: "no data") saat halaman berikutnya sudah habis atau kosong.
      final dynamic data = decoded['data'];
      if (data == null) {
        break;
      }

      if (data is! List) {
        _logDiagnostik('masterdata/$endpoint properti data bukan List');
        throw const SatuSehatException(
          'Data wilayah dari layanan SATUSEHAT tidak tersedia.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      if (data.isEmpty) {
        break;
      }

      for (final item in data) {
        if (item is Map) {
          final code = item['code']?.toString() ?? '';
          final name = item['name']?.toString() ?? '';

          if (code.isNotEmpty && name.isNotEmpty && kodeSudahAda.add(code)) {
            hasil.add({
              'code': code,
              'name': name,
              'parent_code': item['parent_code']?.toString() ?? '',
            });
          }
        }
      }

      final dynamic meta = decoded['meta'];
      final dynamic pageInfo = meta is Map
          ? (meta['page'] ?? meta['pagination'])
          : null;
      final int? perPage = pageInfo is Map
          ? (_parseInt(pageInfo['limit']) ?? _parseInt(pageInfo['per_page']))
          : null;
      final int? total = pageInfo is Map ? _parseInt(pageInfo['total']) : null;

      // Halaman terakhir: kalau data di halaman ini kurang dari limit/perPage,
      // atau jumlah total sudah tercapai.
      if (perPage != null && perPage > 0 && data.length < perPage) {
        break;
      }
      if (total != null && hasil.length >= total) {
        break;
      }

      final dynamic cursors = meta is Map ? meta['cursors'] : null;
      final String? cursorBerikutnya = cursors is Map
          ? cursors['next']?.toString()
          : null;

      if (cursorBerikutnya == null || cursorBerikutnya.isEmpty) {
        break;
      }

      if (!cursorYangSudahDipakai.add(cursorBerikutnya)) {
        _logDiagnostik('masterdata/$endpoint pagination cursor berulang');
        throw const SatuSehatException(
          'Gagal memuat seluruh daftar wilayah. Silakan coba lagi.',
          category: SatuSehatErrorCategory.serverError,
        );
      }

      nextCursor = cursorBerikutnya;
      currentPage++;

      if (currentPage > 10000) {
        throw const SatuSehatException(
          'Batas halaman daftar wilayah tercapai.',
          category: SatuSehatErrorCategory.serverError,
        );
      }
    }

    hasil.sort(
      (a, b) => (a['name'] ?? '').toLowerCase().compareTo(
        (b['name'] ?? '').toLowerCase(),
      ),
    );

    _logDiagnostik(
      'GET masterdata/$endpoint selesai',
      statusCode: 200,
      detail: 'jumlah=${hasil.length}',
    );
    return hasil;
  }

  static Future<List<Map<String, String>>> getProvinsi() {
    return _ambilWilayah(endpoint: 'provinces');
  }

  static Future<List<Map<String, String>>> getKabupaten(String kodeProvinsi) {
    return _ambilWilayah(
      endpoint: 'cities',
      parameterInduk: 'province_codes',
      kodeInduk: kodeProvinsi,
    );
  }

  static Future<List<Map<String, String>>> getKecamatan(String kodeKabupaten) {
    return _ambilWilayah(
      endpoint: 'districts',
      parameterInduk: 'city_codes',
      kodeInduk: kodeKabupaten,
    );
  }

  static Future<List<Map<String, String>>> getKelurahan(String kodeKecamatan) {
    return _ambilWilayah(
      endpoint: 'sub-districts',
      parameterInduk: 'district_codes',
      kodeInduk: kodeKecamatan,
    );
  }

  // ============================================================
  // 3. CEK PASIEN (NIK & DEMOGRAFI)
  // ============================================================

  static String? _ekstrakIhsDariBundle(dynamic decoded) {
    if (decoded is! Map<String, dynamic>) {
      throw const SatuSehatException(
        'Respons pencarian pasien tidak valid.',
        category: SatuSehatErrorCategory.fhirFormatError,
      );
    }

    if (decoded['resourceType'] != null &&
        decoded['resourceType'] != 'Bundle') {
      throw const SatuSehatException(
        'Format respons pencarian pasien tidak sesuai.',
        category: SatuSehatErrorCategory.fhirFormatError,
      );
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

  static Future<String?> cekIhsByNik(String nik) async {
    if (!RegExp(r'^\d{16}$').hasMatch(nik)) {
      throw const SatuSehatException(
        'NIK harus terdiri dari 16 digit angka.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    final url = Uri.parse('$baseUrl/Patient').replace(
      queryParameters: {'identifier': 'https://fhir.kemkes.go.id/id/nik|$nik'},
    );

    final res = await _sendWithAuthRetry(
      'GET Patient by NIK',
      (token) => _client.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ),
    );

    if (res.statusCode != 200) {
      throw _buatExceptionDariResponse(
        konteks: 'Gagal memeriksa NIK',
        statusCode: res.statusCode,
        body: res.body,
      );
    }

    _logDiagnostik('GET Patient by NIK selesai', statusCode: res.statusCode);
    try {
      return _ekstrakIhsDariBundle(jsonDecode(res.body));
    } on FormatException {
      _logDiagnostik('Respons GET Patient by NIK bukan JSON valid');
      throw const SatuSehatException(
        'Respons pencarian pasien dari server tidak dapat dibaca.',
        category: SatuSehatErrorCategory.fhirFormatError,
      );
    }
  }

  /// Pencarian berdasarkan nama, tanggal lahir, dan gender sesuai panduan MPI.
  static Future<String?> cekIhsByDemografi({
    required String namaLengkap,
    required String tanggalLahir,
    required String gender,
  }) async {
    if (namaLengkap.trim().isEmpty) {
      throw const SatuSehatException(
        'Nama lengkap wajib diisi.',
        category: SatuSehatErrorCategory.validationError,
      );
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(tanggalLahir.trim())) {
      throw const SatuSehatException(
        'Format tanggal lahir tidak valid.',
        category: SatuSehatErrorCategory.validationError,
      );
    }
    if (!['male', 'female'].contains(gender)) {
      throw const SatuSehatException(
        'Jenis kelamin tidak valid.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    final url = Uri.parse('$baseUrl/Patient').replace(
      queryParameters: {
        'name': namaLengkap.trim(),
        'birthdate': tanggalLahir.trim(),
        'gender': gender,
      },
    );

    final res = await _sendWithAuthRetry(
      'GET Patient by demografi',
      (token) => _client.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ),
    );

    if (res.statusCode != 200) {
      throw _buatExceptionDariResponse(
        konteks: 'Gagal mencari data pasien',
        statusCode: res.statusCode,
        body: res.body,
      );
    }

    _logDiagnostik(
      'GET Patient by demografi selesai',
      statusCode: res.statusCode,
    );
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final total = _parseInt(decoded['total']) ?? 0;
        if (total != 1) {
          return null;
        }
      }

      return _ekstrakIhsDariBundle(decoded);
    } on FormatException {
      _logDiagnostik('Respons GET Patient by demografi bukan JSON valid');
      throw const SatuSehatException(
        'Respons pencarian pasien dari server tidak dapat dibaca.',
        category: SatuSehatErrorCategory.fhirFormatError,
      );
    }
  }

  // ============================================================
  // [FIX] Helper: masking payload untuk debug log (tanpa NIK/telp)
  // ============================================================
  static Map<String, dynamic> _maskPayloadUntukLog(Map<String, dynamic> body) {
    final clone = Map<String, dynamic>.from(body);

    // Mask NIK di identifier
    if (clone['identifier'] is List) {
      final identifiers = (clone['identifier'] as List)
          .map((e) {
            if (e is Map) {
              final m = Map<String, dynamic>.from(e);
              if (m['value'] is String && (m['value'] as String).length == 16) {
                m['value'] = '[NIK_MASKED]';
              }
              return m;
            }
            return e;
          })
          .toList();
      clone['identifier'] = identifiers;
    }

    // Mask telepon
    if (clone['telecom'] is List) {
      clone['telecom'] = (clone['telecom'] as List)
          .map((e) {
            if (e is Map) {
              final m = Map<String, dynamic>.from(e);
              if (m['value'] is String) m['value'] = '[PHONE_MASKED]';
              return m;
            }
            return e;
          })
          .toList();
    }

    // Mask nama (hanya tampilkan inisial)
    if (clone['name'] is List) {
      clone['name'] = (clone['name'] as List)
          .map((e) {
            if (e is Map) {
              final m = Map<String, dynamic>.from(e);
              if (m['text'] is String) m['text'] = '[NAME_MASKED]';
              if (m['family'] is String) m['family'] = '[FAMILY_MASKED]';
              if (m['given'] is List) m['given'] = ['[GIVEN_MASKED]'];
              return m;
            }
            return e;
          })
          .toList();
    }

    return clone;
  }

  // ============================================================
  // 4. DAFTARKAN PASIEN BARU
  // ============================================================

  static Future<SatuSehatResult> daftarkanPasien({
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
      throw const SatuSehatException(
        'NIK harus terdiri dari 16 digit angka.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (namaLengkap.trim().isEmpty) {
      throw const SatuSehatException(
        'Nama lengkap wajib diisi.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (alamat.trim().isEmpty) {
      throw const SatuSehatException(
        'Alamat lengkap wajib diisi.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (kota.trim().isEmpty) {
      throw const SatuSehatException(
        'Kabupaten/kota wajib dipilih.',
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    if (provinsi.trim().isEmpty) {
      throw const SatuSehatException(
        'Provinsi wajib dipilih.',
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    if (!RegExp(r'^\d{5}$').hasMatch(kodePos.trim())) {
      throw const SatuSehatException(
        'Kode pos harus terdiri dari 5 digit angka.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (!['male', 'female'].contains(gender)) {
      throw const SatuSehatException(
        'Jenis kelamin tidak valid.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(tanggalLahir.trim())) {
      throw const SatuSehatException(
        'Format tanggal lahir tidak valid.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    if (!['S', 'M', 'D', 'U'].contains(statusPernikahan)) {
      throw const SatuSehatException(
        'Status pernikahan tidak valid.',
        category: SatuSehatErrorCategory.validationError,
      );
    }

    final kodeProv = kodeProvinsi.trim();
    final kodeKab = kodeKabupaten.trim();
    final kodeKec = kodeKecamatan.trim();
    final kodeKel = kodeKelurahan.trim();

    if ([kodeProv, kodeKab, kodeKec, kodeKel].any((e) => e.isEmpty)) {
      throw const SatuSehatException(
        'Kode wilayah administratif belum lengkap. Pilih ulang Provinsi hingga Desa/Kelurahan.',
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    // ============================================================
    // [FIX] Validasi format kode wilayah:
    //   - province  : 2 digit
    //   - city      : 4 digit
    //   - district  : 6 atau 7 digit (Kemendagri Puso vs lama)
    //   - village   : 10 digit WAJIB (sebelumnya 9-10, sering ditolak staging)
    // ============================================================
    if (!RegExp(r'^\d{2}$').hasMatch(kodeProv) ||
        !RegExp(r'^\d{4}$').hasMatch(kodeKab) ||
        !RegExp(r'^\d{6,7}$').hasMatch(kodeKec) ||
        !RegExp(r'^\d{10}$').hasMatch(kodeKel)) {
      _logDiagnostik(
        'Validasi lokal gagal: format kode wilayah tidak sesuai '
        'prov=$kodeProv kab=$kodeKab kec=$kodeKec kel=$kodeKel',
      );
      throw const SatuSehatException(
        'Kode wilayah administratif tidak valid. Pilih ulang wilayah sesuai KTP Anda.',
        category: SatuSehatErrorCategory.administrativeCodeError,
      );
    }

    // [FIX] RT/RW otomatis dipad ke 3 digit (008, 001, dst)
    final rtValue = _validasiRtRw(rt, 'RT');
    final rwValue = _validasiRtRw(rw, 'RW');

    // Pencegahan duplikasi: pastikan NIK belum terdaftar sebelum membuat baru.
    final existingIhs = await cekIhsByNik(nik);
    if (existingIhs != null) {
      _logDiagnostik('NIK sudah terdaftar, menggunakan IHS yang ada');
      return SatuSehatResult(
        ihsNumber: existingIhs,
        sudahTerdaftarSebelumnya: true,
      );
    }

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

    final orgId = organizationId.trim();

    final Map<String, dynamic> body = {
      'resourceType': 'Patient',
      'meta': {
        'profile': ['https://fhir.kemkes.go.id/r4/StructureDefinition/Patient'],
      },
      'identifier': [
        {
          'use': 'official',
          'system': 'https://fhir.kemkes.go.id/id/nik',
          'value': nik,
        },
      ],
      'active': true,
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
          {'system': 'phone', 'value': noHp.trim(), 'use': 'mobile'},
        ],
      'gender': gender,
      'birthDate': tanggalLahir.trim(),
      'deceasedBoolean': false,

      'address': [
        {
          'use': 'home',
          'line': [alamat.trim()],
          'city': kota.trim(),
          'postalCode': kodePos.trim(),
          'country': 'ID',
          // ============================================================
          // [FIX] Struktur extension administrativeCode:
          //  - Satu extension induk dengan URL canonical penuh
          //  - 6 sub-extension bersarang di dalamnya (bukan di root)
          //  - valueCode wajib kode wilayah Kemendagri, bukan nama
          //  - RT/RW sudah di-pad ke 3 digit
          // ============================================================
          'extension': [
            {
              'url':
                  'https://fhir.kemkes.go.id/r4/StructureDefinition/administrativeCode',
              'extension': [
                {'url': 'province', 'valueCode': kodeProv},
                {'url': 'city',     'valueCode': kodeKab},
                {'url': 'district', 'valueCode': kodeKec},
                {'url': 'village',  'valueCode': kodeKel},
                {'url': 'rt',       'valueCode': rtValue},
                {'url': 'rw',       'valueCode': rwValue},
              ],
            },
          ],
        },
      ],

      'maritalStatus': {
        'coding': [
          {
            'system': 'http://terminology.hl7.org/CodeSystem/v3-MaritalStatus',
            'code': statusPernikahan,
            if (_maritalDisplayMap[statusPernikahan] != null)
              'display': _maritalDisplayMap[statusPernikahan],
          },
        ],
      },
      'multipleBirthBoolean': false,
      if (orgId.isNotEmpty)
        'managingOrganization': {'reference': 'Organization/$orgId'},
    };

    final encodedBody = jsonEncode(body);

    // ============================================================
    // [FIX] Debug log payload (masked) sebelum POST — sementara, untuk
    // diagnosa saat migrasi. Setelah stabil, comment baris ini.
    // Tidak mencetak NIK, nama, atau telepon.
    // ============================================================
    if (kDebugMode) {
      final masked = _maskPayloadUntukLog(body);
      debugPrint(
        '[SATUSEHAT][DEBUG] POST Patient payload='
        '${jsonEncode(masked)}',
      );
    }

    // Jangan mencetak data pasien/NIK ke log aplikasi.
    final res = await _sendWithAuthRetry(
      'POST Patient',
      (token) => _client.post(
        Uri.parse('$baseUrl/Patient'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: encodedBody,
      ),
      retryOnNetworkFailure: false,
      timeout: _writeTimeout,
    );

    if (res.statusCode == 201 || res.statusCode == 200) {
      final dynamic decoded;
      try {
        decoded = jsonDecode(res.body);
      } on FormatException {
        _logDiagnostik('Respons POST Patient bukan JSON valid');
        throw const SatuSehatException(
          'Respons pendaftaran pasien dari server tidak dapat dibaca.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      if (decoded is! Map<String, dynamic> ||
          decoded['resourceType'] != 'Patient') {
        _logDiagnostik('Respons POST Patient bukan resource Patient FHIR');
        throw const SatuSehatException(
          'Format respons pendaftaran pasien tidak sesuai standar FHIR.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      final ihsNumber = decoded['id']?.toString();

      if (ihsNumber == null || ihsNumber.isEmpty) {
        _logDiagnostik('Respons Patient tidak memiliki id IHS');
        throw const SatuSehatException(
          'Nomor identitas SATUSEHAT (IHS) belum diterima dari server.',
          category: SatuSehatErrorCategory.fhirFormatError,
        );
      }

      _logDiagnostik('POST Patient berhasil', statusCode: res.statusCode);

      return SatuSehatResult(
        ihsNumber: ihsNumber,
        tanpaKodeWilayah: false,
        sudahTerdaftarSebelumnya: false,
      );
    }

    // Jika terjadi race/duplikasi saat create, cek ulang IHS berdasarkan NIK.
    if (res.statusCode == 409 || res.statusCode == 422) {
      _logDiagnostik(
        'POST Patient respons duplikasi/validasi, cek ulang NIK',
        statusCode: res.statusCode,
      );
      final duplikatIhs = await cekIhsByNik(nik);
      if (duplikatIhs != null) {
        return SatuSehatResult(
          ihsNumber: duplikatIhs,
          sudahTerdaftarSebelumnya: true,
        );
      }
    }

    throw _buatExceptionDariResponse(
      konteks: 'Gagal mendaftarkan pasien',
      statusCode: res.statusCode,
      body: res.body,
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
