import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';

class _GenreSlice {
  final String label;
  final int count;
  final double percentage;
  final Color color;
  final bool isOther;

  const _GenreSlice({
    required this.label,
    required this.count,
    required this.percentage,
    required this.color,
    this.isOther = false,
  });
}

class MovieGenreChartCard extends StatefulWidget {
  final List<MovieGenreStat> genres;
  final ValueChanged<String>? onGenreTap;

  const MovieGenreChartCard({
    super.key,
    required this.genres,
    this.onGenreTap,
  });

  @override
  State<MovieGenreChartCard> createState() => _MovieGenreChartCardState();
}

class _MovieGenreChartCardState extends State<MovieGenreChartCard> {
  static const double _chartSize = 152.0;
  static const double _strokeWidth = 20.0;
  static const int _compactVisibleLimit = 6;

  static const List<Color> _palette = [
    Color(0xFF4F8EF7),
    Color(0xFFF06292),
    Color(0xFF26A69A),
    Color(0xFFFFB300),
    Color(0xFF9575CD),
    Color(0xFF66BB6A),
    Color(0xFFFF7043),
    Color(0xFF29B6F6),
  ];
  static const Color _otherColor = Color(0xFF78909C);

  String? _selectedGenre;

  @override
  void didUpdateWidget(covariant MovieGenreChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedGenre != null &&
        _selectedGenre != 'Other' &&
        !widget.genres.any((g) => g.genre == _selectedGenre)) {
      _selectedGenre = null;
    }
  }

  List<_GenreSlice> _buildSlices() {
    final list = widget.genres;
    if (list.isEmpty) return const [];

    if (list.length <= _compactVisibleLimit + 1) {
      return List.generate(list.length, (i) {
        final item = list[i];
        return _GenreSlice(
          label: item.genre,
          count: item.count,
          percentage: item.percentage,
          color: _palette[i % _palette.length],
        );
      });
    }

    final topSlices = List.generate(_compactVisibleLimit, (i) {
      final item = list[i];
      return _GenreSlice(
        label: item.genre,
        count: item.count,
        percentage: item.percentage,
        color: _palette[i],
      );
    });

    final totalCount = list.fold<int>(0, (sum, item) => sum + item.count);
    final restCount = list
        .skip(_compactVisibleLimit)
        .fold<int>(0, (sum, item) => sum + item.count);
    final restPercentage = totalCount > 0
        ? (restCount / totalCount) * 100.0
        : 0.0;

    return [
      ...topSlices,
      _GenreSlice(
        label: 'Other',
        count: restCount,
        percentage: restPercentage,
        color: _otherColor,
        isOther: true,
      ),
    ];
  }

  Color _colorForGenreIndex(int index, bool hasOtherGroup) {
    if (!hasOtherGroup) {
      return _palette[index % _palette.length];
    }
    if (index < _compactVisibleLimit) {
      return _palette[index];
    }
    return _otherColor;
  }

  int? _activeSliceIndex(List<_GenreSlice> slices) {
    if (_selectedGenre == null) return null;
    final directIdx = slices.indexWhere((s) => s.label == _selectedGenre);
    if (directIdx != -1) return directIdx;
    final otherIdx = slices.indexWhere((s) => s.isOther);
    return otherIdx != -1 ? otherIdx : null;
  }

  void _handleChartTap(Offset localPosition, List<_GenreSlice> slices) {
    if (slices.isEmpty) return;
    final center = _chartSize / 2;
    final dx = localPosition.dx - center;
    final dy = localPosition.dy - center;
    final dist = math.sqrt(dx * dx + dy * dy);

    final outerRadius = center;
    final innerRadius = outerRadius - _strokeWidth - 12;

    if (dist < innerRadius * 0.8) {
      if (_selectedGenre != null) {
        setState(() => _selectedGenre = null);
      }
      return;
    }

    if (dist > outerRadius + 8) return;

    final totalCount = slices.fold<int>(0, (sum, s) => sum + s.count);
    if (totalCount <= 0) return;

    double angle = math.atan2(dy, dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    double cumulative = 0.0;
    for (final slice in slices) {
      final sweep = (slice.count / totalCount) * 2 * math.pi;
      if (angle >= cumulative && angle <= cumulative + sweep) {
        setState(() {
          _selectedGenre = _selectedGenre == slice.label ? null : slice.label;
        });
        return;
      }
      cumulative += sweep;
    }
  }

  void _openAllGenresSheet() {
    final hasOtherGroup = widget.genres.length > _compactVisibleLimit + 1;
    final maxPercentage = widget.genres.first.percentage;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'All Watched Genres',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap a genre to filter watched movies',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    itemCount: widget.genres.length,
                    itemBuilder: (_, index) {
                      final g = widget.genres[index];
                      final color = _colorForGenreIndex(index, hasOtherGroup);
                      final ratio = maxPercentage > 0
                          ? (g.percentage / maxPercentage).clamp(0.0, 1.0)
                          : 0.0;

                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        title: Text(
                          g.genre,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 4,
                              backgroundColor: theme
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.6),
                              color: color,
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${g.percentage.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (widget.onGenreTap != null) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                        onTap: widget.onGenreTap != null
                            ? () {
                                Navigator.pop(sheetContext);
                                widget.onGenreTap!(g.genre);
                              }
                            : null,
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  ({String title, String percentageText, String subtitle, Color accent})
  _centerInfo(List<_GenreSlice> slices, ThemeData theme) {
    if (_selectedGenre != null) {
      if (_selectedGenre == 'Other') {
        final other = slices.where((s) => s.isOther).firstOrNull;
        if (other != null) {
          return (
            title: 'Other',
            percentageText: '${other.percentage.toStringAsFixed(1)}%',
            subtitle: '${other.count} tags',
            accent: other.color,
          );
        }
      } else {
        final idx = widget.genres.indexWhere((g) => g.genre == _selectedGenre);
        if (idx != -1) {
          final g = widget.genres[idx];
          final hasOther = widget.genres.length > _compactVisibleLimit + 1;
          return (
            title: g.genre,
            percentageText: '${g.percentage.toStringAsFixed(1)}%',
            subtitle: '${g.count} ${g.count == 1 ? 'movie' : 'movies'}',
            accent: _colorForGenreIndex(idx, hasOther),
          );
        }
      }
    }

    final top = widget.genres.first;
    return (
      title: top.genre,
      percentageText: '${top.percentage.toStringAsFixed(1)}%',
      subtitle: 'Top Genre',
      accent: _palette.first,
    );
  }

  Widget _buildDonut(ThemeData theme, List<_GenreSlice> slices) {
    final center = _centerInfo(slices, theme);
    final activeIdx = _activeSliceIndex(slices);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (details) => _handleChartTap(details.localPosition, slices),
      child: SizedBox(
        width: _chartSize,
        height: _chartSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: const Size(_chartSize, _chartSize),
                painter: _DonutChartPainter(
                  slices: slices,
                  selectedIndex: activeIdx,
                  strokeWidth: _strokeWidth,
                ),
              ),
            ),
            SizedBox(
              width: _chartSize - (_strokeWidth * 2) - 20,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    center.percentageText,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: center.accent,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    center.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    center.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactTile({
    required ThemeData theme,
    required String label,
    required double percentage,
    required Color color,
    required bool isOther,
  }) {
    final isSelected = _selectedGenre == label;
    final canFilter = widget.onGenreTap != null;

    return Material(
      color: isSelected
          ? color.withValues(alpha: 0.14)
          : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedGenre = isSelected ? null : label;
          });
        },
        onDoubleTap: canFilter
            ? () {
                if (isOther) {
                  _openAllGenresSheet();
                } else {
                  widget.onGenreTap!(label);
                }
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${percentage.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? color : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (canFilter) ...[
                const SizedBox(width: 2),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (isOther) {
                      _openAllGenresSheet();
                    } else {
                      widget.onGenreTap!(label);
                    }
                  },
                  child: Icon(
                    isOther
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactGrid(
    ThemeData theme,
    List<_GenreSlice> slices,
    bool hasOtherGroup,
  ) {
    final tiles = <Widget>[];
    if (!hasOtherGroup) {
      for (int i = 0; i < widget.genres.length; i++) {
        final g = widget.genres[i];
        tiles.add(
          _buildCompactTile(
            theme: theme,
            label: g.genre,
            percentage: g.percentage,
            color: _colorForGenreIndex(i, false),
            isOther: false,
          ),
        );
      }
    } else {
      for (final s in slices) {
        tiles.add(
          _buildCompactTile(
            theme: theme,
            label: s.label,
            percentage: s.percentage,
            color: s.color,
            isOther: s.isOther,
          ),
        );
      }
    }

    const spacing = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: tiles
              .map((tile) => SizedBox(width: tileWidth, child: tile))
              .toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.genres.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final slices = _buildSlices();
    final hasOtherGroup = widget.genres.length > _compactVisibleLimit + 1;

    return Card(
      elevation: 4,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Genres Breakdown',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _openAllGenresSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${widget.genres.length} genres',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(child: _buildDonut(theme, slices)),
            const SizedBox(height: 14),
            _buildCompactGrid(theme, slices, hasOtherGroup),
          ],
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<_GenreSlice> slices;
  final int? selectedIndex;
  final double strokeWidth;

  const _DonutChartPainter({
    required this.slices,
    required this.selectedIndex,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty) return;

    final totalCount = slices.fold<int>(0, (sum, s) => sum + s.count);
    if (totalCount <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius =
        (math.min(size.width, size.height) - strokeWidth) / 2 - 4;

    double startAngle = -math.pi / 2;
    final hasMultiple = slices.length > 1;

    for (int i = 0; i < slices.length; i++) {
      final slice = slices[i];
      final sweep = (slice.count / totalCount) * 2 * math.pi;
      if (sweep <= 0) continue;

      final isSelected = selectedIndex == i;
      final isDimmed = selectedIndex != null && !isSelected;

      final gap = hasMultiple ? math.min(0.032, sweep * 0.3) : 0.0;
      final drawStart = startAngle + gap / 2;
      final drawSweep = math.max(0.004, sweep - gap);

      final radius = isSelected ? baseRadius + 2.5 : baseRadius;
      final rect = Rect.fromCircle(center: center, radius: radius);

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? strokeWidth + 3.0 : strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = isDimmed
            ? slice.color.withValues(alpha: 0.35)
            : slice.color;

      canvas.drawArc(rect, drawStart, drawSweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.slices.length != slices.length;
  }
}