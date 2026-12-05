import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:migracare/screens/hubungkan_satusehat_page.dart';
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

  http.Response masterdataResponse(List<Map<String, String>> items) {
    return http.Response(
      jsonEncode({
        'status': 200,
        'error': false,
        'data': items,
        'meta': {
          'page': {'limit': 10},
          'cursors': {'next': ''},
        },
      }),
      200,
    );
  }

  Future<void> isiFormLengkap(WidgetTester tester) async {
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'NIK (16 digit)'),
      '3171234567890001',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama lengkap sesuai KTP'),
      'Budi Santoso',
    );

    await tester.tap(find.text('Pilih tanggal lahir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama jalan / alamat lengkap'),
      'Jl. Merdeka No. 1',
    );

    // Pilih Provinsi -> Kabupaten -> Kecamatan -> Kelurahan
    final provDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Provinsi',
    );
    await tester.ensureVisible(provDropdown);
    await tester.tap(provDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('DKI Jakarta').last);
    await tester.pumpAndSettle();

    final kabDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Kabupaten/Kota',
    );
    await tester.ensureVisible(kabDropdown);
    await tester.tap(kabDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kota Adm. Jakarta Pusat').last);
    await tester.pumpAndSettle();

    final kecDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Kecamatan',
    );
    await tester.ensureVisible(kecDropdown);
    await tester.tap(kecDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gambir').last);
    await tester.pumpAndSettle();

    final kelDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Desa/Kelurahan',
    );
    await tester.ensureVisible(kelDropdown);
    await tester.tap(kelDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cideng').last);
    await tester.pumpAndSettle();

    final rtField = find.widgetWithText(TextFormField, 'RT');
    await tester.ensureVisible(rtField);
    await tester.enterText(rtField, '01');

    final rwField = find.widgetWithText(TextFormField, 'RW');
    await tester.ensureVisible(rwField);
    await tester.enterText(rwField, '02');

    final posField = find.widgetWithText(TextFormField, 'Kode pos');
    await tester.ensureVisible(posField);
    await tester.enterText(posField, '10110');
  }

  MockClient buatMockStandar({
    Future<http.Response> Function(http.Request request)? onPostPatient,
    Future<http.Response> Function(http.Request request)? onGetPatient,
  }) {
    return MockClient((request) async {
      if (request.url.path.endsWith('/accesstoken')) {
        return http.Response(
          jsonEncode({'access_token': 'tok-ui', 'expires_in': '3600'}),
          200,
        );
      }
      if (request.url.path.endsWith('/provinces')) {
        return masterdataResponse([
          {'code': '31', 'name': 'DKI Jakarta', 'parent_code': ''},
          {'code': '32', 'name': 'Jawa Barat', 'parent_code': ''},
        ]);
      }
      if (request.url.path.endsWith('/cities')) {
        final prov = request.url.queryParameters['province_codes'];
        if (prov == '31') {
          return masterdataResponse([
            {
              'code': '3171',
              'name': 'Kota Adm. Jakarta Pusat',
              'parent_code': '31',
            },
          ]);
        }
        return masterdataResponse([
          {'code': '3273', 'name': 'Kota Bandung', 'parent_code': '32'},
        ]);
      }
      if (request.url.path.endsWith('/districts')) {
        return masterdataResponse([
          {'code': '317101', 'name': 'Gambir', 'parent_code': '3171'},
        ]);
      }
      if (request.url.path.endsWith('/sub-districts')) {
        return masterdataResponse([
          {'code': '3171011002', 'name': 'Cideng', 'parent_code': '317101'},
        ]);
      }
      if (request.url.path.endsWith('/Patient') && request.method == 'GET') {
        if (onGetPatient != null) return onGetPatient(request);
        return http.Response(
          jsonEncode({'resourceType': 'Bundle', 'total': 0, 'entry': []}),
          200,
        );
      }
      if (request.url.path.endsWith('/Patient') && request.method == 'POST') {
        if (onPostPatient != null) return onPostPatient(request);
        return http.Response(
          jsonEncode({'resourceType': 'Patient', 'id': 'P11112222333'}),
          201,
        );
      }
      return http.Response('Not found', 404);
    });
  }

  Widget bungkusHalaman({
    required Future<void> Function(String uid, Map<String, dynamic> data)
        onSave,
  }) {
    return MaterialApp(
      home: HubungkanSatusehatPage(
        getCurrentUserId: () => 'uid-test-1',
        saveUserConnection: onSave,
      ),
    );
  }

  testWidgets(
      'Sukses penuh: mengirim kode wilayah, menyimpan IHS, dan mencegah double submit',
      (tester) async {
    Map<String, dynamic>? savedData;
    Map<String, dynamic>? postedBody;
    var postCalls = 0;
    final postCompleter = Completer<http.Response>();

    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onPostPatient: (request) {
          postCalls++;
          postedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return postCompleter.future;
        },
      ),
    );

    await tester.pumpWidget(
      bungkusHalaman(
        onSave: (uid, data) async {
          savedData = data;
        },
      ),
    );

    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pump();

    // Saat proses berjalan, tombol harus nonaktif dan menampilkan loading.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final buttonWidget = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(buttonWidget.onPressed, isNull);

    // Tap kedua tidak memicu submit ganda.
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    postCompleter.complete(
      http.Response(
        jsonEncode({'resourceType': 'Patient', 'id': 'P11112222333'}),
        201,
      ),
    );
    await tester.pumpAndSettle();

    expect(postCalls, 1);
    expect(savedData?['satusehatId'], 'P11112222333');
    expect(savedData?['satusehatPartialAddress'], isFalse);

    // Pastikan kode wilayah yang dikirim adalah KODE, bukan nama.
    final addr = (postedBody?['address'] as List).first as Map<String, dynamic>;
    final subExts =
        ((addr['extension'] as List).first as Map)['extension'] as List;
    expect(subExts, [
      {'url': 'province', 'valueCode': '31'},
      {'url': 'city', 'valueCode': '3171'},
      {'url': 'district', 'valueCode': '317101'},
      {'url': 'village', 'valueCode': '3171011002'},
      {'url': 'rt', 'valueCode': '01'},
      {'url': 'rw', 'valueCode': '02'},
    ]);

    expect(find.text('Berhasil!'), findsOneWidget);
    expect(find.textContaining('P11112222333'), findsOneWidget);
  });

  testWidgets('Mengganti Provinsi mereset dropdown Kabupaten/Kecamatan/Kelurahan',
      (tester) async {
    SatuSehatService.setHttpClientForTest(buatMockStandar());

    await tester.pumpWidget(
      bungkusHalaman(onSave: (_, _) async {}),
    );
    await tester.pumpAndSettle();

    final provDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Provinsi',
    );
    await tester.ensureVisible(provDropdown);
    await tester.tap(provDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('DKI Jakarta').last);
    await tester.pumpAndSettle();

    final kabDropdown = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.decoration.labelText == 'Kabupaten/Kota',
    );
    await tester.ensureVisible(kabDropdown);
    await tester.tap(kabDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kota Adm. Jakarta Pusat').last);
    await tester.pumpAndSettle();

    expect(find.text('Kota Adm. Jakarta Pusat'), findsOneWidget);

    // Ganti Provinsi ke Jawa Barat -> Kabupaten sebelumnya harus ter-reset.
    await tester.scrollUntilVisible(
      provDropdown,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(provDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jawa Barat').last);
    await tester.pumpAndSettle();

    expect(find.text('Kota Adm. Jakarta Pusat'), findsNothing);
    expect(find.text('Pilih Kabupaten/Kota'), findsOneWidget);
  });

  testWidgets(
      'NIK sudah terdaftar di SATUSEHAT langsung dihubungkan tanpa POST baru',
      (tester) async {
    Map<String, dynamic>? savedData;
    var postCalls = 0;

    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onGetPatient: (request) async {
          return http.Response(
            jsonEncode({
              'resourceType': 'Bundle',
              'total': 1,
              'entry': [
                {
                  'resource': {'id': 'P22223333444'},
                },
              ],
            }),
            200,
          );
        },
        onPostPatient: (request) async {
          postCalls++;
          return http.Response('{}', 201);
        },
      ),
    );

    await tester.pumpWidget(
      bungkusHalaman(
        onSave: (uid, data) async {
          savedData = data;
        },
      ),
    );

    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pumpAndSettle();

    expect(postCalls, 0);
    expect(savedData?['satusehatId'], 'P22223333444');
    expect(savedData?['satusehatPartialAddress'], isFalse);
    expect(find.text('Berhasil!'), findsOneWidget);
    expect(find.textContaining('sudah terdaftar di SATUSEHAT'), findsOneWidget);
  });

  testWidgets('Menampilkan dialog kategori bug validasi Staging',
      (tester) async {
    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onPostPatient: (request) async {
          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'issue': [
                {
                  'severity': 'error',
                  'code': 'value',
                  'details': {
                    'text': 'Invalid extension url: province (RuleNumber: 10621)',
                  },
                },
              ],
            }),
            400,
          );
        },
      ),
    );

    await tester.pumpWidget(bungkusHalaman(onSave: (_, _) async {}));
    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pumpAndSettle();

    expect(find.text('Kendala Data Wilayah Alamat'), findsOneWidget);
    expect(find.textContaining('--dart-define'), findsNothing);
  });

  testWidgets('Menampilkan dialog kategori kesalahan validasi umum (422)',
      (tester) async {
    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onPostPatient: (request) async {
          return http.Response(
            jsonEncode({
              'resourceType': 'OperationOutcome',
              'issue': [
                {
                  'severity': 'error',
                  'code': 'invalid',
                  'details': {'text': 'Birthdate mismatch with Dukcapil'},
                },
              ],
            }),
            422,
          );
        },
      ),
    );

    await tester.pumpWidget(bungkusHalaman(onSave: (_, _) async {}));
    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pumpAndSettle();

    expect(
      find.text('Data Identitas Belum Sesuai'),
      findsOneWidget,
    );
    expect(find.textContaining('OperationOutcome'), findsNothing);
  });

  testWidgets('Menampilkan dialog kategori kredensial/izin (403)',
      (tester) async {
    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onGetPatient: (request) async {
          return http.Response('Forbidden', 403);
        },
      ),
    );

    await tester.pumpWidget(bungkusHalaman(onSave: (_, _) async {}));
    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pumpAndSettle();

    expect(find.text('Izin Layanan SATUSEHAT Bermasalah'), findsOneWidget);
    expect(find.textContaining('--dart-define'), findsNothing);
  });

  testWidgets('Menampilkan dialog kategori jaringan/timeout', (tester) async {
    SatuSehatService.setHttpClientForTest(
      buatMockStandar(
        onGetPatient: (request) async {
          throw TimeoutException('Request timed out');
        },
      ),
    );

    await tester.pumpWidget(bungkusHalaman(onSave: (_, _) async {}));
    await isiFormLengkap(tester);

    final tombolHubungkan = find.widgetWithText(FilledButton, 'Hubungkan');
    await tester.ensureVisible(tombolHubungkan);
    await tester.tap(tombolHubungkan);
    await tester.pumpAndSettle();

    expect(find.text('Koneksi Bermasalah'), findsOneWidget);
    expect(find.textContaining('terlalu lama'), findsOneWidget);
  });
}
