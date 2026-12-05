import '../model/study_models.dart';
import 'api_client.dart';

/// 自习任务端口。登录后的界面通过 HttpStudyApi 连接服务端。
abstract interface class StudyApi {
  Future<TaskSnapshot> createTask({
    required String regionId,
    required String requestId,
    required String locationSource,
  });

  Future<TaskSnapshot> uploadSample({
    required String taskId,
    required LocationSampleDto sample,
  });

  Future<TaskSnapshot?> getCurrent();

  Future<TaskSnapshot> endTask({
    required String taskId,
    required String requestId,
  });

  /// 读取一次任务的完整轨迹（按时间升序）。
  Future<TrackView> track(String taskId);
}

class HttpStudyApi implements StudyApi {
  const HttpStudyApi(this._client);

  final ApiClient _client;

  @override
  Future<TaskSnapshot> createTask({
    required String regionId,
    required String requestId,
    required String locationSource,
  }) async {
    final data = await _client.post(
      '/study/tasks',
      body: <String, dynamic>{
        'regionId': regionId,
        'requestId': requestId,
        'locationSource': locationSource,
      },
    );
    return TaskSnapshot.fromJson(data);
  }

  @override
  Future<TaskSnapshot> uploadSample({
    required String taskId,
    required LocationSampleDto sample,
  }) async {
    final data = await _client.post(
      '/study/tasks/${Uri.encodeComponent(taskId)}/samples',
      body: sample.toJson(),
    );
    return TaskSnapshot.fromJson(data);
  }

  @override
  Future<TaskSnapshot?> getCurrent() async {
    final data = await _client.get('/study/tasks/current');
    return TaskSnapshot.fromCurrentEnvelope(data);
  }

  @override
  Future<TaskSnapshot> endTask({
    required String taskId,
    required String requestId,
  }) async {
    final data = await _client.post(
      '/study/tasks/${Uri.encodeComponent(taskId)}/end',
      body: <String, dynamic>{'requestId': requestId},
    );
    return TaskSnapshot.fromJson(data);
  }

  @override
  Future<TrackView> track(String taskId) async {
    final data = await _client.get(
      '/study/tasks/${Uri.encodeComponent(taskId)}/track',
    );
    return TrackView.fromJson(data);
  }
}
