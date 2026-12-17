import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../models.dart';
import '../services/api_client.dart';
import '../services/settings_service.dart';
import '../widgets/universal_image.dart';
import 'movie_info_screen.dart';

class MovieFilterRequest {
  final String genre;
  final String watchFilter;

  MovieFilterRequest({
    required this.genre,
    this.watchFilter = 'watched',
  });
}

class MovieCollectionScreen extends StatefulWidget {
  final bool isActive;
  final VoidCallback? onAddMovieTap;
  final ValueNotifier<MovieFilterRequest?>? filterNotifier;

  const MovieCollectionScreen({
    super.key,
    this.isActive = true,
    this.onAddMovieTap,
    this.filterNotifier,
  });

  @override
  State<MovieCollectionScreen> createState() => _MovieCollectionScreenState();
}

class _MovieCollectionScreenState extends State<MovieCollectionScreen> {
  static const int _pageSize = 30;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Movie> _movies = [];
  Timer? _debounce;

  String _watchFilter = 'all';
  String _sort = 'title';
  String _order = 'asc';
  String _query = '';
  String? _selectedGenre;
  late bool _isGridView;

  int _page = 1;
  int _total = 0;
  int _requestSeq = 0;
  bool _hasMore = true;
  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  bool _hasError = false;

  int _lastSeenMutationVersion = 0;
  bool _needsRefreshOnActivate = false;
  MovieFilterRequest? _lastHandledFilter;

  @override
  void initState() {
    super.initState();
    _isGridView = SettingsService.instance.moviesIsGridView;
    final initialFilter = widget.filterNotifier?.value;
    if (initialFilter != null) {
      _lastHandledFilter = initialFilter;
      _watchFilter = initialFilter.watchFilter;
      _selectedGenre = initialFilter.genre;
    }
    widget.filterNotifier?.addListener(_onExternalFilterRequest);
    _lastSeenMutationVersion = ApiClient.instance.movieCollectionVersion.value;
    ApiClient.instance.movieCollectionVersion.addListener(
      _onExternalMovieMutation,
    );
    _scrollController.addListener(_onScroll);
    _resetAndLoad();
  }

