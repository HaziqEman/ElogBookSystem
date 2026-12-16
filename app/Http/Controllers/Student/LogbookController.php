<?php

namespace App\Http\Controllers\Student;

use App\Http\Controllers\Controller;
use App\Http\Requests\Student\AiHelpLogbookRequest;
use App\Http\Requests\Student\StoreLogbookRequest;
use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\Logbook;
use App\Services\AttachmentStorage;
use App\Services\GeminiDraftService;
use App\Services\LogbookTaskParser;
use App\Services\WeekPlanner;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class LogbookController extends Controller
{
    public function aiHelp(AiHelpLogbookRequest $request, GeminiDraftService $gemini)
    {
        $student = Auth::guard('student')->user();
        $today = Carbon::now(Attendance::TIMEZONE)->startOfDay();

        $data = $request->validated();

        $notes = trim((string) ($data['description'] ?? ''));
        $files = [];
        if ($request->boolean('use_file')) {
            foreach ((array) $request->file('attachments', []) as $index => $file) {
                if (! $file) {
                    continue;
                }

                $taskValue = $request->input("attachment_tasks.$index");
                $files[] = [
                    'file' => $file,
                    'task' => filled($taskValue) ? (int) $taskValue : null,
                ];
            }

            if (! $files && $request->hasFile('attachment')) {
                $files[] = [
                    'file' => $request->file('attachment'),
                    'task' => null,
                ];
            }
        }
        $files = array_slice($files, 0, 5);

        if ($notes === '' && ! $files) {
            throw ValidationException::withMessages([
                'description' => 'Type a few words about what you did, or tick "Let AI Help read my attached photos/files", so there is something real to write from.',
            ]);
        }

        $date = filled($data['activity_date'] ?? null)
            ? Carbon::parse($data['activity_date'], Attendance::TIMEZONE)->startOfDay()
            : $today;

        $planner = new WeekPlanner($student, $today);
        $week = $planner->hasStart() ? $planner->weekNumberFor($date) : ($data['week_no'] ?? null);

        if ($week !== null && (int) $week < 1) {
            $week = null;
        }

        // The student's role is saved the first time they type it, so they do not have to repeat it.
        $typedRole = trim((string) ($data['role'] ?? ''));
        $role = $typedRole !== '' ? $typedRole : trim((string) ($student->internship_role ?? ''));

        if ($typedRole !== '' && $typedRole !== (string) $student->internship_role && Schema::hasColumn('students', 'internship_role')) {
            try {
                $student->forceFill(['internship_role' => $typedRole])->save();
            } catch (\Throwable $e) {
                Log::notice('Could not save internship role: '.$e->getMessage());
            }
        }

        $previous = Logbook::where('student_id', $student->student_id)
            ->where('activity_date', '<', $date->toDateString())
            ->orderByDesc('activity_date')
            ->orderByDesc('logbook_id')
            ->take(3)
            ->pluck('description')
            ->map(fn ($text) => Str::limit(trim((string) $text), 250, '...'))
            ->all();

        $result = $gemini->draft([
            'student_name' => $student->name,
            'role' => $role,
            'company' => trim((string) ($student->company_name ?: optional($student->supervisor)->company_name)),
            'department' => $student->department,
            'programme' => $student->course,
            'industry' => optional($student->supervisor)->position,
            'supervisor' => trim((string) ($student->company_supervisor_name ?: optional($student->supervisor)->name)),
            'university' => optional($student->university)->name,
            'organization_address' => $student->organization_address,
            'about' => trim((string) ($data['background'] ?? '')),
            'notes' => $notes,
            'format' => $data['format'] ?? null,
            'style' => $data['style'] ?? null,
            'week' => $week,
            'date' => $date,
            'previous' => $previous,
        ], $files);

        // The file could not be read and there are no notes to fall back on.
        if ($result['fallback'] && $notes === '') {
            return response()->json([
                'message' => 'AI could not read your file right now. Type a few words about what you did and try again.',
            ], 503);
        }

        return response()->json($result);
    }

    public function store(
        StoreLogbookRequest $request,
        AttachmentStorage $storage,
        LogbookTaskParser $taskParser
    )
    {
        $student = Auth::guard('student')->user();
        $today = Carbon::now(Attendance::TIMEZONE)->startOfDay();
        $planner = new WeekPlanner($student, $today);

        $data = $request->validated();
        $date = Carbon::parse($data['activity_date'], Attendance::TIMEZONE)->startOfDay();

        if ($date->gt($today)) {
            throw ValidationException::withMessages([
                'activity_date' => 'You cannot write an entry for a day that has not started yet.',
            ]);
        }

        if ($planner->hasStart()) {
            $week = $planner->weekNumberFor($date);

            if ($week < 1 || $week > $planner->totalWeeks()) {
                throw ValidationException::withMessages([
                    'activity_date' => 'This date is outside your internship weeks.',
                ]);
            }

            // if (! $planner->isWorkingDay($date)) {
            //     throw ValidationException::withMessages([
            //         'activity_date' => 'That day is not one of your working days. Your administrator sets your working days.',
            //     ]);
            // }

            // The week always comes from the date, never from what the browser sent.
            $data['week_no'] = $week;
        } elseif (empty($data['week_no'])) {
            throw ValidationException::withMessages([
                'week_no' => 'Please enter the week number.',
            ]);
        }

        $alreadyWritten = Logbook::where('student_id', $student->student_id)
            ->where('activity_date', $date->toDateString())
            ->exists();

        if ($alreadyWritten) {
            throw ValidationException::withMessages([
                'activity_date' => 'You already have an entry for this day. Edit it from the week list instead.',
            ]);
        }

        $attachments = array_values($data['attachments'] ?? []);
        if (isset($data['attachment'])) {
            $attachments[] = $data['attachment'];
        }
        $taskAttachments = $data['task_attachments'] ?? [];

        try {
            DB::transaction(function () use ($student, $data, $date, $storage, $attachments, $taskAttachments, $taskParser) {
                $logbook = $student->logbooks()->create([
                    'week_no' => $data['week_no'],
                    'title' => 'Week '.$data['week_no'],
                    'description' => $data['description'],
                    'activity_date' => $date->toDateString(),
                    'status' => Logbook::STATUS_PENDING,
                    'supervisor_status' => Logbook::SUPERVISOR_STATUS_PENDING,
                ]);

                $saveAttachment = function ($file, ?int $taskIndex = null) use ($storage, $logbook): void {
                    $stored = $storage->store($file);

                    Attachment::create([
                        'logbook_id' => $logbook->logbook_id,
                        'task_index' => $taskIndex,
                        'file_name' => $stored['file_name'],
                        'file_path' => $stored['file_path'],
                        'upload_date' => now(),
                    ]);
                };

                foreach ($attachments as $file) {
                    $saveAttachment($file);
                }

                $taskCount = count($taskParser->parse((string) $data['description']));
                foreach ($taskAttachments as $taskIndex => $files) {
                    if ((int) $taskIndex < 1 || (int) $taskIndex > $taskCount) {
                        throw ValidationException::withMessages([
                            'task_attachments' => 'Attach task images only to a numbered task in your description.',
                        ]);
                    }

                    foreach ($files as $file) {
                        $saveAttachment($file, (int) $taskIndex);
                    }
                }
            });

            if ($request->wantsJson()) {
                return response()->json(['message' => 'Log entry created successfully.']);
            }

            return redirect('/student/dashboard#logbook-week')->with('success', 'Log entry created successfully.');
        } catch (\Throwable $e) {
            Log::error('Logbook store failed: '.$e->getMessage());

            if ($request->wantsJson()) {
                return response()->json(['message' => 'Failed to create log entry. Please try again.'], 500);
            }

            return redirect()->back()->withInput()->with('error', 'Failed to create log entry. Please try again.');
        }
    }

    public function destroy(Request $request, $id, AttachmentStorage $storage)
    {
        $student = Auth::guard('student')->user();
        $logbook = $student->logbooks()->with('attachments')->findOrFail($id);

        if (! $logbook->isEditableByStudent()) {
            $message = 'This entry has been validated by your supervisor and can no longer be deleted.';

            return $this->deleteReply($request, false, $message, 403);
        }

        try {
            foreach ($logbook->attachments as $attachment) {
                $storage->delete($attachment);
            }

            $logbook->delete();
        } catch (\Throwable $e) {
            Log::error('Logbook deletion failed: '.$e->getMessage(), [
                'logbook_id' => $logbook->logbook_id,
                'exception' => $e,
            ]);

            return $this->deleteReply($request, false, 'The logbook entry could not be deleted. Please try again.', 500);
        }

        return $this->deleteReply($request, true, 'Logbook entry deleted.');
    }

    private function deleteReply(Request $request, bool $success, string $message, int $status = 200)
    {
        if ($request->wantsJson()) {
            return response()->json(['message' => $message], $status);
        }

        return redirect('/student/logbooks#logbook-week')
            ->with($success ? 'success' : 'error', $message);
    }
}
