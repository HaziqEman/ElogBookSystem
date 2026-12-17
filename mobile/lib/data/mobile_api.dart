import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

typedef JsonMap = Map<String, dynamic>;

class MobileUpload {
  const MobileUpload({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

abstract interface class MobileCredentialStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureMobileCredentialStore implements MobileCredentialStore {
  SecureMobileCredentialStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MobileApiException implements Exception {
  const MobileApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class MobileApi {
  MobileApi({
    http.Client? client,
    MobileCredentialStore? credentialStore,
    String? defaultBaseUrl,
  }) : _client = client ?? http.Client(),
       _credentialStore = credentialStore ?? SecureMobileCredentialStore(),
       _defaultBaseUrl =
           defaultBaseUrl ??
           const String.fromEnvironment(
             'API_BASE_URL',
             defaultValue: 'https://elogbooksystem-5mov.onrender.com',
           );

  static const _tokenKey = 'mobile_api_token';

  final http.Client _client;
  final MobileCredentialStore _credentialStore;
  final String _defaultBaseUrl;
  String? _baseUrl;
  String? _token;
  bool _supportsClientMessageId = true;

  String get serverUrl => _baseUrl ?? _defaultBaseUrl;

  Future<JsonMap?> restoreSession() async {
    _baseUrl = _normalizeBaseUrl(_defaultBaseUrl);
    _token = await _credentialStore.read(_tokenKey);

    if (_baseUrl == null || _token == null) return null;

    try {
      return (await _request('GET', 'me'))['student'] as JsonMap;
    } on MobileApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearToken();
        return null;
      }
      rethrow;
    }
  }

  Future<JsonMap> signIn({
    String? serverUrl,
    required String email,
    required String password,
    bool keepSignedIn = true,
  }) async {
    _baseUrl = _normalizeBaseUrl(serverUrl ?? _defaultBaseUrl);
    if (_baseUrl == null) {
      throw const MobileApiException(
        'The app server address is invalid. Contact the administrator.',
      );
    }

    final response = await _request(
      'POST',
      'login',
      body: {'email': email.trim(), 'password': password},
      authenticated: false,
    );
    final token = response['token'];
    final student = response['student'];
    if (token is! String || student is! Map<String, dynamic>) {
      throw const MobileApiException(
        'The server returned an invalid sign-in response.',
      );
    }

    _token = token;
    _supportsClientMessageId = true;
    if (keepSignedIn) {
      await _credentialStore.write(_tokenKey, token);
    } else {
      await _credentialStore.delete(_tokenKey);
    }

    return student;
  }

  Future<List<JsonMap>> fetchLecturers({String? serverUrl}) async {
    _baseUrl ??= _normalizeBaseUrl(serverUrl ?? _defaultBaseUrl);
    if (_baseUrl == null) {
      throw const MobileApiException(
        'The app server address is invalid. Contact the administrator.',
      );
    }

    final response = await _request('GET', 'lecturers', authenticated: false);
    final raw = response['lecturers'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<JsonMap> register({
    String? serverUrl,
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    required String matricNo,
    String? phoneNo,
    String? course,
    int? lecturerId,
    required String companyName,
    required String organizationAddress,
    required String companyPhone,
    required String companyEmail,
    String? companySupervisorName,
    String? companySupervisorPosition,
    String? companySupervisorPhone,
    String? companySupervisorEmail,
    String? internshipStart,
    int? internshipWeeks,
    List<int>? workingDays,
  }) async {
    _baseUrl = _normalizeBaseUrl(serverUrl ?? _defaultBaseUrl);
    if (_baseUrl == null) {
      throw const MobileApiException(
        'The app server address is invalid. Contact the administrator.',
      );
    }

    final response = await _request(
      'POST',
      'register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
        'matric_no': matricNo.trim(),
        if (phoneNo != null && phoneNo.trim().isNotEmpty)
          'phone_no': phoneNo.trim(),
        if (course != null && course.trim().isNotEmpty) 'course': course.trim(),
        'lecturer_id': ?lecturerId,
        'company_name': companyName.trim(),
        'organization_address': organizationAddress.trim(),
        'company_phone': companyPhone.trim(),
        'company_email': companyEmail.trim(),
        if (companySupervisorName != null &&
            companySupervisorName.trim().isNotEmpty)
          'company_supervisor_name': companySupervisorName.trim(),
        if (companySupervisorPosition != null &&
            companySupervisorPosition.trim().isNotEmpty)
          'company_supervisor_position': companySupervisorPosition.trim(),
        if (companySupervisorPhone != null &&
            companySupervisorPhone.trim().isNotEmpty)
          'company_supervisor_phone': companySupervisorPhone.trim(),
        if (companySupervisorEmail != null &&
            companySupervisorEmail.trim().isNotEmpty)
          'company_supervisor_email': companySupervisorEmail.trim(),
        if (internshipStart != null && internshipStart.trim().isNotEmpty)
          'internship_start': internshipStart.trim(),
        'internship_weeks': ?internshipWeeks,
        if (workingDays != null && workingDays.isNotEmpty)
          'working_days': workingDays,
      },
      authenticated: false,
    );
    final token = response['token'];
    final student = response['student'];
    if (token is! String || student is! Map<String, dynamic>) {
      throw const MobileApiException(
        'The server returned an invalid registration response.',
      );
    }

    _token = token;
    _supportsClientMessageId = true;
    await _credentialStore.write(_tokenKey, token);

    return student;
  }

  Future<JsonMap> dashboard() => _request('GET', 'dashboard');

  Future<JsonMap> profile() => _request('GET', 'profile');

  Future<JsonMap> requestProfileChange(Map<String, dynamic> fields) =>
      _request('POST', 'profile/request-change', body: fields);

  Future<JsonMap> updateProfileMedia({
    MobileUpload? avatar,
    MobileUpload? cover,
  }) async {
    final request = http.MultipartRequest('POST', _uri('profile/media'));
    request.headers.addAll(_headers());
    if (avatar != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'avatar',
          avatar.bytes,
          filename: _normalizedImageFilename(avatar.name),
        ),
      );
    }
    if (cover != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'cover',
          cover.bytes,
          filename: _normalizedImageFilename(cover.name),
        ),
      );
    }
    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  static String _normalizedImageFilename(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return 'photo.jpg';
    final dot = trimmed.lastIndexOf('.');
    if (dot <= 0 || dot == trimmed.length - 1) return '$trimmed.jpg';
    return trimmed;
  }

  Future<JsonMap> logbooks({int page = 1}) =>
      _request('GET', 'logbooks', query: {'page': '$page'});

  Future<List<JsonMap>> allLogbooks() async {
    final entries = <JsonMap>[];
    var page = 1;
    var lastPage = 1;
    do {
      final response = await logbooks(page: page);
      final data = response['data'];
      final reportedLastPage = response['last_page'];
      if (data is! List || reportedLastPage is! num) {
        throw const MobileApiException(
          'The server returned an invalid logbook list.',
        );
      }
      for (final item in data) {
        if (item is! Map) {
          throw const MobileApiException(
            'The server returned an invalid logbook entry.',
          );
        }
        entries.add(Map<String, dynamic>.from(item));
      }
      lastPage = reportedLastPage.toInt();
      if (lastPage < page) {
        throw const MobileApiException(
          'The server returned an invalid logbook page count.',
        );
      }
      page++;
    } while (page <= lastPage);

    return entries;
  }

  Future<JsonMap> logbookPlanner() => _request('GET', 'logbook/planner');

  Future<JsonMap> saveWorkingDays(List<int> workingDays) =>
      _request('POST', 'logbook/schedule', body: {'working_days': workingDays});

  Future<JsonMap> calendar(DateTime month) => _request(
    'GET',
    'calendar',
    query: {'month': '${month.year}-${month.month.toString().padLeft(2, '0')}'},
  );

  Future<JsonMap> calendarDay(DateTime date) => _request(
    'GET',
    'calendar/day',
    query: {
      'date':
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    },
  );

  Future<JsonMap> saveCalendarPin({
    required String date,
    required String type,
    int? imageId,
  }) => _request(
    'PUT',
    'calendar/pin',
    body: {'date': date, 'type': type, 'image_id': ?imageId},
  );

  Future<JsonMap> deleteCalendarPin({required String date}) =>
      _request('DELETE', 'calendar/pin', body: {'date': date});

  Future<JsonMap> attendance({String week = 'recent'}) =>
      _request('GET', 'attendance', query: {'week': week});

  Future<JsonMap> tasks() => _request('GET', 'tasks');

  Future<JsonMap> conversation(String role, {int? before}) => _request(
    'GET',
    'messages/$role',
    query: before != null ? {'before': '$before'} : null,
  );

  Future<JsonMap> sendMessage({
    required int conversationId,
    required String message,
    required String clientMessageId,
    MobileUpload? attachment,
  }) async {
    Future<JsonMap> postJson({required bool includeClientId}) => _request(
      'POST',
      'messages/$conversationId/messages',
      body: {
        'message': message,
        if (includeClientId) 'client_message_id': clientMessageId,
      },
    );

    Future<JsonMap> postMultipart({required bool includeClientId}) async {
      final file = attachment!;
      final request = http.MultipartRequest(
        'POST',
        _uri('messages/$conversationId/messages'),
      );
      request.headers.addAll(_headers());
      request.fields['message'] = message;
      if (includeClientId) {
        request.fields['client_message_id'] = clientMessageId;
      }
      request.files.add(
        http.MultipartFile.fromBytes('attachment', file.bytes, filename: file.name),
      );
      return _decode(
        await http.Response.fromStream(await _client.send(request)),
      );
    }

    Future<JsonMap> dispatch({required bool includeClientId}) =>
        attachment == null
        ? postJson(includeClientId: includeClientId)
        : postMultipart(includeClientId: includeClientId);

    if (!_supportsClientMessageId) {
      return dispatch(includeClientId: false);
    }
    try {
      return await dispatch(includeClientId: true);
    } on MobileApiException catch (error) {
      if (error.statusCode != null && error.statusCode! >= 500) {
        final response = await dispatch(includeClientId: false);
        _supportsClientMessageId = false;
        return response;
      }
      rethrow;
    }
  }

  Future<JsonMap> markMessagesRead(int conversationId) =>
      _request('POST', 'messages/$conversationId/read');

  Future<JsonMap> notifications() => _request('GET', 'notifications');

  Future<JsonMap> markAllNotificationsRead() =>
      _request('POST', 'notifications/read-all');

  Future<JsonMap> markNotificationRead(int id) =>
      _request('POST', 'notifications/$id/read');

  Future<JsonMap> dismissNotification(int id) =>
      _request('DELETE', 'notifications/$id');

  Future<({Uint8List bytes, String filename})> downloadLogbookPdf() async {
    final request = http.Request('GET', _uri('logbooks/pdf'));
    request.headers.addAll({
      ..._headers(),
      'Accept': 'application/pdf, application/json',
    });
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    final disposition = response.headers['content-disposition'] ?? '';
    final match = RegExp(
      r'filename="?([^";\n]+)"?',
      caseSensitive: false,
    ).firstMatch(disposition);
    final filename = (match?.group(1)?.trim().isNotEmpty ?? false)
        ? match!.group(1)!.trim()
        : 'logbook-export.pdf';
    return (bytes: response.bodyBytes, filename: filename);
  }

  Future<JsonMap> universityInfo() => _request('GET', 'university');

  Future<JsonMap> saveUniversity({
    required String mode,
    int? universityId,
    String? name,
    MobileUpload? logo,
    String? organizationAddress,
    String? department,
    bool export = true,
  }) async {
    if (logo == null) {
      return _request(
        'POST',
        'university',
        body: {
          'mode': mode,
          'export': export,
          'university_id': ?universityId,
          'name': ?name,
          'organization_address': ?organizationAddress,
          'department': ?department,
        },
      );
    }

    final request = http.MultipartRequest('POST', _uri('university'));
    request.headers.addAll(_headers());
    request.fields['mode'] = mode;
    request.fields['export'] = export ? '1' : '0';
    if (universityId != null) {
      request.fields['university_id'] = '$universityId';
    }
    if (name != null) request.fields['name'] = name;
    if (organizationAddress != null) {
      request.fields['organization_address'] = organizationAddress;
    }
    if (department != null) request.fields['department'] = department;
    request.files.add(
      http.MultipartFile.fromBytes('logo', logo.bytes, filename: logo.name),
    );
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    return _decode(response);
  }

  Future<JsonMap> clockIn(
    String workMode, {
    String? locationStatus,
    double? latitude,
    double? longitude,
    double? accuracy,
  }) => _request(
    'POST',
    'attendance/clock-in',
    body: {
      'work_mode': workMode,
      'location_status': ?locationStatus,
      'latitude': ?latitude,
      'longitude': ?longitude,
      'accuracy': ?accuracy,
    },
  );

  Future<JsonMap> clockOut() => _request('POST', 'attendance/clock-out');

  Future<JsonMap> saveDayOff({
    required String type,
    required String date,
    String? note,
    XFile? mcFile,
  }) async {
    final request = http.MultipartRequest('POST', _uri('attendance/day-off'));
    request.headers.addAll(_headers());
    request.fields['day_off_type'] = type;
    request.fields['leave_date'] = date;
    if (note != null && note.trim().isNotEmpty) {
      request.fields['note'] = note.trim();
    }
    if (mcFile != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'mc_file',
          await mcFile.readAsBytes(),
          filename: mcFile.name,
        ),
      );
    }

    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  Future<JsonMap> toggleTask(int id) => _request('POST', 'tasks/$id/toggle');

