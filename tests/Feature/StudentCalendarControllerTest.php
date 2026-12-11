<?php

namespace Tests\Feature;

use App\Livewire\Student\CalendarNoteForm;
use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\CalendarDailyNote;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Todo;
use App\Services\AttachmentStorage;
use Carbon\Carbon;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Livewire\Livewire;
use Tests\TestCase;

class StudentCalendarControllerTest extends TestCase
{
    use RefreshDatabase;

    public function test_calendar_shows_upcoming_weekly_supervisor_deadlines(): void
    {
        Schema::table('students', function (Blueprint $table): void {
            $table->date('internship_start')->nullable();
            $table->unsignedInteger('internship_weeks')->nullable();
        });

        $this->travelTo(Carbon::parse('2026-12-10 12:00:00', Attendance::TIMEZONE));
        $student = $this->createStudent('WEEKLYCAL');
        $student->forceFill([
            'internship_start' => '2026-10-12',
            'internship_weeks' => 14,
        ])->save();

        $response = $this->actingAs($student, 'student')
            ->get('/student/calendar?month=2026-12');

        $response->assertOk()
            ->assertSee('value="week">Weekly submissions', false)
            ->assertSee('data-event-type="week"', false)
            ->assertSee('Supervisor deadline');

        foreach ([
            '2026-12-11' => 'Week 9 sent to supervisor',
            '2026-12-18' => 'Week 10 sent to supervisor',
        ] as $date => $title) {
            $matched = preg_match(
                '~<button\\b(?=[^>]*data-date="'.preg_quote($date, '~').'")[^>]*>(.*?)</button>~s',
                $response->getContent(),
                $dayCell
            );
            $this->assertSame(1, $matched);
            $this->assertStringContainsString($title, $dayCell[1]);
        }
    }

