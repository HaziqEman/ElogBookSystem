<?php

namespace Tests\Feature;

use App\Models\Attendance;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Services\AttachmentStorage;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Mockery\MockInterface;
use Tests\TestCase;

class LogbookAttachmentUploadTest extends TestCase
{
    use RefreshDatabase;

    public function test_student_can_create_an_entry_with_a_camera_photo_over_five_megabytes(): void
    {
        $student = $this->createStudent();

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->once()
                ->andReturn([
                    'file_name' => 'site-photo.jpg',
                    'file_path' => 'https://example.test/site-photo.jpg',
                ]);
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/store', [
                'week_no' => 1,
                'description' => 'Captured and documented the site inspection progress.',
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'attachment' => UploadedFile::fake()->image('site-photo.jpg')->size(6 * 1024),
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Log entry created successfully.']);

        $this->assertDatabaseHas('attachments', [
            'file_name' => 'site-photo.jpg',
            'file_path' => 'https://example.test/site-photo.jpg',
        ]);
    }

    public function test_student_can_create_an_entry_with_multiple_attachments(): void
    {
        $student = $this->createStudent();

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->twice()
                ->andReturn(
                    ['file_name' => 'site-photo.jpg', 'file_path' => 'https://example.test/site-photo.jpg'],
                    ['file_name' => 'work-proof.png', 'file_path' => 'https://example.test/work-proof.png'],
                );
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/store', [
                'week_no' => 1,
                'description' => 'Captured and documented the site inspection progress.',
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'attachments' => [
                    UploadedFile::fake()->image('site-photo.jpg'),
                    UploadedFile::fake()->image('work-proof.png'),
                ],
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Log entry created successfully.']);

        $this->assertDatabaseCount('attachments', 2);
        $this->assertDatabaseHas('attachments', ['file_name' => 'site-photo.jpg']);
        $this->assertDatabaseHas('attachments', ['file_name' => 'work-proof.png']);
    }

    public function test_student_can_associate_photos_with_tasks_or_leave_them_at_the_bottom(): void
    {
        $student = $this->createStudent();

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->times(3)
                ->andReturn(
                    ['file_name' => 'bottom-photo.jpg', 'file_path' => 'https://example.test/bottom-photo.jpg'],
                    ['file_name' => 'task-one.jpg', 'file_path' => 'https://example.test/task-one.jpg'],
                    ['file_name' => 'task-two.jpg', 'file_path' => 'https://example.test/task-two.jpg'],
                );
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/store', [
                'week_no' => 1,
                'description' => "1. Prepare the presentation slides.\n2. Present them to my supervisor.",
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'attachments' => [
                    UploadedFile::fake()->image('bottom-photo.jpg'),
                ],
                'task_attachments' => [
                    1 => [UploadedFile::fake()->image('task-one.jpg')],
                    2 => [UploadedFile::fake()->image('task-two.jpg')],
                ],
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Log entry created successfully.']);

        $this->assertDatabaseHas('attachments', [
            'file_name' => 'bottom-photo.jpg',
            'task_index' => null,
        ]);
        $this->assertDatabaseHas('attachments', [
            'file_name' => 'task-one.jpg',
            'task_index' => 1,
        ]);
        $this->assertDatabaseHas('attachments', [
            'file_name' => 'task-two.jpg',
            'task_index' => 2,
        ]);
    }

    public function test_task_photos_require_a_matching_numbered_task(): void
    {
        $student = $this->createStudent();

        $response = $this->actingAs($student, 'student')
            ->post('/student/logbook/store', [
                'week_no' => 1,
                'description' => 'Completed the assigned project work today.',
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'task_attachments' => [
                    1 => [UploadedFile::fake()->image('task-one.jpg')],
                ],
            ], ['Accept' => 'application/json']);

        $this->assertSame(302, $response->status());
        $errors = session('errors');
        $this->assertIsArray($errors);
        $this->assertSame(
            'Attach task images only to a numbered task in your description.',
            $errors['default']['messages']['task_attachments'][0] ?? null
        );
    }

