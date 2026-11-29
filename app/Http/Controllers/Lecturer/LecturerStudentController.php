<?php

namespace App\Http\Controllers\Lecturer;

use App\Http\Controllers\Controller;
use App\Models\Attendance;
use App\Models\Conversation;
use App\Models\Logbook;
use App\Models\Student;
use App\Services\LecturerInsights;
use App\Services\SupervisorWeekService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\RedirectResponse;
use Illuminate\Support\Facades\Auth;

class LecturerStudentController extends Controller
{
    protected function ownStudent($id): Student
    {
        $lecturer = Auth::guard('lecturer')->user();

        return Student::with('supervisor')
            ->where('student_id', $id)
            ->where('lecturer_id', $lecturer->lecturer_id)
            ->firstOrFail();
    }

    public function show(Request $request, $id, SupervisorWeekService $weekService)
    {
        $lecturer = Auth::guard('lecturer')->user();
        $student = $this->ownStudent($id);
        $today = Carbon::now(Attendance::TIMEZONE);

        $insights = (new LecturerInsights($lecturer, $today))->build();
        $row = $insights['students']->get($student->student_id);
        $planner = $row['planner'];

        $weekData = $weekService->pageData($student, $today, $request->query('week'));
        $drafts = session('lecturer_clarification_drafts', []);
        $draft = collect(is_array($drafts) ? $drafts : [])
            ->first(fn ($item) => is_array($item)
                && (int) ($item['lecturer_id'] ?? 0) === (int) $lecturer->lecturer_id
                && (int) ($item['student_id'] ?? 0) === (int) $student->student_id
                && (int) ($item['week'] ?? 0) === (int) ($weekData['selected']['number'] ?? 0));
        $selected = $weekData['selected'];
        $editingDraft = $request->boolean('editClarification')
            && is_array($draft)
            && $selected
            && (int) ($draft['lecturer_id'] ?? 0) === (int) $lecturer->lecturer_id
            && (int) ($draft['student_id'] ?? 0) === (int) $student->student_id
            && (int) ($draft['week'] ?? 0) === (int) $selected['number'];

        return view('lecturer.students.week', [
            'student' => $student,
            'row' => $row,
            'planner' => $planner,
            'today' => $today,
            'showClarificationPanel' => $request->boolean('clarify'),
            'clarificationDraft' => $editingDraft ? $draft : null,
        ] + $weekData);
    }

    public function summary(
        Request $request,
        $id,
        int|string $week,
        SupervisorWeekService $weekService
    ): JsonResponse
    {
        $student = $this->ownStudent($id);
        $week = (int) $week;
        $submission = $weekService->submission($student, $week);

        if (! $submission || ! $submission->sent_at) {
            return response()->json(['message' => 'AI summaries are available after the week is sent for review.'], 422);
        }

        $data = $weekService->summaryData(
            $student,
            $week,
            $request->boolean('force', true),
            Carbon::now(Attendance::TIMEZONE)
        );

        abort_unless($data !== null, 404);

        if ($data['empty']) {
            return response()->json(['message' => 'This week has no entries to summarise.'], 422);
        }

        return response()->json([
            'html' => view('lecturer.students.week-summary', [
                'summary' => $data['summary'],
                'generatedAt' => $data['generatedAt'],
                'studentId' => $student->student_id,
                'week' => $week,
                'canGenerateSummary' => true,
                'summaryUrl' => route('lecturer.weeks.summary', [$student->student_id, $week]),
                'livewire' => false,
            ])->render(),
        ])->header('Cache-Control', 'no-store');
    }

    public function clarificationDraft(
        Request $request,
        $id,
        int|string $week,
        SupervisorWeekService $weekService
    ): RedirectResponse
    {
        $student = $this->ownStudent($id);
        $lecturer = Auth::guard('lecturer')->user();
        $week = (int) $week;
        $now = Carbon::now(Attendance::TIMEZONE);
        $pageData = $weekService->pageData($student, $now, $week);
        $selected = $pageData['selected'];

        abort_unless($selected && (int) $selected['number'] === $week, 404);
        abort_unless($selected['submission'] && $selected['submission']->sent_at, 404);

        if (! is_array($selected['summary'])) {
            return redirect('/lecturer/students/'.$student->student_id.'?week='.$week)
                ->with('error', 'Generate a current AI summary before requesting clarification.');
        }

        $data = $request->validate([
            'entry_ids' => ['required', 'array', 'min:1', 'max:20'],
            'entry_ids.*' => ['required', 'integer', 'distinct'],
            'attendance' => ['nullable', 'boolean'],
            'reply_by' => ['required', 'date_format:Y-m-d', 'after_or_equal:today'],
        ]);

        $flagged = collect($selected['summary']['flagged_entries'] ?? [])
            ->filter(fn ($flag) => is_array($flag) && isset($flag['entry_id']))
            ->keyBy(fn ($flag) => (int) $flag['entry_id']);
        $entryIds = collect($data['entry_ids'])->map(fn ($entryId) => (int) $entryId)->unique()->values();

        if ($entryIds->diff($flagged->keys())->isNotEmpty()) {
            return back()->withInput()->withErrors([
                'entry_ids' => 'Choose only entries flagged in the current AI summary.',
            ]);
        }

        $entriesById = $selected['entries']->keyBy('logbook_id');
        $entries = $entryIds->map(function ($entryId) use ($entriesById, $flagged) {
            $entry = $entriesById->get($entryId);
            $flag = $flagged->get($entryId);

            if (! $entry || ! $flag) {
                abort(422, 'A flagged entry is no longer available. Refresh the week and try again.');
            }

            return [
                'entry_id' => (int) $entry->logbook_id,
                'date' => Carbon::parse($entry->activity_date)->toDateString(),
                'quote' => (string) $flag['quote'],
                'reason' => (string) $flag['reason'],
                'description_hash' => hash('sha256', (string) $entry->description),
            ];
        })->all();

        $conversation = Conversation::firstOrCreate([
            'student_id' => $student->student_id,
            'lecturer_id' => $lecturer->lecturer_id,
        ]);
        $draft = [
            'lecturer_id' => (int) $lecturer->lecturer_id,
            'student_id' => (int) $student->student_id,
            'conversation_id' => (int) $conversation->conversation_id,
            'week' => $week,
            'entry_ids' => $entryIds->all(),
            'entries' => $entries,
            'attendance' => $request->boolean('attendance'),
            'reply_by' => $data['reply_by'],
        ];

        session()->put('lecturer_clarification_drafts.'.$conversation->conversation_id, $draft);

        return redirect()->route('lecturer.messages.show', $conversation->conversation_id);
    }

    /** Open (or start) the chat with this student. */
    public function message($id)
    {
        $student = $this->ownStudent($id);
        $lecturer = Auth::guard('lecturer')->user();

        $conversation = Conversation::firstOrCreate([
            'student_id' => $student->student_id,
            'lecturer_id' => $lecturer->lecturer_id,
        ]);

        return redirect()->route('lecturer.messages.show', $conversation->conversation_id);
    }

    /** Old links to a single entry now open that student's week. */
    public function entry($id)
    {
        $lecturer = Auth::guard('lecturer')->user();

        $logbook = Logbook::with('student')->findOrFail($id);

        abort_unless($logbook->student && (int) $logbook->student->lecturer_id === (int) $lecturer->lecturer_id, 404);

        return redirect('/lecturer/students/'.$logbook->student_id.'?week='.$logbook->week_no.'#logbook');
    }
}
