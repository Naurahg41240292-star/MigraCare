import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/artikel.dart';
import 'detail_artikel.dart';

// =======================================================================
// MIGRACARE — Halaman Daftar Artikel (pasien)
// Sekarang membaca artikel langsung dari Firestore (koleksi 'artikel',
// status 'published') — artikel yang dibuat admin langsung muncul di sini.
// File: lib/screens/daftar_artikel.dart
// =======================================================================

abstract class _C {
  static const Color background = Color(0xFFFAF4EA);
  static const Color surface = Colors.white;
  static const Color darkBrown = Color(0xFF3D2B1A);
  static const Color accent = Color(0xFFF2C230);
  static const Color accentDark = Color(0xFFB07E1F);
  static const Color textDark = Color(0xFF33261A);
  static const Color textGrey = Color(0xFF9C948A);
  static const Color outline = Color(0xFFEDE3D4);
}

const _namaBulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

DateTime? _tanggalDoc(Map<String, dynamic> d) {
  for (final k in const ['dibuatPada', 'createdAt', 'tanggal', 'diubahPada']) {
    final v = d[k];
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v);
  }
  return null;
}

String _formatTanggal(DateTime t) =>
    '${t.day} ${_namaBulan[t.month - 1]} ${t.year}';

/// Ubah satu dokumen Firestore menjadi objek Artikel milik model.
/// Isi artikel dipisah per paragraf (dipisah baris kosong).
Artikel _artikelDariDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
  final data = doc.data();
  final tgl = _tanggalDoc(data);
  final isi = (data['isi'] ?? '').toString();
  final ringkasan = (data['ringkasan'] ?? '').toString();
  final paragraf = isi
      .split('\n\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  // Estimasi waktu baca: ±200 kata per menit
  final teksHitung = isi.isNotEmpty ? isi : ringkasan;
  final jumlahKata =
      teksHitung.trim().isEmpty ? 0 : teksHitung.trim().split(RegExp(r'\s+')).length;
  final menit = (jumlahKata / 200).ceil();
  final readMinutes = jumlahKata == 0
      ? null
      : (menit < 1 ? 1 : (menit > 60 ? 60 : menit));

  return Artikel(
    category: (data['kategori'] ?? 'Umum').toString(),
    title: (data['judul'] ?? 'Tanpa judul').toString(),
    subtitle: ringkasan,
    date: tgl == null ? '' : _formatTanggal(tgl),
    readMinutes: readMinutes,
    imageUrl: (data['gambarUrl'] ?? '').toString(),
    sections: [
      ArtikelSection(
        heading: '',
        paragraphs: paragraf.isEmpty
            ? (ringkasan.isEmpty ? ['Belum ada isi artikel.'] : [ringkasan])
            : paragraf,
      ),
    ],
  );
}

class DaftarArtikelPage extends StatefulWidget {
  const DaftarArtikelPage({super.key});

  @override
  State<DaftarArtikelPage> createState() => _DaftarArtikelPageState();
}

class _DaftarArtikelPageState extends State<DaftarArtikelPage> {
  String _query = '';
  String _activeCategory = 'Semua';

