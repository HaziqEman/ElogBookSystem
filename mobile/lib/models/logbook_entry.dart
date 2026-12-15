enum EntryStatus { draft, waiting, revision, validated }

class LogbookAttachment {
  const LogbookAttachment({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
  });

  final int id;
  final String name;
  final String url;
  final String kind;

  factory LogbookAttachment.fromJson(Map<String, dynamic> json) =>
      LogbookAttachment(
        id: json['id'] as int,
        name: json['name'] as String? ?? 'Attachment',
        url: json['url'] as String? ?? '',
        kind: json['kind'] as String? ?? 'other',
      );
}

class LogbookFeedback {
  const LogbookFeedback({
    required this.comment,
    required this.date,
    this.reviewer,
  });

  final String comment;
  final DateTime? date;
  final String? reviewer;

  factory LogbookFeedback.fromJson(Map<String, dynamic> json) =>
      LogbookFeedback(
        comment: json['comment'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? ''),
        reviewer: json['reviewer'] as String?,
      );
}

class LogbookEntry {
  const LogbookEntry({
    this.id,
    required this.date,
    required this.week,
    required this.description,
    required this.status,
    this.editable = true,
    this.attachments = const [],
    this.feedback = const [],
  });

  final int? id;
  final DateTime date;
  final int week;
  final String description;
  final EntryStatus status;
  final bool editable;
  final List<LogbookAttachment> attachments;
  final List<LogbookFeedback> feedback;

  int get attachmentCount => attachments.length;

  String get title {
    final firstLine = description.trim().split('\n').first;
    if (firstLine.length <= 56) return firstLine;
    return '${firstLine.substring(0, 53).trimRight()}...';
  }

  factory LogbookEntry.fromJson(Map<String, dynamic> json) {
    final review = (json['supervisor_status'] as String? ?? '').toLowerCase();
    final status = switch (review) {
      'validated' => EntryStatus.validated,
      'revision requested' => EntryStatus.revision,
      'pending' => EntryStatus.waiting,
      _ => EntryStatus.draft,
    };

    return LogbookEntry(
      id: json['id'] as int?,
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      week: json['week'] as int? ?? 0,
      description: json['description'] as String? ?? '',
      status: status,
      editable: json['editable'] as bool? ?? true,
      attachments: (json['attachments'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(
            (attachment) => LogbookAttachment.fromJson(
              Map<String, dynamic>.from(attachment),
            ),
          )
          .toList(),
      feedback: (json['feedback'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map(
            (item) => LogbookFeedback.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
    );
  }
}
