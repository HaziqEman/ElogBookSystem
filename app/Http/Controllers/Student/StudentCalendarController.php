<?php

namespace App\Http\Controllers\Student;

use App\Http\Controllers\Controller;
use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\CalendarDailyNote;
use App\Models\CalendarDailyNoteImage;
use App\Models\CalendarDayPin;
use App\Models\CalendarScheduleItem;
use App\Models\Logbook;
use App\Models\Todo;
use App\Services\AttachmentStorage;
use App\Services\StudentCalendarNoteService;
use App\Services\WeekPlanner;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class StudentCalendarController extends Controller
{
    public function dayData(Request $request)
    {
        $data = $request->validate([
            'date' => ['required', 'date_format:Y-m-d'],
        ]);
        $student = Auth::guard('student')->user();
        $date = $data['date'];
        $note = CalendarDailyNote::where('student_id', $student->student_id)
            ->whereDate('note_date', $date)
            ->with('images')
            ->first();
        $tasks = Todo::where('student_id', $student->student_id)
            ->whereDate('due_date', $date)
            ->get(['todo_id', 'title']);
        $timeline = CalendarScheduleItem::where('student_id', $student->student_id)
            ->whereDate('scheduled_date', $date)
            ->with('image')
            ->orderBy('start_time')
            ->get();

        return response()->json([
            'date' => $date,
            'note' => [
                'body' => $note?->body ?? '',
            ],
            'images' => $note?->images->map(fn (CalendarDailyNoteImage $image) => [
                'id' => (int) $image->daily_note_image_id,
                'url' => $image->url,
                'name' => $image->file_name,
            ])->values()->all() ?? [],
            'tasks' => $tasks->map(fn (Todo $todo) => [
                'title' => $todo->title,
            ])->values()->all(),
            'timeline' => $timeline->map(fn (CalendarScheduleItem $item) => [
                'title' => $item->title,
                'body' => $item->body ?? '',
                'image' => $item->image ? [
                    'id' => (int) $item->image->daily_note_image_id,
                    'name' => $item->image->file_name,
                    'url' => $item->image->url,
                ] : null,
            ])->values()->all(),
        ]);
    }

    public function index(Request $request)
    {
        $student = Auth::guard('student')->user();
        $tz = Attendance::TIMEZONE;
        $today = Carbon::now($tz)->startOfDay();

        try {
            $month = Carbon::createFromFormat('!Y-m', (string) $request->query('month', $today->format('Y-m')), $tz)->startOfMonth();

            if ($month->year < 2000 || $month->year > 2100) {
                throw new \InvalidArgumentException('Month out of range.');
            }
        } catch (\Throwable $e) {
            $month = $today->copy()->startOfMonth();
        }

        $gridStart = $month->copy()->startOfWeek(Carbon::MONDAY);
        $gridEnd = $month->copy()->endOfMonth()->endOfWeek(Carbon::SUNDAY);
        $from = $gridStart->toDateString();
        $to = $gridEnd->toDateString();

        $logsByDate = Logbook::where('student_id', $student->student_id)
            ->whereBetween('activity_date', [$from, $to])
            ->get()
            ->groupBy(fn ($log) => Carbon::parse($log->activity_date)->toDateString());

        $attendanceByDate = Attendance::where('student_id', $student->student_id)
            ->whereBetween('attendance_date', [$from, $to])
            ->get()
            ->keyBy(fn ($record) => $record->attendance_date->toDateString());

        $todosByDate = Todo::where('student_id', $student->student_id)
            ->whereBetween('due_date', [$from, $to])
            ->get()
            ->groupBy(fn ($todo) => $todo->due_date->toDateString());

        $notesByDate = CalendarDailyNote::where('student_id', $student->student_id)
            ->whereBetween('note_date', [$from, $to])
            ->with('images')
            ->get()
            ->keyBy(fn ($note) => $note->note_date->toDateString());

        $scheduleByDate = CalendarScheduleItem::where('student_id', $student->student_id)
            ->whereBetween('scheduled_date', [$from, $to])
            ->with(['todo', 'image'])
            ->get()
            ->groupBy(fn ($item) => $item->scheduled_date->toDateString());

        $pinsByDate = CalendarDayPin::where('student_id', $student->student_id)
            ->whereBetween('pin_date', [$from, $to])
            ->get()
            ->keyBy(fn ($pin) => $pin->pin_date->toDateString());

        $weeklyDeadlinesByDate = [];
        $planner = new WeekPlanner($student, $today);

        if ($planner->hasStart()) {
            foreach ($planner->weeks($logsByDate, $attendanceByDate) as $internshipWeek) {
                $deadline = $internshipWeek['last_working'];

                if (! $deadline || $deadline->toDateString() < $today->toDateString()) {
                    continue;
                }

                $weeklyDeadlinesByDate[$deadline->toDateString()] = [
                    'week' => $internshipWeek['number'],
                    'title' => 'Week '.$internshipWeek['number'].' sent to supervisor',
                    'meta' => 'Automatic, after your last working day',
                ];
            }
        }

        $weeks = [];
        $cursor = $gridStart->copy();

        while ($cursor->lte($gridEnd)) {
            $week = [];

            for ($i = 0; $i < 7; $i++) {
                $key = $cursor->toDateString();
                $dayLogs = $logsByDate->get($key, collect());
                $dayTodos = $todosByDate->get($key, collect());
                $dailyNote = $notesByDate->get($key);
                $dayAttendance = $attendanceByDate->get($key);
                $weeklyDeadline = $weeklyDeadlinesByDate[$key] ?? null;
                $daySchedule = $scheduleByDate->get($key, collect())
                    ->sortBy('start_time')
                    ->map(fn (CalendarScheduleItem $item) => [
                        'id' => (int) $item->calendar_schedule_item_id,
                        'kind' => $item->kind,
                        'title' => $item->title,
                        'body' => $item->body ?? '',
                        'start' => substr($item->start_time, 0, 5),
                        'end' => substr($item->end_time, 0, 5),
                        'todo_id' => $item->todo?->todo_id,
                        'done' => (bool) ($item->todo?->is_done ?? false),
                        'assigned' => $item->todo?->isAssigned() ?? false,
                        'image' => $item->image ? [
                            'id' => (int) $item->image->daily_note_image_id,
                            'name' => $item->image->file_name,
                            'url' => $item->image->url,
                        ] : null,
                    ])->values()->all();
                $dayPin = $pinsByDate->get($key);

                $week[] = [
                    'date' => $cursor->copy(),
                    'in_month' => $cursor->month === $month->month,
                    'is_today' => $key === $today->toDateString(),
                    'is_weekend' => $cursor->isWeekend(),
                    'logs' => $dayLogs->count(),
                    'attendance' => $dayAttendance,
                    'daily_note' => $dailyNote,
                    'tasks_open' => $dayTodos->where('is_done', false)->count(),
                    'tasks_done' => $dayTodos->where('is_done', true)->count(),
                    'log_items' => $dayLogs->map(fn ($log) => [
                        'title' => 'Week '.$log->week_no,
                        'summary' => Str::limit(trim((string) $log->description), 90),
                        'locked' => ! $log->isEditableByStudent(),
                    ])->values()->all(),
                    'task_items' => $dayTodos->map(fn ($todo) => [
                        'id' => $todo->todo_id,
                        'title' => $todo->title,
                        'done' => (bool) $todo->is_done,
                        'assigned' => ! empty($todo->supervisor_id),
                    ])->values()->all(),
                    'payload' => [
                        'date' => $key,
                        'label' => $cursor->format('l, j F Y'),
                        'logs' => $dayLogs->map(fn ($log) => [
                            'title' => 'Week '.$log->week_no,
                            'summary' => Str::limit(trim((string) $log->description), 90),
                            'locked' => ! $log->isEditableByStudent(),
                        ])->values()->all(),
                        'tasks' => $dayTodos->map(fn ($todo) => [
                            'id' => $todo->todo_id,
                            'title' => $todo->title,
                            'done' => (bool) $todo->is_done,
                            'assigned' => $todo->isAssigned(),
                            'due_date' => $todo->due_date?->toDateString(),
                            'status' => $todo->is_done
                                ? 'completed'
                                : ($todo->due_date?->toDateString() === $today->toDateString()
                                    ? 'today'
                                    : ($todo->due_date && $todo->due_date->toDateString() < $today->toDateString()
                                        ? 'overdue'
                                        : 'upcoming')),
                        ])->values()->all(),
                        'attendance' => $dayAttendance ? [
                            'status' => $dayAttendance->status === Attendance::STATUS_LEAVE ? 'Leave' : 'Present',
                            'in' => $dayAttendance->checkInLocal(),
                            'out' => $dayAttendance->checkOutLocal(),
                            'note' => $dayAttendance->note,
                            'is_leave' => $dayAttendance->status === Attendance::STATUS_LEAVE,
                        ] : null,
                        'note' => $dailyNote?->body ?? '',
                        'images' => $dailyNote?->images->map(fn ($image) => [
                            'id' => $image->daily_note_image_id,
                            'url' => $image->url,
                            'name' => $image->file_name,
                        ])->values()->all() ?? [],
                        'pin' => $dayPin ? [
                            'type' => $dayPin->type,
                            'image_id' => $dayPin->daily_note_image_id,
                        ] : null,
                        'timeline' => $daySchedule,
                        'weekly_deadline' => $weeklyDeadline,
                    ],
                    'weekly_deadline' => $weeklyDeadline,
                ];

                $cursor->addDay();
            }

            $weeks[] = $week;
        }

        $monthKey = $month->format('Y-m');
        $monthLogs = $logsByDate->filter(fn ($group, $key) => str_starts_with($key, $monthKey))->sum(fn ($group) => $group->count());
        $monthPresent = $attendanceByDate->filter(
            fn ($record, $key) => str_starts_with($key, $monthKey) && $record->status === Attendance::STATUS_PRESENT
        )->count();
        $monthTasks = $todosByDate->filter(fn ($group, $key) => str_starts_with($key, $monthKey))
            ->sum(fn ($group) => $group->where('is_done', false)->count());

        $prevMonth = $month->copy()->subMonthNoOverflow()->format('Y-m');
        $nextMonth = $month->copy()->addMonthNoOverflow()->format('Y-m');
        $isCurrentMonth = $month->format('Y-m') === $today->format('Y-m');
        $selectedDate = $this->selectedDate($request, $month, $today);

        if ($request->expectsJson()) {
            $apiWeeks = collect($weeks)->map(fn (array $week) => array_map(
                fn (array $day) => [
                    'date' => $day['payload']['date'],
                    'in_month' => $day['in_month'],
                    'is_today' => $day['is_today'],
                    'logs' => $day['payload']['logs'],
                    'tasks' => $day['payload']['tasks'],
                    'attendance' => $day['payload']['attendance'],
                    'note' => [
                        'body' => $day['payload']['note'],
                        'images' => $day['payload']['images'],
                    ],
                    'pin' => $day['payload']['pin'],
                    'timeline' => $day['payload']['timeline'],
                    'weekly_deadline' => $day['payload']['weekly_deadline'],
                ],
                $week
            ));

            return response()->json([
                'month' => $month->format('Y-m'),
                'summary' => [
                    'entries' => $monthLogs,
                    'days_present' => $monthPresent,
                    'open_tasks' => $monthTasks,
                ],
                'weeks' => $apiWeeks->values(),
            ]);
        }

        return view('student.calendar', compact(
            'student',
            'month',
            'weeks',
            'prevMonth',
            'nextMonth',
            'isCurrentMonth',
            'monthLogs',
            'monthPresent',
            'monthTasks',
            'selectedDate'
        ));
    }

    public function saveDailyNote(Request $request, StudentCalendarNoteService $noteService)
    {
        $data = $request->validate([
            'note_date' => 'required|date_format:Y-m-d',
            'body' => 'nullable|string|max:5000',
            'images' => 'nullable|array|max:5',
            'images.*' => 'required|file|mimes:jpg,jpeg,png,gif,webp,heic,heif|max:10240',
        ], [
            'images.max' => 'You can upload up to 5 images at a time.',
            'images.*.image' => 'Daily note attachments must be image files.',
            'images.*.max' => 'Each image must be 10 MB or smaller.',
        ]);

        $student = Auth::guard('student')->user();
        try {
            $note = $noteService->save($student, $data, $request->file('images', []));
        } catch (\Throwable $exception) {
            if ($request->expectsJson()) {
                Log::error('Mobile calendar daily note save failed: '.$exception->getMessage(), [
                    'student_id' => $student->student_id,
                    'note_date' => $data['note_date'],
                    'exception' => $exception,
                ]);

                return response()->json([
                    'message' => 'Your daily note or images could not be saved. Please try again.',
                ], 500);
            }

            return back()->withInput()->with('error', 'Your daily note or images could not be saved. Please try again.');
        }

        if ($request->expectsJson()) {
            return response()->json([
                'note' => [
                    'date' => $note->note_date->toDateString(),
                    'body' => $note->body,
                    'images' => $note->images->map(fn ($image) => [
                        'id' => (int) $image->daily_note_image_id,
                        'name' => $image->file_name,
                        'url' => $image->url,
                    ])->values(),
                ],
            ]);
        }

        return redirect($this->calendarUrl($data['note_date']))->with('success', 'Daily note saved.');
    }

    public function deleteDailyNoteImage(Request $request, int $imageId, AttachmentStorage $storage)
    {
        $student = Auth::guard('student')->user();
        $image = CalendarDailyNoteImage::whereHas('dailyNote', fn ($query) => $query
            ->where('student_id', $student->student_id))
            ->findOrFail($imageId);

        try {
            $storage->delete(new Attachment(['file_path' => $image->file_path]));
            $date = $image->dailyNote->note_date->toDateString();
            $image->delete();
        } catch (\Throwable $e) {
            Log::error('Calendar daily note image deletion failed: '.$e->getMessage(), [
                'student_id' => $student->student_id,
                'daily_note_image_id' => $image->daily_note_image_id,
                'exception' => $e,
            ]);

            if ($request->expectsJson()) {
                return response()->json(['message' => 'The image could not be removed. Please try again.'], 500);
            }

            return back()->with('error', 'The image could not be removed. Please try again.');
        }

        if ($request->expectsJson()) {
            return response()->json([
                'deleted' => [[
                    'id' => $image->daily_note_image_id,
                    'date' => $date,
                ]],
            ]);
        }

        return redirect($this->calendarUrl($date))->with('success', 'Image removed.');
    }

    public function deleteDailyNoteImages(Request $request, AttachmentStorage $storage)
    {
        $validated = $request->validate([
            'image_ids' => ['required', 'array', 'min:1', 'max:50'],
            'image_ids.*' => ['required', 'integer', 'distinct', 'min:1'],
        ]);
        $student = Auth::guard('student')->user();
        $images = CalendarDailyNoteImage::whereHas('dailyNote', fn ($query) => $query
            ->where('student_id', $student->student_id))
            ->whereIn('daily_note_image_id', $validated['image_ids'])
            ->with('dailyNote')
            ->get();

        abort_unless($images->count() === count($validated['image_ids']), 404);

        $deleted = [];
        foreach ($images as $image) {
            try {
                $storage->delete(new Attachment(['file_path' => $image->file_path]));
                $image->delete();
                $deleted[] = [
                    'id' => $image->daily_note_image_id,
                    'date' => $image->dailyNote->note_date->toDateString(),
                ];
            } catch (\Throwable $e) {
                Log::error('Calendar daily note image deletion failed: '.$e->getMessage(), [
                    'student_id' => $student->student_id,
                    'daily_note_image_id' => $image->daily_note_image_id,
                    'exception' => $e,
                ]);

                return response()->json([
                    'message' => 'Some images could not be removed. Please try again.',
                    'deleted' => $deleted,
                ], 500);
            }
        }

        return response()->json(['deleted' => $deleted]);
    }

    private function selectedDate(Request $request, Carbon $month, Carbon $today): string
    {
        $selected = $request->query('selected');
        if (is_string($selected) && preg_match('/^\d{4}-\d{2}-\d{2}$/', $selected)) {
            try {
                $date = Carbon::createFromFormat('!Y-m-d', $selected, Attendance::TIMEZONE);
                if ($date && $date->format('Y-m-d') === $selected && $date->format('Y-m') === $month->format('Y-m')) {
                    return $selected;
                }
            } catch (\Throwable) {
                // Fall back to the current date or the first day of the requested month.
            }
        }

        return $month->format('Y-m') === $today->format('Y-m')
            ? $today->toDateString()
            : $month->toDateString();
    }

    private function calendarUrl(string $date): string
    {
        $month = substr($date, 0, 7);

        return '/student/calendar?month='.urlencode($month).'&selected='.urlencode($date);
    }
}
