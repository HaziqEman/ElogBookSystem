import 'dart:async' show unawaited;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'dashboard_skeleton_loader.dart';

import 'package:image_picker/image_picker.dart';

import 'data/mobile_api.dart';
import 'services/chat_media_cache.dart';
import 'widgets/app_feedback_snackbar.dart';
import 'widgets/apple_motion.dart';
import 'widgets/student_avatar.dart';

const _card = Colors.white;
const _surfaceLow = Color(0xFFF7F7FA);
const _surfaceContainer = Color(0xFFEDEDF2);
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _line = Color(0xFFC6C6C8);
const _blue = Color(0xFF0058BC);
const _blueContainer = Color(0xFF0070EB);
const _blueDeep = Color(0xFF003D82);
const _green = Color(0xFF006E28);
const _greenContainer = Color(0xFF6FFB85);
const _onGreenContainer = Color(0xFF00732A);
const _purple = Color(0xFF4C4ACA);
const _warning = Color(0xFF9E4700);
const _warningContainer = Color(0xFFFFE5CC);
const _onWarningContainer = Color(0xFF331500);
const _warningDot = Color(0xFFFFB77D);
const _error = Color(0xFFBA1A1A);
const _dotAttendanceOnBlue = Color(0xFF86EFAC);
const _dotTaskOnBlue = Color(0xFFFDE047);
const _dotNoteOnBlue = Color(0xFFBAE6FD);
const _redContainer = Color(0xFFFFDAD6);

enum _CalendarFormat { month, week, strip }

enum _DayPinType { image, note, task }

class _DayPin {
  const _DayPin({required this.type, this.imageIndex = 0});

  final _DayPinType type;
  final int imageIndex;
}

class _CalImageItem {
  const _CalImageItem({
    required this.name,
    this.id,
    this.url,
    this.localFile,
    this.cachedBytes,
  });

  final int? id;
  final String name;
  final String? url;
  final XFile? localFile;
  final Uint8List? cachedBytes;

