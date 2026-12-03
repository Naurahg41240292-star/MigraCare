import 'dart:convert';

import 'package:flutter/material.dart';
import '../models/artikel.dart';

/// =======================================================================
///  MIGRACARE — Halaman Detail Artikel
///  File: lib/screens/detail_artikel.dart
///
///  Revisi:
///  - Layout gambar + kartu judul diubah dari Stack (overlap) menjadi
///    Column terpisah → gambar artikel sekarang FULL kelihatan, gak
///    ketutup kartu judul lagi.
///  - _ArticleImage diperbaiki: handle URL kosong, loadingBuilder untuk
///    gambar network, placeholder fallback yang jelas muncul, dan fix
///    syntax errorBuilder (_, _, _) -> (_, __, ___).
/// =======================================================================

/// Palet warna (salinan dari beranda.dart — nanti bisa dipindah ke file tema)
abstract class _C {
  static const Color background = Color(0xFFFAF4EA);
  static const Color surface = Colors.white;
  static const Color darkBrown = Color(0xFF3D2B1A);
  static const Color accentDark = Color(0xFFB07E1F);
  static const Color textDark = Color(0xFF33261A);
  static const Color textGrey = Color(0xFF9C948A);
  static const Color outline = Color(0xFFEDE3D4);
  static const Color cardBorder = Color(0xFFE9C98F);
  static const Color noteBg = Color(0xFFFBEFD4);
}

class DetailArtikelPage extends StatelessWidget {
  const DetailArtikelPage({super.key, required this.artikel});

  final Artikel artikel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.background,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ---------------- Tombol atas: kembali -----------------------
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _C.darkBrown,
                  size: 26,
                ),
              ),
              const SizedBox(height: 8),

              // ---------------- Gambar artikel (FULL kelihatan) -------------
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: _ArticleImage(url: artikel.imageUrl),
                ),
              ),
              const SizedBox(height: 14),

              // ---------------- Kartu judul (di bawah gambar) ---------------
              _TitleCard(artikel: artikel),
              const SizedBox(height: 16),

              // ---------------- Isi artikel per bagian ----------------------
              for (final bagian in artikel.sections) ...[
                _ContentCard(bagian: bagian),
                if (bagian.note != null) ...[
                  const SizedBox(height: 12),
                  _NoteBox(text: bagian.note!),
                ],
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
//  KARTU JUDUL
// ===========================================================================
class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.artikel});

  final Artikel artikel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.outline),
        boxShadow: [
          BoxShadow(
            color: Colors.brown.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _C.accentDark,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  artikel.category,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                artikel.date,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: _C.textGrey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            artikel.title.toUpperCase(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              height: 1.3,
              letterSpacing: 0.2,
              color: _C.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            artikel.subtitle,
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: _C.textGrey,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
//  KARTU ISI
// ===========================================================================
class _ContentCard extends StatelessWidget {
  const _ContentCard({required this.bagian});

  final ArtikelSection bagian;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bagian.heading.isNotEmpty) ...[
            Text(
              bagian.heading.toUpperCase(),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: _C.accentDark,
              ),
            ),
            const SizedBox(height: 10),
          ],
          for (var i = 0; i < bagian.paragraphs.length; i++) ...[
            Text(
              bagian.paragraphs[i],
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.65,
                color: _C.textDark,
              ),
            ),
            if (i != bagian.paragraphs.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ===========================================================================
//  KOTAK INFO KUNING
// ===========================================================================
class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.noteBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_rounded, color: Color(0xFFC98A2B), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: _C.darkBrown,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
//  GAMBAR ARTIKEL (anti-kosong, robust)
//
//  Strategi render:
//  1. Placeholder (gradient beige + ikon + label) SELALU dirender di
//     lapisan paling bawah Stack — jadi kalau gambar belum load / gagal /
//     URL kosong, placeholder pasti muncul (gak lagi tembus ke bg cream).
//  2. Gambar asli dirender di lapisan atas. Selama loading, tampilkan
//     SizedBox.shrink() (transparan) supaya placeholder kelihatan.
//  3. URL kosong / data URI rusak → langsung return SizedBox.shrink(),
//     placeholder yang tampil.
// ===========================================================================
class _ArticleImage extends StatelessWidget {
  const _ArticleImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Lapisan placeholder — SELALU ada sebagai fallback.
        const _ImagePlaceholder(),

        // Lapisan gambar asli (transparan selama loading / saat error /
        // saat URL kosong, supaya placeholder di bawah kelihatan).
        _buildImage(),
      ],
    );
  }

  Widget _buildImage() {
    // URL kosong → gak ada yang bisa dimuat, biarkan placeholder tampil.
    if (url.isEmpty) return const SizedBox.shrink();

    // Gambar base64 (data URI) — biasanya dari upload admin.
    if (url.startsWith('data:image')) {
      final commaIdx = url.indexOf(',');
      if (commaIdx < 0 || commaIdx == url.length - 1) {
        return const SizedBox.shrink(); // data URI tanpa payload
      }
      try {
        final bytes = base64Decode(url.substring(commaIdx + 1));
        if (bytes.isEmpty) return const SizedBox.shrink();
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      } catch (_) {
        // base64 rusak → biarkan placeholder tampil.
        return const SizedBox.shrink();
      }
    }

    // URL http(s) — gambar dari internet.
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // Selama loading, tampilkan transparan supaya placeholder
        // di bawah kelihatan (bukan blank putih).
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child; // selesai load
          return const SizedBox.shrink();
        },
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    // Skema URL lain yang gak dikenali → placeholder.
    return const SizedBox.shrink();
  }
}

// ===========================================================================
//  PLACEHOLDER GAMBAR — fallback yang JELAS muncul
//  Gradient beige + ikon health + label, supaya pengguna tahu itu area
//  gambar (bukan area kosong yang tembus ke background halaman).
// ===========================================================================
class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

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
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.health_and_safety_rounded,
            color: Color(0xFFB99B6B),
            size: 44,
          ),
          SizedBox(height: 8),
          Text(
            'Memuat gambar artikel...',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF8A6B3E),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
//  BOTTOM NAV — dihapus sesuai permintaan revisi.
//  (Tombol back panah kiri di header tetap tersedia untuk navigasi balik.)
// ===========================================================================
