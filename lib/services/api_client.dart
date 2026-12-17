import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import '../models.dart';

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static const Duration _timeout = Duration(seconds: 10);

  final http.Client _client = http.Client();
  final Map<String, List<CastMember>> _castCache = {};
  final Map<int, String> _personImdbCache = {};
  final ValueNotifier<int> movieCollectionVersion = ValueNotifier<int>(0);

  Future<UserStats?> fetchUserStats() async {
    try {
      await _ensureAuth();
      final uri = Uri.parse('${AuthService.instance.apiBaseUrl}/user/stats');
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        return UserStats.fromJson(body);
      }
    } catch (_) {}
    return null;
  }

  Future<List<MapEntry<Series, Episode>>?> fetchUnwatchedEpisodes({
    required int page,
    required int pageSize,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/unwatched?page=$page&pageSize=$pageSize',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body)['items'];
        if (body is List) {
          return body.map<MapEntry<Series, Episode>>((item) {
            final data = item as Map<String, dynamic>;
            return _parseEpisodeEntry(data);
          }).toList();
        }
        return [];
      }
    } catch (_) {}
    return null;
  }

  Future<List<MapEntry<Series, Episode>>?> fetchCalendarEpisodes({
    required int page,
    required int pageSize,
    String direction = 'future',
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/calendar?page=$page&pageSize=$pageSize&direction=$direction',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body)['items'];
        if (body is List) {
          return body.map<MapEntry<Series, Episode>>((item) {
            final data = item as Map<String, dynamic>;
            return _parseEpisodeEntry(data);
          }).toList();
        }
        return [];
      }
    } catch (_) {}
    return null;
  }

  Future<List<FollowedSeriesItem>?> fetchFollowedSeries({
    int page = 1,
    int pageSize = 50,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/followed?page=$page&pageSize=$pageSize',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final body = json.decode(response.body)['items'];
        if (body is List) {
          return body.map((item) => FollowedSeriesItem.fromJson(item)).toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<Series>?> searchSeries({
    required String query,
    required int page,
    required int pageSize,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/search?q=${Uri.encodeQueryComponent(query)}&page=$page&pageSize=$pageSize',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body)['items'];
        if (body is List) {
          return body.map<Series>((item) {
            return Series.fromJson(item as Map<String, dynamic>);
          }).toList();
        }
        return [];
      }
    } catch (_) {}
    return null;
  }

  Future<Series?> fetchSeriesbyId(String seriesId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/$seriesId',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          return Series.fromJson(body);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Series?> fetchEpisodebyId(String episodeId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/episodes/$episodeId',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          return Series.fromJson(body);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Episode?> getNextUnwatchedEpisode(String seriesId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/$seriesId/next-unwatched-episode',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final epData = Map<String, dynamic>.from(data['latestEpisode'] ?? {});
        epData['watched'] = data['watched'];
        epData['rewatchCount'] = data['rewatchCount'];
        if (epData['id'] == null) epData['id'] = data['id'];
        return Episode.fromJson(epData);
      }
    } catch (_) {}
    return null;
  }

  Future<Episode?> getEpisode(String episodeId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/episodes/$episodeId',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final epData = Map<String, dynamic>.from(data['episode'] ?? {});
        epData['watched'] = data['watched'];
        epData['rewatchCount'] = data['rewatchCount'];
        epData['history'] = data['history'];
        if (epData['id'] == null) epData['id'] = data['id'];
        return Episode.fromJson(epData);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> markEpisodeWatched(
    String episodeId, 
    bool watched, {
    String? progressId,
    DateTime? watchedAt,
  }) async {
    try {
      await _ensureAuth();
      
      if (watched) {
        final uri = Uri.parse('${AuthService.instance.apiBaseUrl}/episodes/$episodeId/mark-watched');
        final body = watchedAt != null ? jsonEncode({'watchedAt': watchedAt.toUtc().toIso8601String()}) : null;
        final response = await _client.post(uri, headers: _authHeaders(), body: body).timeout(_timeout);
        return response.statusCode >= 200 && response.statusCode < 300;
      } else {
        String url = '${AuthService.instance.apiBaseUrl}/episodes/$episodeId/mark-watched';
        if (progressId != null) url += '?progressId=$progressId';
        final uri = Uri.parse(url);
        final response = await _client.delete(uri, headers: _authHeaders()).timeout(_timeout);
        return response.statusCode >= 200 && response.statusCode < 300;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> followSeries(String seriesId, bool followed) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/$seriesId/follow',
      );
      final response = followed
          ? await _client.post(uri, headers: _authHeaders()).timeout(_timeout)
          : await _client
                .delete(uri, headers: _authHeaders())
                .timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> changeSeriesStatus(String seriesId, bool dropped) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/series/$seriesId/status',
      );
      final response = await _client
          .patch(
            uri,
            headers: _authHeaders(),
            body: jsonEncode({'status': dropped ? 'DROPPED' : 'WATCHING'}),
          )
          .timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _ensureAuth() async {
    final auth = AuthService.instance;
    if (!await auth.ensureAccessToken()) {
      throw StateError('Authentication required. Token refresh failed.');
    }
  }

  MapEntry<Series, Episode> _parseEpisodeEntry(Map<String, dynamic> data) {
    final series = Series(
      id: data['seriesId']?.toString() ?? 'unknown',
      title: data['seriesTitle']?.toString() ?? 'Unknown Series',
      posterUrl: data['posterUrl']?.toString() ?? '',
      description: data['overview']?.toString() ?? '',
      status: data['status']?.toString(),
      releaseDate: DateTime.tryParse(data['releaseDate']?.toString() ?? ''),
      seasons: [],
      isDropped: false,
      isFollowed: true,
    );
    
    final epData = Map<String, dynamic>.from(data['latestEpisode'] ?? {});
    epData['watched'] = data['watched'];
    epData['rewatchCount'] = data['rewatchCount'];
    if (epData['id'] == null) epData['id'] = data['id'];
    final episode = Episode.fromJson(epData);
    return MapEntry(series, episode);
  }

  Map<String, String> _authHeaders() {
    final auth = AuthService.instance;
    return {
      'Content-Type': 'application/json',
      'Authorization': auth.bearerToken,
    };
  }

  Future<List<AdminUser>?> fetchAllUsers() async {
    try {
      await _ensureAuth();
      final uri = Uri.parse('${AuthService.instance.apiBaseUrl}/admin/users');
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is List) {
          return body.map((item) => AdminUser.fromJson(item)).toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> createAdminUser(
    String username,
    String password,
    String name,
    bool isAdmin,
  ) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse('${AuthService.instance.apiBaseUrl}/admin/users');
      final response = await _client
          .post(
            uri,
            headers: _authHeaders(),
            body: jsonEncode({
              'username': username,
              'password': password,
              'name': name,
              'isAdmin': isAdmin,
            }),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> updateAdminUser(
    String id, {
    String? username,
    String? name,
    bool? isAdmin,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/users/$id',
      );
      final Map<String, dynamic> payload = {};
      if (username != null) payload['username'] = username;
      if (name != null) payload['name'] = name;
      if (isAdmin != null) payload['isAdmin'] = isAdmin;

      final response = await _client
          .put(uri, headers: _authHeaders(), body: jsonEncode(payload))
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> deleteAdminUser(String id) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/users/$id',
      );
      final response = await _client
          .delete(uri, headers: _authHeaders())
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> resetUserPassword(String id, String newPassword) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/users/$id/reset-password',
      );
      final response = await _client
          .post(
            uri,
            headers: _authHeaders(),
            body: jsonEncode({'newPassword': newPassword}),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> selfChangePassword(String newPassword) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/auth/change-password',
      );
      final response = await _client
          .post(
            uri,
            headers: _authHeaders(),
            body: jsonEncode({'newPassword': newPassword}),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> syncAllSeries() async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/sync/all',
      );
      final response = await _client
          .post(uri, headers: _authHeaders())
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> syncUpcomingSeries() async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/sync/upcoming',
      );
      final response = await _client
          .post(uri, headers: _authHeaders())
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }

  Future<bool> syncSingleSeries(int tmdbId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/admin/sync/$tmdbId',
      );
      final response = await _client
          .post(uri, headers: _authHeaders())
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {}
    return false;
  }
  
  Future<WatchHistoryResponse?> fetchWatchHistory({
    required DateTime start, 
    required DateTime end,
    String type = 'series',
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/user/history?start=${start.toUtc().toIso8601String()}&end=${end.toUtc().toIso8601String()}&type=$type',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        return WatchHistoryResponse.fromJson(json.decode(response.body));
      }
    } catch (_) {}
    return null;
  }

  Future<List<CastMember>?> fetchSeriesCast(
    String seriesId, {
    bool forceRefresh = false,
  }) {
    return _fetchCast(
      cacheKey: 'series:$seriesId',
      path: '/series/$seriesId/cast',
      forceRefresh: forceRefresh,
    );
  }

  Future<List<CastMember>?> fetchEpisodeCast(
    String episodeId, {
    bool forceRefresh = false,
  }) {
    return _fetchCast(
      cacheKey: 'episode:$episodeId',
      path: '/episodes/$episodeId/cast',
      forceRefresh: forceRefresh,
    );
  }

  Future<List<CastMember>?> fetchMovieCast(
    String movieId, {
    bool forceRefresh = false,
  }) {
    return _fetchCast(
      cacheKey: 'movie:$movieId',
      path: '/movies/$movieId/cast',
      forceRefresh: forceRefresh,
    );
  }

  Future<List<CastMember>?> _fetchCast({
    required String cacheKey,
    required String path,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _castCache.containsKey(cacheKey)) {
      return _castCache[cacheKey];
    }
    try {
      await _ensureAuth();
      final uri = Uri.parse('${AuthService.instance.apiBaseUrl}$path');
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final items = json.decode(response.body)['items'];
        if (items is List) {
          final parsed = items
              .map((item) => CastMember.fromJson(item as Map<String, dynamic>))
              .toList();
          if (parsed.isNotEmpty) {
            if (_castCache.length >= 60) {
              _castCache.remove(_castCache.keys.first);
            }
            _castCache[cacheKey] = parsed;
          }
          return parsed;
        }
        return [];
      }
    } catch (_) {}
    return null;
  }

  Future<String?> fetchPersonImdbId(int personId) async {
    if (personId <= 0) return null;
    if (_personImdbCache.containsKey(personId)) {
      return _personImdbCache[personId];
    }
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/people/$personId/external-ids',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final imdbId = json.decode(response.body)['imdbId']?.toString();
        if (imdbId != null && imdbId.isNotEmpty) {
          if (_personImdbCache.length >= 200) {
            _personImdbCache.remove(_personImdbCache.keys.first);
          }
          _personImdbCache[personId] = imdbId;
          return imdbId;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<MovieCollectionPage?> fetchMovieCollection({
    int page = 1,
    int pageSize = 30,
    String sort = 'watchedAt',
    String? order,
    String filter = 'all',
    String? query,
    String? genre,
  }) async {
    try {
      await _ensureAuth();
      final params = <String, String>{
        'page': '$page',
        'pageSize': '$pageSize',
        'sort': sort,
        'filter': filter,
      };
      if (order != null && order.isNotEmpty) params['order'] = order;
      if (query != null && query.trim().isNotEmpty) {
        params['q'] = query.trim();
      }
      if (genre != null && genre.trim().isNotEmpty) {
        params['genre'] = genre.trim();
      }

      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/collection',
      ).replace(queryParameters: params);

      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          return MovieCollectionPage.fromJson(body);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<Movie>?> searchMovies({
    required String query,
    required int page,
    int pageSize = 20,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/search?q=${Uri.encodeQueryComponent(query)}&page=$page&pageSize=$pageSize',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body)['items'];
        if (body is List) {
          return body.map<Movie>((item) {
            return Movie.fromJson(item as Map<String, dynamic>);
          }).toList();
        }
        return [];
      }
    } catch (_) {}
    return null;
  }

  Future<Movie?> fetchMovieById(String movieId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId',
      );
      final response = await _client
          .get(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          return Movie.fromJson(body);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<MovieMutationResult?> addMovieToCollection(String movieId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId/collection',
      );
      final response = await _client
          .post(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        movieCollectionVersion.value++;
        return MovieMutationResult.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<MovieMutationResult?> removeMovieFromCollection(String movieId) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId/collection',
      );
      final response = await _client
          .delete(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        movieCollectionVersion.value++;
        return MovieMutationResult.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<MovieMutationResult?> markMovieWatched(
    String movieId, {
    DateTime? watchedAt,
    int? rating,
  }) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId/mark-watched',
      );
      final payload = <String, dynamic>{};
      if (watchedAt != null) {
        payload['watchedAt'] = watchedAt.toUtc().toIso8601String();
      }
      if (rating != null) {
        payload['rating'] = rating;
      }

      final response = await _client
          .post(
            uri,
            headers: _authHeaders(),
            body: payload.isNotEmpty ? jsonEncode(payload) : null,
          )
          .timeout(_timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        movieCollectionVersion.value++;
        return MovieMutationResult.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<MovieMutationResult?> unmarkMovieWatched(
    String movieId, {
    String? progressId,
    bool removeAll = false,
  }) async {
    try {
      await _ensureAuth();
      final params = <String, String>{};
      if (progressId != null) params['progressId'] = progressId;
      if (removeAll) params['all'] = 'true';

      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId/mark-watched',
      ).replace(queryParameters: params.isNotEmpty ? params : null);

      final response = await _client
          .delete(uri, headers: _authHeaders())
          .timeout(_timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        movieCollectionVersion.value++;
        return MovieMutationResult.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<MovieMutationResult?> rateMovie(String movieId, int? rating) async {
    try {
      await _ensureAuth();
      final uri = Uri.parse(
        '${AuthService.instance.apiBaseUrl}/movies/$movieId/rating',
      );
      final response = await _client
          .patch(
            uri,
            headers: _authHeaders(),
            body: jsonEncode({'rating': rating}),
          )
          .timeout(_timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        movieCollectionVersion.value++;
        return MovieMutationResult.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }
}