  bool get isLocal => localFile != null;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    required this.api,
    this.onNotificationsTap,
    this.onProfileTap,
    this.profileInitial = 'S',
    this.profilePhotoUrl,
    this.unreadCount = 0,
    this.syncVersion,
    this.onTasksChanged,
    this.activationEpoch = 0,
    super.key,
  });

  final MobileApi api;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final String profileInitial;
  final String? profilePhotoUrl;
  final int unreadCount;
  final ValueListenable<int>? syncVersion;
  final VoidCallback? onTasksChanged;
  final int activationEpoch;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _taskController = TextEditingController();
  final TextEditingController _editTaskController = TextEditingController();
  final ScrollController _stripController = ScrollController();

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDate = DateTime.now();
  String _eventFilter = 'All';
  _CalendarFormat _format = _CalendarFormat.month;
  int _slideDir = 0;

  final ValueNotifier<JsonMap> _dataNotifier = ValueNotifier<JsonMap>({});
  JsonMap get _data => _dataNotifier.value;
  bool _loading = true;
  bool _refreshingMonth = false;
  int _loadEpoch = 0;
  Object? _error;

  int _activeImageIdx = 0;
  final List<XFile> _pendingImages = [];
  final Map<String, Uint8List> _pendingImageBytes = {};
  final Set<int> _selectedImageIndices = {};
  final Map<String, _DayPin> _pins = {};
  bool _savingNote = false;
  bool _addingTask = false;
  bool _deletingImages = false;
  int? _editingTaskId;
  bool _updatingTask = false;

  @override
  void initState() {
    super.initState();
    widget.syncVersion?.addListener(_onExternalSync);
    _loadMonth(showLoading: true);
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncVersion != widget.syncVersion) {
      oldWidget.syncVersion?.removeListener(_onExternalSync);
      widget.syncVersion?.addListener(_onExternalSync);
    }
  }

  @override
  void dispose() {
    widget.syncVersion?.removeListener(_onExternalSync);
    _dataNotifier.dispose();
    _noteController.dispose();
    _taskController.dispose();
    _editTaskController.dispose();
    _stripController.dispose();
    super.dispose();
  }

  void _onExternalSync() {
    _loadMonth(showLoading: false, syncNoteInput: false);
  }

  void _showRetrySnackBar(String message, VoidCallback onRetry) {
    if (!mounted) return;
    showAppFeedbackSnackBar(
      context,
      message: message,
      tone: AppFeedbackTone.error,
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }

  Future<void> _loadMonth({
    bool showLoading = false,
    bool syncNoteInput = true,
  }) async {
    final epoch = ++_loadEpoch;
    final useSkeleton = showLoading || _data.isEmpty;
    if (useSkeleton) {
      if (!_loading || _error != null) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }
    } else if (!_refreshingMonth) {
      setState(() => _refreshingMonth = true);
    }

    try {
      final data = await widget.api.calendar(_month);
      if (!mounted || epoch != _loadEpoch) return;
      _dataNotifier.value = data;
      setState(() {
        _loading = false;
        _refreshingMonth = false;
        _error = null;
        _syncSelectedDayInputs(resetNoteText: syncNoteInput);
        _syncPins();
      });
    } catch (error) {
      if (!mounted || epoch != _loadEpoch) return;
      if (_data.isEmpty) {
        setState(() {
          _error = error;
          _loading = false;
          _refreshingMonth = false;
        });
      } else {
        setState(() => _refreshingMonth = false);
        _showRetrySnackBar(
          friendlyErrorMessage(error, fallback: 'Could not refresh calendar.'),
          () => _loadMonth(showLoading: false, syncNoteInput: syncNoteInput),
        );
      }
    }
  }

  Map<String, JsonMap> _daysFromData(JsonMap data) {
    final result = <String, JsonMap>{};
    for (final week in data['weeks'] as List<dynamic>? ?? const []) {
      for (final day in week as List<dynamic>) {
        final item = Map<String, dynamic>.from(day as Map);
        final key = item['date'] as String?;
        if (key != null) result[key] = item;
      }
    }
    return result;
  }

  Map<String, JsonMap> get _calendarDays => _daysFromData(_data);

  JsonMap _cloneCalendarData(JsonMap source) {
    final next = Map<String, dynamic>.from(source);
    next['summary'] = source['summary'] is Map
        ? Map<String, dynamic>.from(source['summary'] as Map)
        : <String, dynamic>{};
    final weeks = <List<JsonMap>>[];
    for (final week in source['weeks'] as List<dynamic>? ?? const []) {
      final clonedWeek = <JsonMap>[];
      for (final rawDay in week as List<dynamic>) {
        final day = Map<String, dynamic>.from(rawDay as Map);
        if (day['tasks'] is List) {
          day['tasks'] = (day['tasks'] as List)
              .map((t) => Map<String, dynamic>.from(t as Map))
              .toList();
        }
        if (day['timeline'] is List) {
          day['timeline'] = (day['timeline'] as List)
              .map((t) => Map<String, dynamic>.from(t as Map))
              .toList();
        }
        if (day['images'] is List) {
          day['images'] = (day['images'] as List)
              .map((img) => Map<String, dynamic>.from(img as Map))
              .toList();
        }
        if (day['logs'] is List) {
          day['logs'] = List<dynamic>.from(day['logs'] as List);
        }
        if (day['note'] is Map) {
          final noteMap = Map<String, dynamic>.from(day['note'] as Map);
          if (noteMap['images'] is List) {
            noteMap['images'] = (noteMap['images'] as List)
                .map((img) => Map<String, dynamic>.from(img as Map))
                .toList();
          }
          day['note'] = noteMap;
        }
        clonedWeek.add(day);
      }
      weeks.add(clonedWeek);
    }
    next['weeks'] = weeks;
    return next;
  }

  JsonMap _mutateDay(
    String dayKey,
    void Function(JsonMap day, JsonMap summary) mutate,
  ) {
    final previous = _data;
    final next = _cloneCalendarData(previous);
    final summary = next['summary'] as JsonMap;
    final weeks = next['weeks'] as List<List<JsonMap>>;

    JsonMap? targetDay;
    for (final week in weeks) {
      for (final day in week) {
        if (day['date'] == dayKey) {
          targetDay = day;
          break;
        }
      }
      if (targetDay != null) break;
    }

    if (targetDay == null) {
      targetDay = <String, dynamic>{
        'date': dayKey,
        'logs': <dynamic>[],
        'tasks': <JsonMap>[],
        'images': <JsonMap>[],
        'timeline': <JsonMap>[],
      };
      weeks.add([targetDay]);
    }

    mutate(targetDay, summary);
    _dataNotifier.value = next;
    return previous;
  }

  void _adjustSummaryOpenTasks(JsonMap summary, int delta) {
    final key = summary.containsKey('open_tasks') ? 'open_tasks' : 'pending';
    final current = (summary[key] as num? ?? 0).toInt();
    summary[key] = (current + delta).clamp(0, 9999);
  }

  void _syncSelectedDayInputs({bool resetNoteText = true}) {
    final dayInfo = _calendarDays[_dateKey(_selectedDate)] ?? const {};
    if (resetNoteText) {
      _noteController.text = _extractNoteBody(dayInfo);
    }
    _pendingImages.clear();
    _pendingImageBytes.clear();
    _selectedImageIndices.clear();
    _activeImageIdx = 0;
  }

  void _syncPins() {
    final pins = <String, _DayPin>{};
    for (final entry in _calendarDays.entries) {
      final pinData = entry.value['pin'];
      if (pinData is! Map) continue;
      final type = switch (pinData['type']) {
        'image' => _DayPinType.image,
        'note' => _DayPinType.note,
        'task' => _DayPinType.task,
        _ => null,
      };
      if (type == null) continue;
      var imageIndex = 0;
      if (type == _DayPinType.image) {
        final imageId = (pinData['image_id'] as num?)?.toInt();
        imageIndex = _extractNoteImages(entry.value)
            .indexWhere((image) => (image['id'] as num?)?.toInt() == imageId);
        if (imageIndex < 0) continue;
      }
      pins[entry.key] = _DayPin(type: type, imageIndex: imageIndex);
    }
    _pins
      ..clear()
      ..addAll(pins);
  }

  void _scrollStripToSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_stripController.hasClients) return;
      final target = ((_selectedDate.day - 1) * 56.0) - 120.0;
      _stripController.animateTo(
        target.clamp(0.0, _stripController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 280),
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      );
    });
  }

  void _setFormat(_CalendarFormat next) {
    if (next == _format) return;
    setState(() {
      _format = next;
    });
    if (next == _CalendarFormat.strip) {
      _scrollStripToSelected();
    }
  }

  void _selectDate(DateTime date, {bool reloadIfMonthChanged = false}) {
    final monthChanged = date.year != _month.year || date.month != _month.month;
    setState(() {
      if (monthChanged) {
        _slideDir = date.isAfter(_month) ? 1 : -1;
        _month = DateTime(date.year, date.month);
      }
      _selectedDate = date;
      _syncSelectedDayInputs();
    });
    if (_format == _CalendarFormat.strip) {
      _scrollStripToSelected();
    }
    if (monthChanged && reloadIfMonthChanged) {
      _loadMonth(showLoading: false);
    }
  }

  void _goToToday() {
    final today = DateTime.now();
    final sameMonth = today.year == _month.year && today.month == _month.month;
    setState(() {
      if (!sameMonth) {
        final targetMonth = DateTime(today.year, today.month);
        _slideDir = targetMonth.isAfter(_month) ? 1 : -1;
      } else {
        _slideDir = 0;
      }
      _month = DateTime(today.year, today.month);
      _selectedDate = today;
      _syncSelectedDayInputs();
    });
    if (_format == _CalendarFormat.strip) {
      _scrollStripToSelected();
    }
    if (!sameMonth) _loadMonth(showLoading: false);
  }

  void _stepCalendar(int dir) {
    _slideDir = dir;
    if (_format == _CalendarFormat.week) {
      final next = _selectedDate.add(Duration(days: dir * 7));
      _selectDate(next, reloadIfMonthChanged: true);
      return;
    }
    final nextMonth = DateTime(_month.year, _month.month + dir, 1);
    setState(() {
      _month = nextMonth;
      _selectedDate = nextMonth;
      _syncSelectedDayInputs();
    });
    _loadMonth(showLoading: false);
  }

  List<_CalImageItem> _imagesForDay(JsonMap dayInfo) {
    final serverImages = _extractNoteImages(dayInfo).map(
      (img) => _CalImageItem(
        id: img['id'] as int?,
        name: img['name'] as String? ?? 'Image',
        url: img['url'] as String? ?? '',
      ),
    );
    final localImages = _pendingImages.map(
      (file) => _CalImageItem(
        name: file.name,
        localFile: file,
        cachedBytes: _pendingImageBytes[file.path],
      ),
    );
    return [...serverImages, ...localImages];
  }

  Future<void> _pickImages(int existingCount) async {
    final remaining = (5 - existingCount).clamp(0, 5);
    if (remaining == 0) {
      showAppFeedbackSnackBar(
        context,
        message: 'You can attach up to 5 images per day.',
        tone: AppFeedbackTone.warning,
      );
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(imageQuality: 85);
      if (!mounted || files.isEmpty) return;
      var addedCount = 0;
      var hitImageLimit = false;
      for (final file in files) {
        if (addedCount >= remaining) {
          hitImageLimit = true;
          break;
        }
        if (await file.length() > 10 * 1024 * 1024) {
          if (!mounted) return;
          showAppFeedbackSnackBar(
            context,
            message: '${file.name} is larger than 10 MB.',
            tone: AppFeedbackTone.warning,
          );
          continue;
        }
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        _pendingImages.add(file);
        _pendingImageBytes[file.path] = bytes;
        addedCount++;
      }
      if (hitImageLimit && mounted) {
        showAppFeedbackSnackBar(
          context,
          message: 'Only 5 images can be attached to a day.',
          tone: AppFeedbackTone.warning,
        );
      }
      setState(() {
        final total = existingCount + addedCount;
        if (total > 0) _activeImageIdx = total - 1;
      });
    } catch (error) {
      if (mounted) {
        showAppFeedbackSnackBar(
          context,
          message: friendlyErrorMessage(
            error,
            fallback: 'Could not select photos.',
          ),
          tone: AppFeedbackTone.error,
        );
      }
    }
  }

  Future<void> _saveNote() async {
    if (_savingNote) return;
    final dayKey = _dateKey(_selectedDate);
    final body = _noteController.text.trim();
    final pending = List<XFile>.from(_pendingImages);

    final previous = _mutateDay(dayKey, (day, _) {
      if (day['note'] is Map) {
        (day['note'] as JsonMap)['body'] = body;
      } else {
        day['note'] = body;
      }
    });

    setState(() => _savingNote = true);
    try {
      final pendingBytes = <Uint8List>[];
      for (final file in pending) {
        pendingBytes.add(await file.readAsBytes());
      }
      final response = await widget.api.saveCalendarNote(
        date: dayKey,
        body: body,
        images: pending,
      );
      if (pendingBytes.isNotEmpty) {
        final note = response['note'];
        if (note is Map && note['images'] is List) {
          final rawImages = note['images'] as List;
          final startIdx = rawImages.length - pendingBytes.length;
          if (startIdx >= 0) {
            final baseUri = Uri.tryParse(widget.api.serverUrl);
            for (var i = 0; i < pendingBytes.length; i++) {
              final img = rawImages[startIdx + i];
              if (img is Map && img['url'] is String) {
                final rawUrl = (img['url'] as String).trim();
                if (rawUrl.isNotEmpty) {
                  final parsed = Uri.tryParse(rawUrl);
                  final resolved =
                      (parsed != null && parsed.hasAuthority) || baseUri == null
                      ? rawUrl
                      : baseUri.resolve(rawUrl).toString();
                  await ChatMediaCache.put(resolved, pendingBytes[i]);
                }
              }
            }
          }
        }
      }
      if (!mounted) return;
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.success,
          title: 'Note Saved',
          message: 'Calendar note saved.',
          autoDismiss: true,
        ),
      );
      await _loadMonth(showLoading: false, syncNoteInput: true);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not save note.'),
        _saveNote,
      );
    } finally {
      if (mounted) setState(() => _savingNote = false);
    }
  }

  void _removeServerImageIds(JsonMap day, Set<int> serverIdSet) {
    if (day['images'] is List) {
      day['images'] = (day['images'] as List)
          .where((img) => img is! Map || !serverIdSet.contains(img['id']))
          .toList();
    }
    if (day['note'] is Map && (day['note'] as Map)['images'] is List) {
      final noteMap = day['note'] as JsonMap;
      noteMap['images'] = (noteMap['images'] as List)
          .where((img) => img is! Map || !serverIdSet.contains(img['id']))
          .toList();
    }
  }

  Future<void> _deleteSelectedImages(List<_CalImageItem> allImages) async {
    if (_selectedImageIndices.isEmpty || _deletingImages) return;
    final serverIds = <int>[];
    final localToRemove = <XFile>[];

    for (final idx in _selectedImageIndices) {
      if (idx < 0 || idx >= allImages.length) continue;
      final item = allImages[idx];
      if (item.id != null) {
        serverIds.add(item.id!);
      } else if (item.localFile != null) {
        localToRemove.add(item.localFile!);
      }
    }

    final dayKey = _dateKey(_selectedDate);
    final serverIdSet = serverIds.toSet();
    final previous = serverIds.isEmpty
        ? null
        : _mutateDay(
            dayKey,
            (day, _) => _removeServerImageIds(day, serverIdSet),
          );

    setState(() {
      for (final file in localToRemove) {
        _pendingImages.remove(file);
        _pendingImageBytes.remove(file.path);
      }
      _selectedImageIndices.clear();
      _activeImageIdx = 0;
      _deletingImages = serverIds.isNotEmpty;
    });
    if (serverIds.isEmpty) return;

    try {
      await widget.api.deleteCalendarImages(serverIds);
      if (!mounted) return;
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      if (previous != null) _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not delete images.'),
        () => _deleteSelectedImages(allImages),
      );
    } finally {
      if (mounted) setState(() => _deletingImages = false);
    }
  }

  Future<void> _deleteSingleImage(_CalImageItem item) async {
    if (item.localFile != null) {
      setState(() {
        _pendingImages.remove(item.localFile);
        _pendingImageBytes.remove(item.localFile!.path);
        _selectedImageIndices.clear();
        _activeImageIdx = 0;
      });
      return;
    }
    final imageId = item.id;
    if (imageId == null || _deletingImages) return;

    final dayKey = _dateKey(_selectedDate);
    final previous = _mutateDay(
      dayKey,
      (day, _) => _removeServerImageIds(day, {imageId}),
    );
    setState(() {
      _selectedImageIndices.clear();
      _activeImageIdx = 0;
      _deletingImages = true;
    });
    try {
      await widget.api.deleteCalendarImages([imageId]);
      if (!mounted) return;
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not delete image.'),
        () => _deleteSingleImage(item),
      );
    } finally {
      if (mounted) setState(() => _deletingImages = false);
    }
  }

  Future<void> _addTask() async {
    final title = _taskController.text.trim();
    if (title.isEmpty || _addingTask) return;
    final dayKey = _dateKey(_selectedDate);
    final tempId = -DateTime.now().microsecondsSinceEpoch;
    final previous = _mutateDay(dayKey, (day, summary) {
      final tasks = day['tasks'] as List<dynamic>? ?? <JsonMap>[];
      day['tasks'] = [
        ...tasks,
        <String, dynamic>{
          'id': tempId,
          'title': title,
          'done': false,
          'assigned': false,
          'due_date': dayKey,
        },
      ];
      _adjustSummaryOpenTasks(summary, 1);
    });
    _taskController.clear();

    setState(() => _addingTask = true);
    try {
      await widget.api.createTask(title: title, dueDate: dayKey);
      if (!mounted) return;
      widget.onTasksChanged?.call();
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _taskController.text = title;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not add task.'),
        _addTask,
      );
    } finally {
      if (mounted) setState(() => _addingTask = false);
    }
  }

  void _startTaskEdit(int id, String title) {
    setState(() {
      _editingTaskId = id;
      _editTaskController.text = title;
    });
  }

  void _cancelTaskEdit() {
    setState(() {
      _editingTaskId = null;
      _editTaskController.clear();
    });
  }

  Future<void> _saveTaskEdit(int id) async {
    final title = _editTaskController.text.trim();
    if (_updatingTask) return;
    if (title.isEmpty) {
      showAppFeedbackSnackBar(
        context,
        message: 'Task title cannot be empty.',
        tone: AppFeedbackTone.warning,
      );
      return;
    }

    final dayKey = _dateKey(_selectedDate);
    final previous = _mutateDay(dayKey, (day, _) {
      for (final task in day['tasks'] as List<dynamic>? ?? const []) {
        if (task is Map && task['id'] == id) {
          task['title'] = title;
        }
      }
      for (final item in day['timeline'] as List<dynamic>? ?? const []) {
        if (item is Map && item['todo_id'] == id) {
          item['title'] = title;
        }
      }
    });
    _cancelTaskEdit();

    setState(() => _updatingTask = true);
    try {
      await widget.api.updateTask(id: id, title: title, dueDate: dayKey);
      if (!mounted) return;
      widget.onTasksChanged?.call();
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not update task.'),
        () {
          _editTaskController.text = title;
          _saveTaskEdit(id);
        },
      );
    } finally {
      if (mounted) setState(() => _updatingTask = false);
    }
  }

  Future<void> _toggleTask(int id) async {
    final dayKey = _dateKey(_selectedDate);
    final previous = _mutateDay(dayKey, (day, summary) {
      bool? nextDone;
      for (final task in day['tasks'] as List<dynamic>? ?? const []) {
        if (task is Map && task['id'] == id) {
          nextDone = task['done'] != true;
          task['done'] = nextDone;
        }
      }
      for (final item in day['timeline'] as List<dynamic>? ?? const []) {
        if (item is Map && item['todo_id'] == id) {
          nextDone ??= item['done'] != true;
          item['done'] = nextDone;
        }
      }
      if (nextDone != null) {
        _adjustSummaryOpenTasks(summary, nextDone ? -1 : 1);
      }
    });

    try {
      await widget.api.toggleTask(id);
      if (!mounted) return;
      widget.onTasksChanged?.call();
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not update task.'),
        () => _toggleTask(id),
      );
    }
  }

  Future<void> _deleteTask(int id) async {
    final dayKey = _dateKey(_selectedDate);
    final previous = _mutateDay(dayKey, (day, summary) {
      final tasks = day['tasks'] as List<dynamic>? ?? const [];
      var removedOpen = false;
      day['tasks'] = tasks.where((task) {
        if (task is Map && task['id'] == id) {
          if (task['done'] != true) removedOpen = true;
          return false;
        }
        return true;
      }).toList();
      if (removedOpen) _adjustSummaryOpenTasks(summary, -1);
    });

    try {
      await widget.api.deleteTask(id);
      if (!mounted) return;
      widget.onTasksChanged?.call();
      await _loadMonth(showLoading: false, syncNoteInput: false);
    } catch (error) {
      if (!mounted) return;
      _dataNotifier.value = previous;
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not delete task.'),
        () => _deleteTask(id),
      );
    }
  }

  Future<void> _togglePin(
    String dayKey,
    _DayPinType type, {
    int imageIndex = 0,
  }) async {
    final current = _pins[dayKey];
    final remove =
        current != null &&
        current.type == type &&
        (type != _DayPinType.image || current.imageIndex == imageIndex);
    int? imageId;
    if (!remove && type == _DayPinType.image) {
      final serverImages = _extractNoteImages(
        _calendarDays[dayKey] ?? const <String, dynamic>{},
      );
      if (imageIndex < 0 || imageIndex >= serverImages.length) {
        showAppFeedbackSnackBar(
          context,
          message: 'Save this image before pinning it.',
          tone: AppFeedbackTone.info,
        );
        return;
      }
      imageId = (serverImages[imageIndex]['id'] as num?)?.toInt();
      if (imageId == null) {
        showAppFeedbackSnackBar(
          context,
          message: 'Save this image before pinning it.',
          tone: AppFeedbackTone.info,
        );
        return;
      }
    }

    final previousPins = Map<String, _DayPin>.from(_pins);
    setState(() {
      if (remove) {
        _pins.remove(dayKey);
      } else {
        _pins[dayKey] = _DayPin(type: type, imageIndex: imageIndex);
      }
    });

    try {
      if (remove) {
        await widget.api.deleteCalendarPin(date: dayKey);
      } else {
        await widget.api.saveCalendarPin(
          date: dayKey,
          type: switch (type) {
            _DayPinType.image => 'image',
            _DayPinType.note => 'note',
            _DayPinType.task => 'task',
          },
          imageId: imageId,
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pins
          ..clear()
          ..addAll(previousPins);
      });
      _showRetrySnackBar(
        friendlyErrorMessage(error, fallback: 'Could not update day pin.'),
        () => _togglePin(dayKey, type, imageIndex: imageIndex),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const AnimatedSwitcher(
        duration: Duration(milliseconds: 320),
        child: CalendarSkeletonLoader(key: ValueKey('calendar-skeleton')),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 36, color: _mute),
              const SizedBox(height: 10),
              Text(
                friendlyErrorMessage(
                  _error!,
                  fallback: 'Could not load calendar data.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _mute),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _loadMonth(showLoading: true),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ValueListenableBuilder<JsonMap>(
      valueListenable: _dataNotifier,
      builder: (context, data, _) {
        final calendarDays = _daysFromData(data);
        final summary = Map<String, dynamic>.from(
          data['summary'] as Map? ?? const {},
        );
        final entriesStat = summary['entries'] ?? summary['completed'] ?? 0;
        final presentStat = summary['days_present'] ?? 0;
        final tasksStat = summary['open_tasks'] ?? summary['pending'] ?? 0;

        final selectedKey = _dateKey(_selectedDate);
        final selectedDayInfo =
            calendarDays[selectedKey] ?? const <String, dynamic>{};
        final selectedImages = _imagesForDay(selectedDayInfo);
        final safeImageIdx = selectedImages.isEmpty
            ? 0
            : _activeImageIdx.clamp(0, selectedImages.length - 1);

        final inspector = _SelectedDayInspectorCard(
          api: widget.api,
          date: _selectedDate,
          dayInfo: selectedDayInfo,
          images: selectedImages,
          activeImageIdx: safeImageIdx,
          selectedImageIndices: _selectedImageIndices,
          pin: _pins[selectedKey],
          noteController: _noteController,
          taskController: _taskController,
          savingNote: _savingNote,
          addingTask: _addingTask,
          deletingImages: _deletingImages,
          onPrevHeroImage: () => setState(() {
            _activeImageIdx =
                (safeImageIdx - 1 + selectedImages.length) %
                selectedImages.length;
          }),
          onNextHeroImage: () => setState(() {
            _activeImageIdx = (safeImageIdx + 1) % selectedImages.length;
          }),
          onTapHeroPreview: () {
            if (selectedImages.isNotEmpty) {
              _showImagePreview(context, selectedImages[safeImageIdx]);
            }
          },
          onPinHero: () => _togglePin(
            selectedKey,
            _DayPinType.image,
            imageIndex: safeImageIdx,
          ),
          onPinNote: () => _togglePin(selectedKey, _DayPinType.note),
          onPinTask: () => _togglePin(selectedKey, _DayPinType.task),
          onSaveNote: _saveNote,
          onUploadImages: () => _pickImages(selectedImages.length),
          onToggleSelectAll: (checked) => setState(() {
            _selectedImageIndices.clear();
            if (checked) {
              for (var i = 0; i < selectedImages.length; i++) {
                _selectedImageIndices.add(i);
              }
            }
          }),
          onDeleteSelected: () => _deleteSelectedImages(selectedImages),
          onPickGridImage: (idx) => setState(() => _activeImageIdx = idx),
          onToggleGridSelect: (idx, checked) => setState(() {
            if (checked) {
              _selectedImageIndices.add(idx);
            } else {
              _selectedImageIndices.remove(idx);
            }
          }),
          onPinGridImage: (idx) {
            setState(() => _activeImageIdx = idx);
            _togglePin(selectedKey, _DayPinType.image, imageIndex: idx);
          },
          onDeleteGridImage: (idx) => _deleteSingleImage(selectedImages[idx]),
          onToggleTask: _toggleTask,
          onDeleteTask: _deleteTask,
          onAddTask: _addTask,
          format: _format,
          onFormatChanged: _setFormat,
          editingTaskId: _editingTaskId,
          editTaskController: _editTaskController,
          updatingTask: _updatingTask,
          onStartTaskEdit: _startTaskEdit,
          onCancelTaskEdit: _cancelTaskEdit,
          onSaveTaskEdit: _saveTaskEdit,
          onReload: () => _loadMonth(showLoading: false, syncNoteInput: false),
          onTasksChanged: widget.onTasksChanged,
        );

        final topInset = MediaQuery.paddingOf(context).top;
        return ColoredBox(
          color: _card,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: CustomScrollView(
              key: const PageStorageKey('calendar'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: ColoredBox(
                    color: _blue,
                    child: Stack(
                      children: [
                        if (_refreshingMonth)
                          Positioned(
                            top: topInset,
                            left: 0,
                            right: 0,
                            child: LinearProgressIndicator(
                              minHeight: 2,
                              backgroundColor: Colors.transparent,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            topInset + 20,
                            20,
                            16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _CalendarHeroCard(
                                monthLabel: _formatMonth(_month),
                                entriesCount: '$entriesStat',
                                presentCount: '$presentStat',
                                tasksCount: '$tasksStat',
                                profileInitial: widget.profileInitial,
                                profilePhotoUrl: widget.profilePhotoUrl,
                                api: widget.api,
                                unreadCount: widget.unreadCount,
                                onNotificationsTap: widget.onNotificationsTap,
                                onProfileTap: widget.onProfileTap,
                              ),
                              const SizedBox(height: 16),
                              _CalendarControlsRow(
                                format: _format,
                                onFormatChanged: _setFormat,
                                onToday: _goToToday,
                                onPrev: () => _stepCalendar(-1),
                                onNext: () => _stepCalendar(1),
                              ),
                              const SizedBox(height: 16),
                              AppleChoreographedItem(
                                activationEpoch: widget.activationEpoch,
                                order: 0,
                                startOffset: const Offset(0, -14),
                                startScale: 0.97,
                                child: _InteractiveCalendarCard(
                                  api: widget.api,
                                  month: _month,
                                  selectedDate: _selectedDate,
                                  format: _format,
                                  eventFilter: _eventFilter,
                                  calendarDays: calendarDays,
                                  pins: _pins,
                                  stripController: _stripController,
                                  slideDir: _slideDir,
                                  activationEpoch: widget.activationEpoch,
                                  onSelectDate: _selectDate,
                                  onSwipeStep: _stepCalendar,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 4,
                                runSpacing: 6,
                                children: [
                                  _CalendarFilterChip(
                                    key: const ValueKey('calendar-filter-All'),
                                    label: 'All',
                                    selected: _eventFilter == 'All',
                                    onTap: () =>
                                        setState(() => _eventFilter = 'All'),
                                    onBlueSurface: true,
                                  ),
                                  _CalendarFilterChip(
                                    key: const ValueKey(
                                      'calendar-filter-Logbook',
                                    ),
                                    label: 'Logbook',
                                    dotColor: Colors.white,
                                    selected: _eventFilter == 'Logbook',
                                    onTap: () => setState(
                                      () => _eventFilter = 'Logbook',
                                    ),
                                    onBlueSurface: true,
                                  ),
                                  _CalendarFilterChip(
                                    key: const ValueKey(
                                      'calendar-filter-Attendance',
                                    ),
                                    label: 'Attendance',
                                    dotColor: _greenContainer,
                                    selected: _eventFilter == 'Attendance',
                                    onTap: () => setState(
                                      () => _eventFilter = 'Attendance',
                                    ),
                                    onBlueSurface: true,
                                  ),
                                  _CalendarFilterChip(
                                    key: const ValueKey(
                                      'calendar-filter-Tasks',
                                    ),
                                    label: 'Tasks',
                                    dotColor: _warningDot,
                                    selected: _eventFilter == 'Tasks',
                                    onTap: () =>
                                        setState(() => _eventFilter = 'Tasks'),
                                    onBlueSurface: true,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Stack(
                    children: [
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 36,
                        child: ColoredBox(color: _blue),
                      ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        decoration: const BoxDecoration(
                          color: _card,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x240B1C30),
                              blurRadius: 30,
                              offset: Offset(0, -10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _setFormat(
                                  _format == _CalendarFormat.week
                                      ? _CalendarFormat.month
                                      : _CalendarFormat.week,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 4,
                                  ),
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: _line,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            AppleChoreographedItem(
                              activationEpoch: widget.activationEpoch,
                              order: 2,
                              startOffset: const Offset(0, 20),
                              startScale: 0.975,
                              child: inspector,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: MediaQuery.paddingOf(context).bottom + 112,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showImagePreview(BuildContext context, _CalImageItem image) =>
      showDialog<void>(
        context: context,
        barrierColor: Colors.black87,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.6,
                  maxScale: 4,
                  child: Center(
                    child: _CalImageRenderer(
                      api: widget.api,
                      image: image,
                      fit: BoxFit.contain,
                      lightPlaceholder: false,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                left: 8,
                right: 8,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        image.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close image',
                      onPressed: () => Navigator.pop(context),
                      color: Colors.white,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _CalendarHeroCard extends StatelessWidget {
  const _CalendarHeroCard({
    required this.monthLabel,
    required this.entriesCount,
    required this.presentCount,
    required this.tasksCount,
    required this.profileInitial,
    required this.unreadCount,
    required this.onNotificationsTap,
    required this.onProfileTap,
    this.profilePhotoUrl,
    this.api,
  });

  final String monthLabel;
  final String entriesCount;
  final String presentCount;
  final String tasksCount;
  final String profileInitial;
  final String? profilePhotoUrl;
  final MobileApi? api;
  final int unreadCount;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Text(
                  monthLabel,
                  key: ValueKey(monthLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Jost',
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$entriesCount entries · $presentCount present · $tasksCount tasks',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: onNotificationsTap,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                foregroundColor: Colors.white,
                fixedSize: const Size(36, 36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.notifications_outlined, size: 19),
            ),
            if (unreadCount > 0)
              Positioned(
                top: -3,
                right: -3,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: const BoxDecoration(
                    color: _error,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),
        InkWell(
          customBorder: const CircleBorder(),
          onTap: onProfileTap,
          child: StudentAvatar(
            initial: profileInitial,
            photoUrl: profilePhotoUrl,
            api: api,
            size: 36,
            backgroundColor: Colors.white,
            textColor: _blue,
            fontSize: 14,
            border: Border.all(color: Colors.white, width: 1.5),
          ),
        ),
      ],
    );
  }
}

class _CalendarControlsRow extends StatelessWidget {
  const _CalendarControlsRow({
    required this.format,
    required this.onFormatChanged,
    required this.onToday,
    required this.onPrev,
    required this.onNext,
  });

  final _CalendarFormat format;
  final ValueChanged<_CalendarFormat> onFormatChanged;
  final VoidCallback onToday;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: const Color(0x26000000),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _FormatTab(
                      key: const Key('calendar-view-Month'),
                      label: 'Month',
                      selected: format == _CalendarFormat.month,
                      onTap: () => onFormatChanged(_CalendarFormat.month),
                      onBlueSurface: true,
                    ),
                    _FormatTab(
                      key: const Key('calendar-view-Week'),
                      label: 'Week',
                      selected: format == _CalendarFormat.week,
                      onTap: () => onFormatChanged(_CalendarFormat.week),
                      onBlueSurface: true,
                    ),
                    _FormatTab(
                      key: const Key('calendar-view-Strip'),
                      label: 'Strip',
                      selected: format == _CalendarFormat.strip,
                      onTap: () => onFormatChanged(_CalendarFormat.strip),
                      onBlueSurface: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: onToday,
          borderRadius: BorderRadius.circular(999),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              'Today',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _HeroNavCircle(
          tooltip: 'Previous month',
          icon: Icons.chevron_left_rounded,
          onTap: onPrev,
          size: 32,
          iconSize: 20,
          backgroundColor: Colors.transparent,
        ),
        _HeroNavCircle(
          tooltip: 'Next month',
          icon: Icons.chevron_right_rounded,
          onTap: onNext,
          size: 32,
          iconSize: 20,
          backgroundColor: Colors.transparent,
        ),
      ],
    );
  }
}

class _HeroNavCircle extends StatelessWidget {
  const _HeroNavCircle({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.size = 28,
    this.iconSize = 16,
    this.backgroundColor = const Color(0x73000000),
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        fixedSize: Size(size, size),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, size: iconSize),
    );
  }
}

class _CalendarFilterChip extends StatelessWidget {
  const _CalendarFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
    this.onBlueSurface = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;
  final bool onBlueSurface;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: onBlueSurface
          ? selected
                ? Colors.white.withValues(alpha: 0.20)
                : Colors.transparent
          : selected
          ? _blue
          : _card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: onBlueSurface || selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.7)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: onBlueSurface
                      ? Colors.white.withValues(alpha: selected ? 1.0 : 0.90)
                      : selected
                      ? Colors.white
                      : _mute,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InteractiveCalendarCard extends StatelessWidget {
  const _InteractiveCalendarCard({
    required this.api,
    required this.month,
    required this.selectedDate,
    required this.format,
    required this.eventFilter,
    required this.calendarDays,
    required this.pins,
    required this.stripController,
    required this.slideDir,
    required this.onSelectDate,
    required this.onSwipeStep,
    this.activationEpoch = 0,
  });

  final MobileApi api;
  final DateTime month;
  final DateTime selectedDate;
  final _CalendarFormat format;
  final String eventFilter;
  final Map<String, JsonMap> calendarDays;
  final Map<String, _DayPin> pins;
  final ScrollController stripController;
  final int slideDir;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<int> onSwipeStep;
  final int activationEpoch;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final firstOffset = DateTime(month.year, month.month, 1).weekday - 1;
    final prevMonthDays = DateTime(month.year, month.month, 0).day;
    final totalCells = ((firstOffset + daysInMonth + 6) ~/ 7) * 7;

    final allCells = List.generate(totalCells, (index) {
      final dayNumber = index - firstOffset + 1;
      if (dayNumber < 1) {
        return (date: null, mutedLabel: '${prevMonthDays + dayNumber}');
      }
      if (dayNumber > daysInMonth) {
        return (date: null, mutedLabel: '${dayNumber - daysInMonth}');
      }
      return (
        date: DateTime(month.year, month.month, dayNumber),
        mutedLabel: null,
      );
    });

    final visibleCells = format == _CalendarFormat.week
        ? (() {
            final selDay =
                (selectedDate.year == month.year &&
                    selectedDate.month == month.month)
                ? selectedDate.day
                : 1;
            final selIdx = firstOffset + selDay - 1;
            final rowStart = (selIdx ~/ 7) * 7;
            return allCells.sublist(rowStart, rowStart + 7);
          })()
        : allCells;

    return AnimatedSize(
      duration: const Duration(milliseconds: 380),
      curve: const Cubic(0.22, 1, 0.36, 1),
      alignment: Alignment.topCenter,
      child: Column(
        key: ValueKey(format),
        children: [
          if (format == _CalendarFormat.strip)
            SizedBox(
              height: 74,
              child: ListView.separated(
                controller: stripController,
                scrollDirection: Axis.horizontal,
                itemCount: daysInMonth,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final date = DateTime(month.year, month.month, index + 1);
                  final key = _dateKey(date);
                  final dayInfo =
                      calendarDays[key] ?? const <String, dynamic>{};
                  final isToday = _sameDay(date, DateTime.now());
                  final isSelected = _sameDay(date, selectedDate);
                  return _StripDayCard(
                    date: date,
                    isToday: isToday,
                    isSelected: isSelected,
                    dots: _buildDayDots(
                      date,
                      dayInfo,
                      eventFilter,
                      onBlueSurface: !isSelected,
                      onWhiteSurface: isSelected,
                    ),
                    onTap: () => onSelectDate(date),
                  );
                },
              ),
            )
          else ...[
            Row(
              children: [
                for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            GestureDetector(
              onHorizontalDragEnd: (details) {
                final v = details.primaryVelocity ?? 0;
                if (v.abs() > 180) {
                  onSwipeStep(v < 0 ? 1 : -1);
                }
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: const Cubic(0.22, 1.0, 0.36, 1.0),
                transitionBuilder: (child, anim) {
                  final offset = Offset(slideDir >= 0 ? 0.08 : -0.08, 0);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: offset,
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: GridView.builder(
                  key: ValueKey(
                    '${month.year}-${month.month}-${format.name}-${format == _CalendarFormat.week ? ((selectedDate.day + DateTime(month.year, month.month, 1).weekday - 2) ~/ 7) : 0}',
                  ),
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visibleCells.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 0,
                    mainAxisExtent: 48,
                  ),
                  itemBuilder: (context, index) {
                    final cell = visibleCells[index];
                    final date = cell.date;
                    final rowIndex = index ~/ 7;
                    Widget cellWidget;
                    if (date == null) {
                      cellWidget = Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Center(
                              child: Text(
                                cell.mutedLabel ?? '',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.40),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    } else {
                      final key = _dateKey(date);
                      final dayInfo =
                          calendarDays[key] ?? const <String, dynamic>{};
                      final isToday = _sameDay(date, DateTime.now());
                      final isSelected = _sameDay(date, selectedDate);
                      final pin = pins[key];
                      final images = _extractNoteImages(dayInfo);

                      cellWidget = _CalendarGridCell(
                        api: api,
                        date: date,
                        isToday: isToday,
                        isSelected: isSelected,
                        pin: pin,
                        images: images,
                        dots: _buildDayDots(
                          date,
                          dayInfo,
                          eventFilter,
                          onBlueSurface: true,
                        ),
                        onTap: () => onSelectDate(date),
                      );
                    }
                    return AppleChoreographedItem(
                      activationEpoch: activationEpoch,
                      order: rowIndex,
                      startOffset: const Offset(0, 10),
                      startScale: 0.96,
                      stagger: const Duration(milliseconds: 24),
                      duration: const Duration(milliseconds: 260),
                      child: cellWidget,
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FormatTab extends StatelessWidget {
  const _FormatTab({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onBlueSurface,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool onBlueSurface;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? (onBlueSurface ? Colors.white.withValues(alpha: 0.25) : _card)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              color: onBlueSurface
                  ? Colors.white.withValues(alpha: selected ? 1.0 : 0.90)
                  : selected
                  ? _blue
                  : _mute,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _StripDayCard extends StatelessWidget {
  const _StripDayCard({
    required this.date,
    required this.isToday,
    required this.isSelected,
    required this.dots,
    required this.onTap,
  });

  final DateTime date;
  final bool isToday;
  final bool isSelected;
  final List<Widget> dots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? Colors.white
          : isToday
          ? Colors.white.withValues(alpha: 0.20)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      elevation: isSelected ? 4 : 0,
      shadowColor: const Color(0x260B1C30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 48,
          height: 70,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _shortWeekday(date.weekday),
                  style: TextStyle(
                    color: isSelected
                        ? _blue.withValues(alpha: 0.75)
                        : Colors.white.withValues(alpha: 0.80),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${date.day}',
                  style: TextStyle(
                    color: isSelected ? _blue : Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: dots,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarGridCell extends StatelessWidget {
  const _CalendarGridCell({
    required this.api,
    required this.date,
    required this.isToday,
    required this.isSelected,
    required this.pin,
    required this.images,
    required this.dots,
    required this.onTap,
  });

  final MobileApi api;
  final DateTime date;
  final bool isToday;
  final bool isSelected;
  final _DayPin? pin;
  final List<JsonMap> images;
  final List<Widget> dots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasPinnedImage =
        pin != null &&
        pin!.type == _DayPinType.image &&
        pin!.imageIndex < images.length;
    final hasPinnedMarker =
        pin != null &&
        (pin!.type == _DayPinType.note || pin!.type == _DayPinType.task);

    Widget circle;
    if (hasPinnedImage) {
      final pImg = images[pin!.imageIndex];
      circle = Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.4),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: ClipOval(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _CalImageRenderer(
                api: api,
                image: _CalImageItem(
                  id: pImg['id'] as int?,
                  name: pImg['name'] as String? ?? 'Image',
                  url: pImg['url'] as String? ?? '',
                ),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
              ColoredBox(color: Colors.black.withValues(alpha: 0.65)),
              Center(
                child: Text(
                  '${date.day}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      circle = SizedBox(
        width: 36,
        height: 36,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? _blueDeep : Colors.transparent,
                shape: BoxShape.circle,
                border: !isSelected && isToday
                    ? Border.all(
                        color: Colors.white.withValues(alpha: 0.80),
                        width: 1.5,
                      )
                    : null,
              ),
              child: Text(
                '${date.day}',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: (isSelected || isToday)
                      ? FontWeight.w600
                      : FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (hasPinnedMarker)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    pin!.type == _DayPinType.note
                        ? Icons.edit_note_rounded
                        : Icons.checklist_rounded,
                    size: 10,
                    color: _blue,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            circle,
            const SizedBox(height: 2),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: dots,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedDayInspectorCard extends StatelessWidget {
  const _SelectedDayInspectorCard({
    required this.api,
    required this.date,
    required this.dayInfo,
    required this.images,
    required this.activeImageIdx,
    required this.selectedImageIndices,
    required this.pin,
    required this.noteController,
    required this.taskController,
    required this.savingNote,
    required this.addingTask,
    required this.deletingImages,
    required this.onPrevHeroImage,
    required this.onNextHeroImage,
    required this.onTapHeroPreview,
    required this.onPinHero,
    required this.onPinNote,
    required this.onPinTask,
    required this.onSaveNote,
    required this.onUploadImages,
    required this.onToggleSelectAll,
    required this.onDeleteSelected,
    required this.onPickGridImage,
    required this.onToggleGridSelect,
    required this.onPinGridImage,
    required this.onDeleteGridImage,
    required this.onToggleTask,
    required this.onDeleteTask,
    required this.onAddTask,
    required this.format,
    required this.onFormatChanged,
    required this.editingTaskId,
    required this.editTaskController,
    required this.updatingTask,
    required this.onStartTaskEdit,
    required this.onCancelTaskEdit,
    required this.onSaveTaskEdit,
    required this.onReload,
    this.onTasksChanged,
  });

  final MobileApi api;
  final DateTime date;
  final JsonMap dayInfo;
  final List<_CalImageItem> images;
  final int activeImageIdx;
  final Set<int> selectedImageIndices;
  final _DayPin? pin;
  final TextEditingController noteController;
  final TextEditingController taskController;
  final bool savingNote;
  final bool addingTask;
  final bool deletingImages;
  final VoidCallback onPrevHeroImage;
  final VoidCallback onNextHeroImage;
  final VoidCallback onTapHeroPreview;
  final VoidCallback onPinHero;
  final VoidCallback onPinNote;
  final VoidCallback onPinTask;
  final VoidCallback onSaveNote;
  final VoidCallback onUploadImages;
  final ValueChanged<bool> onToggleSelectAll;
  final VoidCallback onDeleteSelected;
  final ValueChanged<int> onPickGridImage;
  final void Function(int idx, bool checked) onToggleGridSelect;
  final ValueChanged<int> onPinGridImage;
  final ValueChanged<int> onDeleteGridImage;
  final ValueChanged<int> onToggleTask;
  final ValueChanged<int> onDeleteTask;
  final VoidCallback onAddTask;
  final _CalendarFormat format;
  final ValueChanged<_CalendarFormat> onFormatChanged;
  final int? editingTaskId;
  final TextEditingController editTaskController;
  final bool updatingTask;
  final void Function(int id, String title) onStartTaskEdit;
  final VoidCallback onCancelTaskEdit;
  final ValueChanged<int> onSaveTaskEdit;
  final Future<void> Function() onReload;
  final VoidCallback? onTasksChanged;

  @override
  Widget build(BuildContext context) {
    final isToday = _sameDay(date, DateTime.now());
    final isStrip = format == _CalendarFormat.strip;
    final logs = dayInfo['logs'] as List<dynamic>? ?? const [];
    final tasks = dayInfo['tasks'] as List<dynamic>? ?? const [];
    final attendance = dayInfo['attendance'] as Map?;

    final isImgPinned =
        pin?.type == _DayPinType.image &&
        pin?.imageIndex == activeImageIdx &&
        images.isNotEmpty;
    final isNotePinned = pin?.type == _DayPinType.note;
    final isTaskPinned = pin?.type == _DayPinType.task;

    final logSummary = logs.isEmpty
        ? 'No logbook entry for this date.'
        : logs
              .map((item) {
                final m = item as Map;
                final title = m['title'] ?? 'Entry';
                final summary = (m['summary'] as String? ?? '').trim();
                return summary.isEmpty ? '$title' : '$title · $summary';
              })
              .join('\n');

    final attSummary = attendance == null
        ? 'No attendance record for this day.'
        : '${attendance['status'] ?? 'Present'}'
              '${attendance['in'] != null ? ' · Clock in ${attendance['in']}' : ''}'
              '${attendance['out'] != null ? ' · Out ${attendance['out']}' : ''}';

    final rawNote = dayInfo['note'];
    final existingNoteBody = rawNote is Map
        ? (rawNote['body'] as String? ?? '').trim()
        : (rawNote as String? ?? '').trim();
    final stripNotes =
        (dayInfo['timeline'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => item['kind'] == 'note')
            .toList()
          ..sort(
            (a, b) => (a['start'] as String? ?? '').compareTo(
              b['start'] as String? ?? '',
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      _formatStripDate(date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontFamily: 'Jost',
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _warningContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Today',
                        style: TextStyle(
                          color: _onWarningContainer,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            TextButton.icon(
              key: const Key('calendar-sheet-toggle-format'),
              onPressed: () => onFormatChanged(
                format == _CalendarFormat.week
                    ? _CalendarFormat.month
                    : _CalendarFormat.week,
              ),
              icon: Icon(
                format == _CalendarFormat.week
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_up_rounded,
                size: 16,
              ),
              label: Text(
                format == _CalendarFormat.week ? 'Month' : 'Week',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: _blue,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        if (isStrip) ...[
          const SizedBox(height: 16),
          _CalendarTimelineSection(
            key: ValueKey('calendar-timeline-${_dateKey(date)}'),
            api: api,
            date: date,
            noteBody: existingNoteBody,
            items: dayInfo['timeline'] as List<dynamic>? ?? const [],
            images: images,
            onReload: onReload,
            onTasksChanged: onTasksChanged,
          ),
        ] else ...[
          const SizedBox(height: 16),
          _buildStatusCard(
            logSummary: logSummary,
            attSummary: attSummary,
            attendance: attendance,
          ),
          const SizedBox(height: 20),
          _buildAttachmentsSection(isImgPinned: isImgPinned),
          const SizedBox(height: 20),
          _buildNotesSection(
            isNotePinned: isNotePinned,
            stripNotes: stripNotes,
          ),
          const SizedBox(height: 20),
          _buildTasksSection(tasks: tasks, isTaskPinned: isTaskPinned),
        ],
      ],
    );
  }

  Widget _buildStatusCard({
    required String logSummary,
    required String attSummary,
    required Map? attendance,
  }) {
    final clockIn = attendance?['in'] as String?;
    final clockOut = attendance?['out'] as String?;
    return Container(
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.menu_book_rounded,
                    size: 19,
                    color: _blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Logbook',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        logSummary,
                        style: const TextStyle(
                          color: _mute,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: _line.withValues(alpha: 0.4)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _green.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: _green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            const Text(
                              'Attendance',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (clockIn != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _greenContainer.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 13,
                                      color: _onGreenContainer,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$clockIn – ${clockOut ?? '--:--'}',
                                      style: const TextStyle(
                                        color: _onGreenContainer,
                                        fontFamily: 'SourceCodePro',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        attSummary,
                        style: const TextStyle(
                          color: _mute,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentsSection({required bool isImgPinned}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Attachments ',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    TextSpan(
                      text: '(${images.length}/5 max)',
                      style: const TextStyle(
                        color: _mute,
                        fontWeight: FontWeight.w400,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Material(
              color: _blue.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: images.length >= 5 ? null : onUploadImages,
                borderRadius: BorderRadius.circular(999),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 16,
                        color: _blue,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Upload',
                        style: TextStyle(
                          color: _blue,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 144,
          decoration: BoxDecoration(
            color: _surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: images.isEmpty
              ? InkWell(
                  onTap: onUploadImages,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 24,
                          color: _blue.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'No images for this day',
                          style: TextStyle(
                            color: _mute,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: onTapHeroPreview,
                      child: _CalImageRenderer(
                        api: api,
                        image: images[activeImageIdx],
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 28, 10, 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.6),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${activeImageIdx + 1} / ${images.length} · ${images[activeImageIdx].name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _PinPillButton(
                              pinned: isImgPinned,
                              darkSurface: true,
                              onTap: onPinHero,
                            ),
                            if (images.length > 1) ...[
                              const SizedBox(width: 4),
                              _HeroNavCircle(
                                tooltip: 'Previous image',
                                icon: Icons.chevron_left_rounded,
                                onTap: onPrevHeroImage,
                              ),
                              const SizedBox(width: 4),
                              _HeroNavCircle(
                                tooltip: 'Next image',
                                icon: Icons.chevron_right_rounded,
                                onTap: onNextHeroImage,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        if (images.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Checkbox(
                value:
                    selectedImageIndices.length == images.length &&
                    images.isNotEmpty,
                onChanged: (v) => onToggleSelectAll(v == true),
                visualDensity: VisualDensity.compact,
              ),
              const Text(
                'Select all',
                style: TextStyle(
                  color: _mute,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: selectedImageIndices.isEmpty || deletingImages
                    ? null
                    : onDeleteSelected,
                style: TextButton.styleFrom(
                  foregroundColor: _error,
                  backgroundColor: selectedImageIndices.isEmpty
                      ? Colors.transparent
                      : _redContainer.withValues(alpha: 0.6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  deletingImages
                      ? 'Deleting…'
                      : selectedImageIndices.isEmpty
                      ? 'Delete selected'
                      : 'Delete selected (${selectedImageIndices.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: images.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.3,
            ),
            itemBuilder: (context, idx) {
              final item = images[idx];
              final isHero = idx == activeImageIdx;
              final isChecked = selectedImageIndices.contains(idx);
              final isPinned =
                  pin?.type == _DayPinType.image && pin?.imageIndex == idx;

              return Container(
                decoration: BoxDecoration(
                  color: _surfaceLow,
                  borderRadius: BorderRadius.circular(12),
                  border: isHero ? Border.all(color: _blue, width: 2) : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: () => onPickGridImage(idx),
                      child: _CalImageRenderer(
                        api: api,
                        image: item,
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Checkbox(
                          value: isChecked,
                          onChanged: (v) => onToggleGridSelect(idx, v == true),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: InkWell(
                        onTap: () => onDeleteGridImage(idx),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: _ink,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: InkWell(
                        onTap: () => onPinGridImage(idx),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: isPinned
                                ? _blue
                                : Colors.black.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.push_pin_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildNotesSection({
    required bool isNotePinned,
    required List<JsonMap> stripNotes,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Notes',
                style: TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _PinPillButton(pinned: isNotePinned, onTap: onPinNote),
            const SizedBox(width: 6),
            FilledButton(
              onPressed: savingNote ? null : onSaveNote,
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                shape: const StadiumBorder(),
              ),
              child: Text(
                savingNote ? 'Saving…' : 'Save',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          key: const Key('calendar-notes-card'),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stripNotes.isNotEmpty) ...[
                InkWell(
                  onTap: () => onFormatChanged(_CalendarFormat.strip),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < stripNotes.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _buildStripNoteBullet(stripNotes[i]),
                        ],
                      ],
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 14,
                  endIndent: 14,
                  color: _line.withValues(alpha: 0.45),
                ),
              ],
              TextField(
                key: const Key('calendar-note-field'),
                controller: noteController,
                minLines: stripNotes.isEmpty ? 3 : 2,
                maxLines: 5,
                maxLength: 5000,
                decoration: InputDecoration(
                  hintText: stripNotes.isEmpty
                      ? 'What did you work on today?'
                      : 'Add more notes for today...',
                  hintStyle: TextStyle(color: _mute.withValues(alpha: 0.7)),
                  counterText: '',
                  filled: true,
                  fillColor: _surfaceLow,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: stripNotes.isEmpty
                        ? BorderRadius.circular(16)
                        : const BorderRadius.vertical(
                            bottom: Radius.circular(16),
                          ),
                    borderSide: const BorderSide(color: _blue, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStripNoteBullet(JsonMap item) {
    final title = (item['title'] as String? ?? '').trim();
    final body = (item['body'] as String? ?? '').trim();
    final start = item['start'] as String? ?? '';
    final end = item['end'] as String? ?? '';
    final timeRange = start.isNotEmpty
        ? '${_formatTime12(start)}${end.isNotEmpty ? ' – ${_formatTime12(end)}' : ''}'
        : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: _purple,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  Text(
                    title.isEmpty ? 'Note' : title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (timeRange.isNotEmpty)
                    Text(
                      timeRange,
                      style: const TextStyle(
                        color: _mute,
                        fontSize: 11,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  body,
                  textAlign: TextAlign.justify,
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTasksSection({
    required List<dynamic> tasks,
    required bool isTaskPinned,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Tasks ',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    TextSpan(
                      text:
                          '${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'}',
                      style: const TextStyle(
                        color: _mute,
                        fontWeight: FontWeight.w400,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _PinPillButton(pinned: isTaskPinned, onTap: onPinTask),
          ],
        ),
        const SizedBox(height: 6),
        if (tasks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No tasks yet. Add one below.',
              style: TextStyle(color: _mute, fontSize: 14),
            ),
          )
        else
          for (var i = 0; i < tasks.length; i++)
            Builder(
              builder: (context) {
                final task = Map<String, dynamic>.from(tasks[i] as Map);
                final id = task['id'];
                final title = task['title'] as String? ?? 'Task';
                final done = task['done'] == true;
                final canEdit = id is int && task['assigned'] != true;
                final isEditing = id is int && id == editingTaskId;
                return Column(
                  children: [
                    if (i > 0)
                      Divider(height: 1, color: _line.withValues(alpha: 0.4)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          if (isEditing) ...[
                            Expanded(
                              child: TextField(
                                key: Key('calendar-task-edit-$id'),
                                controller: editTaskController,
                                autofocus: true,
                                onSubmitted: (_) => onSaveTaskEdit(id),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'Task title',
                                  filled: true,
                                  fillColor: _surfaceLow,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(999),
                                    borderSide: const BorderSide(color: _blue),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(999),
                                    borderSide: const BorderSide(color: _blue),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Save task',
                              onPressed: updatingTask
                                  ? null
                                  : () => onSaveTaskEdit(id),
                              style: IconButton.styleFrom(
                                backgroundColor: _blue,
                                foregroundColor: Colors.white,
                                fixedSize: const Size(34, 34),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.check_rounded, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Cancel task edit',
                              onPressed: updatingTask ? null : onCancelTaskEdit,
                              style: IconButton.styleFrom(
                                foregroundColor: _mute,
                                fixedSize: const Size(34, 34),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ] else ...[
                            Checkbox(
                              value: done,
                              onChanged: id is int
                                  ? (_) => onToggleTask(id)
                                  : null,
                              shape: const CircleBorder(),
                              activeColor: _blue,
                              visualDensity: VisualDensity.compact,
                            ),
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  color: done
                                      ? _ink.withValues(alpha: 0.6)
                                      : _ink,
                                  fontSize: 14,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                            if (canEdit)
                              IconButton(
                                tooltip: 'Edit task',
                                onPressed: () => onStartTaskEdit(id, title),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: _mute,
                                ),
                              ),
                            if (canEdit)
                              IconButton(
                                tooltip: 'Delete task',
                                onPressed: () => onDeleteTask(id),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: _mute,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('calendar-task-input'),
                controller: taskController,
                onSubmitted: (_) => onAddTask(),
                decoration: InputDecoration(
                  hintText: 'Add a task for this date',
                  hintStyle: TextStyle(color: _mute.withValues(alpha: 0.7)),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  filled: true,
                  fillColor: _surfaceLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: _blue, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const Key('calendar-add-task'),
              tooltip: 'Add task',
              onPressed: addingTask ? null : onAddTask,
              style: IconButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                fixedSize: const Size(40, 40),
                padding: EdgeInsets.zero,
              ),
              icon: addingTask
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 20),
            ),
          ],
        ),
      ],
    );
  }
}

class _CalendarTimelineSection extends StatefulWidget {
  const _CalendarTimelineSection({
    required this.api,
    required this.date,
    this.noteBody = '',
    required this.items,
    required this.images,
    required this.onReload,
    this.onTasksChanged,
    super.key,
  });

  final MobileApi api;
  final DateTime date;
  final String noteBody;
  final List<dynamic> items;
  final List<_CalImageItem> images;
  final Future<void> Function() onReload;
  final VoidCallback? onTasksChanged;

  @override
  State<_CalendarTimelineSection> createState() =>
      _CalendarTimelineSectionState();
}

class _CalendarTimelineSectionState extends State<_CalendarTimelineSection> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  List<JsonMap> _optimisticItems = [];
  bool _composerOpen = false;
  bool _saving = false;
  int? _editingId;
  int? _selectedImageId;
  XFile? _pendingImageFile;
  Uint8List? _pendingImageBytes;
  String _kind = 'note';
  late TimeOfDay _start;
  late TimeOfDay _end;

  (TimeOfDay, TimeOfDay) _defaultTimeWindow() {
    final now = TimeOfDay.now();
    final startMins = now.hour * 60 + now.minute;
    if (startMins >= 23 * 60 + 59) {
      return (
        const TimeOfDay(hour: 22, minute: 59),
        const TimeOfDay(hour: 23, minute: 59),
      );
    }
    final endMins = (startMins + 60).clamp(startMins + 1, 23 * 60 + 59);
    return (now, TimeOfDay(hour: endMins ~/ 60, minute: endMins % 60));
  }

  @override
  void initState() {
    super.initState();
    final (start, end) = _defaultTimeWindow();
    _start = start;
    _end = end;
    _syncItemsFromWidget();
  }

  @override
  void didUpdateWidget(covariant _CalendarTimelineSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items)) {
      _syncItemsFromWidget();
    }
  }

  void _syncItemsFromWidget() {
    _optimisticItems = widget.items
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  List<JsonMap> get _sortedItems {
    final items = _optimisticItems
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    items.sort(
      (a, b) =>
          (a['start'] as String? ?? '').compareTo(b['start'] as String? ?? ''),
    );
    return items;
  }

  int _minutes(String? value) {
    if (value == null) return 0;
    final parts = value.split(':');
    if (parts.length != 2) return 0;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return 0;
    return hour * 60 + minute;
  }

  TimeOfDay _parseTime(Object? value, TimeOfDay fallback) {
    if (value is! String) return fallback;
    final parts = value.split(':');
    if (parts.length != 2) return fallback;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return fallback;
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  String _formatHourLabel(String? value) {
    final hour = _minutes(value) ~/ 60;
    final period = hour >= 12 ? 'PM' : 'AM';
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$hour12 $period';
  }

  bool _overlaps(JsonMap item, int index, List<JsonMap> items) {
    if ((item['kind'] as String? ?? 'note') != 'task') return false;
    final start = _minutes(item['start'] as String?);
    final end = _minutes(item['end'] as String?);
    for (var otherIndex = 0; otherIndex < items.length; otherIndex++) {
      if (otherIndex == index) continue;
      final other = items[otherIndex];
      if ((other['kind'] as String? ?? 'note') != 'task') continue;
      final otherStart = _minutes(other['start'] as String?);
      final otherEnd = _minutes(other['end'] as String?);
      if (start < otherEnd && otherStart < end) return true;
    }
    return false;
  }

  void _resetComposer() {
    _titleController.clear();
    _bodyController.clear();
    _editingId = null;
    _selectedImageId = null;
    _pendingImageFile = null;
    _pendingImageBytes = null;
    _kind = 'note';
    final (start, end) = _defaultTimeWindow();
    _start = start;
    _end = end;
  }

  void _openComposer() {
    setState(() {
      _resetComposer();
      _composerOpen = true;
    });
  }

  void _editItem(JsonMap item) {
    final image = item['image'];
    setState(() {
      _editingId = (item['id'] as num?)?.toInt();
      _kind = item['kind'] as String? ?? 'note';
      _titleController.text = item['title'] as String? ?? '';
      _bodyController.text = item['body'] as String? ?? '';
      _start = _parseTime(item['start'], _start);
      _end = _parseTime(item['end'], _end);
      _selectedImageId = image is Map ? (image['id'] as num?)?.toInt() : null;
      _pendingImageFile = null;
      _pendingImageBytes = null;
      _composerOpen = true;
    });
  }

  Future<void> _selectLocalImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 10 * 1024 * 1024) {
        showAppFeedbackSnackBar(
          context,
          message: '${picked.name} is larger than 10 MB.',
          tone: AppFeedbackTone.warning,
        );
        return;
      }
      setState(() {
        _pendingImageFile = picked;
        _pendingImageBytes = bytes;
        _selectedImageId = null;
      });
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not read selected image.',
        ),
        tone: AppFeedbackTone.error,
      );
    }
  }

  Future<void> _pickImage() async {
    final hasAttached = _pendingImageBytes != null || _selectedImageId != null;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          key: const Key('calendar-schedule-image-sheet'),
          shrinkWrap: true,
          children: [
            ListTile(
              key: const Key('calendar-schedule-pick-gallery'),
              leading: const Icon(Icons.photo_library_outlined, color: _blue),
              title: const Text('Choose from photos'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              key: const Key('calendar-schedule-pick-camera'),
              leading: const Icon(Icons.photo_camera_outlined, color: _blue),
              title: const Text('Take photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            if (hasAttached)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Remove image'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'gallery') {
      await _selectLocalImage(ImageSource.gallery);
    } else if (action == 'camera') {
      await _selectLocalImage(ImageSource.camera);
    } else if (action == 'remove') {
      setState(() {
        _pendingImageFile = null;
        _pendingImageBytes = null;
        _selectedImageId = null;
      });
    }
  }

  Future<void> _chooseTime({required bool isStart}) async {
    final current = isStart ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _start = picked;
        final startMins = _start.hour * 60 + _start.minute;
        final endMins = _end.hour * 60 + _end.minute;
        if (endMins <= startMins) {
          final nextEnd = (startMins + 60).clamp(
            (startMins + 1).clamp(0, 23 * 60 + 59),
            23 * 60 + 59,
          );
          _end = TimeOfDay(hour: nextEnd ~/ 60, minute: nextEnd % 60);
        }
      } else {
        _end = picked;
      }
    });
  }

  void _showTimelineRetry(String message, VoidCallback onRetry) {
    if (!mounted) return;
    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.error,
        title: 'Could not save',
        message: sanitizeErrorText(message),
        onRetry: onRetry,
      ),
    );
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (_saving) return;
    if (title.isEmpty) {
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Check details',
          message: 'Enter a title for this schedule item.',
        ),
      );
      return;
    }
    if (_end.hour * 60 + _end.minute <= _start.hour * 60 + _start.minute) {
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Check details',
          message: 'End time must be after start time.',
        ),
      );
      return;
    }

    final date = _dateKey(widget.date);
    final kind = _kind;
    final body = _bodyController.text.trim();
    final startTime = _formatTime(_start);
    final endTime = _formatTime(_end);
    int? imageId = _selectedImageId;
    final pendingFile = _pendingImageFile;
    final pendingBytes = _pendingImageBytes;
    final editingId = _editingId;

    final previousItems = _optimisticItems
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final attached = widget.images
        .where((img) => img.id != null && img.id == imageId)
        .firstOrNull;
    final imagePayload = attached == null
        ? null
        : <String, dynamic>{
            'id': attached.id,
            'name': attached.name,
            'url': attached.url ?? '',
          };

    final nextItems = previousItems
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (editingId == null) {
      nextItems.add({
        'id': -DateTime.now().microsecondsSinceEpoch,
        'kind': kind,
        'title': title,
        'body': body,
        'start': startTime,
        'end': endTime,
        'done': false,
        'assigned': false,
        'image': imagePayload,
      });
    } else {
      for (final item in nextItems) {
        if ((item['id'] as num?)?.toInt() == editingId) {
          item['kind'] = kind;
          item['title'] = title;
          item['body'] = body;
          item['start'] = startTime;
          item['end'] = endTime;
          item['image'] = imagePayload;
        }
      }
    }

    setState(() {
      _optimisticItems = nextItems;
      _saving = true;
      _resetComposer();
      _composerOpen = false;
    });

    try {
      if (pendingFile != null && pendingBytes != null) {
        final uploadRes = await widget.api.saveCalendarNote(
          date: date,
          body: widget.noteBody,
          images: [pendingFile],
        );
        final note = uploadRes['note'];
        if (note is Map && note['images'] is List) {
          final rawImages = note['images'] as List;
          if (rawImages.isNotEmpty && rawImages.last is Map) {
            final lastImg = rawImages.last as Map;
            imageId = (lastImg['id'] as num?)?.toInt();
            final rawUrl = (lastImg['url'] as String? ?? '').trim();
            if (rawUrl.isNotEmpty) {
              final parsed = Uri.tryParse(rawUrl);
              final baseUri = Uri.tryParse(widget.api.serverUrl);
              final resolved =
                  (parsed != null && parsed.hasAuthority) || baseUri == null
                  ? rawUrl
                  : baseUri.resolve(rawUrl).toString();
              await ChatMediaCache.put(resolved, pendingBytes);
            }
          }
        }
      }
      if (!mounted) return;
      if (editingId == null) {
        await widget.api.createCalendarScheduleItem(
          date: date,
          kind: kind,
          title: title,
          body: body,
          startTime: startTime,
          endTime: endTime,
          imageId: imageId,
        );
      } else {
        await widget.api.updateCalendarScheduleItem(
          id: editingId,
          date: date,
          kind: kind,
          title: title,
          body: body,
          startTime: startTime,
          endTime: endTime,
          imageId: imageId,
        );
      }
      if (!mounted) return;
      if (kind == 'task') widget.onTasksChanged?.call();
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.success,
          title: 'Saved',
          message: 'Schedule item saved.',
          autoDismiss: true,
        ),
      );
      await widget.onReload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _optimisticItems = previousItems);
      _showTimelineRetry(
        friendlyErrorMessage(error, fallback: 'Could not save schedule item.'),
        () {
          _kind = kind;
          _titleController.text = title;
          _bodyController.text = body;
          _start = _parseTime(startTime, _start);
          _end = _parseTime(endTime, _end);
          _selectedImageId = imageId;
          _pendingImageFile = pendingFile;
          _pendingImageBytes = pendingBytes;
          _editingId = editingId;
          _save();
        },
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(JsonMap item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null) return;
    final previousItems = _optimisticItems
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
    setState(() {
      _optimisticItems = previousItems
          .where((entry) => (entry['id'] as num?)?.toInt() != id)
          .toList();
    });
    try {
      await widget.api.deleteCalendarScheduleItem(id);
      if (mounted) await widget.onReload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _optimisticItems = previousItems);
      _showTimelineRetry(
        friendlyErrorMessage(
          error,
          fallback: 'Could not remove schedule item.',
        ),
        () => _delete(item),
      );
    }
  }

  Future<void> _toggleTask(JsonMap item) async {
    final todoId = (item['todo_id'] as num?)?.toInt();
    if (todoId == null) return;
    final previousItems = _optimisticItems
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
    setState(() {
      _optimisticItems = previousItems.map((entry) {
        final copy = Map<String, dynamic>.from(entry);
        if ((copy['todo_id'] as num?)?.toInt() == todoId) {
          copy['done'] = copy['done'] != true;
        }
        return copy;
      }).toList();
    });
    try {
      await widget.api.toggleTask(todoId);
      if (!mounted) return;
      widget.onTasksChanged?.call();
      await widget.onReload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _optimisticItems = previousItems);
      _showTimelineRetry(
        friendlyErrorMessage(
          error,
          fallback: 'Could not update scheduled task.',
        ),
        () => _toggleTask(item),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _sortedItems;
    return GestureDetector(
      key: const Key('calendar-schedule-dismiss-area'),
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Column(
        key: const ValueKey('calendar-daily-schedule'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Daily schedule ',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text:
                            '${items.length} ${items.length == 1 ? 'item' : 'items'}',
                        style: const TextStyle(
                          color: _mute,
                          fontWeight: FontWeight.w400,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              FilledButton.icon(
                key: const Key('calendar-schedule-add'),
                onPressed: _openComposer,
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text(
                  'Add',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _composerOpen
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _buildComposer(),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _surfaceLow.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _line.withValues(alpha: 0.40)),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.event_note_rounded,
                    color: _blue.withValues(alpha: 0.7),
                    size: 26,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Nothing scheduled',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Add a note or task with a time to plan this day.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _mute, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            for (var index = 0; index < items.length; index++)
              _buildTimelineItem(items[index], index, items),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(JsonMap item, int index, List<JsonMap> items) {
    final kind = item['kind'] as String? ?? 'note';
    final isTask = kind == 'task';
    final done = item['done'] == true;
    final assigned = item['assigned'] == true;
    final todoId = (item['todo_id'] as num?)?.toInt();
    final image = item['image'];
    final imageItem = image is Map
        ? _CalImageItem(
            id: (image['id'] as num?)?.toInt(),
            name: image['name'] as String? ?? 'Image',
            url: image['url'] as String? ?? '',
          )
        : null;
    final overlap = _overlaps(item, index, items);
    final String start = item['start'] as String? ?? '';
    final String end = item['end'] as String? ?? '';
    final showHour = index == 0 || items[index - 1]['start'] != start;

    final statusBg = isTask
        ? (done
              ? _greenContainer.withValues(alpha: 0.7)
              : _blue.withValues(alpha: 0.10))
        : _purple.withValues(alpha: 0.10);
    final statusFg = isTask ? (done ? _onGreenContainer : _blue) : _purple;
    final statusLabel = isTask ? (done ? 'Done' : 'In progress') : 'Note';
    final timeRange =
        '${_formatTime12(start)}${end.isNotEmpty ? ' – ${_formatTime12(end)}' : ''}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 46,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                showHour ? _formatHourLabel(start) : '',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: _mute,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Material(
              color: _surfaceLow.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                onTap: isTask && assigned ? null : () => _editItem(item),
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: overlap
                          ? const Color(0xFFED9A55)
                          : _line.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isTask)
                            InkWell(
                              key: todoId == null
                                  ? null
                                  : Key('calendar-schedule-task-$todoId'),
                              onTap: todoId == null
                                  ? null
                                  : () => _toggleTask(item),
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: done ? _green : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: done
                                      ? null
                                      : Border.all(
                                          color: _blue.withValues(alpha: 0.6),
                                          width: 1.5,
                                        ),
                                ),
                                child: done
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: _purple,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  item['title'] as String? ?? 'Schedule item',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isTask && done
                                        ? _ink.withValues(alpha: 0.55)
                                        : _ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    decoration: isTask && done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if (overlap)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _warningContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Overlaps',
                                      style: TextStyle(
                                        color: _onWarningContainer,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    statusLabel,
                                    style: TextStyle(
                                      color: statusFg,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('calendar-schedule-edit-${item['id']}'),
                            tooltip: 'Edit schedule item',
                            onPressed: isTask && assigned
                                ? null
                                : () => _editItem(item),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: _mute,
                              size: 15,
                            ),
                          ),
                          IconButton(
                            key: Key('calendar-schedule-delete-${item['id']}'),
                            tooltip: 'Remove from schedule',
                            onPressed: () => _delete(item),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: _mute,
                              size: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Padding(
                        padding: const EdgeInsets.only(left: 28),
                        child: Text(
                          timeRange,
                          style: const TextStyle(
                            color: _mute,
                            fontSize: 11,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if ((item['body'] as String? ?? '')
                          .trim()
                          .isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Padding(
                          padding: const EdgeInsets.only(left: 28),
                          child: Text(
                            item['body'] as String,
                            textAlign: TextAlign.justify,
                            style: const TextStyle(
                              color: _mute,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                      if (imageItem != null) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.only(left: 28),
                          child: Container(
                            height: 96,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _line.withValues(alpha: 0.35),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _CalImageRenderer(
                              api: widget.api,
                              image: imageItem,
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _composerKindTab(String label, String value) {
    final active = _kind == value;
    return Material(
      color: active ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: active ? 1 : 0,
      shadowColor: const Color(0x140B1C30),
      child: InkWell(
        onTap: _saving ? null : () => setState(() => _kind = value),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: active ? _blue : _mute,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComposer() {
    final attachedImage = widget.images.where(
      (image) => image.id == _selectedImageId,
    );
    return Container(
      key: const Key('calendar-schedule-composer'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line.withValues(alpha: 0.40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: _surfaceContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _composerKindTab('Note', 'note'),
                    _composerKindTab('Task', 'task'),
                  ],
                ),
              ),
              const Spacer(),
              IconButton(
                key: const Key('calendar-schedule-close'),
                tooltip: 'Close composer',
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _resetComposer();
                        _composerOpen = false;
                      }),
                style: IconButton.styleFrom(
                  foregroundColor: _mute,
                  fixedSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('calendar-schedule-title'),
            controller: _titleController,
            maxLength: 150,
            decoration: InputDecoration(
              hintText: 'Title',
              hintStyle: TextStyle(color: _mute.withValues(alpha: 0.7)),
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _blue, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _timePickerTile(
                  'Starts',
                  _start,
                  const Key('calendar-schedule-start'),
                  () => _chooseTime(isStart: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _timePickerTile(
                  'Ends',
                  _end,
                  const Key('calendar-schedule-end'),
                  () => _chooseTime(isStart: false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('calendar-schedule-body'),
            controller: _bodyController,
            maxLines: 2,
            maxLength: 5000,
            decoration: InputDecoration(
              hintText: 'Details, progress, or what you did',
              hintStyle: TextStyle(color: _mute.withValues(alpha: 0.7)),
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _blue, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_pendingImageBytes != null || attachedImage.isNotEmpty) ...[
            SizedBox(
              key: const Key('calendar-schedule-image-preview'),
              width: 96,
              height: 96,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _pendingImageBytes != null
                        ? Image.memory(
                            _pendingImageBytes!,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          )
                        : _CalImageRenderer(
                            api: widget.api,
                            image: attachedImage.first,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          ),
                  ),
                  if (_pendingImageBytes != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _blue,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Pending',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: const Key('calendar-schedule-remove-image'),
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _pendingImageFile = null;
                                _pendingImageBytes = null;
                                _selectedImageId = null;
                              }),
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 22,
                          height: 22,
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              FilledButton.tonalIcon(
                key: const Key('calendar-schedule-image'),
                onPressed: _saving ? null : _pickImage,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _blue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                label: const Text(
                  'Image',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const Spacer(),
              FilledButton(
                key: const Key('calendar-schedule-save'),
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  _saving
                      ? 'Saving…'
                      : _editingId == null
                      ? 'Save'
                      : 'Update',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timePickerTile(
    String label,
    TimeOfDay time,
    Key key,
    VoidCallback onTap,
  ) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: _mute, fontSize: 11)),
            const SizedBox(height: 3),
            Text(
              _formatTime(time),
              style: const TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinPillButton extends StatelessWidget {
  const _PinPillButton({
    required this.pinned,
    required this.onTap,
    this.darkSurface = false,
  });

  final bool pinned;
  final VoidCallback onTap;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final bg = darkSurface
        ? (pinned ? Colors.white : Colors.black.withValues(alpha: 0.45))
        : (pinned ? _blue.withValues(alpha: 0.10) : Colors.transparent);
    final fg = darkSurface
        ? (pinned ? _blue : Colors.white)
        : (pinned ? _blue : _mute);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.push_pin_rounded, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              pinned ? 'Pinned' : 'Pin',
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalImageRenderer extends StatefulWidget {
  const _CalImageRenderer({
    required this.api,
    required this.image,
    required this.fit,
    this.alignment = Alignment.center,
    this.lightPlaceholder = true,
  });

  final MobileApi api;
  final _CalImageItem image;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final bool lightPlaceholder;

  @override
  State<_CalImageRenderer> createState() => _CalImageRendererState();
}

class _CalImageRendererState extends State<_CalImageRenderer> {
  Uint8List? _bytes;
  bool _failed = false;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _CalImageRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.url != widget.image.url ||
        oldWidget.image.cachedBytes != widget.image.cachedBytes ||
        oldWidget.image.localFile?.path != widget.image.localFile?.path) {
      _resolve();
    }
  }

  String _resolvedUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed);
    final baseUri = Uri.tryParse(widget.api.serverUrl);
    if ((parsed != null && parsed.hasAuthority) || baseUri == null) {
      return trimmed;
    }
    return baseUri.resolve(trimmed).toString();
  }

  void _resolve() {
    final image = widget.image;
    if (image.cachedBytes != null) {
      _bytes = image.cachedBytes;
      _failed = false;
      return;
    }
    if (image.localFile != null) {
      _bytes = null;
      _failed = false;
      final token = ++_loadToken;
      image.localFile!
          .readAsBytes()
          .then((data) {
            if (!mounted || token != _loadToken) return;
            setState(() => _bytes = data);
          })
          .catchError((_) {
            if (!mounted || token != _loadToken) return;
            setState(() => _failed = true);
          });
      return;
    }
    final resolved = _resolvedUrl(image.url ?? '');
    if (resolved.isEmpty) {
      _bytes = null;
      _failed = true;
      return;
    }
    final cached = ChatMediaCache.peek(resolved);
    if (cached != null) {
      _bytes = cached;
      _failed = false;
      return;
    }
    _bytes = null;
    _failed = false;
    final token = ++_loadToken;
    ChatMediaCache.getOrFetch(resolved, widget.api.attachmentBytes).then((
      data,
    ) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        if (data != null && data.isNotEmpty) {
          _bytes = data;
          _failed = false;
        } else {
          _failed = true;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      final decodeWidth = (MediaQuery.devicePixelRatioOf(context) * 320)
          .round()
          .clamp(256, 1024);
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        alignment: widget.alignment,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _broken(),
      );
    }
    if (_failed) return _broken();
    return _loadingBox();
  }

  Widget _loadingBox() => Container(
    color: widget.lightPlaceholder ? _surfaceLow : Colors.transparent,
    alignment: Alignment.center,
    child: const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );

  Widget _broken() => Container(
    color: widget.lightPlaceholder ? _surfaceLow : Colors.transparent,
    alignment: Alignment.center,
    child: Icon(
      Icons.broken_image_outlined,
      color: widget.lightPlaceholder ? _mute : Colors.white,
    ),
  );
}

List<Widget> _buildDayDots(
  DateTime date,
  JsonMap dayInfo,
  String eventFilter, {
  bool onBlueSurface = false,
  bool onWhiteSurface = false,
}) {
  final logItems = dayInfo['logs'] as List<dynamic>? ?? const [];
  final taskItems = dayInfo['tasks'] as List<dynamic>? ?? const [];
  final scheduleItems = dayInfo['timeline'] as List<dynamic>? ?? const [];
  final attendance = dayInfo['attendance'] as Map?;
  final noteBody = _extractNoteBody(dayInfo).trim();

  final hasLogs = logItems.isNotEmpty;
  final hasAttendance = attendance != null;
  final hasTasks =
      taskItems.isNotEmpty ||
      scheduleItems.any((item) => item is Map && item['kind'] == 'task');
  final hasNote =
      noteBody.isNotEmpty ||
      _extractNoteImages(dayInfo).isNotEmpty ||
      scheduleItems.any((item) => item is Map && item['kind'] == 'note');
  final keyStr = _dateKey(date);
  final logbookColor = onWhiteSurface
      ? _blue
      : onBlueSurface
      ? Colors.white
      : _blue;
  final attendanceColor = onWhiteSurface
      ? _green
      : onBlueSurface
      ? _dotAttendanceOnBlue
      : _green;
  final taskColor = onWhiteSurface
      ? _warning
      : onBlueSurface
      ? _dotTaskOnBlue
      : _purple;
  final noteColor = onWhiteSurface
      ? _purple
      : onBlueSurface
      ? _dotNoteOnBlue
      : _blueContainer;

  return [
    if (hasLogs && (eventFilter == 'All' || eventFilter == 'Logbook'))
      _CalendarDot(
        key: ValueKey('calendar-logbook-dot-$keyStr'),
        color: logbookColor,
      ),
    if (hasAttendance && (eventFilter == 'All' || eventFilter == 'Attendance'))
      _CalendarDot(
        key: ValueKey('calendar-attendance-dot-$keyStr'),
        color: attendanceColor,
      ),
    if (hasTasks && (eventFilter == 'All' || eventFilter == 'Tasks'))
      _CalendarDot(
        key: ValueKey('calendar-task-dot-$keyStr'),
        color: taskColor,
      ),
    if (hasNote && eventFilter == 'All') _CalendarDot(color: noteColor),
  ];
}

class _CalendarDot extends StatelessWidget {
  const _CalendarDot({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

String _extractNoteBody(JsonMap dayInfo) {
  final rawNote = dayInfo['note'];
  if (rawNote is String) return rawNote;
  if (rawNote is Map) return rawNote['body'] as String? ?? '';
  return '';
}

List<JsonMap> _extractNoteImages(JsonMap dayInfo) {
  final rawImages = dayInfo['images'];
  if (rawImages is List) {
    return rawImages
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  final rawNote = dayInfo['note'];
  if (rawNote is Map && rawNote['images'] is List) {
    return (rawNote['images'] as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  return const [];
}

bool _sameDay(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String _shortWeekday(int weekday) =>
    const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

String _formatMonth(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[date.month - 1]} ${date.year}';
}

String _formatLongDate(DateTime date) {
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

String _formatStripDate(DateTime date) {
  final dateWithYear = _formatLongDate(date);
  return dateWithYear.substring(0, dateWithYear.lastIndexOf(' '));
}

String _formatTime12(String? value) {
  if (value == null || !value.contains(':')) return value ?? '';
  final parts = value.split(':');
  final hour24 = int.tryParse(parts[0]);
  if (hour24 == null || parts.length < 2) return value;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = (hour24 % 12 == 0 ? 12 : hour24 % 12).toString().padLeft(
    2,
    '0',
  );
  return '$hour12:${parts[1]} $period';
}