  Future<JsonMap> createTask({required String title, String? dueDate}) =>
      _request('POST', 'tasks', body: {'title': title, 'due_date': ?dueDate});

  Future<JsonMap> updateTask({
    required int id,
    required String title,
    String? dueDate,
  }) => _request(
    'PUT',
    'tasks/$id',
    body: {'title': title, 'due_date': ?dueDate},
  );

  Future<JsonMap> deleteTask(int id) => _request('DELETE', 'tasks/$id');

  Future<JsonMap> createCalendarScheduleItem({
    required String date,
    required String kind,
    required String title,
    required String startTime,
    required String endTime,
    String body = '',
    int? imageId,
  }) => _request(
    'POST',
    'calendar/schedule',
    body: {
      'date': date,
      'kind': kind,
      'title': title,
      'body': body,
      'start_time': startTime,
      'end_time': endTime,
      'image_id': ?imageId,
    },
  );

  Future<JsonMap> updateCalendarScheduleItem({
    required int id,
    required String date,
    required String kind,
    required String title,
    required String startTime,
    required String endTime,
    String body = '',
    int? imageId,
  }) => _request(
    'PUT',
    'calendar/schedule/$id',
    body: {
      'date': date,
      'kind': kind,
      'title': title,
      'body': body,
      'start_time': startTime,
      'end_time': endTime,
      'image_id': ?imageId,
    },
  );

