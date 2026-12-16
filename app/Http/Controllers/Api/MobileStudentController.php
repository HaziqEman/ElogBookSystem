<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\ChatMessageRequest;
use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\CalendarDailyNoteImage;
use App\Models\Conversation;
use App\Models\Logbook;
use App\Models\Message;
use App\Models\Student;
use App\Models\Todo;
use App\Models\University;
use App\Models\UserNotification;
use App\Services\AttachmentStorage;
use App\Services\ChatService;
use App\Services\ChatUploader;
use App\Services\CloudinaryUploader;
use App\Services\StudentAttendanceService;
use App\Services\StudentProfileChangeService;
use App\Services\WeekPlanner;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

class MobileStudentController extends Controller
{
    public function dashboard(Request $request): JsonResponse
    {
        $student = $this->student($request);
        $today = Carbon::now(Attendance::TIMEZONE);
        $monthRecords = Attendance::where('student_id', $student->student_id)
            ->whereBetween('attendance_date', [
                $today->copy()->startOfMonth()->toDateString(),
                $today->copy()->endOfMonth()->toDateString(),
            ])
            ->get();
        $attendance = $monthRecords->first(
            fn (Attendance $record) => $record->attendance_date->toDateString() === $today->toDateString()
        );
        $openTodos = Todo::where('student_id', $student->student_id)->where('is_done', false);
        $overdueTodos = (clone $openTodos)
            ->whereNotNull('due_date')
            ->whereDate('due_date', '<', $today->toDateString());
        $conversationIds = Conversation::where('student_id', $student->student_id)->pluck('conversation_id');
        $unreadMessages = Message::whereIn('conversation_id', $conversationIds)
            ->where('sender_type', '!=', Student::class)
            ->whereNull('read_at')
            ->where('deleted_for_student', false)
            ->count();

        $recentEntries = $student->logbooks()
            ->with(['attachments', 'feedbacks.lecturer', 'feedbacks.supervisor'])
            ->orderByDesc('activity_date')
            ->orderByDesc('logbook_id')
            ->limit(4)
            ->get()
            ->map(fn ($entry) => $this->entryPayload($entry));

        $deadlines = (clone $openTodos)
            ->orderByRaw('CASE WHEN due_date IS NULL THEN 1 ELSE 0 END')
            ->orderBy('due_date')
            ->limit(4)
            ->get()
            ->map(fn ($todo) => $this->todoPayload($todo, $today));

        return response()->json([
            'student' => [
                'id' => (int) $student->student_id,
                'name' => $student->name,
                'course' => $student->course,
                'profile_photo_url' => $student->profilePhotoUrl(),
                'cover_photo_url' => $this->mediaUrl($student->banner_image_path ?? null),
                'internship_start' => $student->internship_start?->toDateString(),
                'internship_weeks' => $student->internship_weeks,
                'working_days' => WeekPlanner::parseDays($student->working_days),
            ],
            'attendance' => $attendance ? $this->attendancePayload($attendance) : null,
            'stats' => [
                'logbooks' => $student->logbooks()->count(),
                'entries_with_feedback' => $student->logbooks()->whereHas('feedbacks')->count(),
                'days_present' => $monthRecords->where('status', Attendance::STATUS_PRESENT)
                    ->filter(fn (Attendance $record) => $record->check_in !== null)
                    ->count(),
                'days_off' => $monthRecords->where('status', Attendance::STATUS_LEAVE)->count(),
                'open_tasks' => (clone $openTodos)->count(),
                'overdue_tasks' => $overdueTodos->count(),
                'unread_messages' => $unreadMessages,
            ],
            'deadlines' => $deadlines,
            'recent_entries' => $recentEntries,
        ]);
    }

    public function logbooks(Request $request): JsonResponse
    {
        $student = $this->student($request);
        $entries = $student->logbooks()
            ->with(['attachments', 'feedbacks.lecturer', 'feedbacks.supervisor'])
            ->orderByDesc('activity_date')
            ->orderByDesc('logbook_id')
            ->paginate(50);

        return response()->json([
            'data' => $entries->getCollection()->map(fn (Logbook $entry) => $this->entryPayload($entry)),
            'current_page' => $entries->currentPage(),
            'last_page' => $entries->lastPage(),
            'total' => $entries->total(),
        ]);
    }

