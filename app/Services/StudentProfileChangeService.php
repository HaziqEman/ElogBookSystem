<?php

namespace App\Services;

use App\Models\Admin;
use App\Models\Student;
use App\Models\StudentProfileChangeRequest;
use App\Models\Supervisor;
use App\Models\UserNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Students edit their own profile, but nothing changes until an admin confirms it.
 */
class StudentProfileChangeService
{
    public const FIELD_LABELS = [
        'name' => 'Full name',
        'phone_no' => 'Phone number',
        'course' => 'Course',
        'internship_role' => 'Internship role',
        'internship_start' => 'Internship start date',
        'internship_weeks' => 'Total weeks',
        'working_days' => 'Working days',
        'company_name' => 'Company name',
        'department' => 'Department',
        'organization_address' => 'Workplace address',
        'company_phone' => 'Office phone',
        'company_email' => 'Workplace email',
        'company_supervisor_name' => 'Industry supervisor name',
        'company_supervisor_position' => 'Supervisor position',
        'company_supervisor_phone' => 'Supervisor phone',
        'company_supervisor_email' => 'Supervisor email',
    ];

    public function __construct(protected NotificationService $notifications) {}

    /** @return array<string, array<int, string>|string> */
    public function validationRules(): array
    {
        return [
            'name' => 'sometimes|required|string|max:255',
            'phone_no' => 'sometimes|nullable|string|max:50',
            'course' => 'sometimes|nullable|string|max:255',
            'internship_role' => 'sometimes|nullable|string|max:150',
            'internship_start' => 'sometimes|nullable|date|after_or_equal:2020-01-01|before_or_equal:2100-12-31',
            'internship_weeks' => 'sometimes|nullable|integer|between:1,52',
            'working_days' => 'sometimes|nullable|array',
            'working_days.*' => 'integer|between:1,7',
            'company_name' => 'sometimes|nullable|string|max:255',
            'department' => 'sometimes|nullable|string|max:255',
            'organization_address' => 'sometimes|nullable|string|max:500',
            'company_phone' => 'sometimes|nullable|string|max:50',
            'company_email' => 'sometimes|nullable|email|max:255',
            'company_supervisor_name' => 'sometimes|nullable|string|max:255',
            'company_supervisor_position' => 'sometimes|nullable|string|max:255',
            'company_supervisor_phone' => 'sometimes|nullable|string|max:50',
            'company_supervisor_email' => 'sometimes|nullable|email|max:255',
        ];
    }

    public function pendingFor(Student $student): ?StudentProfileChangeRequest
    {
        if (! Schema::hasTable('student_profile_change_requests')) {
            return null;
        }

        return StudentProfileChangeRequest::where('student_id', $student->student_id)
            ->where('status', StudentProfileChangeRequest::STATUS_PENDING)
            ->latest('id')
            ->first();
    }

    public function latestDecidedFor(Student $student): ?StudentProfileChangeRequest
    {
        if (! Schema::hasTable('student_profile_change_requests')) {
            return null;
        }

        return StudentProfileChangeRequest::where('student_id', $student->student_id)
            ->where('status', '!=', StudentProfileChangeRequest::STATUS_PENDING)
            ->latest('id')
            ->first();
    }

    /**
     * Save the requested edits as "pending" and alert every admin.
     * Returns null when nothing differs from the confirmed profile.
     *
     * @param  array<string, mixed>  $validated
     */
    public function submit(Student $student, array $validated): ?StudentProfileChangeRequest
    {
        $changes = [];
        $previous = [];

        foreach (array_keys(self::FIELD_LABELS) as $field) {
            if (! array_key_exists($field, $validated)) {
                continue;
            }

            if (! $this->columnExists($field)) {
                continue;
            }

            $new = $this->normalize($field, $validated[$field]);
            $old = $this->normalize($field, $this->currentValue($student, $field));

            if ($new === $old) {
                continue;
            }

            $changes[$field] = $new;
            $previous[$field] = $old;
        }

        if ($changes === []) {
            return null;
        }

        $request = $this->pendingFor($student);

        if ($request) {
            // Keep the oldest confirmed values as "previous", but replace the requested values.
            $request->update([
                'changes' => $changes,
                'previous_values' => $previous,
            ]);
        } else {
            $request = StudentProfileChangeRequest::create([
                'student_id' => $student->student_id,
                'status' => StudentProfileChangeRequest::STATUS_PENDING,
                'changes' => $changes,
                'previous_values' => $previous,
            ]);
        }

        $labels = array_map(fn (string $f): string => self::FIELD_LABELS[$f], array_keys($changes));

        foreach (Admin::all() as $admin) {
            $this->notifications->notify(
                $admin,
                'profile_change',
                $student->name.' requested profile changes',
                'Pending approval: '.implode(', ', $labels),
                '/admin/profile-requests',
                'profile_change:'.$student->student_id,
                true
            );
        }

        return $request;
    }