    public function test_calendar_renders_daily_drawer_and_date_payloads(): void
    {
        $day = Carbon::parse('2026-11-25', Attendance::TIMEZONE);
        $this->travelTo($day->copy()->setTime(12, 0));
        $student = $this->createStudent();

        $log = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 3,
            'description' => str_repeat('Logbook description ', 8),
            'activity_date' => $day->toDateString(),
        ]);
        $log->forceFill(['supervisor_status' => Logbook::SUPERVISOR_STATUS_VALIDATED])->save();
        $todo = Todo::create([
            'student_id' => $student->student_id,
            'title' => 'Finish project report',
            'due_date' => $day->toDateString(),
        ]);
        Attendance::create([
            'student_id' => $student->student_id,
            'attendance_date' => $day->toDateString(),
            'status' => Attendance::STATUS_PRESENT,
            'check_in' => $day->copy()->setTime(9, 0),
        ]);
        CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => $day->toDateString(),
            'body' => 'Review the team notes.',
        ]);

        $response = $this->actingAs($student, 'student')->get('/student/calendar?month=2026-11');

        $response->assertOk()
            ->assertSee('id="calendar-daily-panel"', false)
            ->assertSee('data-day=', false)
            ->assertSee('Your Notes')
            ->assertSee('wire:submit="save(', false)
            ->assertSee('wire:target="save, images"', false)
            ->assertSee('data-calendar-note-save', false)
            ->assertSee('id="calendar-delete-confirmation"', false)
            ->assertSee('data-calendar-attendance-footer', false)
            ->assertSee('17:00')
            ->assertSee('--:--')
            ->assertSee('data-calendar-task-marker', false)
            ->assertSee('Due today')
            ->assertSee('data-calendar-note-sticky', false)
            ->assertSee('pushpin-3d', false)
            ->assertSee('Review the team notes.')
            ->assertSee('Clocked out')
            ->assertSee('Day Summary')
            ->assertSee('Filter View')
            ->assertSee('data-calendar-search', false)
            ->assertViewHas('weeks', function ($weeks) use ($day, $log, $todo) {
                foreach ($weeks as $week) {
                    foreach ($week as $calendarDay) {
                        if ($calendarDay['date']->toDateString() !== $day->toDateString()) {
                            continue;
                        }

                        return $calendarDay['log_items'] === [[
                            'title' => 'Week '.$log->week_no,
                            'summary' => Str::limit(trim((string) $log->description), 90),
                            'locked' => true,
                        ]]
                            && $calendarDay['task_items'] === [[
                                'id' => $todo->todo_id,
                                'title' => $todo->title,
                                'done' => false,
                                'assigned' => false,
                            ]]
                            && $calendarDay['payload']['tasks'] === [[
                                'id' => $todo->todo_id,
                                'title' => $todo->title,
                                'done' => false,
                                'assigned' => false,
                                'due_date' => $day->toDateString(),
                                'status' => 'today',
                            ]]
                            && $calendarDay['payload']['attendance']['in'] === '17:00'
                            && $calendarDay['payload']['attendance']['out'] === null
                            && $calendarDay['tasks_open'] === 1;
                    }
                }

                return false;
            });
    }

    public function test_student_can_save_daily_notes_and_multiple_images_and_remove_an_image(): void
    {
        $date = '2026-11-25';
        $student = $this->createStudent();

        $response = $this->actingAs($student, 'student')
            ->from('/student/calendar?month=2026-11&selected='.$date)
            ->post('/student/calendar/daily-notes', [
                'note_date' => $date,
                'body' => 'Discuss progress with supervisor.',
                'images' => [
                    UploadedFile::fake()->image('meeting.jpg'),
                    UploadedFile::fake()->image('whiteboard.png'),
                ],
            ]);

        $response->assertRedirect('/student/calendar?month=2026-11&selected='.$date);
        $note = CalendarDailyNote::with('images')->where('student_id', $student->student_id)->firstOrFail();
        $this->assertSame('Discuss progress with supervisor.', $note->body);
        $this->assertCount(2, $note->images);

        foreach ($note->images as $image) {
            $this->delete('/student/calendar/daily-note-images/'.$image->daily_note_image_id)
                ->assertRedirect('/student/calendar?month=2026-11&selected='.$date);
            $this->assertDatabaseMissing('calendar_daily_note_images', [
                'daily_note_image_id' => $image->daily_note_image_id,
            ]);
        }
    }

    public function test_student_can_save_calendar_notes_and_images_asynchronously_with_livewire(): void
    {
        $date = '2026-11-25';
        $student = $this->createStudent();
        $storage = \Mockery::mock(AttachmentStorage::class);
        $storage->shouldReceive('store')
            ->once()
            ->with(\Mockery::type(UploadedFile::class))
            ->andReturn(['file_name' => 'whiteboard.png', 'file_path' => 'uploads/whiteboard.png']);
        $this->app->instance(AttachmentStorage::class, $storage);

        $this->actingAs($student, 'student');

        Livewire::test(CalendarNoteForm::class, ['selectedDate' => $date])
            ->assertSee('wire:ignore class="mt-2 flex min-h-14', false)
            ->assertSee('data-daily-images class="mt-2 grid grid-cols-3 gap-2" wire:ignore', false)
            ->set('images', [UploadedFile::fake()->image('whiteboard.png')])
            ->call('save', $date, 'Review the whiteboard with my supervisor.')
            ->assertHasNoErrors()
            ->assertDispatched('calendar-note-saved');

        $note = CalendarDailyNote::with('images')
            ->where('student_id', $student->student_id)
            ->whereDate('note_date', $date)
            ->firstOrFail();

        $this->assertSame('Review the whiteboard with my supervisor.', $note->body);
        $this->assertCount(1, $note->images);
        $this->assertSame('uploads/whiteboard.png', $note->images->first()->file_path);
    }

    public function test_student_can_save_livewire_temporary_calendar_images_to_local_storage(): void
    {
        $date = '2026-11-25';
        $student = $this->createStudent();
        $storedPath = null;
        config(['cloudinary.url' => null]);

        try {
            $this->actingAs($student, 'student');

            Livewire::test(CalendarNoteForm::class, ['selectedDate' => $date])
                ->set('images', [UploadedFile::fake()->image('livewire-note.png')])
                ->call('save', $date, 'Review these notes.')
                ->assertHasNoErrors()
                ->assertDispatched('calendar-note-saved');

            $note = CalendarDailyNote::with('images')
                ->where('student_id', $student->student_id)
                ->whereDate('note_date', $date)
                ->firstOrFail();
            $this->assertCount(1, $note->images);
            $storedPath = $note->images->first()->file_path;
            $this->assertFileExists(public_path($storedPath));
        } finally {
            if ($storedPath && is_file(public_path($storedPath))) {
                unlink(public_path($storedPath));
            }
        }
    }

    public function test_student_can_delete_one_calendar_note_image_without_a_redirect(): void
    {
        $student = $this->createStudent();
        $note = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-11-25',
            'body' => 'Daily note',
        ]);
        $image = $note->images()->create([
            'file_name' => 'whiteboard.png',
            'file_path' => 'uploads/whiteboard.png',
        ]);
        $storage = \Mockery::mock(AttachmentStorage::class);
        $storage->shouldReceive('delete')
            ->once()
            ->with(\Mockery::on(fn (Attachment $attachment) => $attachment->file_path === 'uploads/whiteboard.png'));
        $this->app->instance(AttachmentStorage::class, $storage);

        $this->actingAs($student, 'student')
            ->deleteJson('/student/calendar/daily-note-images/'.$image->daily_note_image_id)
            ->assertOk()
            ->assertJsonPath('deleted.0.id', $image->daily_note_image_id)
            ->assertJsonPath('deleted.0.date', '2026-11-25');

        $this->assertDatabaseMissing('calendar_daily_note_images', [
            'daily_note_image_id' => $image->daily_note_image_id,
        ]);
    }

    public function test_student_can_bulk_delete_own_calendar_note_images_but_not_another_students(): void
    {
        $student = $this->createStudent();
        $otherStudent = $this->createStudent('OTHER002');
        $ownNote = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-11-25',
            'body' => 'My note',
        ]);
        $ownImages = collect(['one.png', 'two.png'])->map(fn ($name) => $ownNote->images()->create([
            'file_name' => $name,
            'file_path' => 'uploads/'.$name,
        ]));
        $otherNote = CalendarDailyNote::create([
            'student_id' => $otherStudent->student_id,
            'note_date' => '2026-11-25',
            'body' => 'Another student note',
        ]);
        $otherImage = $otherNote->images()->create([
            'file_name' => 'private.png',
            'file_path' => 'uploads/private.png',
        ]);
        $storage = \Mockery::mock(AttachmentStorage::class);
        $storage->shouldReceive('delete')->twice();
        $this->app->instance(AttachmentStorage::class, $storage);

        $this->actingAs($student, 'student')
            ->deleteJson('/student/calendar/daily-note-images', [
                'image_ids' => $ownImages->pluck('daily_note_image_id')->all(),
            ])
            ->assertOk()
            ->assertJsonCount(2, 'deleted');

        foreach ($ownImages as $image) {
            $this->assertDatabaseMissing('calendar_daily_note_images', [
                'daily_note_image_id' => $image->daily_note_image_id,
            ]);
        }
        $this->assertDatabaseHas('calendar_daily_note_images', [
            'daily_note_image_id' => $otherImage->daily_note_image_id,
        ]);
    }

    public function test_bulk_calendar_note_image_delete_rejects_images_owned_by_another_student(): void
    {
        $student = $this->createStudent();
        $otherStudent = $this->createStudent('OTHER003');
        $otherNote = CalendarDailyNote::create([
            'student_id' => $otherStudent->student_id,
            'note_date' => '2026-11-25',
            'body' => 'Another student note',
        ]);
        $otherImage = $otherNote->images()->create([
            'file_name' => 'private.png',
            'file_path' => 'uploads/private.png',
        ]);
        $storage = \Mockery::mock(AttachmentStorage::class);
        $storage->shouldNotReceive('delete');
        $this->app->instance(AttachmentStorage::class, $storage);

        $this->actingAs($student, 'student')
            ->deleteJson('/student/calendar/daily-note-images', [
                'image_ids' => [$otherImage->daily_note_image_id],
            ])
            ->assertNotFound();

        $this->assertDatabaseHas('calendar_daily_note_images', [
            'daily_note_image_id' => $otherImage->daily_note_image_id,
        ]);
    }

    public function test_student_can_only_view_their_own_daily_notes_and_tasks_keep_the_selected_date(): void
    {
        $date = '2026-11-25';
        $student = $this->createStudent();
        $otherStudent = $this->createStudent('OTHER001');
        CalendarDailyNote::create([
            'student_id' => $otherStudent->student_id,
            'note_date' => $date,
            'body' => 'Private note from another student',
        ]);

        $this->actingAs($student, 'student')
            ->from('/student/calendar?month=2026-11&selected='.$date)
            ->post('/student/todos', [
                'title' => 'Submit weekly logbook',
                'due_date' => $date,
            ])->assertRedirect('/student/calendar?month=2026-11&selected='.$date);

        $this->assertTrue(Todo::where('student_id', $student->student_id)
            ->where('title', 'Submit weekly logbook')
            ->whereDate('due_date', $date)
            ->exists());

        $response = $this->get('/student/calendar?month=2026-11&selected='.$date);
        $response->assertOk()
            ->assertDontSee('Private note from another student')
            ->assertSee('Submit weekly logbook');
    }

    private function createStudent(string $matricNo = 'CALENDAR001'): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Calendar Lecturer',
            'email' => strtolower($matricNo).'.lecturer@example.test',
            'password' => bcrypt('secret'),
            'faculty' => 'Test Faculty',
        ]);

        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => $matricNo,
            'name' => 'Calendar Student',
            'email' => strtolower($matricNo).'@example.test',
            'password' => bcrypt('secret'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
    }
}