    public function logbookPlanner(Request $request): JsonResponse
    {
        $student = $this->student($request);
        $today = Carbon::now(Attendance::TIMEZONE);
        $planner = new WeekPlanner($student, $today);
        $weeks = [];

        if ($planner->hasStart()) {
            $firstMonday = $planner->firstMonday();
            if ($firstMonday !== null) {
                $lastSunday = $firstMonday->copy()->addWeeks($planner->totalWeeks())->subDay();
                $logbooks = $student->logbooks()
                    ->with(['attachments', 'feedbacks.lecturer', 'feedbacks.supervisor'])
                    ->whereBetween('activity_date', [
                        $firstMonday->toDateString(),
                        $lastSunday->toDateString(),
                    ])
                    ->orderBy('activity_date')
                    ->orderBy('logbook_id')
                    ->get()
                    ->groupBy(fn (Logbook $entry) => $entry->activity_date->toDateString());

                $attendance = collect();
                foreach ($student->attendances()
                    ->whereBetween('attendance_date', [
                        $firstMonday->toDateString(),
                        $lastSunday->toDateString(),
                    ])
                    ->get() as $record) {
                    if ($record instanceof Attendance) {
                        $attendance->put($record->attendance_date->toDateString(), $record);
                    }
                }

                $weeks = collect($planner->weeks($logbooks, $attendance))
                    ->map(fn (array $week) => [
                        'number' => $week['number'],
                        'start' => $week['start']->toDateString(),
                        'end' => $week['end']->toDateString(),
                        'required' => $week['required'],
                        'done' => $week['done'],
                        'missing' => $week['missing'],
                        'percent' => $week['percent'],
                        'status' => $week['status'],
                        'is_current' => $week['is_current'],
                        'days' => collect($week['days'])->map(fn (array $day) => [
                            'date' => $day['key'],
                            'state' => $day['state'],
                            'extra' => $day['extra'],
                            'entry_ids' => $day['entries']->pluck('logbook_id')->map(fn ($id) => (int) $id)->values(),
                        ])->values(),
                    ])->values()->all();
            }
        }

        return response()->json([
            'start_date' => $student->internship_start?->toDateString(),
            'total_weeks' => $planner->totalWeeks(),
            'working_days' => $planner->workingDays(),
            'weeks' => $weeks,
        ]);
    }

    public function todos(Request $request): JsonResponse
    {
        $student = $this->student($request);
        $today = Carbon::now(Attendance::TIMEZONE)->startOfDay();
        /** @var Collection<int, Todo> $todos */
        $todos = Todo::where('student_id', $student->student_id)
            ->orderBy('is_done')
            ->orderByRaw('CASE WHEN due_date IS NULL THEN 1 ELSE 0 END')
            ->orderBy('due_date')
            ->get()
            ->map(fn ($todo) => $this->todoPayload($todo, $today));

        return response()->json(['data' => $todos]);
    }

    public function attendance(
        Request $request,
        StudentAttendanceService $attendanceService
    ): JsonResponse {
        $student = $this->student($request);
        $today = Carbon::now(Attendance::TIMEZONE);
        $allowedWeeks = ['recent'];

        if ($student->internship_start) {
            $totalWeeks = max(1, (int) ($student->internship_weeks ?: 14));
            $allowedWeeks = array_merge($allowedWeeks, array_map('strval', range(1, $totalWeeks)));
        }

        $filters = $request->validate([
            'date' => ['nullable', 'date_format:Y-m-d', 'before_or_equal:'.$today->toDateString()],
            'week' => ['nullable', Rule::in($allowedWeeks)],
        ]);
        $data = $attendanceService->indexData(
            $student,
            $today,
            $filters['date'] ?? null,
            $filters['week'] ?? null
        );

        return response()->json([
            'today' => $data['attendance'] ? $this->attendancePayload($data['attendance']) : null,
            'summary' => [
                'month_present' => $data['monthPresent'],
                'month_leave' => $data['monthLeave'],
                'month_missing' => $data['monthMissing'],
                'month_minutes' => $data['monthMinutes'],
                'present' => $data['presentCount'],
                'days_off' => $data['offCount'],
                'missing' => $data['missingCount'],
            ],
            'history_label' => $data['historyLabel'],
            'selected_week' => $data['selectedWeek'],
            'week_options' => $data['weekOptions'],
            'records' => $data['records']->map(fn (Attendance $record) => $this->attendancePayload($record)),
        ]);
    }

