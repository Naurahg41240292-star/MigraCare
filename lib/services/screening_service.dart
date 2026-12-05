import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

class ScreeningResult {
  final String label;
  final double confidence;
  final List<MapEntry<String, double>> probabilities;

  ScreeningResult({
    required this.label,
    required this.confidence,
    required this.probabilities,
  });
}

class ScreeningService {
  ScreeningService._();

  static final ScreeningService instance = ScreeningService._();

  Interpreter? _interpreter;

  List<String> _featureOrder = [];
  List<String> _labels = [];
  List<String> _categoricalFeatures = [];
  List<List<double>> _categories = [];

  double _ageMean = 0.0;
  double _ageScale = 1.0;

  static const int expectedRawFeatures = 17;
  static const int expectedModelInputs = 46;
  static const int expectedOutputs = 6;

  bool get isLoaded => _interpreter != null;

  List<String> get featureOrder => List.unmodifiable(_featureOrder);

  List<String> get labels => List.unmodifiable(_labels);

  Future<void> ensureLoaded() async {
    if (isLoaded) return;

    try {
      // 1. Muat metadata Model D Final.
      final raw = await rootBundle.loadString(
        'assets/images/metadata_migrain_D_final.json',
      );

      final meta = jsonDecode(raw) as Map<String, dynamic>;

      _featureOrder = (meta['raw_feature_order'] as List)
          .map((e) => e.toString())
          .toList();

      _labels = (meta['classes'] as List)
          .map((e) => e.toString())
          .toList();

      _categoricalFeatures = (meta['categorical_features'] as List)
          .map((e) => e.toString())
          .toList();

      final rawCategories = meta['categorical_categories'] as List;

      _categories = rawCategories.map((item) {
        return (item as List)
            .map((value) => (value as num).toDouble())
            .toList();
      }).toList();

      // 2. Muat parameter StandardScaler untuk fitur Age.
      final means = meta['age_scaler_mean'] as List;
      final scales = meta['age_scaler_scale'] as List;

      if (means.length != 1 || scales.length != 1) {
        throw StateError('Parameter Age Scaler tidak valid.');
      }

      _ageMean = (means[0] as num).toDouble();
      _ageScale = (scales[0] as num).toDouble();

      if (!_ageMean.isFinite || !_ageScale.isFinite || _ageScale <= 0) {
        throw StateError('Nilai Age Scaler tidak valid.');
      }

      // 3. Validasi metadata.
      final inputShape = (meta['input_shape'] as num).toInt();
      final outputClasses = (meta['output_classes'] as num).toInt();

      if (_featureOrder.length != expectedRawFeatures) {
        throw StateError(
          'Fitur mentah harus $expectedRawFeatures, '
          'ditemukan ${_featureOrder.length}.',
        );
      }

      if (_categoricalFeatures.length != 16 || _categories.length != 16) {
        throw StateError('Jumlah fitur kategorik harus 16.');
      }

      if (_labels.length != expectedOutputs ||
          outputClasses != expectedOutputs) {
        throw StateError('Jumlah kelas output harus $expectedOutputs.');
      }

      if (inputShape != expectedModelInputs) {
        throw StateError(
          'Metadata harus memiliki $expectedModelInputs input, '
          'ditemukan $inputShape.',
        );
      }

      if (_featureOrder.first != 'Age') {
        throw StateError('Fitur pertama harus Age.');
      }

      if (_featureOrder.sublist(1).join(',') !=
          _categoricalFeatures.join(',')) {
        throw StateError(
          'Urutan fitur kategorik tidak sama dengan urutan fitur mentah.',
        );
      }

      // 4. Validasi total kategori untuk proses One-Hot Encoding.
      int totalInputs = 1; // Satu input untuk Age.

      for (final categories in _categories) {
        if (categories.isEmpty) {
          throw StateError('Ada kategori fitur yang kosong.');
        }

        totalInputs += categories.length;
      }

      if (totalInputs != expectedModelInputs) {
        throw StateError(
          'Total preprocessing $totalInputs, '
          'seharusnya $expectedModelInputs.',
        );
      }

      // 5. Muat model TFLite Model D Final.
      _interpreter = await Interpreter.fromAsset(
        'assets/images/model_migrain_D_final.tflite',
      );

      // 6. Pastikan bentuk tensor model sesuai metadata.
      final inputTensor = _interpreter!.getInputTensor(0);
      final outputTensor = _interpreter!.getOutputTensor(0);

      final inputShapeActual = inputTensor.shape;
      final outputShapeActual = outputTensor.shape;

      if (inputShapeActual.length != 2 ||
          inputShapeActual[1] != expectedModelInputs ||
          outputShapeActual.length != 2 ||
          outputShapeActual[1] != expectedOutputs) {
        throw StateError(
          'Bentuk TFLite tidak cocok. '
          'Input: $inputShapeActual, Output: $outputShapeActual.',
        );
      }

      print('======================================');
      print('MIGRACARE MODEL D FINAL BERHASIL DIMUAT');
      print('Fitur mentah: ${_featureOrder.length}');
      print('Fitur kategorik: ${_categoricalFeatures.length}');
      print('Input ANN: $inputShapeActual');
      print('Output ANN: $outputShapeActual');
      print('Label: $_labels');
      print('======================================');
    } catch (e) {
      _interpreter?.close();
      _interpreter = null;
      print('ERROR LOAD MODEL: $e');
      rethrow;
    }
  }

