<?php

namespace App\Http\Controllers\Student;

use App\Http\Controllers\Controller;
use App\Models\CalendarDailyNoteImage;
use App\Models\CalendarScheduleItem;
use App\Models\Student;
use App\Models\Todo;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class StudentCalendarScheduleController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $data = $this->validatedData($request);
        $student = $this->student();
        $image = $this->ownedImage($data['image_id'] ?? null, $student, $data['date']);

        $item = DB::transaction(function () use ($data, $student, $image): CalendarScheduleItem {
            $todo = $data['kind'] === 'task'
                ? $this->createTodo($student, $data['title'], $data['date'])
                : null;

            return CalendarScheduleItem::create([
                'student_id' => $student->student_id,
                'scheduled_date' => $data['date'],
                'kind' => $data['kind'],
                'title' => trim($data['title']),
                'body' => trim($data['body'] ?? '') ?: null,
                'start_time' => $data['start_time'],
                'end_time' => $data['end_time'],
                'todo_id' => $todo?->todo_id,
                'daily_note_image_id' => $image?->daily_note_image_id,
            ]);
        });

        return response()->json(['item' => $this->itemPayload($item->fresh(['todo', 'image']))], 201);
    }

    public function update(Request $request, int $id): JsonResponse
    {
        $data = $this->validatedData($request);
        $student = $this->student();
        $image = $this->ownedImage($data['image_id'] ?? null, $student, $data['date']);
        $item = CalendarScheduleItem::where('student_id', $student->student_id)->findOrFail($id);

        DB::transaction(function () use ($data, $item, $student, $image): void {
            $todo = $item->todo;
            if ($todo && $todo->isAssigned()) {
                abort(403, 'Supervisor-assigned tasks cannot be edited.');
            }

            if ($data['kind'] === 'task') {
                if ($todo) {
                    $todo->update([
                        'title' => trim($data['title']),
                        'due_date' => $data['date'],
                    ]);
                } else {
                    $todo = $this->createTodo($student, $data['title'], $data['date']);
                }
            } elseif ($todo) {
                $item->todo_id = null;
                $item->save();
                $todo->delete();
            }

            $item->fill([
                'scheduled_date' => $data['date'],
                'kind' => $data['kind'],
                'title' => trim($data['title']),
                'body' => trim($data['body'] ?? '') ?: null,
                'start_time' => $data['start_time'],
                'end_time' => $data['end_time'],
                'todo_id' => $data['kind'] === 'task' ? $todo?->todo_id : null,
                'daily_note_image_id' => $image?->daily_note_image_id,
            ])->save();
        });

        return response()->json([
            'item' => $this->itemPayload($item->fresh(['todo', 'image'])),
        ]);
    }

    public function destroy(int $id): JsonResponse
    {
        $item = CalendarScheduleItem::where('student_id', $this->student()->student_id)
            ->findOrFail($id);

        if ($item->todo) {
            $item->todo_id = null;
            $item->save();
        }

        $item->delete();

        return response()->json(['deleted' => true]);
    }

    private function validatedData(Request $request): array
    {
        return $request->validate([
            'date' => ['required', 'date_format:Y-m-d'],
            'kind' => ['required', Rule::in(['note', 'task'])],
            'title' => ['required', 'string', 'max:150'],
            'body' => ['nullable', 'string', 'max:5000'],
            'start_time' => ['required', 'date_format:H:i'],
            'end_time' => ['required', 'date_format:H:i', 'after:start_time'],
            'image_id' => ['nullable', 'integer', 'min:1'],
        ]);
    }

    private function student(): Student
    {
        return Auth::guard('student')->user();
    }

    private function createTodo(Student $student, string $title, string $date): Todo
    {
        if (Todo::where('student_id', $student->student_id)->count() >= 200) {
            abort(422, 'You have 200 tasks. Please delete some completed ones first.');
        }

        return Todo::create([
            'student_id' => $student->student_id,
            'title' => trim($title),
            'due_date' => $date,
            'is_done' => false,
        ]);
    }

    private function ownedImage(?int $imageId, Student $student, string $date): ?CalendarDailyNoteImage
    {
        if ($imageId === null) {
            return null;
        }

        return CalendarDailyNoteImage::whereHas('dailyNote', fn ($query) => $query
            ->where('student_id', $student->student_id)
            ->whereDate('note_date', $date))
            ->findOrFail($imageId);
    }

    private function itemPayload(CalendarScheduleItem $item): array
    {
        return [
            'id' => (int) $item->calendar_schedule_item_id,
            'kind' => $item->kind,
            'title' => $item->title,
            'body' => $item->body ?? '',
            'start' => substr($item->start_time, 0, 5),
            'end' => substr($item->end_time, 0, 5),
            'todo_id' => $item->todo?->todo_id,
            'done' => (bool) ($item->todo?->is_done ?? false),
            'assigned' => $item->todo?->isAssigned() ?? false,
            'image' => $item->image ? [
                'id' => (int) $item->image->daily_note_image_id,
                'name' => $item->image->file_name,
                'url' => $item->image->url,
            ] : null,
        ];
    }
}