    public function messages(
        Request $request,
        string $partnerRole,
        ChatService $chat
    ): JsonResponse {
        abort_unless(\in_array($partnerRole, ['lecturer', 'supervisor'], true), 404);

        $student = $this->student($request);
        $student->loadMissing(['lecturer', 'supervisor']);
        $partner = $partnerRole === 'lecturer' ? $student->lecturer : $student->supervisor;
        abort_unless($partner !== null, 404, 'No '.$partnerRole.' is assigned to this student.');

        $conversation = Conversation::firstOrCreate([
            'student_id' => $student->student_id,
            $partnerRole.'_id' => $partner->{$partnerRole.'_id'},
        ]);
        $participant = $chat->participant($conversation, 'student');
        abort_unless($participant !== null, 403);

        $before = null;
        if ($request->filled('before')) {
            $validated = $request->validate([
                'before' => ['integer', 'min:1'],
            ]);
            $before = (int) $validated['before'];
        }

        $history = $before !== null
            ? $chat->olderHistory($conversation, $participant, $before)
            : $chat->initialHistory($conversation, $participant);

        return response()->json([
            'conversation_id' => (int) $conversation->conversation_id,
            'partner' => [
                'name' => $partner->name,
                'role' => $partnerRole,
            ],
            'messages' => $history['messages']->map(fn ($message) => $message->toChatPayload()),
            'has_more' => $history['has_more'],
            'oldest_id' => $history['messages']->first()?->message_id,
        ]);
    }

    public function sendMessage(
        Request $request,
        int $conversationId,
        ChatService $chat,
        ChatUploader $uploader
    ): JsonResponse {
        $student = $this->student($request);
        $conversation = Conversation::where('student_id', $student->student_id)
            ->where('conversation_id', $conversationId)
            ->firstOrFail();
        $participant = $chat->participant($conversation, 'student');
        abort_unless($participant !== null, 403);

        app(ChatMessageRequest::class)->validated();

        return $chat->send($request, $conversation, $participant, $uploader);
    }

    public function readMessages(
        Request $request,
        int $conversationId,
        ChatService $chat
    ): JsonResponse {
        $student = $this->student($request);
        $conversation = Conversation::where('student_id', $student->student_id)
            ->where('conversation_id', $conversationId)
            ->firstOrFail();
        $participant = $chat->participant($conversation, 'student');
        abort_unless($participant !== null, 403);

        return $chat->markRead($conversation, $participant);
    }

    public function notifications(Request $request): JsonResponse
    {
        $student = $this->student($request);

        if (! Schema::hasTable('user_notifications')) {
            return response()->json([
                'items' => [],
                'unread_count' => 0,
                'counts' => [
                    'all' => 0,
                    'unread' => 0,
                    'messages' => 0,
                    'entries' => 0,
                    'reminders' => 0,
                ],
            ]);
        }

        $records = UserNotification::where('recipient_type', Student::class)
            ->where('recipient_id', $student->student_id)
            ->whereNull('dismissed_at')
            ->orderByDesc('created_at')
            ->orderByDesc('notification_id')
            ->limit(50)
            ->get();

        $items = $records->map(function (UserNotification $notification): array {
            $category = match ($notification->type) {
                'reminder' => 'reminders',
                'message' => 'messages',
                'week', 'review', 'task' => 'entries',
                default => 'entries',
            };
            $label = match ($notification->type) {
                'reminder' => 'Reminder',
                'message' => 'Message',
                'week' => 'New entries',
                'review' => 'Review',
                'task' => 'Task',
                default => 'Activity',
            };

            return [
                'id' => (int) $notification->notification_id,
                'type' => $notification->type,
                'category' => $category,
                'label' => $label,
                'title' => $notification->title,
                'body' => $notification->body,
                'url' => $notification->url,
                'unread' => $notification->read_at === null,
                'created_at' => $notification->created_at?->toIso8601String(),
            ];
        })->values();

        return response()->json([
            'items' => $items,
            'unread_count' => $items->where('unread', true)->count(),
            'counts' => [
                'all' => $items->count(),
                'unread' => $items->where('unread', true)->count(),
                'messages' => $items->where('category', 'messages')->count(),
                'entries' => $items->where('category', 'entries')->count(),
                'reminders' => $items->where('category', 'reminders')->count(),
            ],
        ]);
    }

