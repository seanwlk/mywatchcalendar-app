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

  @override
  void initState() {
    super.initState();
    GlobalSync.trigger.addListener(_onGlobalSync);
    _scrollController.addListener(_onScroll);
    _loadNextPage();
  }

  @override
  void dispose() {
    GlobalSync.trigger.removeListener(_onGlobalSync);
    _scrollController.dispose();
    super.dispose();
  }

  void _publishToWidget() {
    WidgetUpdater.publish(_items.take(30).toList());
  }

  void _onGlobalSync() {
    final event = GlobalSync.trigger.value;
    if (event == null) return;

    // Self-originated mutations already publish _items directly via _publishToWidget().
    if (event.source == SyncSource.toWatch) {
      event.widgetRefreshHandled = true;
      return;
    }

    if (!widget.isActive) {
      _isDataStale = true;
      return;
    }

    if (_isNavigatingToChild) {
      // Leave widgetRefreshHandled = false so GlobalSync updates the Android
      // widget immediately while inside the child screen, and apply UI list
      // updates once the user pops back.
      if (event.isBulkOrSeriesChange ||
          event.seriesId == null ||
          !_items.any((e) => e.key.id == event.seriesId)) {
        _pendingChildFullRefresh = true;
      } else {
        _pendingChildSeriesIds.add(event.seriesId!);
      }
      return;
    }

    // External route pushed on top of HomeScreen (e.g. Android widget deep link)
    // while Tab 0 is active: reload page 1 immediately and publish to widget.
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
            _items.addAll(nextItems);
            _page += 1;
          }
          if (nextItems.length < _pageSize) _hasMore = false;
        }
      });
      if (requestedPage == 1 && nextItems != null) {
        WidgetUpdater.publish(nextItems.take(30).toList());
      }
    } finally {
      if (mounted && token == _loadSeq) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    _loadSeq++;
    setState(() {
      _page = 1;
      _items.clear();
      _hasMore = true;
      _loading = false;
      _failed = false;
    });
    await _loadNextPage();
  }

  Future<void> _refreshSeriesEntry(String seriesId) async {
    final index = _items.indexWhere((e) => e.key.id == seriesId);
    if (index == -1) return;

    final series = _items[index].key;
    final nextEpisode = await ApiClient.instance.getNextUnwatchedEpisode(
      seriesId,
    );

    if (!mounted) {
      WidgetUpdater.refresh();
      return;
    }

    final currentIndex = _items.indexWhere((e) => e.key.id == seriesId);
    if (currentIndex == -1) return;

    setState(() {
      if (nextEpisode != null) {
        _items[currentIndex] = MapEntry(series, nextEpisode);
      } else {
        _items.removeAt(currentIndex);
      }
    });
    _publishToWidget();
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

    final index = _items.indexWhere((entry) => entry.value.id == episode.id);
    if (index == -1) return;

    final removed = _items[index];
    setState(() => _items.removeAt(index));
    // Push optimistic removal immediately so swiping home right away shows updated data.
    _publishToWidget();

    final success = await ApiClient.instance.markEpisodeWatched(
      episode.id,
      true,
    );

    if (!success) {
      if (mounted) {
        setState(() {
          if (!_items.any((e) => e.value.id == removed.value.id)) {
            _items.insert(index.clamp(0, _items.length), removed);
          }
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
    if (next == null) return;
    if (!mounted) {
      WidgetUpdater.refresh();
      return;
    }
    if (_items.any((e) => e.value.id == next.id)) return;

    setState(
      () =>
          _items.insert(index.clamp(0, _items.length), MapEntry(series, next)),
    );
    // Publish again once the series' next unwatched episode is inserted.
    _publishToWidget();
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
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (!_loading && _items.isEmpty) {
      return ListView(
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
        return EpisodeCard(
          series: entry.key,
          episode: entry.value,
          onSeriesTap: () =>
              _openChildRoute(() => SeriesInfoScreen(series: entry.key)),
          onEpisodeTap: () => _openChildRoute(
            () => EpisodeInfoScreen(series: entry.key, episode: entry.value),
          ),
          onMarkWatched: () => _markWatched(entry.value, entry.key),
          onMarkWatchedLongPress: () =>
              _handleMarkWatchedLongPress(entry.value, entry.key),
        );
      },
    );
  }
}
