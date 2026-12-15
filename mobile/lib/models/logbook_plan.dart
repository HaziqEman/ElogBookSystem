class LogbookPlan {
  const LogbookPlan({
    required this.startDate,
    required this.totalWeeks,
    required this.workingDays,
    required this.weeks,
  });

  final DateTime? startDate;
  final int totalWeeks;
  final List<int> workingDays;
  final List<LogbookWeek> weeks;

  factory LogbookPlan.fromJson(Map<String, dynamic> json) => LogbookPlan(
    startDate: DateTime.tryParse(json['start_date'] as String? ?? ''),
    totalWeeks: json['total_weeks'] as int? ?? 0,
    workingDays: (json['working_days'] as List<dynamic>? ?? [])
        .whereType<num>()
        .map((day) => day.toInt())
        .toList(),
    weeks: (json['weeks'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((week) => LogbookWeek.fromJson(Map<String, dynamic>.from(week)))
        .toList(),
  );
}

class LogbookWeek {
  const LogbookWeek({
    required this.number,
    required this.start,
    required this.end,
    required this.required,
    required this.done,
    required this.missing,
    required this.percent,
    required this.status,
    required this.isCurrent,
    required this.days,
  });

  final int number;
  final DateTime start;
  final DateTime end;
  final int required;
  final int done;
  final int missing;
  final int percent;
  final String status;
  final bool isCurrent;
  final List<LogbookDay> days;

  factory LogbookWeek.fromJson(Map<String, dynamic> json) => LogbookWeek(
    number: json['number'] as int? ?? 0,
    start: DateTime.parse(json['start'] as String),
    end: DateTime.parse(json['end'] as String),
    required: json['required'] as int? ?? 0,
    done: json['done'] as int? ?? 0,
    missing: json['missing'] as int? ?? 0,
    percent: json['percent'] as int? ?? 0,
    status: json['status'] as String? ?? 'current',
    isCurrent: json['is_current'] as bool? ?? false,
    days: (json['days'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((day) => LogbookDay.fromJson(Map<String, dynamic>.from(day)))
        .toList(),
  );
}

class LogbookDay {
  const LogbookDay({
    required this.date,
    required this.state,
    required this.extra,
    required this.entryIds,
  });

  final DateTime date;
  final String state;
  final bool extra;
  final List<int> entryIds;

  factory LogbookDay.fromJson(Map<String, dynamic> json) => LogbookDay(
    date: DateTime.parse(json['date'] as String),
    state: json['state'] as String? ?? 'upcoming',
    extra: json['extra'] as bool? ?? false,
    entryIds: (json['entry_ids'] as List<dynamic>? ?? [])
        .whereType<num>()
        .map((id) => id.toInt())
        .toList(),
  );
}