    public function readAllNotifications(Request $request): JsonResponse
    {
        $student = $this->student($request);

        if (Schema::hasTable('user_notifications')) {
            UserNotification::where('recipient_type', Student::class)
                ->where('recipient_id', $student->student_id)
                ->whereNull('dismissed_at')
                ->whereNull('read_at')
                ->update(['read_at' => now()]);
        }

        return response()->json(['message' => 'All notifications marked as read.']);
    }

    public function readNotification(Request $request, int $id): JsonResponse
    {
        $student = $this->student($request);

        if (! Schema::hasTable('user_notifications')) {
            return response()->json(['message' => 'Notification updated.']);
        }

        $notification = UserNotification::where('recipient_type', Student::class)
            ->where('recipient_id', $student->student_id)
            ->whereNull('dismissed_at')
            ->where('notification_id', $id)
            ->firstOrFail();

        if ($notification->read_at === null) {
            $notification->update(['read_at' => now()]);
        }

        return response()->json(['message' => 'Notification marked as read.']);
    }

    public function dismissNotification(Request $request, int $id): JsonResponse
    {
        $student = $this->student($request);

        if (! Schema::hasTable('user_notifications')) {
            return response()->json(['message' => 'Notification cleared.']);
        }

        $notification = UserNotification::where('recipient_type', Student::class)
            ->where('recipient_id', $student->student_id)
            ->whereNull('dismissed_at')
            ->where('notification_id', $id)
            ->firstOrFail();

        $notification->update(['dismissed_at' => now()]);

        return response()->json(['message' => 'Notification cleared.']);
    }

    public function university(Request $request): JsonResponse
    {
        $student = $this->student($request);

        return response()->json($this->universityPayload($student));
    }

