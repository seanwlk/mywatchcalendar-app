import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../widgets/cast_sliver_section.dart';
import '../widgets/universal_image.dart';

class MovieInfoScreen extends StatefulWidget {
  final Movie movie;
  final ValueChanged<String>? onGenreSelected;

  const MovieInfoScreen({
    super.key,
    required this.movie,
    this.onGenreSelected,
  });

  @override
  State<MovieInfoScreen> createState() => _MovieInfoScreenState();
}

class _MovieInfoScreenState extends State<MovieInfoScreen> {
  late Movie _currentMovie;
  bool _isTogglingCollection = false;
  bool _isTogglingWatched = false;
  bool _isUpdatingRating = false;

  final ScrollController _scrollController = ScrollController();
  final ScreenshotController _screenshotController = ScreenshotController();

  MediaInfoTab _selectedTab = MediaInfoTab.details;
  List<CastMember>? _cast;
  bool _isCastLoading = false;
  bool _castLoadFailed = false;

  @override
  void initState() {
    super.initState();
    _currentMovie = widget.movie;
    _fetchEnrichedData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<Movie?> _fetchEnrichedData() async {
    final enriched = await ApiClient.instance.fetchMovieById(_currentMovie.id);
    if (!mounted || enriched == null) return enriched;
    setState(() {
      _currentMovie.copyFrom(enriched);
      _currentMovie = enriched;
      widget.movie.copyFrom(enriched);
    });
    return enriched;
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'TBD';
    final localDate = date.toLocal();
    final day = localDate.day.toString().padLeft(2, '0');
    final month = DateConstants.monthsShort[localDate.month];
    final year = localDate.year;
    return '$day $month $year';
  }

  String? _formatRuntime(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours > 0 && mins > 0) return '${hours}h ${mins}m';
    if (hours > 0) return '${hours}h';
    return '${mins}m';
  }

  Color _getStatusAccentColor(String status, BuildContext context) {
    final s = status.toLowerCase();
    if (s.contains('release')) {
      return Colors.green;
    } else if (s.contains('cancel')) {
      return Colors.redAccent;
    }
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  Future<void> _toggleCollection() async {
    if (_isTogglingCollection) return;
    final currentlyInCollection = _currentMovie.inCollection;

    if (currentlyInCollection &&
        (_currentMovie.watched || _currentMovie.rating != null)) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove from Collection'),
          content: Text(
            'Removing "${_currentMovie.title}" from your collection will also clear its watch history and rating.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    setState(() => _isTogglingCollection = true);

    final result = currentlyInCollection
        ? await ApiClient.instance.removeMovieFromCollection(_currentMovie.id)
        : await ApiClient.instance.addMovieToCollection(_currentMovie.id);

    if (!mounted) return;

    if (result != null) {
      setState(() {
        _currentMovie.applyMutation(result);
        widget.movie.applyMutation(result);
        _isTogglingCollection = false;
      });
      _fetchEnrichedData();
    } else {
      setState(() => _isTogglingCollection = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to ${currentlyInCollection ? 'remove from' : 'add to'} collection',
          ),
        ),
      );
    }
  }

  Future<void> _toggleWatched() async {
    if (_currentMovie.watched && _currentMovie.rewatchCount > 1) {
      _openWatchHistoryModal();
      return;
    }
    if (_isTogglingWatched) return;

    setState(() => _isTogglingWatched = true);

    final result = _currentMovie.watched
        ? await ApiClient.instance.unmarkMovieWatched(_currentMovie.id)
        : await ApiClient.instance.markMovieWatched(_currentMovie.id);

    if (!mounted) return;

    if (result != null) {
      setState(() {
        _currentMovie.applyMutation(result);
        widget.movie.applyMutation(result);
        _isTogglingWatched = false;
      });
      _fetchEnrichedData();
    } else {
      setState(() => _isTogglingWatched = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to update status')));
    }
  }

  Future<void> _setRating(int value) async {
    if (_isUpdatingRating) return;
    final int? nextRating = _currentMovie.rating == value ? null : value;

    setState(() => _isUpdatingRating = true);
    final result = await ApiClient.instance.rateMovie(
      _currentMovie.id,
      nextRating,
    );

    if (!mounted) return;

    if (result != null) {
      setState(() {
        _currentMovie.applyMutation(result);
        widget.movie.applyMutation(result);
        _isUpdatingRating = false;
      });
      _fetchEnrichedData();
    } else {
      setState(() => _isUpdatingRating = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to update rating')));
    }
  }

  void _openWatchHistoryModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MovieWatchHistorySheet(
        movie: _currentMovie,
        onChanged: (res) {
          _currentMovie.applyMutation(res);
          widget.movie.applyMutation(res);
          return _fetchEnrichedData();
        },
      ),
    );
  }

