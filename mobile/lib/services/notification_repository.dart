import 'package:dio/dio.dart';

import '../models/notification.dart';
import 'api_client.dart';

class NotificationRepository {
  NotificationRepository._();
  static final instance = NotificationRepository._();

  final Dio _dio = ApiClient.instance.dio;

  Future<NotificationInbox> list() async {
    final response = await _dio.get('/notifications');
    return NotificationInbox.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<void> markRead(String id) async {
    await _dio.patch('/notifications/$id/read');
  }

  Future<void> delete(String id) async {
    await _dio.delete('/notifications/$id');
  }
}
