<?php

namespace App\Livewire\Lecturer;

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
    public ?string $generatedAt = null;

    #[Locked]
    public bool $canGenerateSummary = false;

    #[Locked]
    public ?string $error = null;

    public function mount(
        int $studentId,
        int $week,
        ?array $summary = null,
        ?string $generatedAt = null,
        bool $canGenerateSummary = false,
    ): void {
        $this->studentId = $studentId;
        $this->week = $week;
        $this->summary = $summary;
        $this->generatedAt = $generatedAt;
        $this->canGenerateSummary = $canGenerateSummary;

        $this->ownedStudent();
    }

    public function generateSummary(bool $force = true): void
    {
        $student = $this->ownedStudent();
        $this->error = null;

        if (! $this->canGenerateSummary) {
            $this->error = 'AI summaries are available after the week is sent for review.';

            return;
        }

        $weekService = app(SupervisorWeekService::class);
        $submission = $weekService->submission($student, $this->week);

        if (! $submission || ! $submission->sent_at) {
            $this->error = 'AI summaries are available after the week is sent for review.';

            return;
        }

        $lecturer = Auth::guard('lecturer')->user();
        $rateLimitKey = 'lecturer-week-summary:'.$lecturer->lecturer_id;

        if (RateLimiter::tooManyAttempts($rateLimitKey, 8)) {
            $this->error = 'Too many requests. Please wait a minute and try again.';

            return;
        }

        RateLimiter::hit($rateLimitKey, 60);
        $data = $weekService->summaryData(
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
        $this->generatedAt = $data['generatedAt']?->toIso8601String();
        $this->dispatch('lecturer-week-summary-generated');
    }

    public function render()
    {
        $this->ownedStudent();

        return view('livewire.lecturer.week-summary', [
            'generatedAt' => $this->generatedAt ? Carbon::parse($this->generatedAt) : null,
            'summaryUrl' => route('lecturer.weeks.summary', [$this->studentId, $this->week]),
        ]);
    }

    private function ownedStudent(): Student
    {
        $lecturer = Auth::guard('lecturer')->user();
        abort_unless($lecturer, 403);

        return Student::query()
            ->where('lecturer_id', $lecturer->lecturer_id)
            ->findOrFail($this->studentId);
    }
}