  void _bukaDetail(Artikel artikel) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailArtikelPage(artikel: artikel),
      ),
    );
  }

  void _kembali() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.background,
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('artikel').snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Text(
                  'Gagal memuat artikel: ${snap.error}',
                  style: const TextStyle(fontSize: 12, color: _C.textGrey),
                  textAlign: TextAlign.center,
                ),
              );
            }
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            // Hanya artikel published yang tampil di sisi pasien
            final docs = (snap.data?.docs ?? const [])
                .where((d) =>
                    ((d.data()['status'] ?? 'published').toString()) ==
                    'published')
                .toList();
            docs.sort((a, b) {
              final ta = _tanggalDoc(a.data()), tb = _tanggalDoc(b.data());
              if (ta == null && tb == null) return 0;
              if (ta == null) return 1;
              if (tb == null) return -1;
              return tb.compareTo(ta);
            });
            final semua = docs.map(_artikelDariDoc).toList();

            if (semua.isEmpty) return _buildKosongFirestore();

            final kategoriList = [
              'Semua',
              ...semua.map((a) => a.category).toSet(),
            ];
            if (!kategoriList.contains(_activeCategory)) {
              _activeCategory = 'Semua';
            }

            final hasil = semua.where((artikel) {
              final query = _query.trim().toLowerCase();
              final cocokKategori = _activeCategory == 'Semua' ||
                  artikel.category == _activeCategory;
              final cocokPencarian = query.isEmpty ||
                  artikel.title.toLowerCase().contains(query) ||
                  artikel.subtitle.toLowerCase().contains(query) ||
                  artikel.category.toLowerCase().contains(query);
              return cocokKategori && cocokPencarian;
            }).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                _buildSearchField(),
                _buildCategoryChips(kategoriList),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                  child: Text(
                    '${hasil.length} artikel',
                    style: const TextStyle(
                      fontSize: 11,
                      color: _C.textGrey,
                    ),
                  ),
                ),
                Expanded(
                  child: hasil.isEmpty
                      ? _buildEmptyState()
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          itemCount: hasil.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final artikel = hasil[index];

                            return _ArtikelListCard(
                              artikel: artikel,
                              onTap: () => _bukaDetail(artikel),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ============================ KOSONG (FIRESTORE) ========================

  Widget _buildKosongFirestore() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(
              Icons.article_outlined,
              size: 56,
              color: Color(0x669C948A),
            ),
            SizedBox(height: 12),
            Text(
              'Belum ada artikel',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _C.textDark,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Artikel yang dipublikasikan admin akan muncul di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: _C.textGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ================================ HEADER ================================

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kembali',
            onPressed: _kembali,
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _C.darkBrown,
              size: 26,
            ),
          ),
          const SizedBox(width: 2),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Artikel Migrain',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: _C.textDark,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Baca informasi seputar migrain dan cara mengatasinya',
                  style: TextStyle(
                    fontSize: 12,
                    color: _C.textGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================= PENCARIAN ================================

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: TextField(
        onChanged: (value) {
          setState(() => _query = value);
        },
        style: const TextStyle(
          fontSize: 13.5,
          color: _C.textDark,
        ),
        decoration: InputDecoration(
          hintText: 'Cari artikel...',
          hintStyle: const TextStyle(
            fontSize: 13.5,
            color: _C.textGrey,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _C.textGrey,
            size: 22,
          ),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: _C.textGrey,
                  ),
                  onPressed: () {
                    setState(() => _query = '');
                  },
                ),
          filled: true,
          fillColor: _C.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _C.outline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _C.accentDark,
              width: 1.2,
            ),
          ),
        ),
      ),
    );
  }

  // =========================== FILTER KATEGORI ============================

  Widget _buildCategoryChips(List<String> kategoriList) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 6,
        ),
        itemCount: kategoriList.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final kategori = kategoriList[index];
          final aktif = kategori == _activeCategory;

          return GestureDetector(
            onTap: () {
              setState(() => _activeCategory = kategori);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: aktif ? _C.accent : _C.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: aktif ? _C.accent : _C.outline,
                ),
              ),
              child: Text(
                kategori,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: aktif ? _C.darkBrown : _C.textGrey,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ============================== EMPTY STATE ==============================

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 56,
              color: Color(0x669C948A),
            ),
            const SizedBox(height: 12),
            const Text(
              'Artikel tidak ditemukan',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _C.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Coba kata kunci atau kategori lain.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: _C.textGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =======================================================================
// KARTU ARTIKEL
// =======================================================================

class _ArtikelListCard extends StatelessWidget {
  const _ArtikelListCard({
    required this.artikel,
    required this.onTap,
  });

  final Artikel artikel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.outline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x143D2B1A),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: _C.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 96,
                    height: 104,
                    child: _CardImage(url: artikel.imageUrl),
                  ),
                ),
                const SizedBox(width: 12),

                // Informasi artikel
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        artikel.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: _C.accentDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        artikel.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                          color: _C.textDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        artikel.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: _C.textGrey,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Tanggal dan durasi baca
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_rounded,
                            size: 11,
                            color: _C.textGrey,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              artikel.date,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _C.textGrey,
                              ),
                            ),
                          ),
                          if (artikel.readMinutes != null) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.schedule_rounded,
                              size: 12,
                              color: _C.textGrey,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                '${artikel.readMinutes} mnt baca',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: _C.textGrey,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: _C.accentDark,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =======================================================================
// GAMBAR KARTU ARTIKEL — DENGAN FALLBACK
// Mendukung gambar base64 (data URI) dari admin dan URL http (data lama).
// =======================================================================

class _CardImage extends StatelessWidget {
  const _CardImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    Widget? gambar;
    if (url.startsWith('data:image')) {
      final base64Str = url.contains(',')
          ? url.substring(url.indexOf(',') + 1)
          : '';
      gambar = Image.memory(
        base64Decode(base64Str),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else if (url.isNotEmpty) {
      gambar = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const SizedBox.shrink();
        },
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFEFE3CF),
                Color(0xFFE0CDAF),
              ],
            ),
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.health_and_safety_rounded,
            color: Color(0xFFB99B6B),
            size: 30,
          ),
        ),
        if (gambar != null) gambar!,
      ],
    );
  }
}