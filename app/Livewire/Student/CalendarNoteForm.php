<?php

namespace App\Livewire\Student;

use App\Models\CalendarDailyNoteImage;
use App\Models\Student;
use App\Services\StudentCalendarNoteService;
use Illuminate\Support\Facades\Auth;
use Livewire\Component;
use Livewire\WithFileUploads;
use Throwable;

class CalendarNoteForm extends Component
{
    use WithFileUploads;

    public string $noteDate = '';

    public string $body = '';

    /** @var array<int, mixed> */
    public array $images = [];

    public string $savedMessage = '';

    public function mount(string $selectedDate): void
    {
        $this->noteDate = $selectedDate;
    }

    public function save(string $noteDate, string $body): void
    {
        $this->savedMessage = '';
        $this->noteDate = $noteDate;
        $this->body = $body;

        $validated = $this->validate([
            'noteDate' => ['required', 'date_format:Y-m-d'],
            'body' => ['nullable', 'string', 'max:5000'],
            'images' => ['array', 'max:5'],
            'images.*' => ['required', 'image', 'mimes:jpg,jpeg,png,gif,webp,heic,heif', 'max:10240'],
        ], [
            'images.max' => 'You can upload up to 5 images at a time.',
            'images.*.image' => 'Daily note attachments must be image files.',
            'images.*.max' => 'Each image must be 10 MB or smaller.',
        ]);

        $student = Auth::guard('student')->user();
        abort_unless($student instanceof Student, 403);

        try {
            $note = app(StudentCalendarNoteService::class)->save($student, [
                'note_date' => $validated['noteDate'],
                'body' => $validated['body'] ?? null,
            ], $this->images);
        } catch (Throwable) {
            $this->addError('save', 'Your daily note or images could not be saved. Please try again.');

            return;
        }

        $this->images = [];
        $this->savedMessage = 'Daily note saved.';

        $this->dispatch(
            'calendar-note-saved',
            date: $note->note_date->toDateString(),
            body: $note->body ?? '',
            images: $note->images->map(fn (CalendarDailyNoteImage $image): array => [
                'id' => $image->daily_note_image_id,
                'url' => $image->url,
                'name' => $image->file_name,
            ])->values()->all(),
        );
    }

    public function render()
    {
        abort_unless(Auth::guard('student')->check(), 403);

        return view('livewire.student.calendar-note-form');
    }
}