    public function saveUniversity(Request $request, CloudinaryUploader $cloud): JsonResponse
    {
        $student = $this->student($request);

        $data = $request->validate([
            'mode' => 'required|in:existing,new',
            'export' => 'nullable|boolean',
            'organization_address' => 'nullable|string|max:500',
            'department' => 'nullable|string|max:255',
            'university_id' => 'nullable|integer',
            'name' => 'required_if:mode,new|nullable|string|min:2|max:255',
            'logo' => 'required_if:mode,new|nullable|image|mimes:png,jpg,jpeg,webp|max:2048|dimensions:max_width=4000,max_height=4000',
        ], [
            'logo.required_if' => 'Please upload the university logo.',
            'logo.image' => 'The logo must be a PNG, JPG or WebP image.',
            'logo.mimes' => 'The logo must be a PNG, JPG or WebP image.',
            'logo.max' => 'The logo must be 2 MB or smaller.',
            'logo.dimensions' => 'The logo image is too large (max 4000 x 4000 px).',
            'name.required_if' => 'Please enter the university name.',
        ]);

        $universityId = $student->university_id;
        $notice = 'University information saved.';

        if ($data['mode'] === 'existing') {
            if (filled($data['university_id'] ?? null)) {
                $university = University::visibleTo($student->student_id)
                    ->whereKey((int) $data['university_id'])
                    ->first();

                if (! $university) {
                    return response()->json([
                        'message' => 'Please choose a university from the list.',
                        'errors' => ['university_id' => ['Please choose a university from the list.']],
                    ], 422);
                }

                $universityId = $university->university_id;
            }

            if (! $universityId && $request->boolean('export')) {
                return response()->json([
                    'message' => 'Please choose or add your university before exporting.',
                    'errors' => ['university_id' => ['Please choose or add your university before exporting.']],
                ], 422);
            }
        } else {
            $name = University::normalizeName((string) $data['name']);
            $existing = University::findByName($name);

            if ($existing) {
                $universityId = $existing->university_id;
                $notice = 'That university already exists, so you were linked to it.';
            } else {
                try {
                    $logo = $cloud->upload($request->file('logo'));
                } catch (\Throwable $e) {
                    report($e);

                    return response()->json([
                        'message' => 'The logo could not be uploaded. Please try again.',
                        'errors' => ['logo' => ['The logo could not be uploaded. Please try again.']],
                    ], 422);
                }

                try {
                    $university = University::create([
                        'name' => $name,
                        'logo_url' => $logo['url'],
                        'logo_public_id' => $logo['public_id'],
                        'is_verified' => false,
                        'created_by_student_id' => $student->student_id,
                    ]);
                } catch (\Throwable $e) {
                    $cloud->destroy($logo['public_id']);
                    report($e);

                    return response()->json([
                        'message' => 'Could not save the university. Please try again.',
                        'errors' => ['name' => ['Could not save the university. Please try again.']],
                    ], 422);
                }

                $universityId = $university->university_id;
                $notice = 'University added. It will show for everyone once an admin approves it.';
            }
        }

        $student->forceFill([
            'university_id' => $universityId,
            'organization_address' => $data['organization_address'] ?? null,
            'department' => $data['department'] ?? null,
        ])->save();

        return response()->json([
            'message' => $notice,
            ...$this->universityPayload($student->fresh()),
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function universityPayload(Student $student): array
    {
        $universities = University::visibleTo($student->student_id)
            ->orderBy('name')
            ->get(['university_id', 'name', 'logo_url', 'is_verified'])
            ->map(fn (University $uni) => [
                'university_id' => (int) $uni->university_id,
                'name' => $uni->name,
                'logo_url' => $uni->logo_url,
                'is_verified' => (bool) $uni->is_verified,
            ])
            ->values();

        return [
            'student' => [
                'university_id' => $student->university_id ? (int) $student->university_id : null,
                'organization_address' => $student->organization_address,
                'department' => $student->department,
            ],
            'universities' => $universities,
        ];
    }

    public function profile(Request $request, StudentProfileChangeService $changes): JsonResponse
    {
        $student = $this->student($request);
        $student->loadMissing(['lecturer', 'supervisor', 'university']);

        $logbookCount = $student->logbooks()->count();
        $dayNumbers = WeekPlanner::parseDays($student->working_days);
        $workingDaysLabel = collect($dayNumbers)
            ->map(fn (int $day) => WeekPlanner::DAY_NAMES[$day] ?? null)
            ->filter()
            ->implode(', ');

        $memories = collect();

        Attachment::whereHas('logbook', fn ($query) => $query->where('student_id', $student->student_id))
            ->with('logbook')
            ->orderByDesc('attachment_id')
            ->get()
            ->filter(fn (Attachment $attachment) => $attachment->kind() === 'image')
            ->each(function (Attachment $attachment) use ($memories): void {
                $entry = $attachment->logbook;
                $date = $entry?->activity_date ?? $attachment->created_at;
                $weekNo = $entry?->week_no;
                $memories->push([
                    'id' => 'logbook-'.$attachment->attachment_id,
                    'source' => 'logbook',
                    'label' => trim(($weekNo ? 'Week '.$weekNo : 'Logbook').($date ? ' · '.$date->format('d M') : '')),
                    'title' => trim((string) ($entry?->title ?? '')) !== ''
                        ? (string) $entry->title
                        : (Str::limit(trim((string) ($entry?->description ?? '')), 70) ?: $attachment->file_name),
                    'date' => $date?->toDateString(),
                    'url' => $attachment->url,
                    'name' => $attachment->file_name,
                    'sort_ts' => $date?->timestamp ?? (int) $attachment->attachment_id,
                ]);
            });

        CalendarDailyNoteImage::whereHas('dailyNote', fn ($query) => $query->where('student_id', $student->student_id))
            ->with('dailyNote')
            ->orderByDesc('daily_note_image_id')
            ->get()
            ->each(function (CalendarDailyNoteImage $image) use ($memories): void {
                $note = $image->dailyNote;
                $date = $note?->note_date ?? $image->created_at;
                $memories->push([
                    'id' => 'calendar-'.$image->daily_note_image_id,
                    'source' => 'calendar',
                    'label' => 'Calendar'.($date ? ' · '.$date->format('d M') : ''),
                    'title' => trim((string) ($note?->body ?? '')) !== ''
                        ? Str::limit(trim((string) $note->body), 70)
                        : $image->file_name,
                    'date' => $date?->toDateString(),
                    'url' => $image->url,
                    'name' => $image->file_name,
                    'sort_ts' => $date?->timestamp ?? (int) $image->daily_note_image_id,
                ]);
            });

        $conversationIds = Conversation::where('student_id', $student->student_id)->pluck('conversation_id');
        if ($conversationIds->isNotEmpty()) {
            Message::whereIn('conversation_id', $conversationIds)
                ->where('sender_type', Student::class)
                ->where('sender_id', $student->student_id)
                ->where('type', 'image')
                ->whereNotNull('attachment_url')
                ->where('deleted_for_student', false)
                ->orderByDesc('message_id')
                ->get()
                ->each(function (Message $message) use ($memories): void {
                    $url = $this->mediaUrl($message->attachment_url);
                    if ($url === null) {
                        return;
                    }
                    $date = $message->created_at;
                    $memories->push([
                        'id' => 'chat-'.$message->message_id,
                        'source' => 'chat',
                        'label' => 'Chat'.($date ? ' · '.$date->format('d M') : ''),
                        'title' => trim((string) $message->message) !== ''
                            ? Str::limit(trim((string) $message->message), 70)
                            : ($message->attachment_name ?: 'Chat photo'),
                        'date' => $date?->toDateString(),
                        'url' => $url,
                        'name' => $message->attachment_name ?: 'Chat photo',
                        'sort_ts' => $date?->timestamp ?? (int) $message->message_id,
                    ]);
                });
        }

        $sortedMemories = $memories
            ->filter(fn (array $item) => ! empty($item['url']))
            ->sortByDesc('sort_ts')
            ->values()
            ->map(function (array $item): array {
                unset($item['sort_ts']);

                return $item;
            })
            ->all();

        $pending = $changes->pendingFor($student);
        $latest = $pending ? null : $changes->latestDecidedFor($student);

        return response()->json([
            'student' => $this->profileStudentPayload($student, $workingDaysLabel),
            'pending_change_request' => $changes->payload($pending),
            'latest_change_request' => $changes->payload($latest),
            'stats' => [
                'entries' => $logbookCount,
                'photos' => count($sortedMemories),
                'weeks' => (int) ($student->internship_weeks ?: 0),
            ],
            'memories' => $sortedMemories,
        ]);
    }

    public function requestProfileChange(Request $request, StudentProfileChangeService $changes): JsonResponse
    {
        $student = $this->student($request);
        $validated = $request->validate($changes->validationRules());
        $pending = $changes->submit($student, $validated);

        if (! $pending) {
            return response()->json(['message' => 'No changes detected.'], 422);
        }

        return response()->json([
            'message' => 'Changes submitted for admin approval.',
            'pending_change_request' => $changes->payload($pending),
        ]);
    }

    public function updateProfileMedia(Request $request, AttachmentStorage $storage): JsonResponse
    {
        $request->validate([
            'avatar' => ['nullable', 'file', 'mimes:jpg,jpeg,png,gif,webp,heic,heif', 'max:10240'],
            'cover' => ['nullable', 'file', 'mimes:jpg,jpeg,png,gif,webp,heic,heif', 'max:10240'],
        ], [
            'avatar.max' => 'Profile photo must be 10 MB or smaller.',
            'cover.max' => 'Cover photo must be 10 MB or smaller.',
        ]);

        $avatarFile = $request->file('avatar');
        $coverFile = $request->file('cover');

        if (! $avatarFile && ! $coverFile) {
            return response()->json(['message' => 'Select a profile or cover photo to upload.'], 422);
        }

        $student = $this->student($request);
        $oldPaths = [];

        try {
            if ($avatarFile && Schema::hasColumn('students', 'profile_photo_path')) {
                if (filled($student->profile_photo_path)) {
                    $oldPaths[] = $student->profile_photo_path;
                }
                $storedAvatar = $storage->store($avatarFile, 'avatar-'.$student->student_id);
                $student->profile_photo_path = $storedAvatar['file_path'];
            }

            if ($coverFile && Schema::hasColumn('students', 'banner_image_path')) {
                if (filled($student->banner_image_path)) {
                    $oldPaths[] = $student->banner_image_path;
                }
                $storedCover = $storage->store($coverFile, 'cover-'.$student->student_id);
                $student->banner_image_path = $storedCover['file_path'];
            }

            $student->save();
        } catch (\Throwable $exception) {
            report($exception);

            return response()->json(['message' => 'Could not save photo. Please try again.'], 500);
        }

        foreach ($oldPaths as $oldPath) {
            $storage->deletePath($oldPath);
        }

        $student->loadMissing(['lecturer', 'supervisor', 'university']);
        $workingDaysLabel = collect(WeekPlanner::parseDays($student->working_days))
            ->map(fn (int $day) => WeekPlanner::DAY_NAMES[$day] ?? null)
            ->filter()
            ->implode(', ');

        return response()->json([
            'profile_photo_url' => $this->mediaUrl($student->profile_photo_path ?? null),
            'cover_photo_url' => $this->mediaUrl($student->banner_image_path ?? null),
            'student' => $this->profileStudentPayload($student, $workingDaysLabel),
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function profileStudentPayload(Student $student, string $workingDaysLabel): array
    {
        $supervisor = $student->supervisor;

        return [
            'id' => (int) $student->student_id,
            'name' => $student->name,
            'email' => $student->email,
            'matric_no' => $student->matric_no,
            'phone_no' => $student->phone_no,
            'course' => $student->course,
            'university' => $student->university?->name,
            'lecturer' => $student->lecturer?->name,
            'lecturer_email' => $student->lecturer?->email,
            'lecturer_faculty' => $student->lecturer?->faculty,
            'supervisor' => $supervisor?->name,
            'supervisor_email' => $supervisor?->email,
            'internship_role' => $student->internship_role,
            'internship_start' => $student->internship_start?->toDateString(),
            'internship_weeks' => $student->internship_weeks,
            'working_days' => $workingDaysLabel,
            'working_days_list' => WeekPlanner::parseDays($student->working_days),
            'profile_photo_url' => $this->mediaUrl($student->profile_photo_path ?? null),
            'cover_photo_url' => $this->mediaUrl($student->banner_image_path ?? null),
            'company' => [
                'name' => $student->company_name ?: $supervisor?->company_name,
                'department' => $student->department,
                'address' => $student->organization_address,
                'phone' => $student->company_phone,
                'email' => $student->company_email,
            ],
            'industry_supervisor' => [
                'name' => $student->company_supervisor_name ?: $supervisor?->name,
                'position' => $student->company_supervisor_position ?: $supervisor?->position,
                'phone' => $student->company_supervisor_phone ?: $supervisor?->phone,
                'email' => $student->company_supervisor_email ?: $supervisor?->email,
            ],
        ];
    }

    private function mediaUrl(?string $path): ?string
    {
        $trimmed = trim((string) $path);
        if ($trimmed === '') {
            return null;
        }

        return Str::startsWith($trimmed, ['http://', 'https://'])
            ? $trimmed
            : '/'.ltrim($trimmed, '/');
    }

    private function student(Request $request): Student
    {
        $student = $request->user();
        abort_unless($student instanceof Student, 403);

        return $student;
    }

    /**
     * @return array<string, mixed>
     */
    private function entryPayload(Logbook $entry): array
    {
        return [
            'id' => (int) $entry->logbook_id,
            'date' => $entry->activity_date?->toDateString(),
            'week' => (int) $entry->week_no,
            'description' => $entry->description,
            'status' => $entry->status,
            'supervisor_status' => $entry->supervisor_status,
            'editable' => $entry->isEditableByStudent(),
            'attachments' => $entry->attachments->map(fn ($attachment) => [
                'id' => (int) $attachment->attachment_id,
                'name' => $attachment->file_name,
                'url' => $attachment->url,
                'kind' => $attachment->kind(),
            ])->values(),
            'feedback' => $entry->feedbacks->map(fn ($feedback) => [
                'comment' => $feedback->comment,
                'date' => $feedback->feedback_date,
                'reviewer' => $feedback->supervisor?->name ?? $feedback->lecturer?->name,
            ])->values(),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function todoPayload(Todo $todo, Carbon $today): array
    {
        return [
            'id' => (int) $todo->todo_id,
            'title' => $todo->title,
            'due_date' => $todo->due_date?->toDateString(),
            'done' => (bool) $todo->is_done,
            'assigned' => $todo->isAssigned(),
            'overdue' => ! $todo->is_done
                && $todo->due_date !== null
                && $todo->due_date->lt($today->copy()->startOfDay()),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function attendancePayload(Attendance $record): array
    {
        return [
            'date' => $record->attendance_date?->toDateString(),
            'status' => $record->status,
            'check_in' => $record->checkInLocal(),
            'check_in_iso' => $record->check_in?->toIso8601String(),
            'check_out' => $record->checkOutLocal(),
            'check_out_iso' => $record->check_out?->toIso8601String(),
            'day_off_type' => $record->day_off_type,
            'work_mode' => $record->work_mode,
            'location_name' => $record->location_name,
            'location_status' => $record->location_status,
            'latitude' => $record->latitude !== null ? (float) $record->latitude : null,
            'longitude' => $record->longitude !== null ? (float) $record->longitude : null,
            'location_accuracy' => $record->location_accuracy !== null ? (int) $record->location_accuracy : null,
            'note' => $record->note,
            'worked' => $record->workedLabel(),
        ];
    }
}
