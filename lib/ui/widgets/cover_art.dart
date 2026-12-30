import 'package:flutter/material.dart';

/// 封面图组件：网络封面加载失败或缺失时展示按种子生成的品牌渐变占位图。
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    this.imageUrl,
    this.size = 48,
    this.radius = 10,
    this.seedText,
    this.expand = false,
    this.iconSize,
  });

  final String? imageUrl;
  final double size;
  final double radius;
  final String? seedText;

  /// 为 true 时铺满父级约束（配合 AspectRatio / Grid 使用）。
  final bool expand;
  final double? iconSize;

  static const List<List<Color>> _palettes = [
    [Color(0xFF6D5DF6), Color(0xFFB388FF)],
    [Color(0xFFB06AB3), Color(0xFFFF7EB6)],
    [Color(0xFF4568DC), Color(0xFF6DD5FA)],
    [Color(0xFFF7971E), Color(0xFFFFD200)],
    [Color(0xFF11998E), Color(0xFF38EF7D)],
    [Color(0xFFEE0979), Color(0xFFFF6A00)],
  ];

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    final Widget content;
    if (url != null && url.isNotEmpty) {
      content = Image.network(
        url,
        fit: BoxFit.cover,
        width: expand ? double.infinity : size,
        height: expand ? double.infinity : size,
        errorBuilder: (_, _, _) => _fallback(),
        loadingBuilder: (context, child, progress) => progress == null ? child : _fallback(),
      );
    } else {
      content = _fallback();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: expand
          ? SizedBox.expand(child: content)
          : SizedBox(width: size, height: size, child: content),
    );
  }

  Widget _fallback() {
    final seed = seedText ?? imageUrl ?? 'muse';
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final colors = _palettes[hash % _palettes.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          color: Colors.white.withValues(alpha: 0.85),
          size: iconSize ?? (expand ? 44 : size * 0.44),
        ),
      ),
    );
  }
}
