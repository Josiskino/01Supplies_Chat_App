import '../../../core/abstract/api_client_interface.dart';

class PrivateVideoUpload {
  const PrivateVideoUpload(this._client);

  final ApiClientInterface _client;
  static const _path = 'media/uploads';

  Future<String?> upload(
    String path, {
    required String idempotencyKey,
    required bool Function() isActive,
    required void Function(int, int) onProgress,
  }) async {
    final submitted = await _client.uploadSingleFile<_VideoJob>(
      path: _path,
      filePath: path,
      headers: {'Idempotency-Key': idempotencyKey},
      additionalData: const {'purpose': 'message_attachment'},
      onSendProgress: onProgress,
      fromJson: (json) => _VideoJob.fromJson(
        (json['data'] as Map?)?.cast<String, dynamic>() ?? json,
      ),
    );
    var job = submitted.data;
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    while (job != null && isActive()) {
      if (job.status == 'succeeded') return job.mediaId;
      if (!const {'staging', 'queued', 'processing'}.contains(job.status) ||
          job.id.isEmpty ||
          DateTime.now().isAfter(deadline)) {
        return null;
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!isActive()) return null;
      final polled = await _client.request<_VideoJob>(
        path: '$_path/${Uri.encodeComponent(job.id)}',
        method: HttpMethod.get,
        dataKey: 'data',
        fromJson: _VideoJob.fromJson,
      );
      job = polled.data;
    }
    return null;
  }
}

class _VideoJob {
  const _VideoJob(this.id, this.status, this.mediaId);

  factory _VideoJob.fromJson(Map<String, dynamic> json) => _VideoJob(
    json['id']?.toString() ?? '',
    json['status']?.toString() ?? '',
    json['mediaId']?.toString(),
  );

  final String id;
  final String status;
  final String? mediaId;
}
