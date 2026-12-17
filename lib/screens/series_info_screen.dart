import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/universal_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:screenshot/screenshot.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/global_sync.dart';
import '../widgets/watch_history_modal.dart';
import '../widgets/cast_sliver_section.dart';
import 'episode_info_screen.dart';

class SeriesInfoScreen extends StatefulWidget {
  final Series series;

  const SeriesInfoScreen({super.key, required this.series});

  @override
  State<SeriesInfoScreen> createState() => _SeriesInfoScreenState();
}

class _SeriesInfoScreenState extends State<SeriesInfoScreen> {
  late Series _currentSeries;
  bool _isLoading = true;
  bool _isDataAvailable = true;
  final ScrollController _scrollController = ScrollController();
  final ScreenshotController _screenshotController = ScreenshotController();
  MediaInfoTab _selectedTab = MediaInfoTab.details;
  List<CastMember>? _cast;
  bool _isCastLoading = false;
  bool _castLoadFailed = false;

  @override
  void initState() {
    super.initState();
    _currentSeries = widget.series;
    _fetchEnrichedData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchEnrichedData() async {
    try {
      final enrichedSeries = await ApiClient.instance.fetchSeriesbyId(
        _currentSeries.id,
      );
      if (enrichedSeries == null) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _isDataAvailable = false;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _currentSeries = enrichedSeries;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'TBD';
    final localDate = date.toLocal();
    final day = localDate.day.toString().padLeft(2, '0');
    final month = DateConstants.monthsShort[localDate.month];
    final year = localDate.year;
    return '$day $month $year';
  }

  Future<void> _generateAndShareCard() async {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sharing...')),
    );

    try {
      await precacheImage(
        kIsWeb
            ? NetworkImage(_currentSeries.posterUrl) as ImageProvider
            : CachedNetworkImageProvider(_currentSeries.posterUrl),
        context,
      );

      final capturedImage = await _screenshotController.captureFromWidget(
        _buildShareCardWidget(),
        delay: const Duration(milliseconds: 100),
      );

      final directory = await getTemporaryDirectory();
      final imagePath = '${directory.path}/share_series.png';
      final imageFile = File(imagePath);
      await imageFile.writeAsBytes(capturedImage);

      await SharePlus.instance.share(
        ShareParams(
          text: _currentSeries.title,
          files: [XFile(imagePath)],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to generate image')),
      );
    }
  }

  Widget _buildShareCardWidget() {
    final totalEpisodes = _currentSeries.seasons.fold<int>(
      0,
      (sum, season) => sum + season.episodes.length,
    );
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
              imageUrl: _currentSeries.posterUrl,
              width: double.infinity,
              height: 250,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _currentSeries.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Released: ${_formatDate(_currentSeries.releaseDate)}',
            style: const TextStyle(color: Colors.grey, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            'Seasons: ${_currentSeries.seasons.length} | Episodes: $totalEpisodes',
            style: const TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ],
      ),
    );
  }

  void _handleMarkWatchedLongPress(Episode episode) {
    WatchHistoryModal.show(
      context,
      _currentSeries,
      episode,
      onChanged: () {
        _fetchEnrichedData();
        GlobalSync.notify(
          source: SyncSource.seriesInfo,
          seriesId: _currentSeries.id,
          episodeId: episode.id,
        );
      },
    );
  }

