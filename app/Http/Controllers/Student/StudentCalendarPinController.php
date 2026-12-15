<?php

namespace App\Http\Controllers\Student;

use App\Http\Controllers\Controller;
use App\Models\CalendarDailyNoteImage;
use App\Models\CalendarDayPin;
use App\Models\Student;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\Rule;

class StudentCalendarPinController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'date' => ['required', 'date_format:Y-m-d'],
            'type' => ['required', Rule::in(['image', 'note', 'task'])],
            'image_id' => [
                Rule::requiredIf(fn () => $request->input('type') === 'image'),
                'nullable',
                'integer',
                'min:1',
            ],
        ]);
        $student = $this->student();
        $image = null;
        if ($data['type'] === 'image') {
            $image = CalendarDailyNoteImage::whereHas('dailyNote', fn ($query) => $query
                ->where('student_id', $student->student_id)
                ->whereDate('note_date', $data['date']))
                ->findOrFail($data['image_id']);
        }

        $pin = CalendarDayPin::updateOrCreate(
            [
                'student_id' => $student->student_id,
                'pin_date' => $data['date'],
            ],
            [
                'type' => $data['type'],
                'daily_note_image_id' => $image?->daily_note_image_id,
            ]
        );

        return response()->json([
            'pin' => [
                'type' => $pin->type,
                'image_id' => $pin->daily_note_image_id,
            ],
        ]);
    }

    public function destroy(Request $request): JsonResponse
    {
        $data = $request->validate([
            'date' => ['required', 'date_format:Y-m-d'],
        ]);

        CalendarDayPin::where('student_id', $this->student()->student_id)
            ->whereDate('pin_date', $data['date'])
            ->delete();

        return response()->json(['deleted' => true]);
    }

    private function student(): Student
    {
        return Auth::guard('student')->user();
    }
}
