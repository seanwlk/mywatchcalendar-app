class Series {
  final String id;
  final ExternalIds? externalIds;
  final String title;
  final String posterUrl;
  final String description;
  final DateTime? releaseDate;
  final String? status;
  final List<Season> seasons;
  bool isFollowed;
  bool isDropped;

  Series({
    required this.id,
    this.externalIds,
    required this.title,
    required this.posterUrl,
    required this.description,
    required this.releaseDate,
    required this.seasons,
    this.status,
    this.isFollowed = false,
    this.isDropped = false,
  });

  factory Series.fromJson(Map<String, dynamic> json) {
    return Series(
      id: json['id']?.toString() ?? 'unknown',
      externalIds: json['externalIds'] != null 
          ? ExternalIds.fromJson(json['externalIds']) 
          : null,
      title: json['title']?.toString() ?? 'TBD',
      posterUrl: json['posterUrl']?.toString() ?? '',
      description: json['overview']?.toString() ?? 'No data',
      status: json['status']?.toString(),
      releaseDate: DateTime.tryParse(json['releaseDate']?.toString() ?? ''),
      seasons: (json['seasons'] as List?)
              ?.map((s) => Season.fromJson(s as Map<String, dynamic>))
              .toList() ??
          [],
      isFollowed: json['isFollowed'] ?? false,
      isDropped: json['isDropped'] ?? false,
    );
  }
}

class Season {
  final int number;
  final List<Episode> episodes;

  Season({required this.number, required this.episodes});