  void _onTabChanged(MediaInfoTab tab) {
    if (_selectedTab == tab) return;
    setState(() => _selectedTab = tab);
    if (tab == MediaInfoTab.cast && _cast == null && !_isCastLoading) {
      _fetchCast();
    }
  }

  Future<void> _fetchCast({bool forceRefresh = false}) async {
    setState(() {
      _isCastLoading = true;
      _castLoadFailed = false;
    });

    final result = await ApiClient.instance.fetchMovieCast(
      _currentMovie.id,
      forceRefresh: forceRefresh,
    );

    if (!mounted) return;
    setState(() {
      _cast = result;
      _isCastLoading = false;
      _castLoadFailed = result == null;
    });
  }

  Future<void> _generateAndShareCard() async {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sharing...')),
    );

    try {
      final imageUrl = _currentMovie.posterUrl.isNotEmpty
          ? _currentMovie.posterUrl
          : _currentMovie.backdropUrl;
      if (imageUrl.isNotEmpty) {
        await precacheImage(
          kIsWeb
              ? NetworkImage(imageUrl) as ImageProvider
              : CachedNetworkImageProvider(imageUrl),
          context,
        );
      }

      final capturedImage = await _screenshotController.captureFromWidget(
        _buildShareCardWidget(),
        delay: const Duration(milliseconds: 100),
      );

      final directory = await getTemporaryDirectory();
      final imagePath = '${directory.path}/share_movie.png';
      final imageFile = File(imagePath);
      await imageFile.writeAsBytes(capturedImage);

      await SharePlus.instance.share(
        ShareParams(
          text: _currentMovie.title,
          files: [XFile(imagePath)],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to generate image')),
      );
    }
  }

