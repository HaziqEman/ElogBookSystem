<?php

namespace App\Livewire\Lecturer;

use App\Models\Attendance;
use App\Services\LecturerInsights;
use Carbon\Carbon;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Str;
use Illuminate\View\View;
use Livewire\Component;

class Dashboard extends Component
{
    private const PER_PAGE = 8;

    private const FILTERS = [
        'all',
        'attention',
        'attendance',
        'logbook',
        'risk',
        'review',
        'revision',
        'tasks',
        'nodates',
    ];

    public string $q = '';

    public string $filter = 'all';

    public int $page = 1;

    public function mount(): void
    {
        $this->q = (string) request()->query('q', '');
        $this->filter = (string) request()->query('filter', 'all');
        $requestedPage = filter_var(request()->query('page', 1), FILTER_VALIDATE_INT);
        $this->page = max(1, $requestedPage ?: 1);
    }

    public function setResults(string $q, string $filter, int $page = 1): void
    {
        abort_unless(in_array($filter, self::FILTERS, true), 422);

        $this->q = trim($q);
        $this->filter = $filter;
        $this->page = max(1, $page);
    }

    public function render(): View
    {
        $lecturer = Auth::guard('lecturer')->user();
        abort_unless($lecturer, 403);

        abort_unless(in_array($this->filter, self::FILTERS, true), 422);

        $today = Carbon::now(Attendance::TIMEZONE);
        $insights = (new LecturerInsights($lecturer, $today))->build();
        $rows = $insights['students']->values();
        $order = ['High' => 3, 'Medium' => 2, 'Low' => 1];
        $rows = $rows->sort(function ($a, $b) use ($order) {
            return [$order[$b['priority'] ?? ''] ?? 0, mb_strtolower((string) $a['student']->name)]
                <=> [$order[$a['priority'] ?? ''] ?? 0, mb_strtolower((string) $b['student']->name)];
        })->values();
        $needle = mb_strtolower(trim($this->q));
        $matchingRows = $rows->filter(function (array $row) use ($needle): bool {
            $student = $row['student'];
            $matchesSearch = $needle === ''
                || mb_stripos($student->name.' '.$student->matric_no, $needle) !== false;
            $matchesFilter = match ($this->filter) {
                'attention' => in_array($row['priority'], ['High', 'Medium'], true),
                'attendance' => $row['recent_missing_attendance'] > 0,
                'logbook' => $row['missing_entries'] > 0,
                'risk' => $row['priority'] === 'High',
                'review' => $row['review_label'] === 'Pending review',
                'revision' => $row['review_label'] === 'Revision requested',
                'tasks' => $row['tasks_overdue'] > 0,
                'nodates' => ! $row['has_dates'],
                default => true,
            };

            return $matchesSearch && $matchesFilter;
        })->values();
        $totalMatches = $matchingRows->count();
        $pageCount = max(1, (int) ceil($totalMatches / self::PER_PAGE));
        $this->page = min($this->page, $pageCount);
        $studentPage = $matchingRows
            ->forPage($this->page, self::PER_PAGE)
            ->values();

        $kpis = $insights['kpis'];
        $studentCount = max(1, $kpis['students']);
        $kpiCards = [
            [
                'label' => 'Assigned students',
                'value' => $kpis['students'],
                'icon' => 'fa-users',
                'surface' => 'border-[#D3E0FF] bg-[#EEF3FF]',
                'tile' => 'text-[#1F45D6]',
                'bar' => $kpis['students'] > 0 ? 100 : 0,
                'barColor' => 'bg-[#2F5BFF]',
                'filter' => 'all',
                'note' => $kpis['no_dates'] > 0
                    ? $kpis['no_dates'].' without internship dates'
                    : 'All have internship dates',
            ],
            [
                'label' => 'Attendance alerts',
                'value' => $kpis['attendance_alerts'],
                'icon' => 'fa-calendar-xmark',
                'surface' => 'border-[#FBCFCB] bg-[#FFF1EF]',
                'tile' => 'text-[#BE123C]',
                'bar' => (int) round($kpis['attendance_alerts'] / $studentCount * 100),
                'barColor' => 'bg-[#F43F5E]',
                'filter' => 'attendance',
                'note' => 'students missed a day in the last 5 working days',
            ],
            [
                'label' => 'Overdue logbooks',
                'value' => $kpis['missing_entries'],
                'icon' => 'fa-file-circle-exclamation',
                'surface' => 'border-[#FDE2B8] bg-[#FFF7EA]',
                'tile' => 'text-[#B45309]',
                'bar' => (int) round($kpis['students_missing'] / $studentCount * 100),
                'barColor' => 'bg-[#F59E0B]',
                'filter' => 'logbook',
                'note' => 'missing entries across '.$kpis['students_missing'].' '.Str::plural('student', $kpis['students_missing']),
            ],
            [
                'label' => 'At-risk students',
                'value' => $kpis['at_risk'],
                'icon' => 'fa-triangle-exclamation',
                'surface' => 'border-[#BFEBD3] bg-[#EEFAF3]',
                'tile' => 'text-[#047857]',
                'bar' => (int) round($kpis['at_risk'] / $studentCount * 100),
                'barColor' => 'bg-[#10B981]',
                'filter' => 'risk',
                'note' => 'with a high-priority issue',
                'title' => 'At risk means 3 or more missing attendance days in the last 5 working days, 3 or more overdue entries, or no update for 5 working days.',
            ],
            [
                'label' => 'Tasks completed',
                'value' => $kpis['task_rate'],
                'icon' => 'fa-list-check',
                'surface' => 'border-[#DDD0FB] bg-[#F5F0FF]',
                'tile' => 'text-[#6D28D9]',
                'bar' => $kpis['task_rate'] ?? 0,
                'barColor' => 'bg-[#8B5CF6]',
                'filter' => 'tasks',
                'suffix' => '%',
                'note' => $kpis['students_overdue_tasks'].' '.Str::plural('student', $kpis['students_overdue_tasks']).' with overdue tasks',
                'title' => 'Counts only. Task titles stay private to each student.',
            ],
        ];

        $greeting = $today->hour < 12 ? 'Good morning' : ($today->hour < 17 ? 'Good afternoon' : 'Good evening');
        $weekChart = $insights['week_chart'];
        $barMax = max(
            1,
            (int) collect($weekChart)->max('expected'),
            (int) collect($weekChart)->max('submitted'),
        );

        return view('livewire.lecturer.dashboard', [
            'lecturer' => $lecturer,
            'today' => $today,
            'greeting' => $greeting,
            'kpis' => $kpis,
            'kpiCards' => $kpiCards,
            'weekChart' => $weekChart,
            'barMax' => $barMax,
            'trend' => $insights['trend'],
            'students' => $studentPage,
            'totalStudents' => $rows->count(),
            'totalMatches' => $totalMatches,
            'pageCount' => $pageCount,
            'page' => $this->page,
            'perPage' => self::PER_PAGE,
            'q' => $this->q,
            'filter' => $this->filter,
        ]);
    }
}
