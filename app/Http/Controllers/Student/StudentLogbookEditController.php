<?php

namespace App\Http\Controllers\Student;

use App\Events\ClarificationEntryUpdated;
use App\Http\Controllers\Controller;
use App\Models\Attachment;
use App\Models\Conversation;
use App\Models\Logbook;
use App\Services\AttachmentStorage;
use App\Services\LogbookTaskParser;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;

class StudentLogbookEditController extends Controller
{
    private const LOCKED = 'This entry has been validated by your supervisor and can no longer be edited.';

    public function edit(Request $request, $id)
    {
        $student = Auth::guard('student')->user();

        $logbook = $student->logbooks()
            ->with(['attachments', 'feedbacks.lecturer', 'feedbacks.supervisor'])
            ->findOrFail($id);

        if (! $logbook->isEditableByStudent()) {
            if ($request->ajax()) {
                return response()->json(['message' => self::LOCKED], 403);
            }

            return redirect('/student/dashboard')->with('error', self::LOCKED);
        }

        if (! $request->ajax()) {
            $week = filter_var($request->query('week'), FILTER_VALIDATE_INT);
            $target = '/student/logbooks'.($week !== false && $week > 0 ? '?week='.$week : '');

            return redirect($target.'#logbook-week');
        }

        return response(view('student.logbooks.edit-form', compact('logbook'))->render());
    }

    public function update(Request $request, $id, AttachmentStorage $storage, LogbookTaskParser $taskParser)
    {
        $student = Auth::guard('student')->user();
        $logbook = $student->logbooks()->findOrFail($id);

        if (! $logbook->isEditableByStudent()) {
            return $this->reply($request, false, self::LOCKED, 403);
        }

        $data = $request->validate([
            'week_no' => 'required|integer',
            'description' => 'required|string|min:10',
            'activity_date' => 'required|date',
            'attachments' => 'nullable|array|max:5',
            'attachments.*' => 'file|max:10240|mimes:jpg,jpeg,png,gif,webp,heic,heif,pdf,doc,docx',
            'task_attachments' => 'nullable|array|max:50',
            'task_attachments.*' => 'nullable|array',
            'task_attachments.*.*' => 'file|max:10240|mimes:jpg,jpeg,png,gif,webp,heic,heif',
        ], [
            'description.required' => 'No description written. Please describe what you did before saving.',
            'description.min' => 'Your description is too short. Please write at least 10 characters.',
            'attachments.max' => 'You can add up to 5 attachments at a time.',
            'attachments.*.mimes' => 'Each attachment must be a JPG, PNG, GIF, WEBP, HEIC, HEIF, PDF or Word file.',
            'attachments.*.max' => 'Each attachment must be 10 MB or smaller.',
            'task_attachments.*.*.mimes' => 'Task attachments must be image files.',
            'task_attachments.*.*.max' => 'Each task image must be 10 MB or smaller.',
        ]);
        $taskAttachments = $data['task_attachments'] ?? [];
        $taskCount = count($taskParser->parse((string) $data['description']));
        $attachmentCount = count($data['attachments'] ?? []);

        foreach ($taskAttachments as $taskIndex => $files) {
            $taskIndex = filter_var($taskIndex, FILTER_VALIDATE_INT);
            if ($taskIndex === false || $taskIndex < 1 || $taskIndex > $taskCount) {
                throw ValidationException::withMessages([
                    'task_attachments' => 'Attach task images only to a numbered task in your description.',
                ]);
            }

            $attachmentCount += count($files);
        }

        if ($attachmentCount > 5) {
            throw ValidationException::withMessages([
                'attachments' => 'You can upload up to 5 files total, including task images.',
            ]);
        }

        $descriptionChanged = (string) $logbook->description !== (string) $data['description'];

        try {
            DB::transaction(function () use ($logbook, $data, $storage, $taskAttachments) {
                $logbook->update([
                    'week_no' => $data['week_no'],
                    'title' => 'Week '.$data['week_no'],
                    'description' => $data['description'],
                    'activity_date' => $data['activity_date'],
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

                foreach ($data['attachments'] ?? [] as $file) {
                    $saveAttachment($file);
                }

                foreach ($taskAttachments as $taskIndex => $files) {
                    foreach ($files as $file) {
                        $saveAttachment($file, (int) $taskIndex);
                    }
                }
            });
        } catch (\Throwable $e) {
            Log::error('Logbook update failed: '.$e->getMessage(), [
                'logbook_id' => $logbook->logbook_id,
                'attachment_count' => $attachmentCount,
                'exception' => $e,
            ]);

            $message = $attachmentCount > 0
                ? 'Edit failed: one or more attachments could not be uploaded or saved. Your entry was not saved; please try again.'
                : 'Edit failed: your changes could not be saved. Please try again.';

            return $this->reply($request, false, $message, 500);
        }

        if ($descriptionChanged) {
            $conversation = Conversation::where('student_id', $student->student_id)
                ->whereNotNull('lecturer_id')
                ->first();

            if ($conversation) {
                broadcast(new ClarificationEntryUpdated(
                    (int) $conversation->conversation_id,
                    (int) $logbook->logbook_id,
                    (string) $logbook->description
                ));
            }
        }

        $uploadedCount = $attachmentCount;
        $message = 'Entry updated and sent back for review.';

        if ($uploadedCount > 0) {
            $message .= ' '.$uploadedCount.' attachment'.($uploadedCount === 1 ? '' : 's').' uploaded.';
        }

        return $this->reply($request, true, $message);
    }

    public function destroyAttachment(Request $request, $logbookId, $attachmentId, AttachmentStorage $storage)
    {
        $student = Auth::guard('student')->user();
        $logbook = $student->logbooks()->findOrFail($logbookId);

        if (! $logbook->isEditableByStudent()) {
            return $this->reply($request, false, self::LOCKED, 403);
        }

        $attachment = $logbook->attachments()->findOrFail($attachmentId);

        try {
            $storage->delete($attachment);
            $attachment->delete();
            $logbook->update([
                'status' => Logbook::STATUS_PENDING,
                'supervisor_status' => Logbook::SUPERVISOR_STATUS_PENDING,
            ]);
        } catch (\Throwable $e) {
            Log::error('Logbook attachment deletion failed: '.$e->getMessage(), [
                'logbook_id' => $logbook->logbook_id,
                'attachment_id' => $attachment->attachment_id,
                'exception' => $e,
            ]);

            return $this->reply($request, false, 'Edit failed: the attachment could not be deleted. Please try again.', 500);
        }

        return $this->reply($request, true, 'Attachment removed.');
    }

    protected function reply(Request $request, bool $ok, string $message, int $failStatus = 422)
    {
        if ($request->wantsJson()) {
            return response()->json(['message' => $message], $ok ? 200 : $failStatus);
        }

        return $ok
            ? redirect('/student/dashboard')->with('success', $message)
            : redirect()->back()->withInput()->with('error', $message);
    }
}