  Widget _buildShareCardWidget() {
    final runtimeLabel = _formatRuntime(_currentMovie.runtime);
    return Container(
      width: 400,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: UniversalImage(
              imageUrl: _currentMovie.backdropUrl.isNotEmpty
                  ? _currentMovie.backdropUrl
                  : _currentMovie.posterUrl,
              width: double.infinity,
              height: 240,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _currentMovie.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              'Released: ${_formatDate(_currentMovie.releaseDate)}',
              ?runtimeLabel,
              if (_currentMovie.rating != null) '★ ${_currentMovie.rating}/10',
            ].join(' • '),
            style: const TextStyle(color: Colors.grey, fontSize: 15),
          ),
        ],
      ),
    );
  }

  Future<void> _sendToClipBoard(String? clipText) async {
    if (clipText == null || clipText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No data available to copy')),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: clipText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard')),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open link')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  }

  String? _resolvedTmdbId() {
    final ext = _currentMovie.externalIds?.tmdb;
    if (ext != null && ext.isNotEmpty) return ext;
    if (_currentMovie.tmdbId != null) return _currentMovie.tmdbId.toString();
    if (_currentMovie.id.startsWith('tmdb_')) {
      return _currentMovie.id.replaceFirst('tmdb_', '');
    }
    return null;
  }

  Future<void> _handleMenuSelection(String value) async {
    final tmdbId = _resolvedTmdbId();
    final imdbId = _currentMovie.externalIds?.imdb;

    if (value == 'history') {
      _openWatchHistoryModal();
    } else if (value == 'copy') {
      await _sendToClipBoard(_currentMovie.title);
    } else if (value == 'share') {
      await _generateAndShareCard();
    } else if (value == 'open_tmdb') {
      if (tmdbId != null && tmdbId.isNotEmpty) {
        await _openUrl('https://www.themoviedb.org/movie/$tmdbId');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('TMDB ID not available')),
        );
      }
    } else if (value == 'open_imdb') {
      if (imdbId != null && imdbId.isNotEmpty) {
        await _openUrl('https://www.imdb.com/title/$imdbId/');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('IMDb ID not available')),
        );
      }
    } else if (value == 'copy_tmdb') {
      await _sendToClipBoard(tmdbId);
    } else if (value == 'copy_imdb') {
      await _sendToClipBoard(imdbId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPadding = MediaQuery.paddingOf(context).top;
    final heroUrl = _currentMovie.backdropUrl.isNotEmpty
        ? _currentMovie.backdropUrl
        : _currentMovie.posterUrl;
    final runtimeLabel = _formatRuntime(_currentMovie.runtime);
    final overviewText = _currentMovie.description.trim();

    final compactButtonPadding = const EdgeInsets.symmetric(horizontal: 12);

    return Scaffold(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _scrollController,
            builder: (context, child) {
              final offset = _scrollController.hasClients
                  ? _scrollController.offset
                  : 0.0;
              final parallaxY =
                  offset > 0 ? -(offset * 0.35).clamp(0.0, 120.0) : 0.0;
              final extraScale =
                  offset < 0 ? 1.0 + (-offset / 300).clamp(0.0, 0.25) : 1.0;

              return Positioned(
                top: parallaxY,
                left: 0,
                right: 0,
                height: 310,
                child: Transform.scale(
                  scale: extraScale,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                heroUrl.isNotEmpty
                    ? UniversalImage(
                        imageUrl: heroUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 1080,
                        errorWidget: (_, _, _) =>
                            const Center(child: Icon(Icons.movie_outlined)),
                      )
                    : ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Center(
                          child: Icon(Icons.movie_outlined, size: 48),
                        ),
                      ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.32, 0.68, 1.0],
                      colors: [
                        Colors.black.withValues(alpha: 0.48),
                        Colors.transparent,
                        Colors.transparent,
                        theme.scaffoldBackgroundColor,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          CustomScrollView(
            controller: _scrollController,
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 235)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Card(
                    elevation: 4,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text(
                            _currentMovie.title,
                            style: theme.textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _currentMovie.inCollection
                                    ? FilledButton.tonalIcon(
                                        style: FilledButton.styleFrom(
                                          padding: compactButtonPadding,
                                        ),
                                        onPressed: _isTogglingCollection
                                            ? null
                                            : _toggleCollection,
                                        icon: _isTogglingCollection
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.bookmark_added_rounded,
                                                size: 18,
                                              ),
                                        label: const Text(
                                          'In Collection',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      )
                                    : FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          padding: compactButtonPadding,
                                        ),
                                        onPressed: _isTogglingCollection
                                            ? null
                                            : _toggleCollection,
                                        icon: _isTogglingCollection
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.bookmark_add_outlined,
                                                size: 18,
                                              ),
                                        label: const Text(
                                          'Collect',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _currentMovie.watched
                                    ? FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          padding: compactButtonPadding,
                                        ),
                                        onPressed: _isTogglingWatched
                                            ? null
                                            : _toggleWatched,
                                        onLongPress: _isTogglingWatched
                                            ? null
                                            : _openWatchHistoryModal,
                                        icon: _isTogglingWatched
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.check_circle,
                                                size: 18,
                                              ),
                                        label: Text(
                                          _currentMovie.rewatchCount > 1
                                              ? 'Watched (x${_currentMovie.rewatchCount})'
                                              : 'Watched',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      )
                                    : OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          padding: compactButtonPadding,
                                        ),
                                        onPressed: _isTogglingWatched
                                            ? null
                                            : _toggleWatched,
                                        onLongPress: _isTogglingWatched
                                            ? null
                                            : _openWatchHistoryModal,
                                        icon: _isTogglingWatched
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : const Icon(
                                                Icons.visibility_off_outlined,
                                                size: 18,
                                              ),
                                        label: const Text(
                                          'Mark Watched',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.star_rounded,
                                    size: 18,
                                    color: _currentMovie.rating != null
                                        ? Colors.amber
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _currentMovie.rating != null
                                        ? 'Your Rating: ${_currentMovie.rating}/10'
                                        : 'Rate Movie',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: _currentMovie.rating != null
                                          ? theme.colorScheme.onSurface
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              if (_currentMovie.rating != null)
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _isUpdatingRating
                                      ? null
                                      : () => _setRating(_currentMovie.rating!),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Clear',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: List.generate(10, (index) {
                              final score = index + 1;
                              final isSelected = _currentMovie.rating == score;
                              final isFilled =
                                  _currentMovie.rating != null &&
                                  score <= _currentMovie.rating!;

                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: index == 0 ? 0 : 2,
                                    right: index == 9 ? 0 : 2,
                                  ),
                                  child: Material(
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : (isFilled
                                              ? theme
                                                    .colorScheme
                                                    .primaryContainer
                                                    .withValues(alpha: 0.55)
                                              : theme
                                                    .colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.55)),
                                    borderRadius: BorderRadius.circular(8),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: _isUpdatingRating
                                          ? null
                                          : () => _setRating(score),
                                      child: SizedBox(
                                        height: 34,
                                        child: Center(
                                          child: Text(
                                            '$score',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: isSelected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: isSelected
                                                  ? theme.colorScheme.onPrimary
                                                  : (isFilled
                                                        ? theme
                                                              .colorScheme
                                                              .onPrimaryContainer
                                                        : theme
                                                              .colorScheme
                                                              .onSurfaceVariant),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  color: theme.scaffoldBackgroundColor,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 15,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _formatDate(_currentMovie.releaseDate),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          if (runtimeLabel != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  runtimeLabel,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          if (_currentMovie.status != null &&
                              _currentMovie.status!.isNotEmpty &&
                              _currentMovie.status != 'Unknown')
                            Builder(
                              builder: (context) {
                                final statusColor = _getStatusAccentColor(
                                  _currentMovie.status!,
                                  context,
                                );
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: statusColor.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    _currentMovie.status!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                      if (_currentMovie.genres.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _currentMovie.genres.map((genre) {
                            return Material(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(20),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: widget.onGenreSelected != null
                                    ? () {
                                        widget.onGenreSelected!(genre);
                                        Navigator.pop(context);
                                      }
                                    : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Text(
                                    genre,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      MediaTabToggle(
                        selectedTab: _selectedTab,
                        onChanged: _onTabChanged,
                      ),
                      if (_selectedTab == MediaInfoTab.details) ...[
                        const SizedBox(height: 16),
                        Text(
                          'About',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          overviewText.isNotEmpty
                              ? overviewText
                              : 'No overview available for this movie.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.5,
                            color: overviewText.isNotEmpty
                                ? null
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_selectedTab == MediaInfoTab.cast)
                ...buildCastSlivers(
                  context: context,
                  isLoading: _isCastLoading,
                  hasError: _castLoadFailed,
                  cast: _cast,
                  onRetry: () => _fetchCast(forceRefresh: true),
                ),
              SliverToBoxAdapter(
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: SizedBox(
                    height: 32 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: topPadding + 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: Colors.white),
                    onSelected: _handleMenuSelection,
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'history',
                        child: Row(
                          children: [
                            Icon(Icons.history_rounded, size: 20),
                            SizedBox(width: 12),
                            Text('Watch history'),
                          ],
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share, size: 20),
                            SizedBox(width: 12),
                            Text('Share'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'copy',
                        child: Row(
                          children: [
                            Icon(Icons.copy, size: 20),
                            SizedBox(width: 12),
                            Text('Copy title'),
                          ],
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'open_tmdb',
                        child: Row(
                          children: [
                            Icon(Icons.open_in_browser, size: 20),
                            SizedBox(width: 12),
                            Text('Open in TMDB'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'open_imdb',
                        child: Row(
                          children: [
                            Icon(Icons.open_in_browser, size: 20),
                            SizedBox(width: 12),
                            Text('Open in IMDb'),
                          ],
                        ),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'copy_tmdb',
                        child: Row(
                          children: [
                            Icon(Icons.numbers, size: 20),
                            SizedBox(width: 12),
                            Text('Copy TMDB ID'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'copy_imdb',
                        child: Row(
                          children: [
                            Icon(Icons.numbers, size: 20),
                            SizedBox(width: 12),
                            Text('Copy IMDb ID'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MovieWatchHistorySheet extends StatefulWidget {
  final Movie movie;
  final Future<Movie?> Function(MovieMutationResult result) onChanged;

  const _MovieWatchHistorySheet({
    required this.movie,
    required this.onChanged,
  });

  @override
  State<_MovieWatchHistorySheet> createState() =>
      _MovieWatchHistorySheetState();
}

class _MovieWatchHistorySheetState extends State<_MovieWatchHistorySheet> {
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.movie.watched && widget.movie.history.isEmpty) {
      _reloadHistory();
    }
  }

  Future<void> _reloadHistory() async {
    final enriched = await ApiClient.instance.fetchMovieById(widget.movie.id);
    if (!mounted || enriched == null) return;
    setState(() {
      widget.movie.copyFrom(enriched);
    });
  }

  String _formatHistoryDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = DateConstants.monthsShort[local.month];
    return '$day $month ${local.year}';
  }

  Future<void> _addWatch(DateTime? watchedAt) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final res = await ApiClient.instance.markMovieWatched(
      widget.movie.id,
      watchedAt: watchedAt,
    );
    if (res != null) {
      widget.movie.applyMutation(res);
      final refreshed = await widget.onChanged(res);
      if (refreshed != null) {
        widget.movie.copyFrom(refreshed);
      }
    }
    if (mounted) setState(() => _isBusy = false);
  }

  Future<void> _pickDateAndAdd() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    await _addWatch(
      DateTime(picked.year, picked.month, picked.day, 12),
    );
  }

  Future<void> _deleteRecord(String progressId) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final res = await ApiClient.instance.unmarkMovieWatched(
      widget.movie.id,
      progressId: progressId,
    );
    if (res != null) {
      widget.movie.history = widget.movie.history
          .where((r) => r.id != progressId)
          .toList();
      widget.movie.applyMutation(res);
      final refreshed = await widget.onChanged(res);
      if (refreshed != null) {
        widget.movie.copyFrom(refreshed);
      }
    }
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final records = widget.movie.history;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              'Watch History',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.movie.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isBusy ? null : () => _addWatch(null),
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: const Text('Watched Today'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isBusy ? null : _pickDateAndAdd,
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: const Text('Pick Date'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (records.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No watch records yet.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final record = records[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Icon(
                        Icons.check_circle_outline_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(_formatHistoryDate(record.watchedAt)),
                      trailing: IconButton(
                        tooltip: 'Delete record',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: _isBusy
                            ? null
                            : () => _deleteRecord(record.id),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}