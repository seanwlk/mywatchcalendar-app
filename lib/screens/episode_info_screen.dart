import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../services/global_sync.dart';
import '../widgets/universal_image.dart';
import '../widgets/watch_history_modal.dart';
import '../widgets/cast_sliver_section.dart';
import 'series_info_screen.dart';

class EpisodeInfoScreen extends StatefulWidget {
  final Series? series;
  final Episode? episode;
  final String? seriesId;
  final String? episodeId;

  const EpisodeInfoScreen({
    super.key,
    this.series,
    this.episode,
    this.seriesId,
    this.episodeId,
  }) : assert(
         (series != null && episode != null) ||
             (seriesId != null && episodeId != null),
       );

  @override
  State<EpisodeInfoScreen> createState() => _EpisodeInfoScreenState();
}

class _EpisodeInfoScreenState extends State<EpisodeInfoScreen> {
  Series? _series;
  List<Episode> _episodes = [];
  int _currentIndex = 0;
  int _pageViewGeneration = 0;
  late PageController _pageController;

  bool _isFetchingInitialData = false;
  bool _loadFailed = false;
  bool _isMouseHovering = false;

  final Set<String> _togglingEpisodeIds = {};
  final Map<String, ({bool watched, int rewatchCount})> _localMutations = {};

  @override
  void initState() {
    super.initState();
    _series = widget.series;

    if (widget.series != null && widget.episode != null) {
      if (widget.series!.seasons.isNotEmpty) {
        final flattened = _extractEpisodes(
          widget.series!,
          targetEpisodeId: widget.episode!.id,
          targetSeason: widget.episode!.season,
        );
        final idx = flattened.indexWhere((e) => e.id == widget.episode!.id);
        if (idx == -1) {
          _episodes = [widget.episode!];
          _currentIndex = 0;
        } else {
          _episodes = flattened;
          _currentIndex = idx;
        }
        _pageController = PageController(initialPage: _currentIndex);
      } else {
        _episodes = [widget.episode!];
        _currentIndex = 0;
        _pageController = PageController(initialPage: 0);
        _hydrateSeriesInBackground(widget.series!.id, widget.episode!);
      }
    } else {
      _pageController = PageController();
      _loadFromIds(
        widget.seriesId ?? widget.series!.id,
        widget.episodeId ?? widget.episode!.id,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<Episode> _extractEpisodes(
    Series series, {
    String? targetEpisodeId,
    int? targetSeason,
  }) {
    final bool includeSpecials =
        targetSeason == 0 ||
        (targetEpisodeId != null &&
            series.seasons.any(
              (s) =>
                  s.number == 0 &&
                  s.episodes.any((e) => e.id == targetEpisodeId),
            ));

    final list = <Episode>[
      for (final season in series.seasons)
        if (includeSpecials || season.number != 0) ...season.episodes,
    ];

    list.sort((a, b) {
      final sCmp = a.season.compareTo(b.season);
      if (sCmp != 0) return sCmp;
      return a.number.compareTo(b.number);
    });

    for (final ep in list) {
      final mutation = _localMutations[ep.id];
      if (mutation != null) {
        ep.watched = mutation.watched;
        ep.rewatchCount = mutation.rewatchCount;
      }
    }

    return list;
  }

  Future<void> _hydrateSeriesInBackground(
    String seriesId,
    Episode initialEpisode,
  ) async {
    if (seriesId.startsWith('tmdb_')) return;

    try {
      final fetchedSeries = await ApiClient.instance.fetchSeriesbyId(seriesId);
      if (!mounted || fetchedSeries == null || fetchedSeries.seasons.isEmpty) {
        return;
      }

      final activeId = _episodes.isNotEmpty
          ? _episodes[_currentIndex].id
          : initialEpisode.id;

      final flattened = _extractEpisodes(
        fetchedSeries,
        targetEpisodeId: activeId,
        targetSeason: initialEpisode.season,
      );
      if (flattened.isEmpty) return;

      int newIndex = flattened.indexWhere((e) => e.id == activeId);
      if (newIndex == -1) {
        flattened.insert(0, initialEpisode);
        newIndex = 0;
      }

      PageController? oldController;
      if (newIndex != _currentIndex) {
        oldController = _pageController;
        _pageController = PageController(initialPage: newIndex);
        _pageViewGeneration++;
      }

      setState(() {
        _series = fetchedSeries;
        _episodes = flattened;
        _currentIndex = newIndex;
      });

      if (oldController != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldController?.dispose();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadFromIds(String seriesId, String episodeId) async {
    setState(() {
      _isFetchingInitialData = true;
      _loadFailed = false;
    });

    try {
      final fetchedSeries = await ApiClient.instance.fetchSeriesbyId(seriesId);
      List<Episode> flattened = [];
      int targetIdx = -1;

      if (fetchedSeries != null && fetchedSeries.seasons.isNotEmpty) {
        flattened = _extractEpisodes(
          fetchedSeries,
          targetEpisodeId: episodeId,
        );
        targetIdx = flattened.indexWhere((e) => e.id == episodeId);
      }

      if (targetIdx == -1) {
        final fetchedEpisode = await ApiClient.instance.getEpisode(episodeId);
        if (fetchedEpisode != null) {
          flattened = [fetchedEpisode];
          targetIdx = 0;
        }
      }

      if (!mounted) return;

      if (fetchedSeries != null && flattened.isNotEmpty && targetIdx != -1) {
        final oldController = _pageController;
        _pageController = PageController(initialPage: targetIdx);
        _pageViewGeneration++;

        setState(() {
          _series = fetchedSeries;
          _episodes = flattened;
          _currentIndex = targetIdx;
          _isFetchingInitialData = false;
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldController.dispose();
        });
      } else {
        setState(() {
          _isFetchingInitialData = false;
          _loadFailed = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingInitialData = false;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _refreshSingleEpisode(String episodeId) async {
    final refreshed = await ApiClient.instance.getEpisode(episodeId);
    if (!mounted || refreshed == null) return;

    _localMutations[episodeId] = (
      watched: refreshed.watched,
      rewatchCount: refreshed.rewatchCount,
    );

    final idx = _episodes.indexWhere((e) => e.id == episodeId);
    if (idx != -1) {
      setState(() {
        _episodes[idx].watched = refreshed.watched;
        _episodes[idx].rewatchCount = refreshed.rewatchCount;
      });
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _episodes.length || !_pageController.hasClients) {
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _openSeriesScreen() {
    if (_series == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SeriesInfoScreen(series: _series!)),
    );
  }

  void _handleLongPress(Episode episode) {
    if (_series == null) return;
    final seriesId = _series!.id;
    final episodeId = episode.id;

    WatchHistoryModal.show(
      context,
      _series!,
      episode,
      onChanged: () {
        _refreshSingleEpisode(episodeId);
        GlobalSync.notify(
          source: SyncSource.episodeInfo,
          seriesId: seriesId,
          episodeId: episodeId,
        );
      },
    );
  }

  Future<void> _toggleWatched(Episode episode) async {
    if (episode.watched && episode.rewatchCount > 1) {
      _handleLongPress(episode);
      return;
    }

    final episodeId = episode.id;
    if (_togglingEpisodeIds.contains(episodeId)) return;

    setState(() => _togglingEpisodeIds.add(episodeId));

    final newStatus = !episode.watched;
    final seriesId = _series?.id ?? widget.seriesId;

    final success = await ApiClient.instance.markEpisodeWatched(
      episodeId,
      newStatus,
    );

    if (success) {
      final updatedCount = (episode.rewatchCount + (newStatus ? 1 : -1)).clamp(
        0,
        999999,
      );
      _localMutations[episodeId] = (
        watched: newStatus,
        rewatchCount: updatedCount,
      );

      if (mounted) {
        setState(() {
          episode.watched = newStatus;
          episode.rewatchCount = updatedCount;
        });
      }

      GlobalSync.notify(
        source: SyncSource.episodeInfo,
        seriesId: seriesId,
        episodeId: episodeId,
      );
    } else if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to update status')));
    }

    if (mounted) {
      setState(() => _togglingEpisodeIds.remove(episodeId));
    }
  }

  Widget _buildHoverChevron({
    required bool visible,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.black.withValues(alpha: 0.48),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: tooltip,
            icon: Icon(icon, color: Colors.white, size: 26),
            onPressed: onTap,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isFetchingInitialData) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadFailed || _episodes.isEmpty || _series == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48),
              const SizedBox(height: 12),
              const Text('Failed to load episode data'),
              if (widget.seriesId != null && widget.episodeId != null) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () =>
                      _loadFromIds(widget.seriesId!, widget.episodeId!),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final topPadding = MediaQuery.paddingOf(context).top;
    final canGoPrev = _currentIndex > 0;
    final canGoNext = _currentIndex < _episodes.length - 1;

    return Scaffold(
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _goToPage(_currentIndex - 1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _goToPage(_currentIndex + 1),
        },
        child: Focus(
          autofocus: true,
          child: MouseRegion(
            onEnter: (event) {
              if (event.kind == PointerDeviceKind.mouse) {
                setState(() => _isMouseHovering = true);
              }
            },
            onHover: (event) {
              if (event.kind == PointerDeviceKind.mouse && !_isMouseHovering) {
                setState(() => _isMouseHovering = true);
              }
            },
            onExit: (_) {
              if (_isMouseHovering) {
                setState(() => _isMouseHovering = false);
              }
            },
            child: Stack(
              children: [
                ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                    },
                  ),
                  child: PageView.builder(
                    key: ValueKey<int>(_pageViewGeneration),
                    controller: _pageController,
                    allowImplicitScrolling: true,
                    itemCount: _episodes.length,
                    onPageChanged: (idx) {
                      setState(() => _currentIndex = idx);
                    },
                    itemBuilder: (context, index) {
                      final episode = _episodes[index];
                      return _EpisodePage(
                        key: ValueKey<String>(episode.id),
                        series: _series!,
                        episode: episode,
                        isToggling: _togglingEpisodeIds.contains(episode.id),
                        onSeriesTap: _openSeriesScreen,
                        onToggleWatched: () => _toggleWatched(episode),
                        onLongPressWatched: () => _handleLongPress(episode),
                      );
                    },
                  ),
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
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      if (_episodes.length > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_currentIndex + 1} / ${_episodes.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  top: topPadding + 105,
                  left: 12,
                  child: _buildHoverChevron(
                    visible: _isMouseHovering && canGoPrev,
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Previous episode',
                    onTap: () => _goToPage(_currentIndex - 1),
                  ),
                ),
                Positioned(
                  top: topPadding + 105,
                  right: 12,
                  child: _buildHoverChevron(
                    visible: _isMouseHovering && canGoNext,
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Next episode',
                    onTap: () => _goToPage(_currentIndex + 1),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodePage extends StatefulWidget {
  final Series series;
  final Episode episode;
  final bool isToggling;
  final VoidCallback onSeriesTap;
  final VoidCallback onToggleWatched;
  final VoidCallback onLongPressWatched;

  const _EpisodePage({
    super.key,
    required this.series,
    required this.episode,
    required this.isToggling,
    required this.onSeriesTap,
    required this.onToggleWatched,
    required this.onLongPressWatched,
  });

  @override
  State<_EpisodePage> createState() => _EpisodePageState();
}

class _EpisodePageState extends State<_EpisodePage> {
  final ScrollController _scrollController = ScrollController();
  MediaInfoTab _selectedTab = MediaInfoTab.details;
  List<CastMember>? _cast;
  bool _isCastLoading = false;
  bool _castLoadFailed = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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

    final result = await ApiClient.instance.fetchEpisodeCast(
      widget.episode.id,
      forceRefresh: forceRefresh,
    );

    if (!mounted) return;
    setState(() {
      _cast = result;
      _isCastLoading = false;
      _castLoadFailed = result == null;
    });
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'TBD';
    final localDate = date.toLocal();
    final day = localDate.day.toString().padLeft(2, '0');
    final month = DateConstants.monthsShort[localDate.month];
    final year = localDate.year;
    return '$day $month $year';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final episode = widget.episode;
    final imageUrl = episode.imageUrl.isNotEmpty
        ? episode.imageUrl
        : widget.series.posterUrl;
    final overviewText = episode.description.trim();

    return Stack(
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
                imageUrl: imageUrl,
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
          key: PageStorageKey<String>('ep-scroll-${episode.id}'),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Material(
                          color: theme.colorScheme.primaryContainer.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: widget.onSeriesTap,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.series.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: theme.colorScheme.primary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'S${episode.season.toString().padLeft(2, '0')} E${episode.number.toString().padLeft(2, '0')}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          episode.title,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: widget.isToggling
                                ? null
                                : widget.onToggleWatched,
                            onLongPress: widget.isToggling
                                ? null
                                : widget.onLongPressWatched,
                            icon: widget.isToggling
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    episode.watched
                                        ? Icons.check_circle
                                        : Icons.visibility_off,
                                  ),
                            label: Text(
                              episode.watched
                                  ? (episode.rewatchCount > 1
                                        ? 'Watched (x${episode.rewatchCount})'
                                        : 'Watched')
                                  : 'Mark Watched',
                            ),
                          ),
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
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                          _formatDate(episode.airDate),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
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
                        'Overview',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        overviewText.isNotEmpty
                            ? overviewText
                            : 'No overview available for this episode.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.5,
                          color: overviewText.isNotEmpty
                              ? null
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(
                        height: 40 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_selectedTab == MediaInfoTab.cast) ...[
              ...buildCastSlivers(
                context: context,
                isLoading: _isCastLoading,
                hasError: _castLoadFailed,
                cast: _cast,
                onRetry: () => _fetchCast(forceRefresh: true),
                splitGuestStars: true,
                compactHeaders: true,
              ),
              SliverToBoxAdapter(
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: SizedBox(
                    height: 40 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
