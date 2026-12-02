import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../data/models/media_project.dart';
import '../data/models/media_resource.dart';
import '../data/repositories/media_repository.dart';

class DriveUploadResult {
  const DriveUploadResult({required this.fileId, this.webViewLink});

  final String fileId;
  final String? webViewLink;
}

class GoogleDriveService {
  GoogleDriveService._();
  static final GoogleDriveService instance = GoogleDriveService._();

  static const maxProjectUploadBytes = 50 * 1024 * 1024;
  static const _driveFileScope = 'https://www.googleapis.com/auth/drive.file';
  static const _scopes = [_driveFileScope];
  static const _folderMimeType = 'application/vnd.google-apps.folder';
  static const _driveApi = 'www.googleapis.com';
  static const _driveUploadBase = '/upload/drive/v3/files';
  static final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  static Future<void>? _initialization;

  Future<MediaProject> syncProjectFolder(MediaProject project) async {
    final token = await _authorize();
    return _ensureProjectFolder(token, project);
  }

  Future<DriveUploadResult> uploadResource({
    required MediaResource resource,
    required MediaProject project,
  }) async {
    final projectResources = await MediaRepository.instance.resources(
      projectId: project.id,
    );
    final totalAfterUpload =
        projectResources
            .where((item) => item.driveFileId != null && item.id != resource.id)
            .fold<int>(0, (sum, item) => sum + item.fileSize) +
        resource.fileSize;
    if (totalAfterUpload > maxProjectUploadBytes) {
      throw ArgumentError(
        'El contenido vinculado a este proyecto superaría el límite de 50 MB en Drive.',
      );
    }
    final token = await _authorize();
    final syncedProject = await _ensureProjectFolder(token, project);
    final uploaded = await _uploadResourceToFolder(
      token: token,
      resource: resource,
      project: syncedProject,
    );
    await MediaRepository.instance.updateResource(uploaded);
    return DriveUploadResult(
      fileId: uploaded.driveFileId!,
      webViewLink: uploaded.driveWebViewLink,
    );
  }

  Future<void> uploadProjectResources({
    required MediaProject project,
    required List<MediaResource> resources,
    void Function(int completed, int total)? onProgress,
  }) async {
    final totalBytes = resources.fold<int>(
      0,
      (sum, item) => sum + item.fileSize,
    );
    if (totalBytes > maxProjectUploadBytes) {
      throw ArgumentError('La selección supera el límite total de 50 MB.');
    }
    if (resources.any((item) => item.projectId != project.id)) {
      throw ArgumentError('La selección contiene recursos de otro proyecto.');
    }
    final allProjectResources = await MediaRepository.instance.resources(
      projectId: project.id,
    );
    final selectedIds = resources.map((item) => item.id).toSet();
    final totalAfterUpload = allProjectResources
        .where(
          (item) =>
              selectedIds.contains(item.id) ||
              (item.driveFileId != null && !selectedIds.contains(item.id)),
        )
        .fold<int>(0, (sum, item) => sum + item.fileSize);
    if (totalAfterUpload > maxProjectUploadBytes) {
      throw ArgumentError(
        'Los recursos seleccionados más los que ya están en Drive superarían el límite de 50 MB.',
      );
    }

    final token = await _authorize();
    final syncedProject = await _ensureProjectFolder(token, project);
    for (var index = 0; index < resources.length; index++) {
      final uploaded = await _uploadResourceToFolder(
        token: token,
        resource: resources[index],
        project: syncedProject,
      );
      await MediaRepository.instance.updateResource(uploaded);
      onProgress?.call(index + 1, resources.length);
    }
  }

  Future<String> _authorize() async {
    _initialization ??= _googleSignIn.initialize();
    await _initialization;
    final account = await _googleSignIn.authenticate(scopeHint: _scopes);
    final authorization = await account.authorizationClient.authorizeScopes(
      _scopes,
    );
    return authorization.accessToken;
  }

  Future<MediaProject> _ensureProjectFolder(
    String token,
    MediaProject project,
  ) async {
    final client = http.Client();
    try {
      final folderMetadata = {
        'name': project.name,
        'description': [
          project.projectType,
          project.description,
        ].where((value) => value.isNotEmpty).join('\n'),
      };
      final existingId = project.driveFolderId;
      final uri = existingId == null
          ? Uri.https(_driveApi, '/drive/v3/files', {
              'fields': 'id,webViewLink',
            })
          : Uri.https(_driveApi, '/drive/v3/files/$existingId', {
              'fields': 'id,webViewLink',
            });
      final response = existingId == null
          ? await client.post(
              uri,
              headers: _jsonHeaders(token),
              body: jsonEncode({
                ...folderMetadata,
                'mimeType': _folderMimeType,
              }),
            )
          : await client.patch(
              uri,
              headers: _jsonHeaders(token),
              body: jsonEncode(folderMetadata),
            );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _driveError(response.statusCode, response.body);
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final folderId = data['id'] as String? ?? existingId;
      if (folderId == null) {
        throw const HttpException(
          'Google Drive no devolvió el ID de la carpeta.',
        );
      }
      final updated = MediaProject(
        id: project.id,
        name: project.name,
        description: project.description,
        projectType: project.projectType,
        coverImagePath: project.coverImagePath,
        deliveryDate: project.deliveryDate,
        driveFolderId: folderId,
        driveFolderWebViewLink:
            data['webViewLink'] as String? ?? project.driveFolderWebViewLink,
        driveSyncedAt: DateTime.now(),
        createdAt: project.createdAt,
        updatedAt: project.updatedAt,
      );
      await MediaRepository.instance.updateProject(updated);
      return updated;
    } finally {
      client.close();
    }
  }