    public function approve(StudentProfileChangeRequest $request, Admin $admin, ?string $note = null): Student
    {
        $student = Student::findOrFail($request->student_id);

        DB::transaction(function () use ($request, $admin, $note, $student): void {
            $payload = [];

            foreach ($request->changes as $field => $value) {
                if (! $this->columnExists($field)) {
                    continue;
                }

                $payload[$field] = $value === '' ? null : $value;
            }

            if (array_key_exists('working_days', $payload) && Schema::hasColumn('students', 'working_schedule')) {
                $days = (string) ($payload['working_days'] ?? '');
                $history = WeekPlanner::parseSchedule($student->working_schedule, $student->working_days);
                $from = '1970-01-01';

                // Keep the old days for dates before today so past weeks are not rewritten,
                // unless the start date is being changed in the same request.
                if ($student->internship_start && ! array_key_exists('internship_start', $payload)) {
                    $from = now()->timezone(\App\Models\Attendance::TIMEZONE)->toDateString();
                }

                $list = $from === '1970-01-01'
                    ? [['from' => $from, 'days' => $days]]
                    : array_merge(
                        array_map(
                            fn (array $item): array => ['from' => $item['from'], 'days' => implode(',', $item['days'])],
                            array_values(array_filter($history, fn (array $item): bool => $item['from'] < $from))
                        ),
                        [['from' => $from, 'days' => $days]]
                    );

                $payload['working_schedule'] = json_encode($list);
            }

            if (array_key_exists('company_supervisor_email', $payload) && $payload['company_supervisor_email']) {
                $supervisorId = Supervisor::whereRaw('lower(email) = ?', [strtolower((string) $payload['company_supervisor_email'])])
                    ->value('supervisor_id');
                if ($supervisorId) {
                    $payload['supervisor_id'] = (int) $supervisorId;
                }
            }

            $student->forceFill($payload)->save();

            $request->update([
                'status' => StudentProfileChangeRequest::STATUS_APPROVED,
                'reviewed_by' => $admin->admin_id,
                'reviewed_at' => now(),
                'admin_note' => $note,
            ]);
        });

        $this->markAdminAlertsRead($student);
        $this->notifications->notify(
            $student,
            'profile_change',
            'Profile changes approved',
            'An administrator confirmed your profile updates.',
            '/student/profile'
        );

        return $student->fresh();
    }

    public function reject(StudentProfileChangeRequest $request, Admin $admin, ?string $note = null): void
    {
        $student = Student::findOrFail($request->student_id);

        $request->update([
            'status' => StudentProfileChangeRequest::STATUS_REJECTED,
            'reviewed_by' => $admin->admin_id,
            'reviewed_at' => now(),
            'admin_note' => $note,
        ]);

        $this->markAdminAlertsRead($student);
        $this->notifications->notify(
            $student,
            'profile_change',
            'Profile changes declined',
            $note ? 'Reason: '.$note : 'An administrator declined your requested profile updates.',
            '/student/profile'
        );
    }

    public function formatValue(string $field, mixed $value): string
    {
        if ($value === null || $value === '' || $value === []) {
            return '—';
        }

        if ($field === 'working_days') {
            return implode(', ', array_map(
                fn (int $day): string => WeekPlanner::DAY_NAMES[$day] ?? (string) $day,
                WeekPlanner::parseDays((string) $value)
            ));
        }

        return (string) $value;
    }

    /** @return array<string, mixed>|null */
    public function payload(?StudentProfileChangeRequest $request): ?array
    {
        if (! $request) {
            return null;
        }

        $formatted = [];
        foreach ($request->changes as $field => $value) {
            $formatted[] = [
                'field' => $field,
                'label' => self::FIELD_LABELS[$field] ?? $field,
                'from' => $this->formatValue($field, $request->previous_values[$field] ?? null),
                'to' => $this->formatValue($field, $value),
            ];
        }

        return [
            'id' => (int) $request->id,
            'status' => $request->status,
            'changes' => $request->changes,
            'previous_values' => $request->previous_values,
            'formatted_changes' => $formatted,
            'changed_fields' => array_keys($request->changes),
            'admin_note' => $request->admin_note,
            'created_at' => $request->created_at?->toIso8601String(),
            'reviewed_at' => $request->reviewed_at?->toIso8601String(),
        ];
    }

    protected function columnExists(string $field): bool
    {
        return Schema::hasColumn('students', $field);
    }

    protected function currentValue(Student $student, string $field): mixed
    {
        return match ($field) {
            'internship_start' => $student->internship_start?->toDateString(),
            'working_days' => implode(',', WeekPlanner::parseDays($student->working_days)),
            default => $student->getAttribute($field),
        };
    }

    protected function normalize(string $field, mixed $value): string|int|null
    {
        if ($field === 'working_days') {
            $days = is_array($value) ? $value : explode(',', (string) $value);
            $days = collect($days)
                ->map(fn ($day) => (int) $day)
                ->filter(fn (int $day) => $day >= 1 && $day <= 7)
                ->unique()
                ->sort()
                ->values()
                ->all();

            return implode(',', $days ?: WeekPlanner::DEFAULT_DAYS);
        }

        if ($field === 'internship_start') {
            $trimmed = trim((string) $value);

            return $trimmed === '' ? null : substr($trimmed, 0, 10);
        }

        if ($field === 'internship_weeks') {
            return $value === null || $value === '' ? null : (int) $value;
        }

        $trimmed = trim((string) ($value ?? ''));

        return $trimmed === '' ? null : $trimmed;
    }

    protected function markAdminAlertsRead(Student $student): void
    {
        if (! Schema::hasTable('user_notifications')) {
            return;
        }

        UserNotification::where('recipient_type', Admin::class)
            ->where('group_key', 'profile_change:'.$student->student_id)
            ->whereNull('read_at')
            ->update(['read_at' => now()]);
    }
}