  @override
  void didUpdateWidget(covariant MovieCollectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filterNotifier != widget.filterNotifier) {
      oldWidget.filterNotifier?.removeListener(_onExternalFilterRequest);
      widget.filterNotifier?.addListener(_onExternalFilterRequest);
    }
    if (!oldWidget.isActive && widget.isActive && _needsRefreshOnActivate) {
      _needsRefreshOnActivate = false;
      _resetAndLoad(keepExistingWhileLoading: true);
    }
  }

  @override
  void dispose() {
    widget.filterNotifier?.removeListener(_onExternalFilterRequest);
    _debounce?.cancel();
    ApiClient.instance.movieCollectionVersion.removeListener(
      _onExternalMovieMutation,
    );
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onExternalFilterRequest() {
    final req = widget.filterNotifier?.value;
    if (req == null || identical(req, _lastHandledFilter)) return;
    _lastHandledFilter = req;
    _debounce?.cancel();
    _searchController.clear();
    _query = '';
    _watchFilter = req.watchFilter;
    _selectedGenre = req.genre;
    _needsRefreshOnActivate = false;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _resetAndLoad();
  }

  void _onExternalMovieMutation() {
    final current = ApiClient.instance.movieCollectionVersion.value;
    if (current == _lastSeenMutationVersion) return;
    _lastSeenMutationVersion = current;

    if (!widget.isActive) {
      _needsRefreshOnActivate = true;
    }
  }

  void _onScroll() {
    if (!_isInitialLoading &&
        !_isLoadingMore &&
        _hasMore &&
        _scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 350) {
      _loadNextPage();
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final trimmed = value.trim();
      if (trimmed == _query) return;
      _query = trimmed;
      _resetAndLoad();
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    if (_query.isEmpty) {
      setState(() {});
      return;
    }
    _query = '';
    _resetAndLoad();
  }

  void _selectWatchFilter(String nextFilter) {
    if (_watchFilter == nextFilter) return;
    _watchFilter = nextFilter;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _resetAndLoad();
  }

  void _selectSort(String nextSort) {
    if (_sort == nextSort) {
      _order = _order == 'desc' ? 'asc' : 'desc';
    } else {
      _sort = nextSort;
      _order = nextSort == 'title' ? 'asc' : 'desc';
    }
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _resetAndLoad();
  }

  void _applyGenreFilter(String? genre) {
    if (_selectedGenre == genre) return;
    _selectedGenre = genre;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _resetAndLoad();
  }

  void _toggleViewMode() {
    final next = !_isGridView;
    setState(() => _isGridView = next);
    SettingsService.instance.updateMoviesGridView(next);
  }

  Future<void> _resetAndLoad({bool keepExistingWhileLoading = false}) async {
    final token = ++_requestSeq;
    setState(() {
      _page = 1;
      _hasMore = true;
      _hasError = false;
      _isLoadingMore = false;
      if (!keepExistingWhileLoading) {
        _movies.clear();
        _isInitialLoading = true;
      }
    });

    final response = await ApiClient.instance.fetchMovieCollection(
      page: 1,
      pageSize: _pageSize,
      sort: _sort,
      order: _order,
      filter: _watchFilter,
      query: _query,
      genre: _selectedGenre,
    );

    if (!mounted || token != _requestSeq) return;

    setState(() {
      _isInitialLoading = false;
      if (response == null) {
        _hasError = _movies.isEmpty;
        _hasMore = false;
        return;
      }
      _movies
        ..clear()
        ..addAll(response.items);
      _total = response.total;
      _hasMore = response.hasMore;
      _page = 2;
    });
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore) return;
    final token = _requestSeq;

    setState(() => _isLoadingMore = true);

    final response = await ApiClient.instance.fetchMovieCollection(
      page: _page,
      pageSize: _pageSize,
      sort: _sort,
      order: _order,
      filter: _watchFilter,
      query: _query,
      genre: _selectedGenre,
    );

    if (!mounted || token != _requestSeq) return;

    setState(() {
      _isLoadingMore = false;
      if (response == null) {
        _hasMore = false;
        return;
      }
      _movies.addAll(response.items);
      _total = response.total;
      _hasMore = response.hasMore;
      _page += 1;
    });
  }

  Future<void> _openMovieDetails(int index) async {
    if (index < 0 || index >= _movies.length) return;
    final movie = _movies[index];
    final prevRating = movie.rating;
    final prevLastWatched = movie.lastWatchedAt;
    String? requestedGenre;

    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MovieInfoScreen(
          movie: movie,
          onGenreSelected: (genre) {
            requestedGenre = genre;
          },
        ),
      ),
    );

    if (!mounted) return;
    _lastSeenMutationVersion = ApiClient.instance.movieCollectionVersion.value;
    _needsRefreshOnActivate = false;

    if (requestedGenre != null) {
      _applyGenreFilter(requestedGenre);
      return;
    }

    final noLongerMatchesFilter =
        !movie.inCollection ||
        (_watchFilter == 'unwatched' && movie.watched) ||
        (_watchFilter == 'watched' && !movie.watched);

    if (noLongerMatchesFilter) {
      setState(() {
        _movies.removeAt(index);
        if (_total > 0) _total -= 1;
      });
      return;
    }

    final sortOrderAffected =
        (_sort == 'rating' && movie.rating != prevRating) ||
        (_sort == 'watchedAt' && movie.lastWatchedAt != prevLastWatched);

    if (sortOrderAffected) {
      _resetAndLoad(keepExistingWhileLoading: true);
    } else {
      setState(() {});
    }
  }

  String _formatShortDate(DateTime? date) {
    if (date == null) return '';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = DateConstants.monthsShort[local.month];
    return '$day $month ${local.year}';
  }

  String? _formatRuntime(int? minutes) {
    if (minutes == null || minutes <= 0) return null;
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  Widget _buildFilterMenuRow({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required bool isSelected,
  }) {
    final color = isSelected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        if (isSelected)
          Icon(
            Icons.check_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
      ],
    );
  }

  Widget _buildWatchFilterChip(ThemeData theme) {
    final bool selected = _watchFilter != 'all';
    final String label = switch (_watchFilter) {
      'unwatched' => 'Unwatched',
      'watched' => 'Watched',
      _ => 'All',
    };
    final IconData icon = switch (_watchFilter) {
      'unwatched' => Icons.visibility_off_outlined,
      'watched' => Icons.check_circle_outline_rounded,
      _ => Icons.filter_list_rounded,
    };

    return Builder(
      builder: (chipContext) {
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            selected: selected,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              icon,
              size: 16,
              color: selected
                  ? theme.colorScheme.onSecondaryContainer
                  : theme.colorScheme.onSurfaceVariant,
            ),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label),
                const SizedBox(width: 2),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 18,
                  color: selected
                      ? theme.colorScheme.onSecondaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            onSelected: (_) async {
              final box = chipContext.findRenderObject() as RenderBox?;
              final overlay = Navigator.of(chipContext)
                  .overlay
                  ?.context
                  .findRenderObject() as RenderBox?;
              if (box == null || overlay == null) return;

              final position = RelativeRect.fromRect(
                Rect.fromPoints(
                  box.localToGlobal(
                    Offset(0, box.size.height + 4),
                    ancestor: overlay,
                  ),
                  box.localToGlobal(
                    box.size.bottomRight(const Offset(0, 4)),
                    ancestor: overlay,
                  ),
                ),
                Offset.zero & overlay.size,
              );

              final picked = await showMenu<String>(
                context: chipContext,
                position: position,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                items: [
                  PopupMenuItem<String>(
                    value: 'all',
                    child: _buildFilterMenuRow(
                      theme: theme,
                      icon: Icons.filter_list_rounded,
                      label: 'All',
                      isSelected: _watchFilter == 'all',
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'unwatched',
                    child: _buildFilterMenuRow(
                      theme: theme,
                      icon: Icons.visibility_off_outlined,
                      label: 'Unwatched',
                      isSelected: _watchFilter == 'unwatched',
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'watched',
                    child: _buildFilterMenuRow(
                      theme: theme,
                      icon: Icons.check_circle_outline_rounded,
                      label: 'Watched',
                      isSelected: _watchFilter == 'watched',
                    ),
                  ),
                ],
              );

              if (!mounted || picked == null) return;
              _selectWatchFilter(picked);
            },
          ),
        );
      },
    );
  }

  Widget _buildSortChip({
    required ThemeData theme,
    required String keyValue,
    required String label,
    required IconData icon,
  }) {
    final bool selected = _sort == keyValue;
    final IconData arrowIcon = _order == 'asc'
        ? Icons.arrow_upward_rounded
        : Icons.arrow_downward_rounded;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: selected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        avatar: Icon(
          icon,
          size: 16,
          color: selected
              ? theme.colorScheme.onSecondaryContainer
              : theme.colorScheme.onSurfaceVariant,
        ),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            if (selected) ...[
              const SizedBox(width: 4),
              Icon(
                arrowIcon,
                size: 14,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ],
          ],
        ),
        onSelected: (_) => _selectSort(keyValue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasActiveFilters =
        _watchFilter != 'all' ||
        _query.isNotEmpty ||
        (_selectedGenre != null && _selectedGenre!.isNotEmpty);

    final searchHint = _watchFilter == 'unwatched'
        ? 'Search unwatched movies...'
        : _watchFilter == 'watched'
            ? 'Search watched movies...'
            : 'Search movie collection...';

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Movies'),
            if (!_isInitialLoading && (_total > 0 || hasActiveFilters)) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.7,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$_total',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: _isGridView ? 'List view' : 'Poster grid',
            icon: Icon(
              _isGridView
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
            ),
            onPressed: _toggleViewMode,
          ),
          if (widget.onAddMovieTap != null)
            IconButton(
              tooltip: 'Search movies to add',
              icon: const Icon(Icons.add_rounded),
              onPressed: widget.onAddMovieTap,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: searchHint,
                isDense: true,
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _clearSearch,
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _buildWatchFilterChip(theme),
                if (_selectedGenre != null && _selectedGenre!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      selected: true,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      label: Text(_selectedGenre!),
                      onDeleted: () => _applyGenreFilter(null),
                      onPressed: () => _applyGenreFilter(null),
                    ),
                  ),
                _buildSortChip(
                  theme: theme,
                  keyValue: 'title',
                  label: _sort == 'title' && _order == 'desc' ? 'Z–A' : 'A–Z',
                  icon: Icons.sort_by_alpha_rounded,
                ),
                _buildSortChip(
                  theme: theme,
                  keyValue: 'watchedAt',
                  label: _watchFilter == 'unwatched'
                      ? 'Date Added'
                      : 'Watch Date',
                  icon: Icons.event_available_rounded,
                ),
                _buildSortChip(
                  theme: theme,
                  keyValue: 'rating',
                  label: 'Rating',
                  icon: Icons.star_rounded,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _buildBody(theme, hasActiveFilters),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme, bool hasActiveFilters) {
    if (_isInitialLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_hasError && _movies.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            const Text("Couldn't load your movie collection"),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _resetAndLoad,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_movies.isEmpty) {
      final emptyMessage = _query.isNotEmpty || _selectedGenre != null
          ? 'No movies match your filter'
          : _watchFilter == 'unwatched'
              ? 'No unwatched movies in your collection'
              : _watchFilter == 'watched'
                  ? 'No watched movies yet'
                  : 'Your movie collection is empty';

      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasActiveFilters
                    ? Icons.search_off_rounded
                    : Icons.local_movies_outlined,
                size: 52,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              if (hasActiveFilters)
                OutlinedButton.icon(
                  onPressed: () {
                    _searchController.clear();
                    _query = '';
                    _selectedGenre = null;
                    _watchFilter = 'all';
                    _resetAndLoad();
                  },
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                  label: const Text('Reset Filters'),
                )
              else if (widget.onAddMovieTap != null)
                FilledButton.icon(
                  onPressed: widget.onAddMovieTap,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Find Movies'),
                ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _resetAndLoad(keepExistingWhileLoading: true),
      child: Scrollbar(
        controller: _scrollController,
        interactive: true,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: const ScrollCacheExtent.pixels(600),
          slivers: [
            if (_isGridView)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 145,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.56,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildGridCard(theme, index),
                    childCount: _movies.length,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildListCard(theme, index),
                    childCount: _movies.length,
                  ),
                ),
              ),
            if (_isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridCard(ThemeData theme, int index) {
    final movie = _movies[index];
    final yearText = movie.releaseDate?.year.toString() ?? 'TBD';
    final String subtitleText;
    if (!movie.watched) {
      subtitleText = _watchFilter == 'unwatched'
          ? yearText
          : '$yearText • Unwatched';
    } else if (_sort == 'watchedAt' && movie.lastWatchedAt != null) {
      subtitleText = _formatShortDate(movie.lastWatchedAt);
    } else {
      subtitleText = yearText;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openMovieDetails(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  movie.posterUrl.isNotEmpty
                      ? UniversalImage(
                          imageUrl: movie.posterUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 260,
                          errorWidget: (_, _, _) => ColoredBox(
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.movie_outlined),
                          ),
                        )
                      : ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.movie_outlined),
                        ),
                  if (movie.rating != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: Colors.amber,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${movie.rating}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (movie.watched && _watchFilter == 'all')
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: Colors.greenAccent,
                        ),
                      ),
                    ),
                  if (movie.rewatchCount > 1)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'x${movie.rewatchCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            movie.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            subtitleText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: !movie.watched && _watchFilter == 'all'
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(ThemeData theme, int index) {
    final movie = _movies[index];
    final runtime = _formatRuntime(movie.runtime);
    final metaParts = <String>[
      if (movie.releaseDate != null) '${movie.releaseDate!.year}',
      ?runtime,
      if (movie.rewatchCount > 1) 'x${movie.rewatchCount}',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        color: theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: InkWell(
          onTap: () => _openMovieDetails(index),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 54,
                    height: 80,
                    child: movie.posterUrl.isNotEmpty
                        ? UniversalImage(
                            imageUrl: movie.posterUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 162,
                            errorWidget: (_, _, _) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.movie_outlined),
                            ),
                          )
                        : ColoredBox(
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.movie_outlined),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        movie.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (metaParts.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          metaParts.join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (movie.genres.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: movie.genres.take(3).map((g) {
                            return GestureDetector(
                              onTap: () => _applyGenreFilter(g),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  g,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 5),
                      if (movie.watched && movie.lastWatchedAt != null)
                        Text(
                          'Watched ${_formatShortDate(movie.lastWatchedAt)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      else if (!movie.watched)
                        Text(
                          'Unwatched',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                if (movie.rating != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${movie.rating}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}