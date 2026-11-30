<?php

namespace App\Services;

use App\Models\Attachment;
use App\Models\CalendarDailyNote;
use App\Models\Student;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Throwable;

class StudentCalendarNoteService
{
    public function __construct(private readonly AttachmentStorage $storage) {}

    /**
     * @param  array{note_date: string, body?: ?string}  $data
     * @param  array<int, UploadedFile>  $files
     */
    public function save(Student $student, array $data, array $files = []): CalendarDailyNote
    {
        $storedPaths = [];

        try {
            $note = DB::transaction(function () use ($student, $data, $files, &$storedPaths): CalendarDailyNote {
                $note = CalendarDailyNote::firstOrNew([
                    'student_id' => $student->student_id,
                    'note_date' => $data['note_date'],
                ]);
                $note->body = trim((string) ($data['body'] ?? '')) ?: null;
                $note->save();

                foreach ($files as $file) {
                    $stored = $this->storage->store($file);
                    $storedPaths[] = $stored['file_path'];
                    $note->images()->create($stored);
                }

                return $note;
            });
        } catch (Throwable $exception) {
            foreach ($storedPaths as $path) {
                try {
                    $this->storage->delete(new Attachment(['file_path' => $path]));
                } catch (Throwable $cleanupException) {
                    Log::error('Calendar daily note image cleanup failed: '.$cleanupException->getMessage(), [
                        'student_id' => $student->student_id,
                        'file_path' => $path,
                        'exception' => $cleanupException,
                    ]);
                }
            }

            Log::error('Calendar daily note save failed: '.$exception->getMessage(), [
                'student_id' => $student->student_id,
                'note_date' => $data['note_date'],
                'exception' => $exception,
            ]);

            throw $exception;
        }

        return $note->load('images');
    }
}
