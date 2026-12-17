import '../widgets/universal_image.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../services/api_client.dart';
import 'series_info_screen.dart';
import 'movie_info_screen.dart';
import 'dart:async';

enum SearchMediaType { series, movies }

class SearchScreen extends StatefulWidget {
  final ValueNotifier<SearchMediaType>? modeNotifier;

  const SearchScreen({super.key, this.modeNotifier});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  Timer? _debounce;
  final _queryController = TextEditingController();
  final _scrollController = ScrollController();
  final List<Series> _results = [];
  final List<Movie> _movieResults = [];
  SearchMediaType _searchType = SearchMediaType.series;
  bool _loading = false;
  bool _failed = false;
  bool _hasMore = false;
  int _page = 1;
  int _searchSeq = 0;
  static const int _pageSize = 20;
  String _currentQuery = '';

  @override
  void initState() {
    super.initState();
    if (widget.modeNotifier != null) {
      _searchType = widget.modeNotifier!.value;
      widget.modeNotifier!.addListener(_onExternalModeChange);
    }
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.modeNotifier?.removeListener(_onExternalModeChange);
    _debounce?.cancel();
    _scrollController.dispose();
    _queryController.dispose();
    super.dispose();
  }

  void _onExternalModeChange() {
    final next = widget.modeNotifier?.value;
    if (next != null && next != _searchType) {
      _switchSearchType(next);
    }
  }

  void _switchSearchType(SearchMediaType next) {
    if (_searchType == next) return;
    _debounce?.cancel();
    setState(() {
      _searchType = next;
    });
    widget.modeNotifier?.value = next;
    _performSearch(_queryController.text);
  }

  void _onScroll() {
    if (!_loading &&
        _hasMore &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 120) {
      _loadNextPage();
    }
  }

  void _search(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 500), () {
      _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    final seq = ++_searchSeq;
    setState(() {
      _currentQuery = query.trim();
      _page = 1;
      _hasMore = true;
      _loading = false;
      _failed = false;
      _results.clear();
      _movieResults.clear();
    });
    if (_currentQuery.isEmpty) return;
    await _loadNextPage(seq);
  }

  Future<void> _loadNextPage([int? seq]) async {
    final token = seq ?? _searchSeq;
    if (_currentQuery.isEmpty || _loading) return;

    setState(() => _loading = true);

    if (_searchType == SearchMediaType.series) {
      final nextResults = await ApiClient.instance.searchSeries(
        query: _currentQuery,
        page: _page,
        pageSize: _pageSize,
      );

      if (!mounted || token != _searchSeq) return;

      setState(() {
        _loading = false;
        if (nextResults == null) {
          _failed = _results.isEmpty;
          _hasMore = false;
          return;
        }
        _failed = false;
        _results.addAll(nextResults);
        if (nextResults.length == _pageSize) {
          _page += 1;
          _hasMore = true;
        } else {
          _hasMore = false;
        }
      });
    } else {
      final nextMovies = await ApiClient.instance.searchMovies(
        query: _currentQuery,
        page: _page,
        pageSize: _pageSize,
      );

      if (!mounted || token != _searchSeq) return;

      setState(() {
        _loading = false;
        if (nextMovies == null) {
          _failed = _movieResults.isEmpty;
          _hasMore = false;
          return;
        }
        _failed = false;
        _movieResults.addAll(nextMovies);
        if (nextMovies.length == _pageSize) {
          _page += 1;
          _hasMore = true;
        } else {
          _hasMore = false;
        }
      });
    }
  }

