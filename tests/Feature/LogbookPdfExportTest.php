<?php

namespace Tests\Feature;

use App\Models\Attachment;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Supervisor;
use Barryvdh\DomPDF\Facade\Pdf;
use Barryvdh\DomPDF\PDF as DomPdfDocument;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Mockery;
use Tests\TestCase;

class LogbookPdfExportTest extends TestCase
{
    use RefreshDatabase;

    public function test_student_logbook_page_searches_entries_without_internship_dates(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = $this->createStudent($lecturer, $supervisor, 'STU003');
        $entry = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => 'Completed the assigned project work.',
            'activity_date' => '2026-10-30',
            'status' => 'Pending',
        ]);
        $this->actingAs($student, 'student')
            ->get('/student/logbooks')
            ->assertOk()
            ->assertSee('onclick="openUniversityModal()"', false)
            ->assertSee('id="universityModal"', false)
            ->assertSee('action="/student/university"', false)
            ->assertSee('Save &amp; Export PDF', false)
            ->assertSee('Your internship dates have not been set yet')
            ->assertSee('Completed the assigned project work.');

        $this->get('/student/logbooks?search=project')
            ->assertOk()
            ->assertSee('Search entries, files or feedback')
            ->assertSee('Matching entries')
            ->assertSee('Completed the assigned project work.');
    }

    public function test_student_lecturer_and_assigned_supervisor_can_export_logbooks(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $otherLecturer = Lecturer::create([
            'name' => 'Dr. Tan',
            'email' => 'tan@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Engineering',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $otherSupervisor = Supervisor::create([
            'name' => 'Other Supervisor',
            'email' => 'other-supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = $this->createStudent($lecturer, $supervisor, 'STU001');
        $otherStudent = $this->createStudent($otherLecturer, $otherSupervisor, 'STU002');

        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => 'Completed the assigned project work.',
            'activity_date' => '2026-10-30',
            'status' => 'Pending',
        ]);

        $this->actingAs($student, 'student')
            ->get('/student/dashboard')
            ->assertOk();
        $this->actingAs($student, 'student')
            ->get('/student/logbooks')
            ->assertOk()
            ->assertSee('Export PDF');
        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/students/'.$student->student_id)
            ->assertOk()
            ->assertSee('Export logbook PDF');
        $studentResponse = $this->actingAs($student, 'student')->get(route('student.logbooks.pdf'));
        $this->assertPdfDownload($studentResponse);

        $lecturerResponse = $this->actingAs($lecturer, 'lecturer')
            ->get(route('lecturer.student.logbooks.pdf', $student->student_id));
        $this->assertPdfDownload($lecturerResponse);

        $this->actingAs($lecturer, 'lecturer')
            ->get(route('lecturer.student.logbooks.pdf', $otherStudent->student_id))
            ->assertNotFound();

        $supervisorResponse = $this->actingAs($supervisor, 'supervisor')
            ->get(route('supervisor.student.logbooks.pdf', $student->student_id));
        $this->assertPdfDownload($supervisorResponse);

        $this->actingAs($supervisor, 'supervisor')
            ->get(route('supervisor.student.logbooks.pdf', $otherStudent->student_id))
            ->assertNotFound();
    }

    public function test_pdf_places_task_images_under_their_task_and_general_images_after_all_tasks(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = $this->createStudent($lecturer, $supervisor, 'STU004');
        $logbook = new Logbook([
            'description' => "1. Prepare the presentation slides.\n2. Present them to my supervisor.",
            'activity_date' => '2026-10-30',
            'week_no' => 1,
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_PENDING,
        ]);
        $logbook->setRelation('feedbacks', collect());
        $logbook->setAttribute('pdf_tasks', [
            [
                'marker' => '1.',
                'text' => 'Unique first task text',
                'images' => ['data:image/jpeg;base64,TASK_ONE_IMAGE_MARKER'],
            ],
            [
                'marker' => '2.',
                'text' => 'Unique second task text',
                'images' => ['data:image/jpeg;base64,TASK_TWO_IMAGE_MARKER'],
            ],
        ]);
        $logbook->setAttribute('pdf_has_task_images', true);
        $logbook->setAttribute('pdf_images', ['data:image/jpeg;base64,BOTTOM_IMAGE_MARKER']);
        $logbook->setAttribute('pdf_files', ['bottom-report.pdf']);

        $html = view('logbooks.pdf', [
            'student' => $student,
            'logbooks' => collect([$logbook]),
            'lecturer' => $lecturer,
            'supervisor' => $supervisor,
            'period' => '30 October 2026',
            'university' => null,
            'universityLogo' => null,
        ])->render();

        $orderedContent = [
            'Unique first task text',
            'TASK_ONE_IMAGE_MARKER',
            'Unique second task text',
            'TASK_TWO_IMAGE_MARKER',
            'BOTTOM_IMAGE_MARKER',
            'bottom-report.pdf',
        ];
        $positions = array_map(static fn (string $content): int|false => strpos($html, $content), $orderedContent);

        $this->assertNotContains(false, $positions);
        $this->assertSame($positions, collect($positions)->sort()->values()->all());
    }

    public function test_pdf_export_maps_saved_task_images_to_the_matching_numbered_tasks(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = $this->createStudent($lecturer, $supervisor, 'STU005');
        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => "1. Prepare the presentation slides.\n2. Present them to my supervisor.",
            'activity_date' => '2026-10-30',
            'status' => Logbook::STATUS_PENDING,
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_PENDING,
        ]);

        Attachment::create([
            'logbook_id' => $logbook->logbook_id,
            'task_index' => 1,
            'file_name' => 'task-one.jpg',
            'file_path' => 'https://example.test/task-one.jpg',
            'upload_date' => '2026-10-30',
        ]);
        Attachment::create([
            'logbook_id' => $logbook->logbook_id,
            'task_index' => 2,
            'file_name' => 'task-two.jpg',
            'file_path' => 'https://example.test/task-two.jpg',
            'upload_date' => '2026-10-30',
        ]);
        Attachment::create([
            'logbook_id' => $logbook->logbook_id,
            'file_name' => 'bottom.jpg',
            'file_path' => 'https://example.test/bottom.jpg',
            'upload_date' => '2026-10-30',
        ]);

        $fakeImage = UploadedFile::fake()->image('sample.jpg');
        $imageBytes = file_get_contents($fakeImage->getRealPath());
        Http::fake(['example.test/*' => Http::response($imageBytes)]);

        $pdf = Mockery::mock(DomPdfDocument::class);
        $pdf->shouldReceive('setPaper')->once()->with('a4')->andReturnSelf();
        $pdf->shouldReceive('download')->once()->andReturn(response('fake-pdf'));
        Pdf::shouldReceive('loadView')
            ->once()
            ->with('logbooks.pdf', Mockery::on(function (array $viewData): bool {
                $entry = $viewData['logbooks']->first();
                $tasks = $entry->pdf_tasks;

                $this->assertCount(1, $tasks[0]['images']);
                $this->assertCount(1, $tasks[1]['images']);
                $this->assertCount(1, $entry->pdf_images);

                return true;
            }))
            ->andReturn($pdf);

        $this->actingAs($student, 'student')
            ->get(route('student.logbooks.pdf'))
            ->assertOk()
            ->assertSeeText('fake-pdf');
    }

    private function createStudent(Lecturer $lecturer, Supervisor $supervisor, string $matricNo): Student
    {
        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => $matricNo,
            'name' => 'Test Student '.$matricNo,
            'email' => strtolower($matricNo).'@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
        ]);
    }

    private function assertPdfDownload($response): void
    {
        $response->assertOk();
        $response->assertHeader('content-type', 'application/pdf');
        $this->assertStringStartsWith('%PDF', $response->getContent());
    }
}