  Future<void> _toggleEpisodeWatched(Episode episode) async {
    if (episode.watched && episode.rewatchCount > 1) {
      _handleMarkWatchedLongPress(episode);
      return;
    }

    final bool newStatus = !episode.watched;
    final String episodeId = episode.id;
    final String seriesId = _currentSeries.id;

    setState(() {
      episode.watched = newStatus;
      episode.rewatchCount += newStatus ? 1 : -1;
    });

    final success = await ApiClient.instance.markEpisodeWatched(
      episodeId,
      newStatus,
    );

    if (success) {
      GlobalSync.notify(
        source: SyncSource.seriesInfo,
        seriesId: seriesId,
        episodeId: episodeId,
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      episode.watched = !newStatus;
      episode.rewatchCount += !newStatus ? 1 : -1;
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Failed to update status')));
  }

  Future<void> _toggleFollow(Series series) async {
    final bool currentlyFollowed = series.isFollowed;

    setState(() {
      series.isFollowed = !currentlyFollowed;
      widget.series.isFollowed = !currentlyFollowed;
    });

    final success = await ApiClient.instance.followSeries(
      series.id,
      !currentlyFollowed,
    );

    if (success) {
      GlobalSync.notify(
        source: SyncSource.seriesInfo,
        seriesId: series.id,
        isBulkOrSeriesChange: true,
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      series.isFollowed = currentlyFollowed;
      widget.series.isFollowed = currentlyFollowed;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content: Text(
          'Failed to ${currentlyFollowed ? 'unfollow' : 'follow'} series',
        ),
      ),
    );
  }

  Future<void> _toggleDrop(Series series) async {
    final bool newStatus = !series.isDropped;
    final String seriesId = series.id;

    setState(() {
      series.isDropped = newStatus;
    });

    final success = await ApiClient.instance.changeSeriesStatus(
      seriesId,
      newStatus,
    );

    if (success) {
      GlobalSync.notify(
        source: SyncSource.seriesInfo,
        seriesId: seriesId,
        isBulkOrSeriesChange: true,
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      series.isDropped = !newStatus;
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Failed to update status')));
  }

  Future<void> _bulkRewatchSeason(Season season) async {
    if (season.episodes.isEmpty) return;

    final String seasonText =
        season.number == 0 ? 'Specials' : 'Season ${season.number}';

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Bulk Rewatch Season'),
          content: Text(
            'Are you sure you want to add a new watch record for today for all episodes in $seasonText?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    setState(() {
      for (var e in season.episodes) {
        e.watched = true;
        e.rewatchCount += 1;
      }
    });

    const int maxConcurrent = 4;
    bool hasError = false;
    bool anySuccess = false;
    for (var i = 0; i < season.episodes.length; i += maxConcurrent) {
      final chunk = season.episodes.skip(i).take(maxConcurrent);
      final results = await Future.wait(
        chunk.map(
          (e) => ApiClient.instance.markEpisodeWatched(e.id, true),
        ),
      );
      if (results.any((ok) => !ok)) hasError = true;
      if (results.any((ok) => ok)) anySuccess = true;
    }

    if (anySuccess) {
      GlobalSync.notify(
        source: SyncSource.seriesInfo,
        seriesId: _currentSeries.id,
        isBulkOrSeriesChange: true,
      );
    }

    if (!mounted) return;

    if (hasError) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update some episodes.')),
      );
    }
    _fetchEnrichedData();
  }

  Future<void> _toggleSeasonWatched(Season season) async {
    if (season.episodes.isEmpty) return;

    final bool allWatched = season.episodes.every((e) => e.watched);
    final bool newStatus = !allWatched;

    final String statusText = !allWatched ? 'watched' : 'unwatched';
    final String seasonText =
        season.number == 0 ? 'Specials' : 'Season ${season.number}';
    final bool hasRewatches =
        allWatched && season.episodes.any((e) => e.rewatchCount > 1);

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Confirm Bulk Update'),
          content: Text(
            hasRewatches
                ? 'Are you sure you want to undo the most recent watch for all episodes in $seasonText?\n\nEpisodes watched multiple times will have their count reduced by 1.'
                : 'Are you sure you want to mark all episodes in $seasonText as $statusText?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    final episodesToUpdate = season.episodes
        .where((e) => e.watched != newStatus)
        .toList();

    if (episodesToUpdate.isEmpty) return;

    setState(() {
      for (var e in episodesToUpdate) {
        if (newStatus) {
          e.watched = true;
          e.rewatchCount += 1;
        } else {
          if (e.rewatchCount > 1) {
            e.rewatchCount -= 1;
          } else {
            e.watched = false;
            e.rewatchCount = 0;
          }
        }
      }
    });

    const int maxConcurrent = 4;
    bool hasError = false;
    bool anySuccess = false;
    for (var i = 0; i < episodesToUpdate.length; i += maxConcurrent) {
      final chunk = episodesToUpdate.skip(i).take(maxConcurrent);
      final results = await Future.wait(
        chunk.map(
          (e) => ApiClient.instance.markEpisodeWatched(e.id, newStatus),
        ),
      );
      if (results.any((ok) => !ok)) hasError = true;
      if (results.any((ok) => ok)) anySuccess = true;
    }

    if (anySuccess) {
      GlobalSync.notify(
        source: SyncSource.seriesInfo,
        seriesId: _currentSeries.id,
        isBulkOrSeriesChange: true,
      );
    }

    if (!mounted) return;

    if (hasError) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update some episodes.')),
      );
    }
    _fetchEnrichedData();
  }