  // 7. Preprocessing 17 fitur mentah menjadi 46 input ANN.
  List<double> _preprocess(List<double> features) {
    if (features.length != expectedRawFeatures) {
      throw ArgumentError(
        'Input harus $expectedRawFeatures fitur, '
        'diterima ${features.length}.',
      );
    }

    if (features.any((value) => !value.isFinite)) {
      throw ArgumentError('Input memiliki nilai tidak valid.');
    }

    final processed = <double>[];

    // Age: StandardScaler.
    final scaledAge = (features[0] - _ageMean) / _ageScale;
    processed.add(scaledAge);

    // 16 fitur kategorik: One-Hot Encoding.
    for (int i = 0; i < _categoricalFeatures.length; i++) {
      final rawIndex = i + 1;
      final value = features[rawIndex];
      final availableCategories = _categories[i];

      final isKnown = availableCategories.any(
        (category) => category == value,
      );

      if (!isKnown) {
        throw ArgumentError(
          'Nilai $value untuk fitur ${_categoricalFeatures[i]} '
          'tidak ditemukan. Kategori tersedia: $availableCategories',
        );
      }

      for (final category in availableCategories) {
        processed.add(value == category ? 1.0 : 0.0);
      }
    }

    if (processed.length != expectedModelInputs) {
      throw StateError(
        'Hasil preprocessing ${processed.length}, '
        'seharusnya $expectedModelInputs.',
      );
    }

    return processed;
  }

  // 8. Jalankan prediksi ANN.
  ScreeningResult predict(List<double> features) {
    if (!isLoaded) {
      throw StateError(
        'Model belum dimuat. Panggil ensureLoaded() terlebih dahulu.',
      );
    }

    final processed = _preprocess(features);

    print('');
    print('========== DEBUG MIGRACARE ==========');
    print('URUTAN FITUR: $_featureOrder');
    print('INPUT MENTAH (${features.length}):');
    print(features);

    print('');
    print('INPUT ANN (${processed.length}):');
    print(processed);

    final input = [processed];
    final output = [
      List<double>.filled(expectedOutputs, 0.0),
    ];

    _interpreter!.run(input, output);

    final probabilities = output[0];

    if (probabilities.any(
      (value) => !value.isFinite || value < 0 || value > 1,
    )) {
      throw StateError(
        'Output model bukan probabilitas yang valid. '
        'Periksa aktivasi output model TFLite.',
      );
    }

    print('');
    print('PROBABILITAS SETIAP KELAS:');

    for (int i = 0; i < probabilities.length; i++) {
      print(
        '${_labels[i]}: '
        '${(probabilities[i] * 100).toStringAsFixed(2)}%',
      );
    }

    // Cari kelas dengan probabilitas tertinggi.
    int bestIndex = 0;

    for (int i = 1; i < probabilities.length; i++) {
      if (probabilities[i] > probabilities[bestIndex]) {
        bestIndex = i;
      }
    }

    final allProbabilities = <MapEntry<String, double>>[
      for (int i = 0; i < probabilities.length; i++)
        MapEntry(_labels[i], probabilities[i]),
    ];

    allProbabilities.sort(
      (a, b) => b.value.compareTo(a.value),
    );

    print('');
    print('PREDIKSI AKHIR: ${_labels[bestIndex]}');
    print('====================================');

    return ScreeningResult(
      label: _labels[bestIndex],
      confidence: probabilities[bestIndex],
      probabilities: allProbabilities,
    );
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
