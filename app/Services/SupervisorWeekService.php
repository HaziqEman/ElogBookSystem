<?php

namespace App\Services;

use App\Http\Requests\Supervisor\SupervisorWeekReviewRequest;
use App\Models\Attendance;
use App\Models\Feedback;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\WeekSubmission;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class SupervisorWeekService
{
    /**
     * @return array{student_id: int, week_no: int}|null
     */
    public function nextWaitingWeek(Supervisor $supervisor): ?array
    {
        $studentIds = Student::where('supervisor_id', $supervisor->supervisor_id)->pluck('student_id');
        $students = Student::whereIn('student_id', $studentIds)->get()->keyBy('student_id');
        $submissions = WeekSubmission::whereIn('student_id', $studentIds)
            ->orderBy('sent_at')
            ->orderBy('week_no')
            ->get();

        foreach ($submissions as $submission) {
            $student = $students->get($submission->student_id);

            if (! $student) {
                continue;
            }

            $planner = new WeekPlanner($student, Carbon::now(Attendance::TIMEZONE));
            $waiting = $planner->hasStart()
                && $this->pending($this->weekEntries($student, (int) $submission->week_no, $planner))->exists();

            if ($waiting) {
                return [
                    'student_id' => (int) $submission->student_id,
                    'week_no' => (int) $submission->week_no,
                ];
            }
        }

        return null;
    }

    /**
     * @return array{chips: array, total: int, current: ?int, selected: ?array}
     */
    public function pageData(Student $student, Carbon $now, mixed $requestedWeek): array
    {
        $planner = new WeekPlanner($student, $now);
        $batch = app(WeekBatchService::class);
        $submissions = WeekSubmission::where('student_id', $student->student_id)->get()->keyBy('week_no');
        $stats = [];
        $weekRanges = [];

        $total = $planner->hasStart() ? $planner->totalWeeks() : 0;
        $current = $planner->hasStart() ? $planner->currentWeek() : null;
        $attendanceByDate = collect();

        for ($number = 1; $number <= $total; $number++) {
            $start = $planner->weekStart($number);
            $weekRanges[$number] = [$start->toDateString(), $start->copy()->addDays(6)->toDateString()];
        }

        if ($total > 0) {
            $attendanceByDate = Attendance::where('student_id', $student->student_id)
                ->whereBetween('attendance_date', [
                    $planner->weekStart(1)->toDateString(),
                    $planner->weekStart($total)->addDays(6)->toDateString(),
                ])
                ->get()
                ->keyBy(fn (Attendance $attendance) => $attendance->attendance_date->toDateString());
        }

        foreach (Logbook::where('student_id', $student->student_id)
            ->selectRaw('week_no, activity_date, supervisor_status, COUNT(*) as c')
            ->groupBy('week_no', 'activity_date', 'supervisor_status')
            ->get() as $row) {
            $number = (int) $row->week_no;
            $activityDate = Carbon::parse($row->activity_date)->toDateString();

            if (! isset($weekRanges[$number])
                || $activityDate < $weekRanges[$number][0]
                || $activityDate > $weekRanges[$number][1]) {
                continue;
            }

            $status = $row->supervisor_status ?: Logbook::SUPERVISOR_STATUS_PENDING;
            $stats[$number][$status] = ($stats[$number][$status] ?? 0) + (int) $row->c;
        }

        $chips = [];

        for ($number = 1; $number <= $total; $number++) {
            $group = $stats[$number] ?? [];
            $pending = $group[Logbook::SUPERVISOR_STATUS_PENDING] ?? 0;
            $revision = $group[Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED] ?? 0;
            $entries = array_sum($group);
            $sent = $submissions->has($number);
            $attendanceGap = 0;
            $weekStart = $planner->weekStart($number);
            $lastCompletedDay = $now->copy()->startOfDay()->subDay();
            $weekEnd = $weekStart->copy()->addDays(6);

            if ($weekEnd->gt($lastCompletedDay)) {
                $weekEnd = $lastCompletedDay;
            }

            for ($date = $weekStart->copy(); $date->lte($weekEnd); $date->addDay()) {
                if (! $planner->isWorkingDay($date)) {
                    continue;
                }

                $attendance = $attendanceByDate->get($date->toDateString());

                if (! $attendance || (! $attendance->check_in && ! $attendance->isDayOff())) {
                    $attendanceGap++;
                }
            }

            if ($sent && $pending > 0) {
                $state = 'waiting';
            } elseif ($sent && $revision > 0) {
                $state = 'revision';
            } elseif ($sent && $entries > 0) {
                $state = 'reviewed';
            } elseif ($current !== null && $number === $current) {
                $state = 'current';
            } elseif ($current !== null && $number > $current) {
                $state = 'locked';
            } else {
                $state = 'empty';
            }

            $chips[] = [
                'number' => $number,
                'state' => $state,
                'pending' => $pending,
                'entries' => $entries,
                'attendance_gap' => $attendanceGap,
            ];
        }

        $waitingWeeks = collect($chips)->where('state', 'waiting')->pluck('number');
        $default = $waitingWeeks->first()
            ?? $submissions->keys()->max()
            ?? max(1, min($total ?: 1, (int) $current));
        $week = $total > 0 ? max(1, min($total, (int) ($requestedWeek ?? $default))) : null;
        $selected = null;

        if ($week) {
            $days = $this->buildDays($student, $planner, $week, $now);
            $submission = $submissions->get($week);
            $entries = $days->flatMap(fn ($day) => $day['entries']);
            $summary = null;
            $stale = false;

            if ($submission && $submission->ai_summary) {
                $summary = $submission->ai_summary;
                $stale = $submission->ai_hash !== app(WeekSummaryService::class)->hash($entries);
            }

            $selected = [
                'number' => $week,
                'start' => $planner->weekStart($week)->copy(),
                'end' => $planner->weekStart($week)->copy()->addDays(6),
                'closes' => $batch->lastWorkingDay($planner, $week),
                'days' => $days,
                'submission' => $submission,
                'sent' => (bool) $submission,
                'entries' => $entries,
                'pending' => $entries->filter(fn ($entry) => ($entry->supervisor_status ?? Logbook::SUPERVISOR_STATUS_PENDING) === Logbook::SUPERVISOR_STATUS_PENDING)->count(),
                'validated' => $entries->where('supervisor_status', Logbook::SUPERVISOR_STATUS_VALIDATED)->count(),
                'revision' => $entries->where('supervisor_status', Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED)->count(),
                'summary' => ($summary && ! $stale) ? $summary : null,
                'missing' => $this->missingLabels($days),
            ];
        }

        return [
            'chips' => $chips,
            'total' => $total,
            'current' => $current,
            'selected' => $selected,
        ];
    }

    /**
     * @return array{empty: true}|array{empty: false, summary: array, missing: array, generatedAt: mixed}|null
     */
    public function summaryData(Student $student, int $week, bool $force, Carbon $now): ?array
    {
        $planner = new WeekPlanner($student, $now);

        if (! $planner->hasStart() || $week < 1 || $week > $planner->totalWeeks()) {
            return null;
        }

        $days = $this->buildDays($student, $planner, $week, $now);
        $entries = $days->flatMap(fn ($day) => $day['entries']);

        if ($entries->isEmpty()) {
            return ['empty' => true];
        }

        $submission = WeekSubmission::where('student_id', $student->student_id)
            ->where('week_no', $week)
            ->first();
        $summaryService = app(WeekSummaryService::class);
        $hash = $summaryService->hash($entries);

        if (! $force && $submission && $submission->ai_summary && $submission->ai_hash === $hash) {
            $summary = $submission->ai_summary;
        } else {
            $summary = $summaryService->summarise($entries);

            if ($submission && empty($summary['fallback'])) {
                $submission->update([
                    'ai_summary' => $summary,
                    'ai_hash' => $hash,
                    'ai_generated_at' => now(),
                ]);
            }
        }

        return [
            'empty' => false,
            'summary' => $summary,
            'missing' => $this->missingLabels($days),
            'generatedAt' => ($submission && $submission->ai_hash === $hash) ? $submission->ai_generated_at : null,
        ];
    }

    public function submission(Student $student, int $week): ?WeekSubmission
    {
        return WeekSubmission::where('student_id', $student->student_id)
            ->where('week_no', $week)
            ->first();
    }

    /**
     * @param array{decision: array<int|string, string>, comment?: array<int|string, string|null>} $data
     * @return array{redirect: string, flash: ?string, message: ?string, input: bool, errors: array<string, string>}
     */
    public function review(
        Student $student,
        Supervisor $supervisor,
        WeekSubmission $submission,
        int $week,
        array $data,
        SupervisorWeekReviewRequest $request
    ): array {
        $back = '/supervisor/students/'.$student->student_id.'?week='.$week;
        $planner = new WeekPlanner($student, Carbon::now(Attendance::TIMEZONE));
        $entries = $this->pending($this->weekEntries($student, $week, $planner))
            ->whereIn('logbook_id', array_keys($data['decision']))
            ->get();

        if ($entries->isEmpty()) {
            return [
                'redirect' => $back,
                'flash' => 'error',
                'message' => 'Nothing left to review in this week.',
                'input' => false,
                'errors' => [],
            ];
        }

        $errors = $request->revisionCommentErrors($entries);

        if ($errors) {
            return [
                'redirect' => $back,
                'flash' => null,
                'message' => null,
                'input' => true,
                'errors' => $errors,
            ];
        }

        $validated = 0;
        $revisions = 0;

        try {
            DB::transaction(function () use ($entries, $data, $supervisor, $submission, $student, $week, $planner, &$validated, &$revisions): void {
                foreach ($entries as $entry) {
                    $decision = $data['decision'][$entry->logbook_id];
                    $comment = trim((string) ($data['comment'][$entry->logbook_id] ?? ''));
                    $entry->update(['supervisor_status' => $decision]);
                    $decision === Logbook::SUPERVISOR_STATUS_VALIDATED ? $validated++ : $revisions++;

                    if ($comment !== '') {
                        Feedback::create([
                            'logbook_id' => $entry->logbook_id,
                            'supervisor_id' => $supervisor->supervisor_id,
                            'comment' => $comment,
                            'feedback_date' => now()->toDateString(),
                        ]);
                    }
                }

                $stillPending = $this->pending($this->weekEntries($student, $week, $planner))->exists();
                $submission->update(['reviewed_at' => $stillPending ? null : now()]);
            });
        } catch (\Throwable $e) {
            Log::error('Week review failed: '.$e->getMessage());

            return [
                'redirect' => $back,
                'flash' => 'error',
                'message' => 'Could not save the review. Please try again.',
                'input' => true,
                'errors' => [],
            ];
        }

        app(NotificationService::class)->weekReviewed($student, $week, $supervisor->name, $validated, $revisions);

        $message = 'Week '.$week.' saved: '.$validated.' validated'.($revisions ? ', '.$revisions.' sent back for revision' : '').'.';
        $nextWeek = WeekSubmission::where('student_id', $student->student_id)
            ->where('week_no', '!=', $week)
            ->orderBy('week_no')
            ->get()
            ->first(fn ($submission) => $this->pending(
                $this->weekEntries($student, (int) $submission->week_no, $planner)
            )->exists());

        return [
            'redirect' => $nextWeek
                ? '/supervisor/students/'.$student->student_id.'?week='.$nextWeek->week_no
                : '/supervisor/dashboard',
            'flash' => 'success',
            'message' => $message,
            'input' => false,
            'errors' => [],
        ];
    }

    /**
     * One row per day of the week: entries, leave/MC, missing, upcoming.
     */
    private function buildDays(Student $student, WeekPlanner $planner, int $week, Carbon $now): Collection
    {
        $start = $planner->weekStart($week)->copy()->startOfDay();
        $end = $start->copy()->addDays(6);

        $logs = Logbook::with(['attachments', 'feedbacks.supervisor'])
            ->where('student_id', $student->student_id)
            ->where('week_no', $week)
            ->orderBy('activity_date')
            ->orderBy('logbook_id')
            ->get()
            ->groupBy(fn ($logbook) => Carbon::parse($logbook->activity_date)->toDateString());

        $attendance = Attendance::where('student_id', $student->student_id)
            ->whereBetween('attendance_date', [$start->toDateString(), $end->toDateString()])
            ->get()
            ->keyBy(fn ($attendance) => $attendance->attendance_date->toDateString());
        $off = $attendance->filter(fn (Attendance $record) => $record->isDayOff());

        $today = $now->copy()->startOfDay();
        $days = collect();

        for ($index = 0; $index < 7; $index++) {
            $date = $start->copy()->addDays($index);
            $key = $date->toDateString();
            $entries = $logs->get($key, collect());
            $working = $planner->isWorkingDay($date);

            if ($entries->isNotEmpty()) {
                $state = 'entries';
            } elseif ($off->has($key)) {
                $state = 'dayoff';
            } elseif (! $working) {
                continue;
            } elseif ($date->gt($today)) {
                $state = 'upcoming';
            } elseif ($date->isSameDay($today)) {
                $state = 'today';
            } else {
                $state = 'missing';
            }

            $days->push([
                'date' => $date,
                'key' => $key,
                'state' => $state,
                'working' => $working,
                'extra' => $entries->isNotEmpty() && ! $working,
                'entries' => $entries,
                'attendance' => $attendance->get($key),
                'off' => $off->get($key),
            ]);
        }

        return $days;
    }

    private function missingLabels(Collection $days): array
    {
        return $days->where('state', 'missing')
            ->map(fn ($day) => 'No entry for '.$day['date']->format('l, d M').'.')
            ->values()
            ->all();
    }

    /**
     * @param Builder<Logbook> $query
     * @return Builder<Logbook>
     */
    private function pending(Builder $query): Builder
    {
        return $query->where(fn ($builder) => $builder->where('supervisor_status', Logbook::SUPERVISOR_STATUS_PENDING)
            ->orWhereNull('supervisor_status'));
    }

    /**
     * The review page shows only entries whose activity dates fall within the selected calendar week.
     *
     * @return Builder<Logbook>
     */
    private function weekEntries(Student $student, int $week, WeekPlanner $planner): Builder
    {
        if (! $planner->hasStart() || $week < 1 || $week > $planner->totalWeeks()) {
            return Logbook::whereRaw('1 = 0');
        }

        $start = $planner->weekStart($week);

        return Logbook::where('student_id', $student->student_id)
            ->where('week_no', $week)
            ->whereBetween('activity_date', [$start->toDateString(), $start->copy()->addDays(6)->toDateString()]);
    }
}
