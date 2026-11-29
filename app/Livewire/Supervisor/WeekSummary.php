<?php

namespace App\Livewire\Supervisor;

use App\Models\Attendance;
use App\Models\Student;
use App\Services\SupervisorWeekService;
use Carbon\Carbon;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\RateLimiter;
use Livewire\Attributes\Locked;
use Livewire\Component;

class WeekSummary extends Component
{
    #[Locked]
    public int $studentId;

    #[Locked]
    public int $week;

    #[Locked]
    public ?array $summary = null;

    #[Locked]
    public array $missing = [];

    #[Locked]
    public ?string $generatedAt = null;

    #[Locked]
    public bool $canGenerateSummary = false;

    #[Locked]
    public bool $expanded = true;

    #[Locked]
    public ?string $error = null;

    public function mount(
        int $studentId,
        int $week,
        ?array $summary = null,
        array $missing = [],
        ?string $generatedAt = null,
        bool $canGenerateSummary = false,
    ): void {
        $this->studentId = $studentId;
        $this->week = $week;
        $this->summary = $summary;
        $this->missing = $missing;
        $this->generatedAt = $generatedAt;
        $this->canGenerateSummary = $canGenerateSummary;

        $this->ownedStudent();
    }

    public function toggleExpanded(): void
    {
        $this->ownedStudent();
        $this->expanded = ! $this->expanded;
    }

    public function generateSummary(bool $force = false): void
    {
        $student = $this->ownedStudent();
        $this->error = null;

        if (! $this->canGenerateSummary) {
            $this->error = 'The summary is available after this week is sent for review.';

            return;
        }

        $supervisor = Auth::guard('supervisor')->user();
        $rateLimitKey = 'supervisor-week-summary:'.$supervisor->supervisor_id;

        if (RateLimiter::tooManyAttempts($rateLimitKey, 8)) {
            $this->error = 'Too many requests. Please wait a minute and try again.';

            return;
        }

        RateLimiter::hit($rateLimitKey, 60);
        $data = app(SupervisorWeekService::class)->summaryData(
            $student,
            $this->week,
            $force,
            Carbon::now(Attendance::TIMEZONE),
        );

        abort_unless($data !== null, 404);

        if ($data['empty']) {
            $this->error = 'This week has no entries to summarise.';

            return;
        }

        $this->summary = $data['summary'];
        $this->missing = $data['missing'];
        $this->generatedAt = $data['generatedAt']?->toIso8601String();
        $this->expanded = true;
    }

    public function render()
    {
        $this->ownedStudent();

        return view('livewire.supervisor.week-summary', [
            'generatedAt' => $this->generatedAt ? Carbon::parse($this->generatedAt) : null,
            'autoGenerate' => $this->canGenerateSummary && ! $this->summary,
        ]);
    }

    private function ownedStudent(): Student
    {
        $supervisor = Auth::guard('supervisor')->user();
        abort_unless($supervisor, 403);

        return Student::query()
            ->where('supervisor_id', $supervisor->supervisor_id)
            ->findOrFail($this->studentId);
    }
}
