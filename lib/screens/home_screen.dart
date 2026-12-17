import 'package:flutter/material.dart';
import 'towatch_screen.dart';
import 'calendar_screen.dart';
import 'movie_collection_screen.dart';
import 'search_screen.dart';
import 'profile_screen.dart';

export '../services/global_sync.dart';

class HomeScreen extends StatefulWidget {
  final String username;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.username,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  final Set<int> _visited = <int>{0};
  final ValueNotifier<SearchMediaType> _searchMode =
      ValueNotifier<SearchMediaType>(SearchMediaType.series);
  final ValueNotifier<MovieFilterRequest?> _movieFilter =
      ValueNotifier<MovieFilterRequest?>(null);

  @override
  void dispose() {
    _searchMode.dispose();
    _movieFilter.dispose();
    super.dispose();
  }

  void _openMovieSearch() {
    _searchMode.value = SearchMediaType.movies;
    setState(() {
      _visited.add(3);
      _index = 3;
    });
  }

  void _openMoviesByGenre(String genre) {
    _movieFilter.value = MovieFilterRequest(
      genre: genre,
      watchFilter: 'watched',
    );
    setState(() {
      _visited.add(2);
      _index = 2;
    });
  }

  Widget _page(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    switch (i) {
      case 0:
        return ToWatchScreen(isActive: _index == 0);
      case 1:
        return CalendarScreen(isActive: _index == 1);
      case 2:
        return MovieCollectionScreen(
          isActive: _index == 2,
          onAddMovieTap: _openMovieSearch,
          filterNotifier: _movieFilter,
        );
      case 3:
        return SearchScreen(modeNotifier: _searchMode);
      default:
        return ProfileScreen(
          username: widget.username,
          onLogout: widget.onLogout,
          onGenreTap: _openMoviesByGenre,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: List.generate(5, _page)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() {
          _visited.add(i);
          _index = i;
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.playlist_add),
            label: 'To-Watch',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today),
            label: 'Calendar',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_movies_outlined),
            selectedIcon: Icon(Icons.local_movies),
            label: 'Movies',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}
