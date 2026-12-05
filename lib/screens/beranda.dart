import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/artikel.dart';
import '../services/profil_service.dart';
import 'detail_artikel.dart';
import 'skrining.dart';
import 'pengingat_obat.dart';
import '../models/obat.dart';
import 'daftar_artikel.dart';
import 'informasi_layanan.dart'
    show InformasiLayananPage, daftarLayanan, Layanan, streamLayanan;
import 'detail_layanan.dart' show DetailLayananPage;

/// ==========================================================================
///  MIGRACARE — Halaman Beranda (v15)
///  Tombol khusus "Kelola Pengingat Obat" + kartu notifikasi (toggle).
///
///  PERUBAHAN v15 — Sinkronisasi Informasi Layanan:
///  - 3 kartu layanan di Beranda SEKARANG dibaca dari streamLayanan()
///    (sumber yang sama persis dengan halaman Informasi Layanan).
///    Artinya: kalau admin tambah/edit/hapus layanan di Firestore,
///    Beranda langsung ikut update — gak ada lagi data hard-coded
///    yang gak sinkron.
///  - Klik kartu layanan LANGSUNG ke DetailLayananPage (gak push
///    halaman list dulu). Nama kartu = nama di daftarLayanan, jadi
///    selalu ketemu detailnya.
///  File: lib/screens/beranda.dart
/// ==========================================================================

abstract class AppColors {
  static const Color background = Color(0xFFFAF4EA);
  static const Color surface = Colors.white;
  static const Color primary = Color(0xFF6B4A2B);
  static const Color darkBrown = Color(0xFF3D2B1A);
  static const Color accent = Color(0xFFF2C230);
  static const Color accentDark = Color(0xFFB07E1F);
  static const Color textDark = Color(0xFF33261A);
  static const Color textGrey = Color(0xFF9C948A);
  static const Color outline = Color(0xFFEDE3D4);
}

void showAppSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkBrown,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
}

class BerandaPage extends StatefulWidget {
  const BerandaPage({super.key, this.onBukaSkrining});

  final VoidCallback? onBukaSkrining;

  @override
  State<BerandaPage> createState() => _BerandaPageState();
}

class _BerandaPageState extends State<BerandaPage> {
  String _nama = '';

  @override
  void initState() {
    super.initState();
    _muatDataPengingat();
    _muatNama();
  }

  Future<void> _muatNama() async {
    final nama = await ProfilService.instance.ambilNama();
    if (!mounted) return;
    setState(() => _nama = nama);
  }

  Future<void> _muatDataPengingat() async {
    await PengingatStore.instance.muatDariDisk();
    if (mounted) setState(() {});
  }

