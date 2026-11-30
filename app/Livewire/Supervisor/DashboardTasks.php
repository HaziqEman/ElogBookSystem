<?php

namespace App\Livewire\Supervisor;

use App\Models\Attendance;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\Todo;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\Auth;
use Illuminate\View\View;
use Livewire\Attributes\Locked;
use Livewire\Component;

class DashboardTasks extends Component
{
    private const FILTERS = ['open', 'overdue', 'done'];

    #[Locked]
    public string $taskFilter = 'overdue';

    #[Locked]
    public string $defaultTaskFilter = 'overdue';

    #[Locked]
    public array $pageQuery = [];

    #[Locked]
    public array $taskCounts = [];

    #[Locked]
    public array $taskPreviews = [];

    public function mount(array $pageQuery = []): void
    {
        $this->pageQuery = $pageQuery;
        $this->loadTaskData();

        $requestedFilter = request()->query('task_filter');
        $this->taskFilter = is_string($requestedFilter) && in_array($requestedFilter, self::FILTERS, true)
            ? $requestedFilter
            : $this->defaultTaskFilter;
    }

    public function refreshTasks(string $filter): void
    {
        abort_unless(in_array($filter, self::FILTERS, true), 422);

        $this->taskFilter = $filter;
        $this->loadTaskData();

        $this->dispatch(
            'supervisor-task-card-refreshed',
            taskCounts: $this->taskCounts,
            taskPreviews: $this->taskPreviews,
            defaultTaskFilter: $this->defaultTaskFilter,
        );
    }

    public function render(): View
    {
        $this->currentSupervisor();

        return view('supervisor.dashboard.task-card', [
            'taskCounts' => $this->taskCounts,
            'taskFilter' => $this->taskFilter,
            'defaultTaskFilter' => $this->defaultTaskFilter,
            'taskPageQuery' => $this->pageQuery,
            'taskPreviews' => $this->taskPreviews,
        ]);
    }

    private function loadTaskData(): void
    {
        $supervisor = $this->currentSupervisor();
        $today = Carbon::now(Attendance::TIMEZONE);
        $todayKey = $today->toDateString();
        $tasks = $this->assignedTasksQuery($supervisor);

        $this->taskCounts = [
            'done' => (clone $tasks)->completed()->count(),
            'overdue' => (clone $tasks)->overdueAsOf($todayKey)->count(),
            'open' => (clone $tasks)->currentOpen($todayKey)->count(),
        ];
        $this->defaultTaskFilter = $this->taskCounts['overdue'] > 0 ? 'overdue' : 'open';
        $this->taskPreviews = [
            'overdue' => $this->previewTasks(clone $tasks, 'overdue', $todayKey),
            'open' => $this->previewTasks(clone $tasks, 'open', $todayKey),
            'done' => $this->previewTasks(clone $tasks, 'done', $todayKey),
        ];
    }

    private function previewTasks(Builder $tasks, string $filter, string $todayKey): array
    {
        if ($filter === 'open') {
            $tasks->currentOpen($todayKey);
        } elseif ($filter === 'overdue') {
            $tasks->overdueAsOf($todayKey);
        } elseif ($filter === 'done') {
            $tasks->completed();
        } else {
            abort(422);
        }

        return $tasks
            ->with('student')
            ->orderByRaw('due_date IS NULL')
            ->orderBy('due_date')
            ->orderByDesc('todo_id')
            ->limit(3)
            ->get()
            ->map(function (Todo $task) use ($todayKey): array {
                $dueKey = $task->due_date?->toDateString();
                $isOverdue = ! $task->is_done && $dueKey && $dueKey < $todayKey;
                $daysLate = $isOverdue
                    ? (int) Carbon::parse($dueKey)->diffInDays(Carbon::parse($todayKey))
                    : null;

                return [
                    'id' => $task->todo_id,
                    'title' => $task->title,
                    'studentName' => $task->student?->name ?? 'Unknown student',
                    'dueDate' => $task->due_date?->format('d M Y') ?? 'No due date',
                    'daysLate' => $daysLate,
                    'isDone' => (bool) $task->is_done,
                    'isOverdue' => (bool) $isOverdue,
                ];
            })
            ->all();
    }

    private function currentSupervisor(): Supervisor
    {
        $supervisor = Auth::guard('supervisor')->user();
        abort_unless($supervisor instanceof Supervisor, 403);

        return $supervisor;
    }

    private function assignedTasksQuery(Supervisor $supervisor): Builder
    {
        $studentIds = Student::query()
            ->where('supervisor_id', $supervisor->supervisor_id)
            ->select('student_id');

        return Todo::query()
            ->where('supervisor_id', $supervisor->supervisor_id)
            ->whereIn('student_id', $studentIds);
    }
}
