import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/storage/local_cache_service.dart';
import '../models/progress_models.dart';

class WatchedVideoEntry {
  const WatchedVideoEntry({
    required this.lessonId,
    required this.courseId,
    required this.courseTitle,
    required this.title,
    this.thumbnail,
    required this.progress,
    required this.currentTime,
    required this.duration,
    required this.formattedDuration,
    this.lastWatched,
    required this.status,
  });

  final int lessonId;
  final int courseId;
  final String courseTitle;
  final String title;
  final String? thumbnail;
  final double progress;
  final double currentTime;
  final double duration;
  final String formattedDuration;
  final DateTime? lastWatched;
  final String status;

  factory WatchedVideoEntry.fromJson(Map<String, dynamic> json) {
    return WatchedVideoEntry(
      lessonId: int.tryParse(json['lessonId']?.toString() ?? '') ?? 0,
      courseId:
          (json['courseId'] as num?)?.toInt() ??
          int.tryParse(json['courseId']?.toString() ?? '') ??
          0,
      courseTitle: json['course']?.toString() ?? 'Course',
      title: json['title']?.toString() ?? 'Lesson',
      thumbnail: json['thumbnail']?.toString(),
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      currentTime: (json['currentTime'] as num?)?.toDouble() ?? 0,
      duration: (json['duration'] as num?)?.toDouble() ?? 0,
      formattedDuration: json['formattedDuration']?.toString() ?? '0:00',
      lastWatched: json['lastWatched'] != null
          ? DateTime.tryParse(json['lastWatched'].toString())
          : null,
      status: json['status']?.toString() ?? 'in-progress',
    );
  }
}

class WatchedVideosResponse {
  const WatchedVideosResponse({
    required this.videos,
    required this.totalHours,
    required this.videosCompleted,
    required this.avgSession,
    required this.learningStreak,
  });

  final List<WatchedVideoEntry> videos;
  final String totalHours;
  final int videosCompleted;
  final String avgSession;
  final int learningStreak;

  factory WatchedVideosResponse.fromJson(Map<String, dynamic> json) {
    final metrics = json['metrics'] is Map<String, dynamic>
        ? json['metrics'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawVideos = json['videos'];
    final items = <WatchedVideoEntry>[];
    if (rawVideos is List) {
      for (final item in rawVideos) {
        if (item is Map<String, dynamic>) {
          items.add(WatchedVideoEntry.fromJson(item));
        }
      }
    }
    return WatchedVideosResponse(
      videos: items,
      totalHours: metrics['totalHours']?.toString() ?? '0',
      videosCompleted: (metrics['videosCompleted'] as num?)?.toInt() ?? 0,
      avgSession: metrics['avgSession']?.toString() ?? '0m',
      learningStreak: (metrics['learningStreak'] as num?)?.toInt() ?? 0,
    );
  }
}

class ProgressRepository {
  ProgressRepository(this._dio, this._cache);

  final Dio _dio;
  final LocalCacheService _cache;

  static const String _analyticsCacheKey = 'user_analytics';

  Future<AnalyticsSummary> fetchAnalytics() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/analytics');
      final data = response.data ?? const <String, dynamic>{};
      await _cache.saveJson(_analyticsCacheKey, data);
      return AnalyticsSummary.fromJson(data);
    } on DioException catch (e) {
      final cached = _cache.readJson(_analyticsCacheKey);
      if (cached != null && cached.data is Map<String, dynamic>) {
        return AnalyticsSummary.fromJson(cached.data as Map<String, dynamic>);
      }
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> recordStudySession({
    required double hours,
    DateTime? date,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/analytics/study-session',
        data: {
          'hours': hours,
          if (date != null) 'date': date.toIso8601String(),
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<CalendarTaskModel>> fetchCalendarTasks() async {
    try {
      final response = await _dio.get<List<dynamic>>('/api/calendar');
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarTaskModel.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<CalendarTaskModel> createCalendarTask({
    required String date,
    required String text,
    String status = 'Upcoming',
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/calendar',
        data: {'date': date, 'text': text.trim(), 'status': status},
      );
      return CalendarTaskModel.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<CalendarTaskModel> updateCalendarTask({
    required String id,
    String? date,
    String? text,
    String? status,
  }) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/api/calendar/$id',
        data: {
          if (date != null) 'date': date,
          if (text != null) 'text': text.trim(),
          if (status != null) 'status': status,
        },
      );
      return CalendarTaskModel.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> deleteCalendarTask(String id) async {
    try {
      await _dio.delete<dynamic>('/api/calendar/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<CertificatesOverview> fetchCertificates() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/certificate/list',
      );
      return CertificatesOverview.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<Uint8List> downloadCertificatePdf({
    required int courseId,
    String? enteredName,
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        '/api/certificate/generate',
        queryParameters: {
          'courseId': courseId,
          if (enteredName != null && enteredName.trim().isNotEmpty)
            'enteredName': enteredName.trim(),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<WatchedVideosResponse> fetchWatchedVideos() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/users/watched-videos',
      );
      return WatchedVideosResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}