  void _bukaSkrining() {
    if (widget.onBukaSkrining != null) {
      widget.onBukaSkrining!();
    } else {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => SkriningPage()));
    }
  }

  /// Klik kartu layanan di Beranda → LANGSUNG ke halaman detail layanan
  /// yang dipilih. Gak ada lagi push halaman list di tengah.
  ///
  /// Karena `layanan` sudah berupa objek Layanan utuh (dari streamLayanan),
  /// kita tinggal teruskan ke DetailLayananPage.
  void _bukaDetailLayanan(Layanan layanan) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DetailLayananPage(layanan: layanan)),
    );
  }

  Future<void> _bukaPengingatObat() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PengingatObatPage()),
    );
    setState(() {});
  }

  // ====== SECTION PENGINGAT OBAT (TOMBOL KHUSUS + KARTU NOTIFIKASI) ======
  Widget _buildSectionPengingatObat() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pengingat Obat',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),

          // ===== TOMBOL KHUSUS → HALAMAN PENGINGAT OBAT =====
          InkWell(
            onTap: _bukaPengingatObat,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.accent, width: 1.4),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1AF2C230),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.medication_rounded,
                      color: AppColors.darkBrown,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kelola Pengingat Obat',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Tambah obat, atur jadwal & lihat riwayat',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.accentDark,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ===== KARTU NOTIFIKASI (TOGGLE SAJA) =====
          _isiKartuPengingat(),
        ],
      ),
    );
  }

  Widget _isiKartuPengingat() {
    final store = PengingatStore.instance;

    if (store.daftarObat.isEmpty) {
      return _kartuPengingat(
        Row(
          children: [
            _ikonBulat(Icons.medication_outlined),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Belum ada pengingat obat',
                style: TextStyle(color: AppColors.textGrey, height: 1.4),
              ),
            ),
          ],
        ),
      );
    }

    final jadwal = store.jadwalBerikutnyaHariIni();
    if (jadwal == null) {
      return _kartuPengingat(
        Row(
          children: [
            _ikonBulat(Icons.check_circle_rounded),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Semua obat sudah diminum hari ini 🎉',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final obat = jadwal.obat;
    final keterangan = obat.catatanMinum.isNotEmpty
        ? obat.catatanMinum
        : obat.bentukSediaan;

    return _kartuPengingat(
      Row(
        children: [
          _ikonBulat(Icons.access_time_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  jadwal.jam,
                  style: const TextStyle(
                    color: AppColors.textGrey,
                    fontSize: 13,
                  ),
                ),
                Text(
                  '${obat.nama} ${obat.dosis}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                Text(
                  keterangan,
                  style: const TextStyle(
                    color: AppColors.textGrey,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          if (!jadwal.sudahDiminum)
            ElevatedButton(
              onPressed: () =>
                  setState(() => store.tandaiDiminum(obat, jadwal.jam)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.darkBrown,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Sudah Diminum',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            )
          else
            InkWell(
              onTap: () {
                setState(() => store.batalkanDiminum(obat, jadwal.jam));
                showAppSnack(context, 'Ditandai belum diminum');
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4F3E4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: Color(0xFF3E7C3E),
                      size: 16,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Sudah diminum',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF3E7C3E),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kartuPengingat(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
      ),
      child: child,
    );
  }

  Widget _ikonBulat(IconData icon) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(
        color: AppColors.background,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppColors.primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              _GreetingHeader(nama: _nama),
              const SizedBox(height: 20),
              _AiMigraineBanner(onMulaiSkrining: _bukaSkrining),
              const SizedBox(height: 24),

              // ---------- INFORMASI LAYANAN (SINKRON) ----------
              // Sekarang baca dari streamLayanan() — sumber yang sama
              // dengan halaman Informasi Layanan. Ambil 3 teratas.
              _SectionHeader(
                title: 'Informasi Layanan',
                onSeeAll: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const InformasiLayananPage(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _LayananBeranda(onCardTap: _bukaDetailLayanan),
              const SizedBox(height: 24),

              // ---------- PENGINGAT OBAT ----------
              _buildSectionPengingatObat(),
              const SizedBox(height: 24),

              // ---------- ARTIKEL POPULER ----------
              _SectionHeader(
                title: 'Artikel Populer',
                onSeeAll: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DaftarArtikelPage(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _ArtikelBeranda(),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================ HEADER SAPAAN ================================
class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.nama});

  final String nama;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama.isEmpty ? 'Hi, Ananda 👋' : 'Hai, $nama 👋',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Bagaimana Kondisi Anda hari ini?',
                  style: TextStyle(fontSize: 13, color: AppColors.textGrey),
                ),
              ],
            ),
          ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.outline),
            ),
            child: IconButton(
              onPressed: () {},
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              iconSize: 22,
              color: AppColors.darkBrown,
              icon: const Icon(Icons.notifications_none_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================ BANNER AI ====================================
class _AiMigraineBanner extends StatelessWidget {
  const _AiMigraineBanner({required this.onMulaiSkrining});

  final VoidCallback onMulaiSkrining;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF7A4E24), Color(0xFFC08A47)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D7A4E24),
              blurRadius: 16,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI Migraine Check',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Lakukan skrining migraine Anda dengan bantuan AI',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: onMulaiSkrining,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF7EAD0),
                      foregroundColor: AppColors.darkBrown,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Mulai Skrining',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const _BrainIllustration(),
          ],
        ),
      ),
    );
  }
}

class _BrainIllustration extends StatelessWidget {
  const _BrainIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      height: 130,
      child: Image.asset(
        'assets/images/otak_skrining.png',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Text('🧠', style: TextStyle(fontSize: 54)),
      ),
    );
  }
}