  factory Season.fromJson(Map<String, dynamic> json) {
    return Season(
      number: json['number'] ?? 0,
      episodes: (json['episodes'] as List?)
              ?.map((e) => Episode.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class ExternalIds {
  final String? tmdb;
  final String? imdb;
  final String? tvdb;

  ExternalIds({
    this.imdb = '',
    this.tmdb = '',
    this.tvdb = ''
  });

  factory ExternalIds.fromJson(Map<String, dynamic> json) {
    return ExternalIds(
      tmdb: json['tmdb']?.toString() ?? '',
      imdb: json['imdb']?.toString() ?? '',
      tvdb: json['tvdb']?.toString() ?? '',
    );
  }
}

class EpisodeHistoryRecord {
  final String id;
  final DateTime watchedAt;

  EpisodeHistoryRecord({required this.id, required this.watchedAt});

  factory EpisodeHistoryRecord.fromJson(Map<String, dynamic> json) {
    return EpisodeHistoryRecord(
      id: json['id']?.toString() ?? '',
      watchedAt: DateTime.parse(json['watchedAt']).toLocal(),
    );
  }
}

class Episode {
  final String id;
  final int season;
  final int number;
  final String title;
  final String imageUrl;
  final DateTime? airDate;
  bool watched;
  final int episodesLeft;
  final String description;
  int rewatchCount;
  final List<EpisodeHistoryRecord> history;

  Episode({
    required this.id,
    required this.season,
    required this.number,
    required this.title,
    required this.imageUrl,
    required this.airDate,
    this.watched = false,
    this.episodesLeft = 0,
    this.description = '',
    this.rewatchCount = 0,
    this.history = const [],
  });

  factory Episode.fromJson(Map<String, dynamic> json) {
    return Episode(
      id: json['id']?.toString() ?? 'unknown',
      season: json['seasonNumber'] is int
          ? json['seasonNumber']
          : int.tryParse(json['seasonNumber']?.toString() ?? '1') ?? 1,
      number: json['episodeNumber'] is int
          ? json['episodeNumber']
          : int.tryParse(json['episodeNumber']?.toString() ?? '1') ?? 1,
      title: json['title']?.toString() ?? 'TBD',
      imageUrl: json['posterUrl']?.toString() ?? '',
      airDate: DateTime.tryParse(json['airDate']?.toString() ?? ''),
      watched: json['watched'] == true,
      episodesLeft: json['episodesLeft'] is int
          ? json['episodesLeft']
          : int.tryParse(json['episodesLeft']?.toString() ?? '0') ?? 0,
      description: json['overview']?.toString() ?? 'No data',
      rewatchCount: json['rewatchCount'] ?? 0,
      history: (json['history'] as List?)
              ?.map((e) => EpisodeHistoryRecord.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class MovieGenreStat {
  final String genre;
  final int count;
  final double percentage;

  const MovieGenreStat({
    required this.genre,
    required this.count,
    required this.percentage,
  });

  factory MovieGenreStat.fromJson(Map<String, dynamic> json) {
    return MovieGenreStat(
      genre: json['genre']?.toString() ?? 'Unknown',
      count: (json['count'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class MovieStats {
  final int totalInCollection;
  final int totalMovies;
  final int totalWatches;
  final int rewatches;
  final int totalTimeMinutes;
  final int ratedMovies;
  final double? averageRating;
  final List<MovieGenreStat> genres;

  const MovieStats({
    this.totalInCollection = 0,
    this.totalMovies = 0,
    this.totalWatches = 0,
    this.rewatches = 0,
    this.totalTimeMinutes = 0,
    this.ratedMovies = 0,
    this.averageRating,
    this.genres = const [],
  });

  factory MovieStats.fromJson(Map<String, dynamic> json) {
    return MovieStats(
      totalInCollection: (json['totalInCollection'] as num?)?.toInt() ?? 0,
      totalMovies: (json['totalMovies'] as num?)?.toInt() ?? 0,
      totalWatches: (json['totalWatches'] as num?)?.toInt() ?? 0,
      rewatches: (json['rewatches'] as num?)?.toInt() ?? 0,
      totalTimeMinutes:
          (json['totalTimeMinutes'] as num?)?.toInt() ??
          (json['totalMinutes'] as num?)?.toInt() ??
          0,
      ratedMovies: (json['ratedMovies'] as num?)?.toInt() ?? 0,
      averageRating: (json['averageRating'] as num?)?.toDouble(),
      genres: (json['genres'] as List?)
              ?.map(
                (g) => MovieGenreStat.fromJson(g as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }
}

class UserStats {
  final int totalSeries;
  final int totalEpisodesWatched;
  final int totalTimeMinutes;
  final MovieStats movies;

  UserStats({
    required this.totalSeries,
    required this.totalEpisodesWatched,
    required this.totalTimeMinutes,
    this.movies = const MovieStats(),
  });

  factory UserStats.fromJson(Map<String, dynamic> json) {
    final seriesJson = json['series'] is Map<String, dynamic>
        ? json['series'] as Map<String, dynamic>
        : json;
    final moviesJson = json['movies'] is Map<String, dynamic>
        ? json['movies'] as Map<String, dynamic>
        : null;
    return UserStats(
      totalSeries: seriesJson['totalSeries'] ?? json['totalSeries'] ?? 0,
      totalEpisodesWatched:
          seriesJson['totalEpisodesWatched'] ??
          json['totalEpisodesWatched'] ??
          0,
      totalTimeMinutes:
          seriesJson['totalTimeMinutes'] ?? json['totalTimeMinutes'] ?? 0,
      movies: moviesJson != null
          ? MovieStats.fromJson(moviesJson)
          : const MovieStats(),
    );
  }
}

class AdminUser {
  final String id;
  final String username;
  final String name;
  final bool isAdmin;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  AdminUser({
    required this.id,
    required this.username,
    required this.name,
    required this.isAdmin,
    this.createdAt,
    this.updatedAt,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isAdmin: json['isAdmin'] == true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'])
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'])
          : null,
    );
  }
}

class FollowedSeriesProgress {
  final int total;
  final int watched;

  FollowedSeriesProgress({required this.total, required this.watched});
}

class FollowedSeriesItem {
  final String id;
  final String title;
  final String posterUrl;
  final bool isDropped;
  final FollowedSeriesProgress progress;

  FollowedSeriesItem({
    required this.id,
    required this.title,
    required this.posterUrl,
    required this.isDropped,
    required this.progress,
  });

  factory FollowedSeriesItem.fromJson(Map<String, dynamic> json) {
    return FollowedSeriesItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      posterUrl: json['posterUrl']?.toString() ?? '',
      isDropped: json['isDropped'],
      progress: FollowedSeriesProgress(
        total: json['progress']?['total'] ?? 0,
        watched: json['progress']?['watched'] ?? 0,
      ),
    );
  }
}

class WatchHistoryRecord {
  final DateTime date;
  final int runtime;

  WatchHistoryRecord({
    required this.date,
    required this.runtime,
  });

  factory WatchHistoryRecord.fromJson(Map<String, dynamic> json) {
    return WatchHistoryRecord(
      date: DateTime.parse(json['date']).toLocal(),
      runtime: json['runtime'] ?? 0,
    );
  }
}

class WatchHistoryResponse {
  final bool hasMore;
  final List<WatchHistoryRecord> records;

  WatchHistoryResponse({
    required this.hasMore,
    required this.records,
  });

  factory WatchHistoryResponse.fromJson(Map<String, dynamic> json) {
    return WatchHistoryResponse(
      hasMore: json['hasMore'] ?? false,
      records: (json['records'] as List?)
              ?.map((e) => WatchHistoryRecord.fromJson(e))
              .toList() ??
          [],
    );
  }
}

class CastMember {
  final int personId;
  final String name;
  final String character;
  final String? profileUrl;
  final int order;
  final int? episodeCount;
  final bool isGuestStar;

  const CastMember({
    required this.personId,
    required this.name,
    required this.character,
    this.profileUrl,
    required this.order,
    this.episodeCount,
    this.isGuestStar = false,
  });

  factory CastMember.fromJson(Map<String, dynamic> json) {
    return CastMember(
      personId: (json['personId'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Unknown',
      character: json['character']?.toString() ?? '',
      profileUrl: json['profileUrl']?.toString(),
      order: (json['order'] as num?)?.toInt() ?? 0,
      episodeCount: (json['episodeCount'] as num?)?.toInt(),
      isGuestStar: json['isGuestStar'] == true,
    );
  }
}

class MovieMutationResult {
  final String movieId;
  final bool inCollection;
  final bool watched;
  final int rewatchCount;
  final int? rating;
  final DateTime? lastWatchedAt;

  const MovieMutationResult({
    required this.movieId,
    required this.inCollection,
    required this.watched,
    required this.rewatchCount,
    required this.rating,
    required this.lastWatchedAt,
  });

  factory MovieMutationResult.fromJson(Map<String, dynamic> json) {
    final rawLastWatched = json['lastWatchedAt']?.toString();
    final isWatched = json['watched'] == true;
    return MovieMutationResult(
      movieId: json['movieId']?.toString() ?? '',
      inCollection: json['inCollection'] == true || isWatched,
      watched: isWatched,
      rewatchCount: (json['rewatchCount'] as num?)?.toInt() ?? 0,
      rating: (json['rating'] as num?)?.toInt(),
      lastWatchedAt: rawLastWatched != null
          ? DateTime.tryParse(rawLastWatched)?.toLocal()
          : null,
    );
  }
}

class Movie {
  String id;
  final int? tmdbId;
  final ExternalIds? externalIds;
  final String title;
  final String posterUrl;
  final String backdropUrl;
  final String description;
  final DateTime? releaseDate;
  final int? runtime;
  final String? status;
  final List<String> genres;
  bool inCollection;
  bool watched;
  int rewatchCount;
  int? rating;
  DateTime? lastWatchedAt;
  List<EpisodeHistoryRecord> history;

  Movie({
    required this.id,
    this.tmdbId,
    this.externalIds,
    required this.title,
    required this.posterUrl,
    this.backdropUrl = '',
    required this.description,
    this.releaseDate,
    this.runtime,
    this.status,
    this.genres = const [],
    this.inCollection = false,
    this.watched = false,
    this.rewatchCount = 0,
    this.rating,
    this.lastWatchedAt,
    this.history = const [],
  });

  void applyMutation(MovieMutationResult result) {
    if (result.movieId.isNotEmpty) {
      id = result.movieId;
    }
    inCollection = result.inCollection;
    watched = result.watched;
    rewatchCount = result.rewatchCount;
    rating = result.rating;
    lastWatchedAt = result.lastWatchedAt;
    if (!result.watched) {
      history = [];
    }
  }

  void copyFrom(Movie other) {
    id = other.id;
    inCollection = other.inCollection;
    watched = other.watched;
    rewatchCount = other.rewatchCount;
    rating = other.rating;
    lastWatchedAt = other.lastWatchedAt;
    history = other.history;
  }

  factory Movie.fromJson(Map<String, dynamic> json) {
    final parsedTmdbId = (json['tmdbId'] as num?)?.toInt();
    final ExternalIds? parsedExternalIds = json['externalIds'] != null
        ? ExternalIds.fromJson(json['externalIds'] as Map<String, dynamic>)
        : (parsedTmdbId != null
              ? ExternalIds(tmdb: parsedTmdbId.toString())
              : null);
    final rawLastWatched = json['lastWatchedAt']?.toString();
    final parsedWatched = json['watched'] == true;

    return Movie(
      id: json['id']?.toString() ?? 'unknown',
      tmdbId: parsedTmdbId,
      externalIds: parsedExternalIds,
      title: json['title']?.toString() ?? 'Untitled',
      posterUrl: json['posterUrl']?.toString() ?? '',
      backdropUrl: json['backdropUrl']?.toString() ?? '',
      description: json['overview']?.toString() ?? '',
      releaseDate: DateTime.tryParse(json['releaseDate']?.toString() ?? ''),
      runtime: (json['runtime'] as num?)?.toInt(),
      status: json['status']?.toString(),
      genres: (json['genres'] as List?)
              ?.map((g) => g.toString())
              .where((g) => g.isNotEmpty)
              .toList() ??
          [],
      inCollection: json['inCollection'] == true || parsedWatched,
      watched: parsedWatched,
      rewatchCount: (json['rewatchCount'] as num?)?.toInt() ?? 0,
      rating: (json['rating'] as num?)?.toInt(),
      lastWatchedAt: rawLastWatched != null
          ? DateTime.tryParse(rawLastWatched)?.toLocal()
          : null,
      history: (json['history'] as List?)
              ?.map(
                (e) => EpisodeHistoryRecord.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }
}

class MovieCollectionPage {
  final List<Movie> items;
  final int page;
  final int pageSize;
  final int total;
  final bool hasMore;

  const MovieCollectionPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.hasMore,
  });

  factory MovieCollectionPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return MovieCollectionPage(
      items: rawItems is List
          ? rawItems
                .map((item) => Movie.fromJson(item as Map<String, dynamic>))
                .toList()
          : [],
      page: (json['page'] as num?)?.toInt() ?? 1,
      pageSize: (json['pageSize'] as num?)?.toInt() ?? 30,
      total: (json['total'] as num?)?.toInt() ?? 0,
      hasMore: json['hasMore'] == true,
    );
  }
}

class DateConstants {
  static const List<String> monthsShort = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  
  static const List<String> monthsFull = [
    '', 'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  static const List<String> weekdaysShort = [
    '', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
  ];
  
  static const List<String> weekdaysFull = [
    '', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];
}