  Future<JsonMap> deleteCalendarScheduleItem(int id) =>
      _request('DELETE', 'calendar/schedule/$id');

  Future<JsonMap> aiHelp({
    required String description,
    required String activityDate,
    int? weekNo,
    String? role,
    String? background,
    bool useFile = false,
    MobileUpload? file,
    List<MobileUpload> attachments = const [],
  }) async {
    final isNumbered = RegExp(
      r'^\s*\d+[.)]\s*',
      multiLine: true,
    ).hasMatch(description);
    final request = http.MultipartRequest('POST', _uri('logbook/ai-help'));
    request.headers.addAll(_headers());
    request.fields.addAll({
      'description': description,
      'activity_date': activityDate,
      'format': isNumbered ? 'numbered' : 'free',
    });
    if (weekNo != null && weekNo > 0) request.fields['week_no'] = '$weekNo';
    if (role != null && role.trim().isNotEmpty) {
      request.fields['role'] = role.trim();
    }
    if (background != null && background.trim().isNotEmpty) {
      request.fields['background'] = background.trim();
    }
    final filesToSend = <MobileUpload>[?file, if (useFile) ...attachments];
    if (useFile || file != null) {
      request.fields['use_file'] = '1';
    }
    for (final item in filesToSend.take(5)) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'attachments[]',
          item.bytes,
          filename: item.name,
        ),
      );
    }

    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  Future<JsonMap> createLogbook({
    required String date,
    required int weekNo,
    required String description,
    required List<MobileUpload> attachments,
  }) async {
    final request = http.MultipartRequest('POST', _uri('logbooks'));
    request.headers.addAll(_headers());
    request.fields['activity_date'] = date;
    request.fields['week_no'] = '$weekNo';
    request.fields['description'] = description;

    for (final file in attachments) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'attachments[]',
          file.bytes,
          filename: file.name,
        ),
      );
    }

    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  Future<JsonMap> updateLogbook({
    required int id,
    required String date,
    required int weekNo,
    required String description,
    required List<MobileUpload> attachments,
  }) async {
    final request = http.MultipartRequest('POST', _uri('logbooks/$id'));
    request.headers.addAll(_headers());
    request.fields['activity_date'] = date;
    request.fields['week_no'] = '$weekNo';
    request.fields['description'] = description;

    for (final file in attachments) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'attachments[]',
          file.bytes,
          filename: file.name,
        ),
      );
    }

    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  Future<JsonMap> deleteLogbookAttachment({
    required int entryId,
    required int attachmentId,
  }) => _request('DELETE', 'logbooks/$entryId/attachments/$attachmentId');

  Future<Uint8List> attachmentBytes(String value) async {
    final resolved = resolveAttachmentUri(value);
    final request = http.Request('GET', resolved)
      ..headers.addAll(attachmentHeadersFor(value));

    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MobileApiException(
        response.statusCode >= 500
            ? 'The server encountered an error while loading this attachment.'
            : 'Could not load this attachment (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  Uri resolveAttachmentUri(String value) {
    final baseUri = Uri.parse(serverUrl);
    final uri = Uri.parse(value);
    return uri.hasAuthority ? uri : baseUri.resolve(value);
  }

  Map<String, String> attachmentHeadersFor(String value) {
    final baseUri = Uri.parse(serverUrl);
    final resolved = resolveAttachmentUri(value);
    return {
      'Accept': '*/*',
      if (resolved.origin == baseUri.origin && _token != null)
        'Authorization': 'Bearer $_token',
    };
  }

  Future<JsonMap> saveCalendarNote({
    required String date,
    required String body,
    required List<XFile> images,
  }) async {
    final request = http.MultipartRequest('POST', _uri('calendar/notes'));
    request.headers.addAll(_headers());
    request.fields['note_date'] = date;
    request.fields['body'] = body;

    for (final image in images) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'images[]',
          await image.readAsBytes(),
          filename: _normalizedImageFilename(image.name),
        ),
      );
    }

    return _decode(await http.Response.fromStream(await _client.send(request)));
  }

  Future<JsonMap> deleteCalendarImages(List<int> imageIds) => _request(
    'DELETE',
    'calendar/notes/images',
    body: {'image_ids': imageIds},
  );

  Future<List<JsonMap>> pendingMessages(int conversationId) async {
    final stored = await _credentialStore.read('chat_outbox_$conversationId');
    if (stored == null || stored.isEmpty) return [];
    final decoded = jsonDecode(stored);
    if (decoded is! List) {
      throw const MobileApiException('The saved message queue is invalid.');
    }
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> savePendingMessages(
    int conversationId,
    List<JsonMap> messages,
  ) async {
    final key = 'chat_outbox_$conversationId';
    if (messages.isEmpty) {
      await _credentialStore.delete(key);
    } else {
      await _credentialStore.write(key, jsonEncode(messages));
    }
  }

  Future<void> logout() async {
    try {
      if (_token != null && _baseUrl != null) {
        await _request('POST', 'logout');
      }
    } finally {
      await _clearToken();
    }
  }

  Future<void> _clearToken() async {
    _token = null;
    _supportsClientMessageId = true;
    await _credentialStore.delete(_tokenKey);
  }

  Future<JsonMap> _request(
    String method,
    String path, {
    Map<String, String>? query,
    JsonMap? body,
    bool authenticated = true,
  }) async {
    final request = http.Request(method, _uri(path, query: query));
    request.headers.addAll(_headers(authenticated: authenticated));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    return _decode(response);
  }

  Map<String, String> _headers({bool authenticated = true}) => {
    'Accept': 'application/json',
    if (authenticated && _token != null) 'Authorization': 'Bearer $_token',
  };

  Uri _uri(String path, {Map<String, String>? query}) {
    final baseUrl = _baseUrl;
    if (baseUrl == null) {
      throw const MobileApiException(
        'The app server address is not configured.',
      );
    }
    return Uri.parse('$baseUrl/api/mobile/$path')
        .replace(queryParameters: query);
  }

  JsonMap _decode(http.Response response) {
    if (response.statusCode >= 500) {
      throw MobileApiException(
        'The server encountered an error. Please try again later or contact the administrator.',
        statusCode: response.statusCode,
      );
    }

    JsonMap data = {};
    if (response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errors = data['errors'];
      final message = data['message'] is String
          ? data['message'] as String
          : errors is Map
          ? errors.values
                .expand((value) => value is List ? value : [value])
                .join('\n')
          : 'Request failed (${response.statusCode}).';
      throw MobileApiException(message, statusCode: response.statusCode);
    }

    return data;
  }

  String? _normalizeBaseUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      return null;
    }

    var path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (path.endsWith('/api')) path = path.substring(0, path.length - 4);

    return uri.replace(path: path, query: null, fragment: null).toString();
  }
}