// ============================ JUDUL SECTION ================================
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
          if (onSeeAll != null)
            TextButton.icon(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentDark,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Text(
                'Lihat Semua',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              label: const Icon(Icons.chevron_right_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
//  LAYANAN BERANDA — preview 3 kartu dari streamLayanan().
//  Sumber SAMA dengan halaman Informasi Layanan, jadi selalu sinkron.
// ===========================================================================
class _LayananBeranda extends StatelessWidget {
  const _LayananBeranda({required this.onCardTap});

  /// Dipanggil saat salah satu kartu layanan di-tap.
  /// Menerima objek Layanan utuh (siap diteruskan ke DetailLayananPage).
  final ValueChanged<Layanan> onCardTap;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Layanan>>(
      stream: streamLayanan(),
      builder: (context, snap) {
        // Loading: tampilkan skeleton ringan biar tinggi konsisten.
        if (snap.connectionState == ConnectionState.waiting) {
          return _SkeletonRow();
        }
        // Error / kosong: fallback aman ke daftarLayanan (3 teratas).
        final semua = (snap.hasData && snap.data!.isNotEmpty)
            ? snap.data!
            : daftarLayanan;
        final top3 = semua.take(3).toList(growable: false);
        return _LayananRow(layanan: top3, onCardTap: onCardTap);
      },
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Row(
        children: [
          for (int i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Container(
              width: 180,
              height: 195,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.outline),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LayananRow extends StatelessWidget {
  const _LayananRow({required this.layanan, required this.onCardTap});

  final List<Layanan> layanan;
  final ValueChanged<Layanan> onCardTap;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Row(
        children: [
          for (int i = 0; i < layanan.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            _LayananCard(
              layanan: layanan[i],
              onTap: () => onCardTap(layanan[i]),
            ),
          ],
        ],
      ),
    );
  }
}

/// Kartu layanan vertikal (gambar di atas, info di bawah) untuk Beranda.
/// Memakai objek Layanan langsung — field-nya sudah lengkap
/// (name, location, distance, rating, reviews, icon, imagePath).
class _LayananCard extends StatelessWidget {
  const _LayananCard({required this.layanan, required this.onTap});

  final Layanan layanan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Teks sekunder: gabungkan jarak (kalau ada) + lokasi.
    final punyaJarak = layanan.distance.trim().isNotEmpty;
    final sekunder = punyaJarak
        ? '${layanan.distance} • ${layanan.location}'
        : (layanan.location.isEmpty ? layanan.category : layanan.location);

    // Rating hanya ditampilkan kalau > 0 (layanan dari Firestore
    // mungkin belum punya rating).
    final punyaRating = layanan.rating > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 180,
        height: 195,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.outline),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14A52A2A),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 84,
                width: double.infinity,
                child: _SmartImage(path: layanan.imagePath, icon: layanan.icon),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        layanan.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sekunder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textGrey,
                        ),
                      ),
                      const Spacer(),
                      if (punyaRating)
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 17,
                              color: Color(0xFFF2B01E),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${layanan.rating}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                            Text(
                              '  (${layanan.reviews} ulasan)',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textGrey,
                              ),
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: AppColors.accentDark,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                layanan.category,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.accentDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================ DAFTAR ARTIKEL ===============================
class _ArticleList extends StatelessWidget {
  const _ArticleList({required this.articles});

  final List<Artikel> articles;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Row(
        children: [
          for (int i = 0; i < articles.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            _ArticleCard(article: articles[i]),
          ],
        ],
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.article});

  final Artikel article;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DetailArtikelPage(artikel: article),
          ),
        );
      },
      child: Container(
        width: 205,
        height: 240,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.outline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 112,
                width: double.infinity,
                child: _SmartImage(
                  path: article.imageUrl,
                  icon: Icons.psychology_alt_rounded,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBEFD4),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          article.category,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accentDark,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        article.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: AppColors.textGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================ HELPER GAMBAR ===============================
class _SmartImage extends StatelessWidget {
  const _SmartImage({required this.path, required this.icon});

  final String path;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    // Gambar base64 (data URI) dari artikel/layanan yang disimpan admin
    if (path.startsWith('data:image')) {
      final base64Str = path.contains(',')
          ? path.substring(path.indexOf(',') + 1)
          : '';
      return Stack(
        fit: StackFit.expand,
        children: [
          _GradientPlaceholder(icon: icon),
          Image.memory(
            base64Decode(base64Str),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ],
      );
    }
    final candidates = [
      path,
      if (path.startsWith('http'))
        'https://picsum.photos/seed/${path.hashCode.abs()}/600/400',
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        _GradientPlaceholder(icon: icon),
        _buildImage(candidates, 0),
      ],
    );
  }

  Widget _buildImage(List<String> candidates, int index) {
    if (index >= candidates.length) return const SizedBox.shrink();
    return Image.network(
      candidates[index],
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _buildImage(candidates, index + 1),
    );
  }
}