    public function test_task_and_bottom_attachments_share_the_five_file_limit(): void
    {
        $student = $this->createStudent();
        $attachments = [];
        for ($index = 1; $index <= 5; $index++) {
            $attachments[] = UploadedFile::fake()->image('bottom-'.$index.'.jpg');
        }

        $response = $this->actingAs($student, 'student')
            ->post('/student/logbook/store', [
                'week_no' => 1,
                'description' => "1. Prepare the presentation slides.\n2. Present them to my supervisor.",
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'attachments' => $attachments,
                'task_attachments' => [
                    1 => [UploadedFile::fake()->image('task-one.jpg')],
                ],
            ], ['Accept' => 'application/json']);

        $this->assertSame(302, $response->status());
        $errors = session('errors');
        $this->assertIsArray($errors);
        $this->assertSame(
            'You can upload up to 5 files total, including task images.',
            $errors['default']['messages']['attachments'][0] ?? null
        );
    }

    public function test_student_can_add_a_pdf_while_editing_an_entry(): void
    {
        $student = $this->createStudent();
        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => 'Updated entry waiting for a PDF attachment.',
            'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
            'status' => Logbook::STATUS_PENDING,
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_PENDING,
        ]);

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->once()
                ->andReturn([
                    'file_name' => 'academic-history.pdf',
                    'file_path' => 'https://example.test/academic-history.pdf',
                ]);
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/update/'.$logbook->logbook_id, [
                'week_no' => 1,
                'description' => $logbook->description,
                'activity_date' => $logbook->activity_date,
                'attachments' => [
                    UploadedFile::fake()->create('academic-history.pdf', 100, 'application/pdf'),
                ],
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Entry updated and sent back for review. 1 attachment uploaded.']);

        $this->assertDatabaseHas('attachments', [
            'logbook_id' => $logbook->logbook_id,
            'file_name' => 'academic-history.pdf',
            'file_path' => 'https://example.test/academic-history.pdf',
            'task_index' => null,
        ]);
    }

    public function test_student_can_add_a_task_photo_while_editing_a_numbered_entry(): void
    {
        $student = $this->createStudent();
        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Week 1',
            'description' => "1. Prepare the presentation slides.\n2. Present them to my supervisor.",
            'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
            'status' => Logbook::STATUS_PENDING,
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED,
        ]);

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->once()
                ->andReturn([
                    'file_name' => 'task-two.jpg',
                    'file_path' => 'https://example.test/task-two.jpg',
                ]);
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/update/'.$logbook->logbook_id, [
                'week_no' => 1,
                'description' => $logbook->description,
                'activity_date' => $logbook->activity_date,
                'task_attachments' => [
                    2 => [UploadedFile::fake()->image('task-two.jpg')],
                ],
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Entry updated and sent back for review. 1 attachment uploaded.']);

        $this->assertDatabaseHas('attachments', [
            'logbook_id' => $logbook->logbook_id,
            'file_name' => 'task-two.jpg',
            'task_index' => 2,
        ]);
    }

    public function test_student_can_update_an_entry_with_a_camera_photo_over_five_megabytes(): void
    {
        $student = $this->createStudent();
        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Week 1',
            'description' => 'Previous project work and results.',
            'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
            'status' => Logbook::STATUS_APPROVED,
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED,
        ]);

        $this->mock(AttachmentStorage::class, function (MockInterface $mock): void {
            $mock->shouldReceive('store')
                ->once()
                ->andReturn([
                    'file_name' => 'site-photo.jpg',
                    'file_path' => 'https://example.test/site-photo.jpg',
                ]);
        });

        $this->actingAs($student, 'student')
            ->post('/student/logbook/update/'.$logbook->logbook_id, [
                'week_no' => 1,
                'description' => 'Updated the site inspection entry with the captured photo.',
                'activity_date' => Carbon::now(Attendance::TIMEZONE)->toDateString(),
                'attachments' => [
                    UploadedFile::fake()->image('site-photo.jpg')->size(6 * 1024),
                ],
            ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJson(['message' => 'Entry updated and sent back for review. 1 attachment uploaded.']);

        $this->assertDatabaseHas('attachments', [
            'logbook_id' => $logbook->logbook_id,
            'file_name' => 'site-photo.jpg',
            'file_path' => 'https://example.test/site-photo.jpg',
        ]);
    }

    private function createStudent(): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Test Lecturer',
            'email' => 'lecturer@example.test',
            'password' => Hash::make('password123'),
            'faculty' => 'Test Faculty',
        ]);

        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'STU001',
            'name' => 'Test Student',
            'email' => 'student@example.test',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'Test Course',
        ]);
    }
}