  Color _getStatusAccentColor(String status, BuildContext context) {
    final s = status.toLowerCase();
    if (s.contains('return') || s.contains('airing')) {
      return Colors.green;
    } else if (s.contains('ended') || s.contains('cancel')) {
      return Colors.redAccent;
    }
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  Future<void> _sendToClipBoard(
    String? clipText,
    BuildContext providedContext,
  ) async {
    if (clipText == null || clipText.isEmpty) {
      if (!providedContext.mounted) return;
      ScaffoldMessenger.of(providedContext).showSnackBar(
        const SnackBar(
          content: Text('No data available to copy'),
        ),
      );
      return;
    }
    await Clipboard.setData(
      ClipboardData(text: clipText),
    );
    if (!providedContext.mounted) return;
    ScaffoldMessenger.of(providedContext).showSnackBar(
      const SnackBar(
        content: Text('Copied to clipboard'),
      ),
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  }

  Future<void> _handleMenuSelection(String value) async {
    if (value == 'copy') {
      await _sendToClipBoard(_currentSeries.title, context);
    } else if (value == 'share') {
      await _generateAndShareCard();
    } else if (value == 'open_tmdb') {
      final tmdbId = _currentSeries.externalIds?.tmdb;
      if (tmdbId != null && tmdbId.toString().isNotEmpty) {
        await _openUrl('https://www.themoviedb.org/tv/$tmdbId');
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('TMDB ID not available')),
        );
      }
    } else if (value == 'open_imdb') {
      final imdbId = _currentSeries.externalIds?.imdb;
      if (imdbId != null && imdbId.toString().isNotEmpty) {
        await _openUrl('https://www.imdb.com/title/$imdbId/');
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('IMDb ID not available')),
        );
      }
    } else if (value == 'copy_tmdb') {
      await _sendToClipBoard(
        _currentSeries.externalIds?.tmdb?.toString(),
        context,
      );
    } else if (value == 'copy_imdb') {
      await _sendToClipBoard(
        _currentSeries.externalIds?.imdb?.toString(),
        context,
      );
    } else if (value == 'sync_series') {
      final tmdbIdStr = _currentSeries.externalIds?.tmdb?.toString();
      if (tmdbIdStr != null && tmdbIdStr.isNotEmpty) {
        final tmdbId = int.tryParse(tmdbIdStr);
        if (tmdbId != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Starting sync...')),
          );
          final success = await ApiClient.instance.syncSingleSeries(tmdbId);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success
                      ? 'Sync job for $tmdbId added to queue'
                      : 'Failed to trigger sync',
                ),
              ),
            );
          }
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invalid TMDB ID')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('TMDB ID not available')),
        );
      }
    }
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

    final result = await ApiClient.instance.fetchSeriesCast(
      _currentSeries.id,
      forceRefresh: forceRefresh,
    );

    if (!mounted) return;
    setState(() {
      _cast = result;
      _isCastLoading = false;
      _castLoadFailed = result == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPadding = MediaQuery.paddingOf(context).top;

    final bool showTotalBadge =
        !_isLoading && _isDataAvailable && _currentSeries.seasons.length > 1;
    final int totalEpisodes = showTotalBadge
        ? _currentSeries.seasons.fold<int>(
            0,
            (sum, s) => sum + s.episodes.length,
          )
        : 0;
    final int watchedEpisodes = showTotalBadge
        ? _currentSeries.seasons.fold<int>(
            0,
            (sum, s) => sum + s.episodes.where((e) => e.watched).length,
          )
        : 0;
    final bool allSeriesWatched =
        totalEpisodes > 0 && watchedEpisodes == totalEpisodes;
    final double seriesProgress =
        totalEpisodes > 0 ? watchedEpisodes / totalEpisodes : 0.0;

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
                UniversalImage(
                  imageUrl: _currentSeries.posterUrl,
                  fit: BoxFit.cover,
                  memCacheWidth: 1080,
                  errorWidget: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image)),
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
              const SliverToBoxAdapter(child: SizedBox(height: 245)),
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
                            _currentSeries.title,
                            style: theme.textTheme.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () =>
                                      _toggleFollow(_currentSeries),
                                  icon: Icon(
                                    _currentSeries.isFollowed
                                        ? Icons.favorite_outline
                                        : Icons.favorite,
                                  ),
                                  label: Text(
                                    _currentSeries.isFollowed
                                        ? 'Unfollow'
                                        : 'Follow',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _toggleDrop(_currentSeries),
                                  icon: Icon(
                                    _currentSeries.isDropped
                                        ? Icons.restart_alt
                                        : Icons.stop_circle_outlined,
                                  ),
                                  label: Text(
                                    _currentSeries.isDropped
                                        ? 'Resume watching'
                                        : 'Stop watching',
                                  ),
                                ),
                              ),
                            ],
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
                        spacing: 10,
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
                                _formatDate(_currentSeries.releaseDate),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          if (_currentSeries.status != null &&
                              _currentSeries.status!.isNotEmpty)
                            Builder(
                              builder: (context) {
                                final statusColor = _getStatusAccentColor(
                                  _currentSeries.status!,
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
                                    _currentSeries.status!,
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
                        Text(_currentSeries.description),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              'Seasons',
                              style: theme.textTheme.titleLarge,
                            ),
                            if (showTotalBadge && totalEpisodes > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: allSeriesWatched
                                      ? Colors.green.withValues(alpha: 0.14)
                                      : theme.colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: allSeriesWatched
                                        ? Colors.green.withValues(alpha: 0.35)
                                        : theme.colorScheme.outlineVariant
                                            .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (allSeriesWatched)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 14,
                                        color: Colors.green,
                                      )
                                    else
                                      SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          value: seriesProgress,
                                          strokeWidth: 2.2,
                                          backgroundColor: theme
                                              .colorScheme
                                              .outlineVariant
                                              .withValues(alpha: 0.5),
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                    const SizedBox(width: 7),
                                    Text(
                                      '$watchedEpisodes / $totalEpisodes',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: allSeriesWatched
                                            ? Colors.green
                                            : theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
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
                )
              else if (_isLoading)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Material(
                    color: theme.scaffoldBackgroundColor,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (!_isDataAvailable)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Material(
                    color: theme.scaffoldBackgroundColor,
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text(
                          'No data available for this show. Follow the series and wait for the backend job to sync the episodes.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, idx) {
                    final season = _currentSeries.seasons[idx];

                    final int seasonTotalEpisodes = season.episodes.length;
                    final int seasonWatchedEpisodes = season.episodes
                        .where((e) => e.watched)
                        .length;
                    final double progress = seasonTotalEpisodes > 0
                        ? (seasonWatchedEpisodes / seasonTotalEpisodes)
                        : 0.0;
                    final bool allWatched =
                        seasonTotalEpisodes > 0 &&
                        seasonWatchedEpisodes == seasonTotalEpisodes;

                    int minSeasonRewatch = 0;
                    if (allWatched && season.episodes.isNotEmpty) {
                      minSeasonRewatch = season.episodes
                          .map((e) => e.rewatchCount)
                          .reduce((a, b) => a < b ? a : b);
                    }

                    return ColoredBox(
                      color: theme.scaffoldBackgroundColor,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Card(
                          margin: EdgeInsets.zero,
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          color: theme.colorScheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            title: Row(
                              children: [
                                Text(
                                  season.number == 0
                                      ? 'Specials'
                                      : 'Season ${season.number}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '$seasonWatchedEpisodes/$seasonTotalEpisodes',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => _toggleSeasonWatched(season),
                                  onLongPress: () => _bulkRewatchSeason(season),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Icon(
                                          allWatched
                                              ? Icons.check_circle
                                              : Icons.check_circle_outline,
                                          color:
                                              allWatched ? Colors.green : null,
                                        ),
                                        if (allWatched && minSeasonRewatch > 1)
                                          Positioned(
                                            top: -6,
                                            right: -6,
                                            child: Text(
                                              'x$minSeasonRewatch',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                                color: theme.colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 4),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 4,
                                  backgroundColor: theme
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.35),
                                  color: allWatched
                                      ? Colors.green
                                      : theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            children: season.episodes
                                .map((e) => _buildEpisodeTile(e))
                                .toList(),
                          ),
                        ),
                      ),
                    );
                  }, childCount: _currentSeries.seasons.length),
                ),
              SliverToBoxAdapter(
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: SizedBox(
                    height: 24 + MediaQuery.viewPaddingOf(context).bottom,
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
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share, size: 20),
                            SizedBox(width: 12),
                            Text('Share'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'copy',
                        child: Row(
                          children: [
                            Icon(Icons.copy, size: 20),
                            SizedBox(width: 12),
                            Text('Copy title'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'open_tmdb',
                        child: Row(
                          children: [
                            Icon(Icons.open_in_browser, size: 20),
                            SizedBox(width: 12),
                            Text('Open in TMDB'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'open_imdb',
                        child: Row(
                          children: [
                            Icon(Icons.open_in_browser, size: 20),
                            SizedBox(width: 12),
                            Text('Open in IMDb'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'copy_tmdb',
                        child: Row(
                          children: [
                            Icon(Icons.numbers, size: 20),
                            SizedBox(width: 12),
                            Text('Copy TMDB ID'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'copy_imdb',
                        child: Row(
                          children: [
                            Icon(Icons.numbers, size: 20),
                            SizedBox(width: 12),
                            Text('Copy IMDb ID'),
                          ],
                        ),
                      ),
                      if (AuthService.instance.isAdmin) ...[
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: 'sync_series',
                          child: Row(
                            children: [
                              Icon(Icons.sync, size: 20),
                              SizedBox(width: 12),
                              Text('Sync Series Data'),
                            ],
                          ),
                        ),
                      ],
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

  Widget _buildEpisodeTile(Episode e) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: UniversalImage(
          imageUrl: e.imageUrl,
          width: 60,
          height: 40,
          fit: BoxFit.cover,
          memCacheWidth: 180,
          errorWidget: (_, _, _) => const Icon(Icons.broken_image),
        ),
      ),
      title: Text(
        'S${e.season.toString().padLeft(2, '0')}E${e.number.toString().padLeft(2, '0')}',
      ),
      subtitle: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _toggleEpisodeWatched(e),
        onLongPress: () => _handleMarkWatchedLongPress(e),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                e.watched ? Icons.check_circle : Icons.check_circle_outline,
                color: e.watched ? Colors.green : null,
              ),
              if (e.rewatchCount > 1)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Text(
                    'x${e.rewatchCount}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeInfoScreen(series: _currentSeries, episode: e),
        ),
      ).then((_) => _fetchEnrichedData()),
    );
  }
}