  Future<MediaResource> _uploadResourceToFolder({
    required String token,
    required MediaResource resource,
    required MediaProject project,
  }) async {
    final file = File(resource.localFilePath);
    if (!await file.exists()) {
      throw const FileSystemException(
        'El archivo local ya no está disponible.',
      );
    }
    final fileLength = await file.length();
    final mimeType = _mimeType(resource.fileExtension);
    final existingId = resource.driveFileId;
    final client = http.Client();
    try {
      final query = <String, String>{
        'uploadType': 'resumable',
        'fields': 'id,name,webViewLink',
      };
      if (existingId != null) {
        final currentParents = await _getParents(client, token, existingId);
        final parentsToRemove = currentParents
            .where((parent) => parent != project.driveFolderId)
            .join(',');
        query['addParents'] = project.driveFolderId!;
        if (parentsToRemove.isNotEmpty) {
          query['removeParents'] = parentsToRemove;
        }
      }
      final startUri = Uri.https(
        _driveApi,
        existingId == null ? _driveUploadBase : '$_driveUploadBase/$existingId',
        query,
      );
      final metadata = <String, Object?>{
        'name': resource.originalFileName,
        'description': [
          project.name,
          project.projectType,
          resource.description,
        ].where((value) => value.isNotEmpty).join('\n'),
        if (existingId == null) 'parents': [project.driveFolderId],
      };
      final startResponse = await client
          .send(
            http.Request(existingId == null ? 'POST' : 'PATCH', startUri)
              ..headers.addAll({
                ..._jsonHeaders(token),
                'X-Upload-Content-Type': mimeType,
                'X-Upload-Content-Length': '$fileLength',
              })
              ..body = jsonEncode(metadata),
          )
          .timeout(const Duration(seconds: 45));
      if (startResponse.statusCode < 200 || startResponse.statusCode >= 300) {
        throw _driveError(
          startResponse.statusCode,
          await startResponse.stream.bytesToString(),
        );
      }
      final uploadUrl = startResponse.headers['location'];
      if (uploadUrl == null) {
        throw const HttpException(
          'Google Drive no devolvió la sesión de carga.',
        );
      }

      final uploadRequest = http.StreamedRequest('PUT', Uri.parse(uploadUrl))
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Content-Type': mimeType,
        })
        ..contentLength = fileLength;
      final piping = file.openRead().listen(
        uploadRequest.sink.add,
        onError: uploadRequest.sink.addError,
        onDone: uploadRequest.sink.close,
        cancelOnError: true,
      );
      late final http.StreamedResponse uploadResponse;
      try {
        uploadResponse = await client
            .send(uploadRequest)
            .timeout(const Duration(minutes: 5));
      } finally {
        await piping.cancel();
      }
      final responseBody = await uploadResponse.stream.bytesToString();
      if (uploadResponse.statusCode < 200 || uploadResponse.statusCode >= 300) {
        throw _driveError(uploadResponse.statusCode, responseBody);
      }
      final responseJson = responseBody.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(responseBody) as Map<String, dynamic>;
      final id = responseJson['id'] as String? ?? existingId;
      if (id == null) {
        throw const HttpException(
          'Google Drive no devolvió el ID del archivo.',
        );
      }
      return MediaResource(
        id: resource.id,
        projectId: resource.projectId,
        name: resource.name,
        description: resource.description,
        category: resource.category,
        originalFileName: resource.originalFileName,
        fileExtension: resource.fileExtension,
        localFilePath: resource.localFilePath,
        fileSize: resource.fileSize,
        imageWidth: resource.imageWidth,
        imageHeight: resource.imageHeight,
        driveFileId: id,
        driveWebViewLink:
            responseJson['webViewLink'] as String? ?? resource.driveWebViewLink,
        driveUploadedAt: DateTime.now(),
        createdAt: resource.createdAt,
        updatedAt: DateTime.now(),
      );
    } finally {
      client.close();
    }
  }

  Future<List<String>> _getParents(
    http.Client client,
    String token,
    String fileId,
  ) async {
    final response = await client.get(
      Uri.https(_driveApi, '/drive/v3/files/$fileId', {'fields': 'parents'}),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _driveError(response.statusCode, response.body);
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['parents'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList();
  }

  Map<String, String> _jsonHeaders(String token) => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json; charset=UTF-8',
  };

  Exception _driveError(int statusCode, String body) {
    String? message;
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      message = (json['error'] as Map<String, dynamic>?)?['message'] as String?;
    } catch (_) {
      message = null;
    }
    return HttpException(
      message == null || message.isEmpty
          ? 'Google Drive respondió con el error $statusCode.'
          : 'Google Drive: $message',
    );
  }

  String _mimeType(String extension) => switch (extension.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'txt' => 'text/plain',
    'mp4' => 'video/mp4',
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    _ => 'application/octet-stream',
  };
}
