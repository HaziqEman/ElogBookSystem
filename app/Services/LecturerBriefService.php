<?php

namespace App\Services;

use App\Models\Lecturer;
use App\Models\Student;
use App\Models\WeekSubmission;
use Carbon\Carbon;
use Illuminate\Support\Str;

class LecturerBriefService
{
    public function __construct(protected Lecturer $lecturer, protected Carbon $now)
    {
        $this->now = $now->copy();
    }

    public function items(): array
    {
        $insights = (new LecturerInsights($this->lecturer, $this->now))->build();
        $summaries = $this->summaryItems();
        $attention = $insights['attention']
            ->take(6)
            ->map(fn (array $row) => $this->attentionItem($row))
            ->all();

        if ($summaries === []) {
            return $attention;
        }

        return [
            $summaries[0],
            ...$attention,
            ...array_slice($summaries, 1),
        ];
    }

    protected function summaryItems(): array
    {
        $studentIds = Student::query()
            ->where('lecturer_id', $this->lecturer->lecturer_id)
            ->select('student_id');

        $latestWeeks = WeekSubmission::query()
            ->whereIn('student_id', $studentIds)
            ->whereNotNull('sent_at')
            ->selectRaw('student_id, MAX(week_no) as week_no')
            ->groupBy('student_id');

        return WeekSubmission::query()
            ->joinSub($latestWeeks, 'latest_weeks', function ($join) {
                $join->on('week_submissions.student_id', '=', 'latest_weeks.student_id')
                    ->on('week_submissions.week_no', '=', 'latest_weeks.week_no');
            })
            ->select('week_submissions.*')
            ->with('student')
            ->orderByDesc('week_submissions.sent_at')
            ->limit(10)
            ->get()
            ->filter(fn (WeekSubmission $submission) => $submission->student !== null)
            ->map(fn (WeekSubmission $submission) => $this->summaryItem($submission))
            ->values()
            ->all();
    }

    protected function summaryItem(WeekSubmission $submission): array
    {
        $student = $submission->student;
        $summary = is_array($submission->ai_summary) ? $submission->ai_summary : null;
        $fallback = (bool) ($summary['fallback'] ?? false);
        $flags = collect($summary['flagged_entries'] ?? [])
            ->filter(fn ($flag) => is_array($flag) && isset($flag['entry_id']))
            ->values();
        $days = collect($summary['days'] ?? [])
            ->filter(fn ($day) => is_array($day))
            ->values();
        $verdict = is_array($summary['verdict'] ?? null) ? $summary['verdict'] : [];
        $flaggedCount = $flags->count();
        $totalCount = max($days->count(), (int) ($verdict['total_count'] ?? 0), $flaggedCount);
        $url = '/lecturer/students/'.$student->student_id.'?week='.$submission->week_no.'#week-summary';
        $generatedAt = optional($submission->ai_generated_at)->timestamp ?? 'not-generated';

        $title = match (true) {
            ! $summary => 'AI summary ready to generate',
            $fallback => 'AI review unavailable',
            $flaggedCount > 0 => $flaggedCount.' of '.$totalCount.' '.Str::plural('entry', $totalCount).' '.($totalCount === 1 ? 'needs' : 'need').' more detail',
            default => 'No entries flagged for more detail',
        };

        return [
            'key' => 'ai-summary:'.$student->student_id.':'.$submission->week_no.':'.$generatedAt,
            'kind' => 'ai_summary',
            'level' => $flaggedCount > 0 ? 'high' : 'info',
            'title' => $title,
            'text' => $student->name.' · Week '.$submission->week_no,
            'url' => $url,
            'action' => $summary ? 'Review summary' : 'Open to generate',
            'clarification_url' => $flags->isNotEmpty()
                ? '/lecturer/students/'.$student->student_id.'?week='.$submission->week_no.'&clarify=1#clarification-panel'
                : null,
            'clarification_action' => 'Request clarification',
            'fallback' => $fallback,
            'days' => $days->take(7)->map(fn (array $day) => [
                'label' => isset($day['date']) ? Carbon::parse($day['date'])->format('D d M') : 'Day',
                'flagged' => (bool) ($day['flagged'] ?? false),
            ])->all(),
            'flags' => $flags->take(2)->map(fn (array $flag) => [
                'quote' => Str::limit(strip_tags((string) ($flag['quote'] ?? '')), 110),
                'reason' => Str::limit(strip_tags((string) ($flag['reason'] ?? '')), 100),
            ])->all(),
            'total_flagged' => $flaggedCount,
        ];
    }

    protected function attentionItem(array $row): array
    {
        $student = $row['student'];
        $issue = (string) ($row['main_issue'] ?? 'A student needs attention');

        if (($row['extra_issues'] ?? 0) > 0) {
            $issue .= ' · +'.(int) $row['extra_issues'].' more';
        }

        return [
            'key' => 'attention:'.$student->student_id.':'.substr(hash('sha256', $issue), 0, 12),
            'kind' => 'attention',
            'level' => strtolower((string) ($row['priority'] ?? 'info')),
            'title' => $student->name,
            'text' => $issue,
            'url' => '/lecturer/students/'.$student->student_id,
            'action' => 'View student',
        ];
    }
}
