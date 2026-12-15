import 'dart:async';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../services/global_sync.dart';
import '../services/widget_updater.dart';
import '../widgets/episode_card.dart';
import '../widgets/watch_history_modal.dart';
import 'episode_info_screen.dart';
import 'series_info_screen.dart';

class ToWatchScreen extends StatefulWidget {
  final bool isActive;

  const ToWatchScreen({super.key, required this.isActive});

  @override
  State<ToWatchScreen> createState() => _ToWatchScreenState();
}

class _ToWatchScreenState extends State<ToWatchScreen> {
  final _scrollController = ScrollController();
  final List<MapEntry<Series, Episode>> _items = [];
  bool _loading = false;
  bool _hasMore = true;
  bool _failed = false;
  int _page = 1;
  int _loadSeq = 0;
  static const int _pageSize = 30;

  bool _isDataStale = false;
  bool _isNavigatingToChild = false;
  bool _pendingChildFullRefresh = false;
  final Set<String> _pendingChildSeriesIds = {};

  final Set<String> _updatingSeriesIds = {};
  final Set<String> _removingSeriesIds = {};
  final Map<String, Timer> _removalTimers = {};

  @override
  void initState() {
    super.initState();
    GlobalSync.trigger.addListener(_onGlobalSync);
    _scrollController.addListener(_onScroll);
    _loadNextPage();
  }

  @override
  void dispose() {
    for (final timer in _removalTimers.values) {
      timer.cancel();
    }
    _removalTimers.clear();
    GlobalSync.trigger.removeListener(_onGlobalSync);
    _scrollController.dispose();
    super.dispose();
  }

  void _publishToWidget() {
    final visibleItems = _items
        .where(
          (e) =>
              !_updatingSeriesIds.contains(e.key.id) &&
              !_removingSeriesIds.contains(e.key.id),
        )
        .take(30)
        .toList();
    WidgetUpdater.publish(visibleItems);
  }

  void _onGlobalSync() {
    final event = GlobalSync.trigger.value;
    if (event == null) return;

    if (event.source == SyncSource.toWatch) {
      event.widgetRefreshHandled = true;
      return;
    }

    if (!widget.isActive) {
      _isDataStale = true;
      return;
    }

    if (_isNavigatingToChild) {
      if (event.isBulkOrSeriesChange ||
          event.seriesId == null ||
          !_items.any((e) => e.key.id == event.seriesId)) {
        _pendingChildFullRefresh = true;
      } else {
        _pendingChildSeriesIds.add(event.seriesId!);
      }
      return;
    }

    event.widgetRefreshHandled = true;
    _refresh();
  }

