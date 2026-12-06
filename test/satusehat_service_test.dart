import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:migracare/services/satusehat_service.dart';

void main() {
  setUp(() {
    SatuSehatService.setConfigForTest(
      production: false,
      clientId: 'test-stg-cid',
      clientSecret: 'test-stg-secret',
      organizationId: '00000000-0000-0000-0000-000000000001',
    );
  });

  tearDown(() {
    SatuSehatService.resetToken();
    SatuSehatService.setHttpClientForTest(null);
    SatuSehatService.setConfigForTest();
  });

  test('Konfigurasi default Staging mengarah ke endpoint Staging', () {
    SatuSehatService.setConfigForTest();
    expect(SatuSehatService.isProduction, isFalse);
    expect(
      SatuSehatService.authUrl,
      'https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1',
    );
    expect(
      SatuSehatService.baseUrl,
      'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1',
    );
    expect(
      SatuSehatService.masterDataUrl,
      'https://api-satusehat-stg.dto.kemkes.go.id/masterdata/v2',
    );
  });

  test(
    'Mode Production mengubah seluruh endpoint dan menolak kredensial kosong',
    () async {
      SatuSehatService.setConfigForTest(
        production: true,
        clientId: '',
        clientSecret: '',
        organizationId: '',
      );

      expect(SatuSehatService.isProduction, isTrue);
      expect(
        SatuSehatService.authUrl,
        'https://api-satusehat.kemkes.go.id/oauth2/v1',
      );
      expect(
        SatuSehatService.baseUrl,
        'https://api-satusehat.kemkes.go.id/fhir-r4/v1',
      );
      expect(
        SatuSehatService.masterDataUrl,
        'https://api-satusehat.kemkes.go.id/masterdata/v2',
      );

      await expectLater(
        () => SatuSehatService.getProvinsi(),
        throwsA(
          isA<SatuSehatException>()
              .having(
                (e) => e.category,
                'category',
                SatuSehatErrorCategory.credentialsOrPermission,
              )
              .having(
                (e) => e.message,
                'message',
                isNot(contains('--dart-define')),
              ),
        ),
      );
    },
  );

  test('Mode Production menolak penggunaan kredensial Staging', () async {
    SatuSehatService.setConfigForTest(
      production: true,
      clientId: 'stg-cid',
      clientSecret: 'stg-sec',
      organizationId: 'stg-org',
      isStagingCredential: true,
    );

    await expectLater(
      () => SatuSehatService.cekIhsByNik('3171234567890001'),
      throwsA(
        isA<SatuSehatException>().having(
          (e) => e.category,
          'category',
          SatuSehatErrorCategory.credentialsOrPermission,
        ),
      ),
    );
  });

  test(
    'OAuth2 dan pencarian NIK menggunakan host Production saat aktif',
    () async {
      final hitHosts = <String>[];

      SatuSehatService.setConfigForTest(
        production: true,
        clientId: 'prod-client-id-123',
        clientSecret: 'prod-client-secret-456',
        organizationId: '11111111-2222-3333-4444-555555555555',
      );

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          hitHosts.add(
            '${request.method} ${request.url.host}${request.url.path}',
          );
          if (request.url.path.endsWith('/accesstoken')) {
            expect(request.url.host, 'api-satusehat.kemkes.go.id');
            return http.Response(
              jsonEncode({'access_token': 'prod-tok', 'expires_in': '3600'}),
              200,
            );
          }

          if (request.url.path.endsWith('/Patient')) {
            expect(request.url.host, 'api-satusehat.kemkes.go.id');
            return http.Response(
              jsonEncode({
                'resourceType': 'Bundle',
                'total': 1,
                'entry': [
                  {
                    'resource': {'id': 'P00000000001'},
                  },
                ],
              }),
              200,
            );
          }

          return http.Response('Not found', 404);
        }),
      );

      final ihs = await SatuSehatService.cekIhsByNik('3171234567890001');
      expect(ihs, 'P00000000001');
      expect(hitHosts, [
        'POST api-satusehat.kemkes.go.id/oauth2/v1/accesstoken',
        'GET api-satusehat.kemkes.go.id/fhir-r4/v1/Patient',
      ]);
    },
  );

  test('Pemetaan masterdata provinsi, kabupaten, kecamatan, kelurahan tidak tertukar', () async {
    final recordedQueries = <String>[];

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-wil', 'expires_in': '3600'}),
            200,
          );
        }

        recordedQueries.add('${request.url.path}?${request.url.query}');

        if (request.url.path.endsWith('/provinces')) {
          return http.Response(
            jsonEncode({
              'status': 200,
              'error': false,
              'data': [
                {'code': '31', 'name': 'DKI Jakarta', 'parent_code': ''},
              ],
              'meta': {
                'page': {'limit': 10},
                'cursors': {'next': ''},
              },
            }),
            200,
          );
        }

        if (request.url.path.endsWith('/cities')) {
          expect(request.url.queryParameters['province_codes'], '31');
          return http.Response(
            jsonEncode({
              'status': 200,
              'error': false,
              'data': [
                {
                  'code': '3171',
                  'name': 'Kota Adm. Jakarta Pusat',
                  'parent_code': '31',
                },
              ],
              'meta': {
                'page': {'limit': 10},
                'cursors': {'next': ''},
              },
            }),
            200,
          );
        }

        if (request.url.path.endsWith('/districts')) {
          expect(request.url.queryParameters['city_codes'], '3171');
          return http.Response(
            jsonEncode({
              'status': 200,
              'error': false,
              'data': [
                {'code': '317101', 'name': 'Gambir', 'parent_code': '3171'},
              ],
              'meta': {
                'page': {'limit': 10},
                'cursors': {'next': ''},
              },
            }),
            200,
          );
        }

        if (request.url.path.endsWith('/sub-districts')) {
          expect(request.url.queryParameters['district_codes'], '317101');
          return http.Response(
            jsonEncode({
              'status': 200,
              'error': false,
              'data': [
                {
                  'code': '3171011002',
                  'name': 'Cideng',
                  'parent_code': '317101',
                },
              ],
              'meta': {
                'page': {'limit': 10},
                'cursors': {'next': ''},
              },
            }),
            200,
          );
        }

        return http.Response('Not found', 404);
      }),
    );

    final prov = await SatuSehatService.getProvinsi();
    final kab = await SatuSehatService.getKabupaten(prov.first['code']!);
    final kec = await SatuSehatService.getKecamatan(kab.first['code']!);
    final kel = await SatuSehatService.getKelurahan(kec.first['code']!);

    expect(prov.first['code'], '31');
    expect(kab.first['code'], '3171');
    expect(kec.first['code'], '317101');
    expect(kel.first['code'], '3171011002');
    expect(recordedQueries, [
      '/masterdata/v2/provinces?current_page=1',
      '/masterdata/v2/cities?current_page=1&province_codes=31',
      '/masterdata/v2/districts?current_page=1&city_codes=3171',
      '/masterdata/v2/sub-districts?current_page=1&district_codes=317101',
    ]);
  });

  test(
    'getProvinsi menangani pagination cursor SATUSEHAT V2 dan data: null',
    () async {
      var tokenCalls = 0;
      final requestedPages = <String>[];

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            tokenCalls++;
            return http.Response(
              jsonEncode({
                'access_token': 'tok-123',
                'expires_in': '14399',
                'token_type': 'Bearer',
              }),
              200,
            );
          }

          if (request.url.path.endsWith('/provinces')) {
            final page = request.url.queryParameters['current_page'];
            requestedPages.add(page ?? '');
            if (page == '1') {
              return http.Response(
                jsonEncode({
                  'status': 200,
                  'error': false,
                  'data': [
                    {'code': '31', 'name': 'DKI Jakarta', 'parent_code': ''},
                    {'code': '11', 'name': 'Aceh', 'parent_code': ''},
                  ],
                  'meta': {
                    'page': {'limit': 2},
                    'cursors': {'next': 'MzE='},
                  },
                }),
                200,
              );
            }

            if (page == '2') {
              return http.Response(
                jsonEncode({
                  'status': 200,
                  'error': false,
                  'data': [
                    {'code': '32', 'name': 'Jawa Barat', 'parent_code': ''},
                  ],
                  'meta': {
                    'page': {'limit': 2},
                    'cursors': {'next': 'MzI='},
                  },
                }),
                200,
              );
            }
          }

          return http.Response('Not found', 404);
        }),
      );

      final provinsi = await SatuSehatService.getProvinsi();

      expect(tokenCalls, 1);
      expect(requestedPages, ['1', '2']);
      expect(provinsi.map((e) => e['name']).toList(), [
        'Aceh',
        'DKI Jakarta',
        'Jawa Barat',
      ]);
    },
  );

  test('Auto-refresh token saat endpoint mengembalikan 401', () async {
    var tokenCount = 0;

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          tokenCount++;
          return http.Response(
            jsonEncode({
              'access_token': 'tok-$tokenCount',
              'expires_in': '3600',
            }),
            200,
          );
        }

        if (request.url.path.endsWith('/Patient')) {
          if (request.headers['Authorization'] == 'Bearer tok-1') {
            return http.Response('Unauthorized', 401);
          }
          return http.Response(
            jsonEncode({
              'resourceType': 'Bundle',
              'total': 1,
              'entry': [
                {
                  'resource': {'id': 'P12345678901'},
                },
              ],
            }),
            200,
          );
        }

        return http.Response('Not found', 404);
      }),
    );

    final ihs = await SatuSehatService.cekIhsByNik('3171234567890001');

    expect(tokenCount, 2);
    expect(ihs, 'P12345678901');
  });

  test('daftarkanPasien POST 201 sukses dengan administrativeCode valid tanpa duplikasi extension', () async {
    Map<String, dynamic>? sentBody;
    String? contentTypeHeader;

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-reg', 'expires_in': '3600'}),
            200,
          );
        }

        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
            200,
          );
        }

        if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
          contentTypeHeader = request.headers['Content-Type'];
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'resourceType': 'Patient', 'id': 'P99887766554'}),
            201,
          );
        }

        return http.Response('Not found', 404);
      }),
    );

    final result = await SatuSehatService.daftarkanPasien(
      nik: '3171234567890001',
      namaLengkap: 'Budi Santoso',
      gender: 'male',
      tanggalLahir: '1995-08-17',
      alamat: 'Jl. Merdeka No. 1',
      kota: 'Kota Adm. Jakarta Pusat',
      provinsi: 'DKI Jakarta',
      kodePos: '10110',
      statusPernikahan: 'M',
      kodeProvinsi: '31',
      kodeKabupaten: '3171',
      kodeKecamatan: '317101',
      kodeKelurahan: '3171011002',
      rt: '01',
      rw: '02',
      noHp: '08123456789',
    );

    expect(result.ihsNumber, 'P99887766554');
    expect(result.tanpaKodeWilayah, isFalse);
    expect(result.sudahTerdaftarSebelumnya, isFalse);
    expect(contentTypeHeader, startsWith('application/json'));
    expect(sentBody?['resourceType'], 'Patient');
    expect(sentBody?['active'], true);
    expect(sentBody?['deceasedBoolean'], false);

    final addr = (sentBody?['address'] as List).first as Map<String, dynamic>;
    expect(addr['use'], 'home');
    expect(addr['type'], 'both');
    expect(addr['city'], 'Kota Adm. Jakarta Pusat');
    expect(addr['postalCode'], '10110');
    expect(addr['country'], 'ID');

    final extensions = addr['extension'] as List;
    expect(extensions.length, 1);
    final ext = extensions.first as Map<String, dynamic>;
    expect(
      ext['url'],
      'https://fhir.kemkes.go.id/r4/StructureDefinition/administrativeCode',
    );
    expect(ext['extension'], [
      {'url': 'province', 'valueCode': '31'},
      {'url': 'city', 'valueCode': '3171'},
      {'url': 'district', 'valueCode': '317101'},
      {'url': 'village', 'valueCode': '3171011002'},
      {'url': 'rt', 'valueCode': '01'},
      {'url': 'rw', 'valueCode': '02'},
    ]);
  });

  test('HTTP 201 yang bukan resource Patient valid ditolak sebagai fhirFormatError', () async {
    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-bad201', 'expires_in': '3600'}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'id': 'not-patient',
            }),
            201,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    await expectLater(
      () => SatuSehatService.daftarkanPasien(
        nik: '3171234567890001',
        namaLengkap: 'Budi Santoso',
        gender: 'male',
        tanggalLahir: '1995-08-17',
        alamat: 'Jl. Merdeka No. 1',
        kota: 'Kota Adm. Jakarta Pusat',
        provinsi: 'DKI Jakarta',
        kodePos: '10110',
        statusPernikahan: 'M',
        kodeProvinsi: '31',
        kodeKabupaten: '3171',
        kodeKecamatan: '317101',
        kodeKelurahan: '3171011002',
        rt: '01',
        rw: '02',
      ),
      throwsA(
        isA<SatuSehatException>().having(
          (e) => e.category,
          'category',
          SatuSehatErrorCategory.fhirFormatError,
        ),
      ),
    );
  });

  test('daftarkanPasien mencegah duplikasi bila NIK sudah terdaftar', () async {
    var postCalls = 0;

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-dup', 'expires_in': '3600'}),
            200,
          );
        }

        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'resourceType': 'Bundle',
              'total': 1,
              'entry': [
                {
                  'resource': {'id': 'P55555555555'},
                },
              ],
            }),
            200,
          );
        }

        if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
          postCalls++;
          return http.Response('{}', 201);
        }

        return http.Response('Not found', 404);
      }),
    );

    final result = await SatuSehatService.daftarkanPasien(
      nik: '3171234567890001',
      namaLengkap: 'Budi Santoso',
      gender: 'male',
      tanggalLahir: '1995-08-17',
      alamat: 'Jl. Merdeka No. 1',
      kota: 'Kota Adm. Jakarta Pusat',
      provinsi: 'DKI Jakarta',
      kodePos: '10110',
      statusPernikahan: 'M',
      kodeProvinsi: '31',
      kodeKabupaten: '3171',
      kodeKecamatan: '317101',
      kodeKelurahan: '3171011002',
      rt: '01',
      rw: '02',
    );

    expect(result.ihsNumber, 'P55555555555');
    expect(result.sudahTerdaftarSebelumnya, isTrue);
    expect(result.tanpaKodeWilayah, isFalse);
    expect(postCalls, 0);
  });

  test('Rule 10621 di Staging TIDAK mengirim ulang tanpa administrativeCode dan melempar administrativeCodeError', () async {
    final postBodies = <Map<String, dynamic>>[];

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-stg', 'expires_in': '3600'}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
          final parsed = jsonDecode(request.body) as Map<String, dynamic>;
          postBodies.add(parsed);
          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'issue': [
                {
                  'severity': 'error',
                  'code': 'value',
                  'details': {
                    'text':
                        'Invalid extension url: province (RuleNumber: 10621)',
                  },
                },
              ],
            }),
            400,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    await expectLater(
      () => SatuSehatService.daftarkanPasien(
        nik: '3171234567890001',
        namaLengkap: 'Budi Santoso',
        gender: 'male',
        tanggalLahir: '1995-08-17',
        alamat: 'Jl. Merdeka No. 1',
        kota: 'Kota Adm. Jakarta Pusat',
        provinsi: 'DKI Jakarta',
        kodePos: '10110',
        statusPernikahan: 'M',
        kodeProvinsi: '31',
        kodeKabupaten: '3171',
        kodeKecamatan: '317101',
        kodeKelurahan: '3171011002',
        rt: '01',
        rw: '02',
      ),
      throwsA(
        isA<SatuSehatException>()
            .having((e) => e.isAdministrativeCodeServerBug, 'bug flag', isTrue)
            .having(
              (e) => e.category,
              'category',
              SatuSehatErrorCategory.administrativeCodeError,
            )
            .having((e) => e.statusCode, 'statusCode', 400),
      ),
    );

    expect(postBodies.length, 1);
    expect(
      ((postBodies.first['address'] as List).first as Map).containsKey(
        'extension',
      ),
      isTrue,
    );
  });

  test('HTTP 400 dengan RuleNumber 10621-10624 melempar administrativeCodeError tanpa fallback', () async {
    for (final rule in ['10621', '10622', '10623', '10624']) {
      var postCount = 0;
      SatuSehatService.resetToken();

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            return http.Response(
              jsonEncode({
                'access_token': 'tok-err-$rule',
                'expires_in': '3600',
              }),
              200,
            );
          }

          if (request.url.path.endsWith('/Patient') &&
              request.method == 'GET') {
            return http.Response(
              jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
              200,
            );
          }

          if (request.url.path.endsWith('/Patient') &&
              request.method == 'POST') {
            postCount++;
            return http.Response(
              jsonEncode({
                'resourceType': 'OperationOutcome',
                'issue': [
                  {
                    'severity': 'error',
                    'code': 'value',
                    'details': {
                      'text':
                          'Element not found: Patient.address[0].extension (RuleNumber: $rule)',
                    },
                  },
                ],
              }),
              400,
            );
          }

          return http.Response('Not found', 404);
        }),
      );

      await expectLater(
        () => SatuSehatService.daftarkanPasien(
          nik: '3171234567890001',
          namaLengkap: 'Budi Santoso',
          gender: 'male',
          tanggalLahir: '1995-08-17',
          alamat: 'Jl. Merdeka No. 1',
          kota: 'Kota Adm. Jakarta Pusat',
          provinsi: 'DKI Jakarta',
          kodePos: '10110',
          statusPernikahan: 'M',
          kodeProvinsi: '31',
          kodeKabupaten: '3171',
          kodeKecamatan: '317101',
          kodeKelurahan: '3171011002',
          rt: '01',
          rw: '02',
        ),
        throwsA(
          isA<SatuSehatException>()
              .having(
                (e) => e.isAdministrativeCodeServerBug,
                'bug flag',
                isTrue,
              )
              .having(
                (e) => e.category,
                'category',
                SatuSehatErrorCategory.administrativeCodeError,
              )
              .having(
                (e) => e.message,
                'message',
                isNot(contains('--dart-define')),
              )
              .having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      expect(postCount, 1);
    }
  });

  test('Rule 10621 di Production TIDAK fallback dan melempar administrativeCodeError', () async {
    var postCount = 0;

    SatuSehatService.setConfigForTest(
      production: true,
      clientId: 'prod-cid',
      clientSecret: 'prod-csec',
    );

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-prod', 'expires_in': '3600'}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
          postCount++;
          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'issue': [
                {
                  'severity': 'error',
                  'code': 'value',
                  'details': {
                    'text':
                        'Invalid extension url: province (RuleNumber: 10621)',
                  },
                },
              ],
            }),
            400,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    await expectLater(
      () => SatuSehatService.daftarkanPasien(
        nik: '3171234567890001',
        namaLengkap: 'Budi Santoso',
        gender: 'male',
        tanggalLahir: '1995-08-17',
        alamat: 'Jl. Merdeka No. 1',
        kota: 'Kota Adm. Jakarta Pusat',
        provinsi: 'DKI Jakarta',
        kodePos: '10110',
        statusPernikahan: 'M',
        kodeProvinsi: '31',
        kodeKabupaten: '3171',
        kodeKecamatan: '317101',
        kodeKelurahan: '3171011002',
        rt: '01',
        rw: '02',
      ),
      throwsA(
        isA<SatuSehatException>()
            .having(
              (e) => e.category,
              'category',
              SatuSehatErrorCategory.administrativeCodeError,
            )
            .having((e) => e.message, 'message', isNot(contains('Staging')))
            .having(
              (e) => e.message,
              'message',
              isNot(contains('--dart-define')),
            ),
      ),
    );
    expect(postCount, 1);
  });

  test('Penanganan HTTP 400, 401, 403, 404, 422, 500, dan Rule 20004 menghasilkan kategori tepat', () async {
    final expectedCategories = {
      400: SatuSehatErrorCategory.validationError,
      401: SatuSehatErrorCategory.credentialsOrPermission,
      403: SatuSehatErrorCategory.credentialsOrPermission,
      404: SatuSehatErrorCategory.serverError,
      422: SatuSehatErrorCategory.validationError,
      500: SatuSehatErrorCategory.serverError,
    };

    for (final entry in expectedCategories.entries) {
      final code = entry.key;
      SatuSehatService.resetToken();
      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            return http.Response(
              jsonEncode({'access_token': 'tok-http', 'expires_in': '3600'}),
              200,
            );
          }

          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'issue': [
                {
                  'severity': 'error',
                  'code': 'invalid',
                  'details': {'text': 'Simulasi error HTTP $code'},
                },
              ],
            }),
            code,
          );
        }),
      );

      await expectLater(
        () => SatuSehatService.cekIhsByNik('3171234567890001'),
        throwsA(
          isA<SatuSehatException>()
              .having((e) => e.statusCode, 'statusCode', code)
              .having((e) => e.category, 'category', entry.value)
              .having((e) => e.issueDetails, 'issueDetails', [
                'Simulasi error HTTP $code',
              ])
              .having(
                (e) => e.message,
                'message',
                isNot(contains('"resourceType"')),
              ),
        ),
      );
    }

    // Rule Number: 20004 (HTTP 400 access class) harus dikategorikan credentialsOrPermission.
    SatuSehatService.resetToken();
    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-20004', 'expires_in': '3600'}),
            200,
          );
        }
        if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
          return http.Response(
            jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'resourceType': 'OperationOutcome',
            'issue': [
              {
                'severity': 'error',
                'code': 'access',
                'details': {
                  'text': 'Resource Patient is not allowed for current access class (Rule Number: 20004)',
                },
              },
            ],
          }),
          400,
        );
      }),
    );

    await expectLater(
      () => SatuSehatService.daftarkanPasien(
        nik: '3171234567890001',
        namaLengkap: 'Budi Santoso',
        gender: 'male',
        tanggalLahir: '1995-08-17',
        alamat: 'Jl. Merdeka No. 1',
        kota: 'Kota Adm. Jakarta Pusat',
        provinsi: 'DKI Jakarta',
        kodePos: '10110',
        statusPernikahan: 'M',
        kodeProvinsi: '31',
        kodeKabupaten: '3171',
        kodeKecamatan: '317101',
        kodeKelurahan: '3171011002',
        rt: '01',
        rw: '02',
      ),
      throwsA(
        isA<SatuSehatException>().having(
          (e) => e.category,
          'category',
          SatuSehatErrorCategory.credentialsOrPermission,
        ),
      ),
    );
  });

  test('Penanganan kegagalan jaringan dan timeout', () async {
    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        throw http.ClientException('Failed host lookup');
      }),
    );

    await expectLater(
      () => SatuSehatService.getProvinsi(),
      throwsA(
        isA<SatuSehatException>()
            .having(
              (e) => e.category,
              'category',
              SatuSehatErrorCategory.networkError,
            )
            .having(
              (e) => e.message,
              'message',
              contains('Tidak dapat terhubung ke layanan SATUSEHAT'),
            ),
      ),
    );

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        throw TimeoutException('Request timed out');
      }),
    );

    await expectLater(
      () => SatuSehatService.getProvinsi(),
      throwsA(
        isA<SatuSehatException>()
            .having(
              (e) => e.category,
              'category',
              SatuSehatErrorCategory.networkError,
            )
            .having((e) => e.message, 'message', contains('terlalu lama')),
      ),
    );
  });

  test(
    'cekIhsByDemografi mengembalikan IHS bila hasil unik (total == 1)',
    () async {
      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            return http.Response(
              jsonEncode({'access_token': 'tok-demo', 'expires_in': '3600'}),
              200,
            );
          }

          if (request.url.path.endsWith('/Patient')) {
            expect(request.url.queryParameters['name'], 'Siti Aminah');
            expect(request.url.queryParameters['birthdate'], '1990-05-12');
            expect(request.url.queryParameters['gender'], 'female');
            return http.Response(
              jsonEncode({
                'resourceType': 'Bundle',
                'total': 1,
                'entry': [
                  {
                    'resource': {'id': 'P03647103112'},
                  },
                ],
              }),
              200,
            );
          }

          return http.Response('Not found', 404);
        }),
      );

      final ihs = await SatuSehatService.cekIhsByDemografi(
        namaLengkap: 'Siti Aminah',
        tanggalLahir: '1990-05-12',
        gender: 'female',
      );
      expect(ihs, 'P03647103112');
    },
  );

  test(
    'daftarkanPasien menolak format kode administratif yang tidak valid',
    () async {
      await expectLater(
        () => SatuSehatService.daftarkanPasien(
          nik: '3171234567890001',
          namaLengkap: 'Budi Santoso',
          gender: 'male',
          tanggalLahir: '1995-08-17',
          alamat: 'Jl. Merdeka No. 1',
          kota: 'Kota Adm. Jakarta Pusat',
          provinsi: 'DKI Jakarta',
          kodePos: '10110',
          statusPernikahan: 'M',
          kodeProvinsi: 'ABC',
          kodeKabupaten: '3171',
          kodeKecamatan: '317101',
          kodeKelurahan: '3171011002',
          rt: '01',
          rw: '02',
        ),
        throwsA(
          isA<SatuSehatException>().having(
            (e) => e.category,
            'category',
            SatuSehatErrorCategory.administrativeCodeError,
          ),
        ),
      );
    },
  );

  test(
    'daftarkanPasien cek ulang NIK saat POST mengembalikan 409 atau 422',
    () async {
      for (final statusCode in [409, 422]) {
        var getCount = 0;
        SatuSehatService.resetToken();

        SatuSehatService.setHttpClientForTest(
          MockClient((request) async {
            if (request.url.path.endsWith('/accesstoken')) {
              return http.Response(
                jsonEncode({'access_token': 'tok-dup', 'expires_in': '3600'}),
                200,
              );
            }
            if (request.url.path.endsWith('/Patient') &&
                request.method == 'GET') {
              getCount++;
              if (getCount == 1) {
                return http.Response(
                  jsonEncode({
                    'resourceType': 'Bundle',
                    'total': 0,
                    'entry': [],
                  }),
                  200,
                );
              }
              return http.Response(
                jsonEncode({
                  'resourceType': 'Bundle',
                  'total': 1,
                  'entry': [
                    {
                      'resource': {'id': 'P77777777777'},
                    },
                  ],
                }),
                200,
              );
            }
            if (request.url.path.endsWith('/Patient') &&
                request.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'resourceType': 'OperationOutcome',
                  'issue': [
                    {
                      'severity': 'error',
                      'code': 'duplicate',
                      'details': {'text': 'Duplicate patient'},
                    },
                  ],
                }),
                statusCode,
              );
            }
            return http.Response('Not found', 404);
          }),
        );

        final result = await SatuSehatService.daftarkanPasien(
          nik: '3171234567890001',
          namaLengkap: 'Budi Santoso',
          gender: 'male',
          tanggalLahir: '1995-08-17',
          alamat: 'Jl. Merdeka No. 1',
          kota: 'Kota Adm. Jakarta Pusat',
          provinsi: 'DKI Jakarta',
          kodePos: '10110',
          statusPernikahan: 'M',
          kodeProvinsi: '31',
          kodeKabupaten: '3171',
          kodeKecamatan: '317101',
          kodeKelurahan: '3171011002',
          rt: '01',
          rw: '02',
        );
        expect(result.ihsNumber, 'P77777777777');
        expect(result.sudahTerdaftarSebelumnya, isTrue);
        expect(getCount, 2);
      }
    },
  );

  test(
    'Retry otomatis 1x pada TimeoutException untuk GET idempotent',
    () async {
      var getAttempts = 0;

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            return http.Response(
              jsonEncode({'access_token': 'tok-retry', 'expires_in': '3600'}),
              200,
            );
          }
          if (request.url.path.endsWith('/Patient')) {
            getAttempts++;
            if (getAttempts == 1) {
              throw TimeoutException('Stale socket timeout');
            }
            return http.Response(
              jsonEncode({
                'resourceType': 'Bundle',
                'total': 1,
                'entry': [
                  {
                    'resource': {'id': 'P88888888888'},
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('Not found', 404);
        }),
      );

      final ihs = await SatuSehatService.cekIhsByNik('3171234567890001');
      expect(ihs, 'P88888888888');
      expect(getAttempts, 2);
    },
  );

  test('Masterdata V2 di-cache di memori agar tidak reload berulang', () async {
    var provinceHttpCalls = 0;

    SatuSehatService.setHttpClientForTest(
      MockClient((request) async {
        if (request.url.path.endsWith('/accesstoken')) {
          return http.Response(
            jsonEncode({'access_token': 'tok-cache', 'expires_in': '3600'}),
            200,
          );
        }
        if (request.url.path.endsWith('/provinces')) {
          provinceHttpCalls++;
          return http.Response(
            jsonEncode({
              'status': 200,
              'error': false,
              'data': [
                {'code': '35', 'name': 'Jawa Timur', 'parent_code': ''},
              ],
              'meta': {
                'page': {'limit': 10},
                'cursors': {'next': ''},
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final first = await SatuSehatService.getProvinsi();
    final second = await SatuSehatService.getProvinsi();

    expect(provinceHttpCalls, 1);
    expect(first.first['code'], '35');
    expect(second.first['code'], '35');
  });

  test(
    'POST Patient tidak blind-retry pada TimeoutException agar bebas duplikasi',
    () async {
      var postAttempts = 0;

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          if (request.url.path.endsWith('/accesstoken')) {
            return http.Response(
              jsonEncode({'access_token': 'tok-post-to', 'expires_in': '3600'}),
              200,
            );
          }
          if (request.url.path.endsWith('/Patient') &&
              request.method == 'GET') {
            return http.Response(
              jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
              200,
            );
          }
          if (request.url.path.endsWith('/Patient') &&
              request.method == 'POST') {
            postAttempts++;
            throw TimeoutException('Write timed out');
          }
          return http.Response('Not found', 404);
        }),
      );

      await expectLater(
        () => SatuSehatService.daftarkanPasien(
          nik: '3171234567890001',
          namaLengkap: 'Budi Santoso',
          gender: 'male',
          tanggalLahir: '1995-08-17',
          alamat: 'Jl. Merdeka No. 1',
          kota: 'Kota Adm. Jakarta Pusat',
          provinsi: 'DKI Jakarta',
          kodePos: '10110',
          statusPernikahan: 'M',
          kodeProvinsi: '31',
          kodeKabupaten: '3171',
          kodeKecamatan: '317101',
          kodeKelurahan: '3171011002',
          rt: '01',
          rw: '02',
        ),
        throwsA(
          isA<SatuSehatException>().having(
            (e) => e.category,
            'category',
            SatuSehatErrorCategory.networkError,
          ),
        ),
      );
      expect(postAttempts, 1);
    },
  );

  test(
    'SocketException DNS gagal cepat tanpa mengulang loop timeout',
    () async {
      var attempts = 0;

      SatuSehatService.setHttpClientForTest(
        MockClient((request) async {
          attempts++;
          throw const SocketException(
            'Failed host lookup: api-satusehat-stg.dto.kemkes.go.id',
          );
        }),
      );

      await expectLater(
        () => SatuSehatService.getProvinsi(),
        throwsA(
          isA<SatuSehatException>()
              .having(
                (e) => e.category,
                'category',
                SatuSehatErrorCategory.networkError,
              )
              .having((e) => e.message, 'message', contains('DNS')),
        ),
      );
      expect(attempts, 1);
    },
  );
}