  Future<void> _toggleFollow(Series series) async {
    final bool currentlyFollowed = series.isFollowed;

    setState(() {
      series.isFollowed = !currentlyFollowed;
    });

    final success = await ApiClient.instance.followSeries(
      series.id,
      !currentlyFollowed,
    );

    if (!success && mounted) {
      // Rollback
      setState(() {
        series.isFollowed = currentlyFollowed;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to ${currentlyFollowed ? 'unfollow' : 'follow'} series',
          ),
        ),
      );
    }
  }

  Future<void> _toggleMovieCollection(Movie movie) async {
    final bool currentlyInCollection = movie.inCollection;

    if (currentlyInCollection && (movie.watched || movie.rating != null)) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove from Collection'),
          content: Text(
            'Removing "${movie.title}" from your collection will also clear its watch history and rating.',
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

    setState(() {
      movie.inCollection = !currentlyInCollection;
    });

    final result = currentlyInCollection
        ? await ApiClient.instance.removeMovieFromCollection(movie.id)
        : await ApiClient.instance.addMovieToCollection(movie.id);

    if (!mounted) return;

    if (result != null) {
      setState(() {
        movie.applyMutation(result);
      });
    } else {
      setState(() {
        movie.inCollection = currentlyInCollection;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to ${currentlyInCollection ? 'remove' : 'add'} movie',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _searchType == SearchMediaType.series
        ? _results.length
        : _movieResults.length;
    final bool showEmptyState =
        _currentQuery.isNotEmpty && !_loading && activeCount == 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<SearchMediaType>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment<SearchMediaType>(
                    value: SearchMediaType.series,
                    icon: Icon(Icons.tv_rounded, size: 18),
                    label: Text('Series'),
                  ),
                  ButtonSegment<SearchMediaType>(
                    value: SearchMediaType.movies,
                    icon: Icon(Icons.local_movies_outlined, size: 18),
                    label: Text('Movies'),
                  ),
                ],
                selected: {_searchType},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    _switchSearchType(selection.first);
                  }
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _queryController,
              onChanged: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: _searchType == SearchMediaType.series
                    ? 'Search series...'
                    : 'Search movies...',
              ),
            ),
          ),
          Expanded(
            child: showEmptyState
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _failed ? Icons.cloud_off : Icons.search_off,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _failed
                              ? "Couldn't reach the server"
                              : 'No results for "$_currentQuery"',
                        ),
                        if (_failed) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => _performSearch(_currentQuery),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    itemCount: activeCount + (_loading ? 1 : 0),
                    itemBuilder: (context, idx) {
                      if (idx >= activeCount) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      if (_searchType == SearchMediaType.series) {
                        final s = _results[idx];

                        return ListTile(
                          leading: SizedBox(
                            width: 50,
                            child: UniversalImage(
                              imageUrl: s.posterUrl,
                              fit: BoxFit.cover,
                              memCacheWidth: 150,
                              errorWidget: (_, _, _) =>
                                  const Icon(Icons.broken_image),
                            ),
                          ),
                          title: Text(s.title),
                          subtitle: Text(s.releaseDate?.year.toString() ?? 'TBD'),
                          trailing: IconButton(
                            icon: Icon(
                              s.isFollowed
                                  ? Icons.check_box_rounded
                                  : Icons.add_box_outlined,
                              color: s.isFollowed ? Colors.red : null,
                            ),
                            onPressed: () => _toggleFollow(s),
                          ),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SeriesInfoScreen(series: s),
                              ),
                            );
                            
                            if (mounted) {
                              setState(() {});
                            }
                          },
                        );
                      }

                      final m = _movieResults[idx];
                      final year = m.releaseDate?.year.toString() ?? 'TBD';
                      final subtitleParts = <String>[
                        year,
                        if (m.genres.isNotEmpty) m.genres.take(2).join(', '),
                        if (m.rating != null)
                          '★ ${m.rating}'
                        else if (m.watched)
                          'Watched',
                      ];

                      return ListTile(
                        leading: SizedBox(
                          width: 50,
                          child: m.posterUrl.isNotEmpty
                              ? UniversalImage(
                                  imageUrl: m.posterUrl,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 150,
                                  errorWidget: (_, _, _) =>
                                      const Icon(Icons.broken_image),
                                )
                              : const Icon(Icons.movie_outlined),
                        ),
                        title: Text(m.title),
                        subtitle: Text(
                          subtitleParts.join(' • '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            m.inCollection
                                ? Icons.check_box_rounded
                                : Icons.add_box_outlined,
                            color: m.inCollection ? Colors.red : null,
                          ),
                          onPressed: () => _toggleMovieCollection(m),
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MovieInfoScreen(movie: m),
                            ),
                          );

                          if (mounted) {
                            setState(() {});
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