class _GradientPlaceholder extends StatelessWidget {
  const _GradientPlaceholder({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEFE3CF), Color(0xFFE0CDAF)],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Color(0xFFB99B6B), size: 34),
    );
  }
}

// ===========================================================================
//  ARTIKEL BERANDA — diambil dari Firestore (artikel published dari admin).
//  Kalau Firestore kosong/gagal, tampilkan artikel bawaan (artikelPopuler).
// ===========================================================================
class _ArtikelBeranda extends StatelessWidget {
  const _ArtikelBeranda();

  static const _bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static DateTime? _tanggalDoc(Map<String, dynamic> d) {
    for (final k in const [
      'dibuatPada',
      'createdAt',
      'tanggal',
      'diubahPada',
    ]) {
      final v = d[k];
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
    }
    return null;
  }

  static String _formatTanggal(DateTime t) =>
      '${t.day} ${_bulan[t.month - 1]} ${t.year}';

  static Artikel _dariDoc(Map<String, dynamic> data) {
    final tgl = _tanggalDoc(data);
    final isi = (data['isi'] ?? '').toString();
    final ringkasan = (data['ringkasan'] ?? '').toString();
    final paragraf = isi
        .split('\n\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final teksHitung = isi.isNotEmpty ? isi : ringkasan;
    final jumlahKata = teksHitung.trim().isEmpty
        ? 0
        : teksHitung.trim().split(RegExp(r'\s+')).length;
    final menit = (jumlahKata / 200).ceil();
    return Artikel(
      category: (data['kategori'] ?? 'Umum').toString(),
      title: (data['judul'] ?? 'Tanpa judul').toString(),
      subtitle: ringkasan,
      date: tgl == null ? '' : _formatTanggal(tgl),
      readMinutes: jumlahKata == 0
          ? null
          : (menit < 1 ? 1 : (menit > 60 ? 60 : menit)),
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

  Future<List<Artikel>> _muatArtikel() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('artikel')
          .limit(20)
          .get();
      final docs = snap.docs
          .where(
            (d) =>
                ((d.data()['status'] ?? 'published').toString()) == 'published',
          )
          .toList();
      docs.sort((a, b) {
        final ta = _tanggalDoc(a.data()), tb = _tanggalDoc(b.data());
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      return docs.map((d) => _dariDoc(d.data())).take(5).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Artikel>>(
      future: _muatArtikel(),
      builder: (context, snap) {
        final hasil =
            (snap.connectionState == ConnectionState.done &&
                snap.hasData &&
                snap.data!.isNotEmpty)
            ? snap.data!
            : artikelPopuler;
        return _ArticleList(articles: hasil);
      },
    );
  }
}