  @override
  void didUpdateWidget(ToWatchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && _isDataStale) {
      _isDataStale = false;
      _refresh();
    }
  }

  void _onScroll() {
    if (!_loading &&
        _hasMore &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 120) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    if (_loading) return;
    final token = _loadSeq;
    final requestedPage = _page;
    setState(() => _loading = true);
    try {
      final nextItems = await ApiClient.instance.fetchUnwatchedEpisodes(
        page: requestedPage,
        pageSize: _pageSize,
      );
      if (!mounted || token != _loadSeq) return;
      setState(() {
        if (nextItems == null) {
          _failed = _items.isEmpty;
          _hasMore = false;
        } else {
          _failed = false;
          if (nextItems.isNotEmpty) {
            for (final item in nextItems) {
              if (!_items.any((e) => e.key.id == item.key.id)) {
                _items.add(item);
              }
            }
            _page += 1;
          }
          if (nextItems.length < _pageSize) _hasMore = false;
        }
      });
      if (requestedPage == 1 && nextItems != null) {
        _publishToWidget();
      }
    } finally {
      if (mounted && token == _loadSeq) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    _loadSeq++;
    for (final timer in _removalTimers.values) {
      timer.cancel();
    }
    _removalTimers.clear();
    setState(() {
      _page = 1;
      _items.clear();
      _updatingSeriesIds.clear();
      _removingSeriesIds.clear();
      _hasMore = true;
      _loading = false;
      _failed = false;
    });
    await _loadNextPage();
  }

  void _startSmoothRemoval(String seriesId, int token) {
    setState(() {
      _updatingSeriesIds.remove(seriesId);
      _removingSeriesIds.add(seriesId);
    });
    _publishToWidget();

    // Fallback cleanup in case the item is scrolled off-screen before its
    // widget animation callback fires.
    _removalTimers.remove(seriesId)?.cancel();
    _removalTimers[seriesId] = Timer(const Duration(milliseconds: 420), () {
      _finalizeRemoval(seriesId, token);
    });
  }

  void _finalizeRemoval(String seriesId, int token) {
    _removalTimers.remove(seriesId)?.cancel();
    if (!mounted || token != _loadSeq) return;
    if (!_removingSeriesIds.contains(seriesId)) return;

    setState(() {
      _removingSeriesIds.remove(seriesId);
      _items.removeWhere((e) => e.key.id == seriesId);
    });
  }

  Future<void> _refreshSeriesEntry(String seriesId) async {
    final index = _items.indexWhere((e) => e.key.id == seriesId);
    if (index == -1) return;

    final token = _loadSeq;
    final series = _items[index].key;

    setState(() {
      _updatingSeriesIds.add(seriesId);
    });

    final nextEpisode = await ApiClient.instance.getNextUnwatchedEpisode(
      seriesId,
    );

    if (!mounted) {
      WidgetUpdater.refresh();
      return;
    }
    if (token != _loadSeq) return;

    final currentIndex = _items.indexWhere((e) => e.key.id == seriesId);
    if (currentIndex == -1) {
      setState(() => _updatingSeriesIds.remove(seriesId));
      return;
    }

    if (nextEpisode != null) {
      setState(() {
        _updatingSeriesIds.remove(seriesId);
        _items[currentIndex] = MapEntry(series, nextEpisode);
      });
      _publishToWidget();
    } else {
      _startSmoothRemoval(seriesId, token);
    }
  }

  Future<void> _openChildRoute(Widget Function() builder) async {
    _isNavigatingToChild = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => builder()),
      );
    } finally {
      _isNavigatingToChild = false;
    }

    if (!mounted) return;

    if (_pendingChildFullRefresh) {
      _pendingChildFullRefresh = false;
      _pendingChildSeriesIds.clear();
      await _refresh();
    } else if (_pendingChildSeriesIds.isNotEmpty) {
      final ids = _pendingChildSeriesIds.toList();
      _pendingChildSeriesIds.clear();
      for (final id in ids) {
        await _refreshSeriesEntry(id);
      }
    }
  }

  void _handleMarkWatchedLongPress(Episode episode, Series series) {
    WatchHistoryModal.show(
      context,
      series,
      episode,
      onChanged: () async {
        await _refreshSeriesEntry(series.id);
        GlobalSync.notify(
          source: SyncSource.toWatch,
          seriesId: series.id,
          episodeId: episode.id,
        );
      },
    );
  }

  Future<void> _markWatched(Episode episode, Series series) async {
    if (episode.watched && episode.rewatchCount > 1) {
      _handleMarkWatchedLongPress(episode, series);
      return;
    }

    if (_updatingSeriesIds.contains(series.id) ||
        _removingSeriesIds.contains(series.id)) {
      return;
    }

    final index = _items.indexWhere((entry) => entry.value.id == episode.id);
    if (index == -1) return;

    final token = _loadSeq;

    // Keep the card in-place with a loading overlay instead of removing it immediately.
    setState(() {
      _updatingSeriesIds.add(series.id);
    });
    _publishToWidget();

    // Pair the API call with a short minimum beat so fast local responses feel smooth.
    final results = await Future.wait<dynamic>([
      ApiClient.instance.markEpisodeWatched(episode.id, true),
      Future<void>.delayed(const Duration(milliseconds: 200)),
    ]);
    final bool success = results[0] as bool;

    if (!success) {
      if (mounted && token == _loadSeq) {
        setState(() {
          _updatingSeriesIds.remove(series.id);
        });
        _publishToWidget();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to update status')));
      } else {
        WidgetUpdater.refresh();
      }
      return;
    }

    GlobalSync.notify(
      source: SyncSource.toWatch,
      seriesId: series.id,
      episodeId: episode.id,
    );

    final next = await ApiClient.instance.getNextUnwatchedEpisode(series.id);
    if (!mounted) {
      WidgetUpdater.refresh();
      return;
    }
    if (token != _loadSeq) return;

    final currentIndex = _items.indexWhere((e) => e.key.id == series.id);
    if (currentIndex == -1) {
      setState(() => _updatingSeriesIds.remove(series.id));
      return;
    }

    if (next != null) {
      setState(() {
        _updatingSeriesIds.remove(series.id);
        _items[currentIndex] = MapEntry(series, next);
      });
      _publishToWidget();
    } else {
      _startSmoothRemoval(series.id, token);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('To-Watch'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _refresh,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        edgeOffset: 0,
        onRefresh: _refresh,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_loading && _items.isEmpty) {
      return ListView(
        key: const ValueKey('towatch-empty'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.25),
          Center(
            child: Column(
              children: [
                Icon(
                  _failed ? Icons.cloud_off : Icons.check_circle_outline,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  _failed
                      ? "Couldn't reach the server"
                      : 'Nothing left to watch',
                ),
                const SizedBox(height: 12),
                if (_failed)
                  FilledButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      key: const ValueKey('towatch-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      controller: _scrollController,
      itemCount: _items.length + (_loading ? 1 : 0),
      itemBuilder: (context, idx) {
        if (idx >= _items.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: LinearProgressIndicator()),
          );
        }
        final entry = _items[idx];
        final seriesId = entry.key.id;
        final token = _loadSeq;

        return _ToWatchItemTile(
          key: ValueKey('towatch-$seriesId'),
          series: entry.key,
          episode: entry.value,
          isUpdating: _updatingSeriesIds.contains(seriesId),
          isRemoving: _removingSeriesIds.contains(seriesId),
          onSeriesTap: () =>
              _openChildRoute(() => SeriesInfoScreen(series: entry.key)),
          onEpisodeTap: () => _openChildRoute(
            () => EpisodeInfoScreen(series: entry.key, episode: entry.value),
          ),
          onMarkWatched: () => _markWatched(entry.value, entry.key),
          onMarkWatchedLongPress: () =>
              _handleMarkWatchedLongPress(entry.value, entry.key),
          onRemoveAnimationComplete: () => _finalizeRemoval(seriesId, token),
        );
      },
    );
  }
}

class _ToWatchItemTile extends StatefulWidget {
  final Series series;
  final Episode episode;
  final bool isUpdating;
  final bool isRemoving;
  final VoidCallback onSeriesTap;
  final VoidCallback onEpisodeTap;
  final VoidCallback onMarkWatched;
  final VoidCallback onMarkWatchedLongPress;
  final VoidCallback onRemoveAnimationComplete;

  const _ToWatchItemTile({
    super.key,
    required this.series,
    required this.episode,
    required this.isUpdating,
    required this.isRemoving,
    required this.onSeriesTap,
    required this.onEpisodeTap,
    required this.onMarkWatched,
    required this.onMarkWatchedLongPress,
    required this.onRemoveAnimationComplete,
  });

  @override
  State<_ToWatchItemTile> createState() => _ToWatchItemTileState();
}

class _ToWatchItemTileState extends State<_ToWatchItemTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _removeController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _sizeAnimation;

  @override
  void initState() {
    super.initState();
    _removeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _removeController,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.07, 0.0),
    ).animate(
      CurvedAnimation(
        parent: _removeController,
        curve: const Interval(0.0, 0.75, curve: Curves.easeInCubic),
      ),
    );

    _sizeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _removeController,
        curve: const Interval(0.15, 1.0, curve: Curves.easeInOutCubic),
      ),
    );

    if (widget.isRemoving) {
      _runRemoval();
    }
  }

  @override
  void didUpdateWidget(_ToWatchItemTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isRemoving && !oldWidget.isRemoving) {
      _runRemoval();
    } else if (!widget.isRemoving && oldWidget.isRemoving) {
      _removeController.reset();
    }
  }

  void _runRemoval() {
    if (_removeController.isAnimating || _removeController.isCompleted) return;
    _removeController.forward().then((_) {
      if (mounted) {
        widget.onRemoveAnimationComplete();
      }
    });
  }

  @override
  void dispose() {
    _removeController.dispose();
    super.dispose();
  }

  Widget _buildStatusBadge(ThemeData theme, {required bool isFinished}) {
    final isDark = theme.brightness == Brightness.dark;
    const accentGreen = Color(0xFF2EBD59);

    return Container(
      key: ValueKey(isFinished ? 'finished' : 'updating'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xEB18181B) : const Color(0xF5FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accentGreen.withValues(alpha: isDark ? 0.45 : 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isFinished)
            const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: accentGreen,
            )
          else
            SizedBox(
              width: 18,
              height: 18,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: accentGreen.withValues(alpha: 0.9),
                  ),
                  const Icon(
                    Icons.check_rounded,
                    size: 11,
                    color: accentGreen,
                  ),
                ],
              ),
            ),
          const SizedBox(width: 10),
          Text(
            isFinished ? 'All caught up' : 'Updating...',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBusy = widget.isUpdating || widget.isRemoving;

    return SizeTransition(
      sizeFactor: _sizeAnimation,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: IgnorePointer(
            ignoring: isBusy,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                AnimatedScale(
                  scale: isBusy ? 0.985 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: isBusy ? 0.32 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (currentChild, previousChildren) {
                          return Stack(
                            fit: StackFit.passthrough,
                            alignment: Alignment.topCenter,
                            children: [
                              ...previousChildren.map(
                                (child) => IgnorePointer(child: child),
                              ),
                              ?currentChild,
                            ],
                          );
                        },
                        transitionBuilder: (child, animation) {
                          final isIncoming =
                              child.key == ValueKey(widget.episode.id);
                          final slide = Tween<Offset>(
                            begin: isIncoming
                                ? const Offset(0.04, 0.0)
                                : const Offset(-0.04, 0.0),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: slide,
                              child: child,
                            ),
                          );
                        },
                        child: EpisodeCard(
                          key: ValueKey(widget.episode.id),
                          series: widget.series,
                          episode: widget.episode,
                          onSeriesTap: widget.onSeriesTap,
                          onEpisodeTap: widget.onEpisodeTap,
                          onMarkWatched: widget.onMarkWatched,
                          onMarkWatchedLongPress: widget.onMarkWatchedLongPress,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutBack,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.88,
                                end: 1.0,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: isBusy
                            ? _buildStatusBadge(
                                theme,
                                isFinished: widget.isRemoving,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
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