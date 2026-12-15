<?php

namespace Tests\Feature;

use App\Models\CalendarDailyNote;
use App\Models\CalendarDayPin;
use App\Models\CalendarScheduleItem;
use App\Models\Lecturer;
use App\Models\Student;
use App\Models\Todo;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MobileCalendarScheduleTest extends TestCase
{
    use RefreshDatabase;

    public function test_calendar_day_pins_are_persisted_and_returned_with_the_month_data(): void
    {
        $student = $this->createStudent();
        $note = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-12-15',
            'body' => 'Daily note',
        ]);
        $image = $note->images()->create([
            'file_name' => 'notes.png',
            'file_path' => 'uploads/notes.png',
        ]);
        $token = $student->createToken('calendar-test', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->putJson('/api/mobile/calendar/pin', [
                'date' => '2026-12-15',
                'type' => 'image',
                'image_id' => $image->daily_note_image_id,
            ])
            ->assertOk()
            ->assertJsonPath('pin.type', 'image')
            ->assertJsonPath('pin.image_id', $image->daily_note_image_id);

        $calendar = $this->withToken($token)
            ->getJson('/api/mobile/calendar?month=2026-12')
            ->assertOk();
        $day = collect($calendar->json('weeks'))
            ->flatMap(fn (array $week) => $week)
            ->firstWhere('date', '2026-12-15');
        $this->assertSame('image', $day['pin']['type']);
        $this->assertSame($image->daily_note_image_id, $day['pin']['image_id']);

        $this->withToken($token)
            ->deleteJson('/api/mobile/calendar/pin', ['date' => '2026-12-15'])
            ->assertOk()
            ->assertJsonPath('deleted', true);
        $this->assertDatabaseMissing('calendar_day_pins', [
            'student_id' => $student->student_id,
            'pin_date' => '2026-12-15',
        ]);
    }

    public function test_student_can_create_overlapping_schedule_notes_and_tasks_and_load_them_for_a_day(): void
    {
        $student = $this->createStudent();
        $note = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-12-15',
            'body' => 'Daily note',
        ]);
        $image = $note->images()->create([
            'file_name' => 'whiteboard.png',
            'file_path' => 'uploads/whiteboard.png',
        ]);
        $token = $student->createToken('calendar-test', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->postJson('/api/mobile/calendar/schedule', [
                'date' => '2026-12-15',
                'kind' => 'note',
                'title' => 'Review design',
                'body' => 'Discuss updated calendar screens.',
                'start_time' => '09:00',
                'end_time' => '10:00',
                'image_id' => $image->daily_note_image_id,
            ])
            ->assertCreated()
            ->assertJsonPath('item.kind', 'note')
            ->assertJsonPath('item.image.name', 'whiteboard.png');

        $taskResponse = $this->withToken($token)
            ->postJson('/api/mobile/calendar/schedule', [
                'date' => '2026-12-15',
                'kind' => 'task',
                'title' => 'Submit the report',
                'body' => 'Attach the final PDF.',
                'start_time' => '09:30',
                'end_time' => '10:30',
            ])
            ->assertCreated()
            ->assertJsonPath('item.kind', 'task')
            ->assertJsonPath('item.done', false);

        $todoId = $taskResponse->json('item.todo_id');
        $this->assertDatabaseHas('todos', [
            'todo_id' => $todoId,
            'student_id' => $student->student_id,
            'title' => 'Submit the report',
        ]);
        $this->assertSame(
            '2026-12-15',
            Todo::findOrFail($todoId)->due_date->toDateString()
        );

        $calendar = $this->withToken($token)
            ->getJson('/api/mobile/calendar?month=2026-12')
            ->assertOk();
        $day = collect($calendar->json('weeks'))
            ->flatMap(fn (array $week) => $week)
            ->firstWhere('date', '2026-12-15');

        $this->assertCount(2, $day['timeline']);
        $this->assertSame('Review design', $day['timeline'][0]['title']);
        $this->assertSame('whiteboard.png', $day['timeline'][0]['image']['name']);
        $this->assertSame('Submit the report', $day['timeline'][1]['title']);
        $this->assertSame($todoId, $day['timeline'][1]['todo_id']);
    }

    public function test_schedule_edits_sync_task_data_and_removing_a_schedule_item_keeps_its_task(): void
    {
        $student = $this->createStudent();
        $token = $student->createToken('calendar-test', ['mobile'])->plainTextToken;
        $created = $this->withToken($token)
            ->postJson('/api/mobile/calendar/schedule', [
                'date' => '2026-12-15',
                'kind' => 'task',
                'title' => 'Draft report',
                'start_time' => '09:00',
                'end_time' => '10:00',
            ])
            ->assertCreated();
        $scheduleId = $created->json('item.id');
        $todoId = $created->json('item.todo_id');

        $this->withToken($token)
            ->putJson('/api/mobile/calendar/schedule/'.$scheduleId, [
                'date' => '2026-12-15',
                'kind' => 'task',
                'title' => 'Review report',
                'body' => 'Check the references.',
                'start_time' => '10:00',
                'end_time' => '11:00',
            ])
            ->assertOk()
            ->assertJsonPath('item.title', 'Review report');

        $this->withToken($token)
            ->putJson('/api/mobile/tasks/'.$todoId, [
                'title' => 'Finalize report',
                'due_date' => '2026-12-16',
            ])
            ->assertOk()
            ->assertJsonPath('message', 'Task updated.');

        $this->assertDatabaseHas('calendar_schedule_items', [
            'calendar_schedule_item_id' => $scheduleId,
            'title' => 'Finalize report',
            'scheduled_date' => '2026-12-16',
        ]);

        $this->withToken($token)
            ->deleteJson('/api/mobile/calendar/schedule/'.$scheduleId)
            ->assertOk()
            ->assertJsonPath('deleted', true);

        $this->assertDatabaseMissing('calendar_schedule_items', [
            'calendar_schedule_item_id' => $scheduleId,
        ]);
        $this->assertDatabaseHas('todos', [
            'todo_id' => $todoId,
            'title' => 'Finalize report',
        ]);
        $this->assertSame(
            '2026-12-16',
            Todo::findOrFail($todoId)->due_date->toDateString()
        );
    }

    public function test_schedule_items_and_attached_images_are_scoped_to_the_authenticated_student(): void
    {
        $student = $this->createStudent('MOBILE-CALENDAR-001');
        $otherStudent = $this->createStudent('MOBILE-CALENDAR-002');
        $otherNote = CalendarDailyNote::create([
            'student_id' => $otherStudent->student_id,
            'note_date' => '2026-12-15',
            'body' => 'Private note.',
        ]);
        $otherImage = $otherNote->images()->create([
            'file_name' => 'private.png',
            'file_path' => 'uploads/private.png',
        ]);
        $otherItem = CalendarScheduleItem::create([
            'student_id' => $otherStudent->student_id,
            'scheduled_date' => '2026-12-15',
            'kind' => 'note',
            'title' => 'Private schedule item',
            'body' => null,
            'start_time' => '09:00',
            'end_time' => '10:00',
        ]);
        $token = $student->createToken('calendar-test', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->postJson('/api/mobile/calendar/schedule', [
                'date' => '2026-12-15',
                'kind' => 'note',
                'title' => 'Use another student image',
                'start_time' => '09:00',
                'end_time' => '10:00',
                'image_id' => $otherImage->daily_note_image_id,
            ])
            ->assertNotFound();

        $this->withToken($token)
            ->putJson('/api/mobile/calendar/schedule/'.$otherItem->calendar_schedule_item_id, [
                'date' => '2026-12-15',
                'kind' => 'note',
                'title' => 'Attempted edit',
                'start_time' => '09:00',
                'end_time' => '10:00',
            ])
            ->assertNotFound();

        $this->withToken($token)
            ->deleteJson('/api/mobile/calendar/schedule/'.$otherItem->calendar_schedule_item_id)
            ->assertNotFound();

        $this->withToken($token)
            ->postJson('/api/mobile/calendar/schedule', [
                'date' => '2026-12-15',
                'kind' => 'note',
                'title' => 'Invalid time range',
                'start_time' => '11:00',
                'end_time' => '10:00',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('end_time');
    }

    private function createStudent(string $matricNo = 'MOBILE-CALENDAR-001'): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Calendar Lecturer',
            'email' => strtolower($matricNo).'.lecturer@example.test',
            'password' => bcrypt('test-password'),
            'faculty' => 'Test Faculty',
        ]);

        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => $matricNo,
            'name' => 'Calendar Student',
            'email' => strtolower($matricNo).'@example.test',
            'password' => bcrypt('test-password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
    }
}
