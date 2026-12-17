<?php

namespace Tests\Feature;

use App\Events\MessageSent;
use App\Models\Admin;
use App\Models\CalendarDailyNote;
use App\Models\CalendarDailyNoteImage;
use App\Models\CalendarScheduleItem;
use App\Models\Conversation;
use App\Models\Feedback;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\Todo;
use App\Models\University;
use App\Models\UserNotification;
use App\Services\ChatUploader;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\TestCase;

class MobileApiTest extends TestCase
{
    use RefreshDatabase;

    public function test_student_can_sign_in_read_their_profile_and_revoke_the_mobile_token(): void
    {
        $student = $this->createStudent();

        $response = $this->postJson('/api/mobile/login', [
            'email' => $student->email,
            'password' => 'correct-password',
        ])->assertOk()
            ->assertJsonStructure([
                'token',
                'student' => ['id', 'name', 'email', 'course'],
            ])
            ->assertJsonMissingPath('student.password');

        $token = $response->json('token');

        $this->withToken($token)
            ->getJson('/api/mobile/me')
            ->assertOk()
            ->assertJsonPath('student.id', $student->student_id)
            ->assertJsonPath('student.name', $student->name);

        $this->withToken($token)
            ->postJson('/api/mobile/logout')
            ->assertOk();

        $this->assertDatabaseCount('personal_access_tokens', 0);

        Auth::forgetGuards();

        $this->withToken($token)
            ->getJson('/api/mobile/me')
            ->assertUnauthorized();
    }

    public function test_invalid_credentials_and_guest_api_requests_are_rejected(): void
    {
        $student = $this->createStudent();

        $this->postJson('/api/mobile/login', [
            'email' => $student->email,
            'password' => 'incorrect-password',
        ])->assertUnauthorized();

        $this->getJson('/api/mobile/dashboard')->assertUnauthorized();
    }

    public function test_authenticated_student_can_load_mobile_screen_data(): void
    {
        $student = $this->createStudent();
        $entry = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => 'Completed the mobile API test entry.',
            'activity_date' => '2026-12-14',
            'status' => Logbook::STATUS_PENDING,
        ]);
        Feedback::create([
            'logbook_id' => $entry->logbook_id,
            'lecturer_id' => $student->lecturer_id,
            'comment' => 'Please add one more detail.',
            'feedback_date' => '2026-12-15',
        ]);
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->getJson('/api/mobile/dashboard')
            ->assertOk()
            ->assertJsonPath('student.name', $student->name)
            ->assertJsonPath('stats.logbooks', 1)
            ->assertJsonPath('recent_entries.0.date', '2026-12-14');

        $this->withToken($token)
            ->getJson('/api/mobile/logbooks')
            ->assertOk()
            ->assertJsonPath('total', 1)
            ->assertJsonPath('data.0.date', '2026-12-14')
            ->assertJsonPath('data.0.feedback.0.comment', 'Please add one more detail.')
            ->assertJsonPath('data.0.feedback.0.reviewer', 'Mobile API Lecturer')
            ->assertJsonStructure(['data' => [['feedback', 'attachments']]]);

        $this->withToken($token)
            ->getJson('/api/mobile/calendar?month=2026-11')
            ->assertOk()
            ->assertJsonPath('month', '2026-11')
            ->assertJsonStructure(['summary', 'weeks']);

        $this->withToken($token)
            ->getJson('/api/mobile/attendance?week=recent')
            ->assertOk()
            ->assertJsonPath('selected_week', 'recent')
            ->assertJsonStructure([
                'today',
                'summary',
                'records',
                'week_options' => [['value', 'label']],
            ]);

        $this->withToken($token)
            ->getJson('/api/mobile/tasks')
            ->assertOk()
            ->assertJsonPath('data', []);

        $this->withToken($token)
            ->getJson('/api/mobile/messages/lecturer')
            ->assertOk()
            ->assertJsonPath('partner.role', 'lecturer');
    }

    public function test_calendar_day_merge_returns_only_selected_day_content(): void
    {
        $student = $this->createStudent();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;
        $note = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-12-17',
            'body' => 'Prepare the release notes.',
        ]);
        $image = CalendarDailyNoteImage::create([
            'daily_note_id' => $note->daily_note_id,
            'file_name' => 'calendar-proof.png',
            'file_path' => 'uploads/calendar-proof.png',
        ]);
        CalendarScheduleItem::create([
            'student_id' => $student->student_id,
            'scheduled_date' => '2026-12-17',
            'kind' => 'task',
            'title' => 'Daily stand-up',
            'body' => 'Discuss progress.',
            'start_time' => '09:00:00',
            'end_time' => '09:30:00',
            'daily_note_image_id' => $image->daily_note_image_id,
        ]);
        Todo::create([
            'student_id' => $student->student_id,
            'title' => 'Review the release build',
            'due_date' => '2026-12-17',
        ]);
        Todo::create([
            'student_id' => $student->student_id,
            'title' => 'Tomorrow task',
            'due_date' => '2026-12-18',
        ]);

        $this->withToken($token)
            ->getJson('/api/mobile/calendar/day?date=2026-12-17')
            ->assertOk()
            ->assertJsonPath('date', '2026-12-17')
            ->assertJsonPath('note.body', 'Prepare the release notes.')
            ->assertJsonPath('images.0.name', 'calendar-proof.png')
            ->assertJsonPath('images.0.url', '/uploads/calendar-proof.png')
            ->assertJsonPath('tasks.0.title', 'Review the release build')
            ->assertJsonCount(1, 'tasks')
            ->assertJsonPath('timeline.0.title', 'Daily stand-up')
            ->assertJsonPath('timeline.0.image.name', 'calendar-proof.png');

        $this->withToken($token)
            ->deleteJson('/api/mobile/calendar/notes/images', [
                'image_ids' => [$image->daily_note_image_id],
            ])
            ->assertOk()
            ->assertJsonPath('deleted.0.id', $image->daily_note_image_id);

        $this->withToken($token)
            ->getJson('/api/mobile/calendar/day?date=2026-12-17')
            ->assertOk()
            ->assertJsonCount(0, 'images')
            ->assertJsonPath('timeline.0.image', null);

        $this->withToken($token)
            ->getJson('/api/mobile/calendar/day?date=invalid')
            ->assertUnprocessable()
            ->assertJsonValidationErrors('date');
    }

    public function test_mobile_logbook_planner_uses_the_student_schedule_and_can_update_it(): void
    {
        $student = $this->createStudent();
        $student->forceFill([
            'internship_start' => now()->subDays(2)->toDateString(),
            'internship_weeks' => 2,
            'working_days' => '1,2,3,4,5',
        ])->save();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->getJson('/api/mobile/logbook/planner')
            ->assertOk()
            ->assertJsonPath('total_weeks', 2)
            ->assertJsonPath('working_days', [1, 2, 3, 4, 5])
            ->assertJsonCount(2, 'weeks');

        $this->withToken($token)
            ->postJson('/api/mobile/logbook/schedule', ['working_days' => [1, 3, 5]])
            ->assertOk()
            ->assertJsonPath('message', 'Working days saved. Changes apply from today.');

        $this->assertSame('1,3,5', $student->fresh()->working_days);
    }

    public function test_authenticated_student_can_send_mobile_chat_message_with_uuid_client_id(): void
    {
        $student = $this->createStudent();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;
        Event::fake([MessageSent::class]);

        $conversationId = $this->withToken($token)
            ->getJson('/api/mobile/messages/lecturer')
            ->assertOk()
            ->json('conversation_id');

        $clientMessageId = (string) Str::uuid();
        $payload = [
            'message' => 'Hello from Flutter mobile app.',
            'client_message_id' => $clientMessageId,
        ];

        $first = $this->withToken($token)
            ->postJson("/api/mobile/messages/{$conversationId}/messages", $payload)
            ->assertCreated()
            ->assertJsonPath('message.message', 'Hello from Flutter mobile app.');

        $messageId = $first->json('message.message_id');

        $this->withToken($token)
            ->postJson("/api/mobile/messages/{$conversationId}/messages", $payload)
            ->assertOk()
            ->assertJsonPath('message.message_id', $messageId);

        $this->assertDatabaseCount('messages', 1);
    }

    public function test_mobile_messages_paginates_older_history_with_before_cursor(): void
    {
        $student = $this->createStudent();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $firstLoad = $this->withToken($token)
            ->getJson('/api/mobile/messages/lecturer')
            ->assertOk();
        $conversationId = (int) $firstLoad->json('conversation_id');
        $conversation = \App\Models\Conversation::findOrFail($conversationId);

        for ($i = 1; $i <= 35; $i++) {
            $conversation->messages()->create([
                'sender_type' => \App\Models\Student::class,
                'sender_id' => $student->student_id,
                'message' => "Message {$i}",
                'type' => 'text',
            ]);
        }

        $latest = $this->withToken($token)
            ->getJson('/api/mobile/messages/lecturer')
            ->assertOk()
            ->assertJsonPath('has_more', true)
            ->assertJsonCount(30, 'messages');

        $oldestId = (int) $latest->json('oldest_id');
        $this->assertSame('Message 6', $latest->json('messages.0.message'));
        $this->assertSame('Message 35', $latest->json('messages.29.message'));

        $older = $this->withToken($token)
            ->getJson("/api/mobile/messages/lecturer?before={$oldestId}")
            ->assertOk()
            ->assertJsonPath('has_more', false)
            ->assertJsonCount(5, 'messages');

        $this->assertSame('Message 1', $older->json('messages.0.message'));
        $this->assertSame('Message 5', $older->json('messages.4.message'));
    }

    public function test_mobile_clock_in_saves_and_returns_on_site_location_and_skips_location_for_home(): void
    {
        Http::fake([
            'https://nominatim.openstreetmap.org/*' => Http::response([
                'display_name' => 'Menara TM, Kuala Lumpur',
            ], 200),
        ]);

        $student = $this->createStudent();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $response = $this->withToken($token)
            ->postJson('/api/mobile/attendance/clock-in', [
                'work_mode' => 'Workplace',
                'location_status' => 'shared',
                'latitude' => 3.1162,
                'longitude' => 101.6664,
                'accuracy' => 18,
            ]);
        $this->assertSame(200, $response->status(), $response->getContent());

        $this->withToken($token)
            ->getJson('/api/mobile/dashboard')
            ->assertOk()
            ->assertJsonPath('attendance.work_mode', 'Workplace')
            ->assertJsonPath('attendance.location_status', 'shared')
            ->assertJsonPath('attendance.location_name', 'Menara TM, Kuala Lumpur')
            ->assertJsonPath('attendance.latitude', 3.1162)
            ->assertJsonPath('attendance.longitude', 101.6664)
            ->assertJsonPath('attendance.location_accuracy', 18);

        $this->withToken($token)
            ->getJson('/api/mobile/attendance?week=recent')
            ->assertOk()
            ->assertJsonPath('today.location_status', 'shared')
            ->assertJsonPath('today.location_name', 'Menara TM, Kuala Lumpur');

        $homeStudent = Student::create([
            'lecturer_id' => $student->lecturer_id,
            'matric_no' => 'MOBILE-API-002',
            'name' => 'Home Mode Student',
            'email' => 'home.student@example.test',
            'password' => bcrypt('correct-password'),
            'phone_no' => '0000000001',
            'course' => 'Test Course',
        ]);
        $homeToken = $homeStudent->createToken('mobile', ['mobile'])->plainTextToken;
        Auth::forgetGuards();

        $homeResponse = $this->withToken($homeToken)
            ->postJson('/api/mobile/attendance/clock-in', [
                'work_mode' => 'Home',
                'location_status' => 'shared',
                'latitude' => 3.1162,
                'longitude' => 101.6664,
                'accuracy' => 12,
            ]);
        $this->assertSame(200, $homeResponse->status(), $homeResponse->getContent());

        $this->withToken($homeToken)
            ->getJson('/api/mobile/dashboard')
            ->assertOk()
            ->assertJsonPath('attendance.work_mode', 'Home')
            ->assertJsonPath('attendance.location_status', 'unavailable')
            ->assertJsonPath('attendance.latitude', null)
            ->assertJsonPath('attendance.longitude', null)
            ->assertJsonPath('attendance.location_name', null);
    }

    public function test_mobile_logbook_pdf_notifications_and_chat_attachment_endpoints(): void
    {
        $student = $this->createStudent();
        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'description' => 'Built REST API sync and tested export.',
            'activity_date' => '2026-12-15',
            'status' => Logbook::STATUS_PENDING,
        ]);

        $notif = UserNotification::create([
            'recipient_type' => Student::class,
            'recipient_id' => $student->student_id,
            'type' => 'message',
            'title' => 'New message from Lecturer',
            'body' => 'Please upload your screenshot.',
            'url' => '/student/messages',
        ]);

        $uni = University::create([
            'name' => 'Universiti Teknologi MARA (UiTM)',
            'logo_url' => null,
            'is_verified' => true,
        ]);

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->getJson('/api/mobile/university')
            ->assertOk()
            ->assertJsonPath('universities.0.university_id', $uni->university_id);

        $this->withToken($token)
            ->postJson('/api/mobile/university', [
                'mode' => 'existing',
                'university_id' => $uni->university_id,
                'organization_address' => 'UiTM Arau, Perlis',
                'department' => 'IT DEPARTMENT',
                'export' => true,
            ])
            ->assertOk()
            ->assertJsonPath('student.university_id', $uni->university_id)
            ->assertJsonPath('student.department', 'IT DEPARTMENT');

        $pdfResponse = $this->withToken($token)
            ->get('/api/mobile/logbooks/pdf')
            ->assertOk();
        $this->assertStringContainsString('application/pdf', (string) $pdfResponse->headers->get('content-type'));
        $this->assertStringStartsWith('%PDF', (string) $pdfResponse->getContent());

        $this->withToken($token)
            ->getJson('/api/mobile/notifications')
            ->assertOk()
            ->assertJsonPath('unread_count', 1)
            ->assertJsonPath('items.0.id', $notif->notification_id)
            ->assertJsonPath('items.0.category', 'messages');

        $this->withToken($token)
            ->postJson("/api/mobile/notifications/{$notif->notification_id}/read")
            ->assertOk();

        $this->withToken($token)
            ->getJson('/api/mobile/notifications')
            ->assertOk()
            ->assertJsonPath('unread_count', 0);

        $this->withToken($token)
            ->deleteJson("/api/mobile/notifications/{$notif->notification_id}")
            ->assertOk();

        $this->withToken($token)
            ->getJson('/api/mobile/notifications')
            ->assertOk()
            ->assertJsonCount(0, 'items');

        $conversationId = $this->withToken($token)
            ->getJson('/api/mobile/messages/lecturer')
            ->assertOk()
            ->json('conversation_id');

        Event::fake([MessageSent::class]);
        $uploader = $this->mock(ChatUploader::class);
        $uploader->shouldReceive('upload')
            ->once()
            ->andReturn([
                'type' => 'file',
                'url' => 'https://example.test/chat/report.pdf',
                'public_id' => 'elogbook/chat/test',
                'resource_type' => 'raw',
                'name' => 'report.pdf',
                'mime' => 'application/pdf',
                'size' => 1024,
            ]);

        $file = UploadedFile::fake()->create('report.pdf', 10, 'application/pdf');
        $this->withToken($token)
            ->post('/api/mobile/messages/'.$conversationId.'/messages', [
                'message' => '',
                'attachment' => $file,
                'client_message_id' => (string) Str::uuid(),
            ], ['Accept' => 'application/json'])
            ->assertCreated()
            ->assertJsonPath('message.type', 'file')
            ->assertJsonPath('message.attachment.name', 'report.pdf');
    }

    public function test_mobile_lecturers_registration_and_case_insensitive_sign_in(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Aina Rahman',
            'email' => 'aina.reg@example.test',
            'password' => bcrypt('secret-pass'),
            'faculty' => 'Computing',
        ]);

        $this->getJson('/api/mobile/lecturers')
            ->assertOk()
            ->assertJsonCount(1, 'lecturers')
            ->assertJsonPath('lecturers.0.id', $lecturer->lecturer_id)
            ->assertJsonPath('lecturers.0.name', 'Dr. Aina Rahman');

        $this->postJson('/api/mobile/register', [
            'name' => 'Missing Workplace',
            'email' => 'missing-workplace@example.test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110599',
            'lecturer_id' => $lecturer->lecturer_id,
        ])->assertStatus(422)
            ->assertJsonValidationErrors(['company_name', 'organization_address', 'company_phone', 'company_email']);

        $registerRes = $this->postJson('/api/mobile/register', [
            'name' => 'Nurul Izzah Azman',
            'email' => 'Izzah@Example.Test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110501',
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
            'lecturer_id' => $lecturer->lecturer_id,
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC, 50088 Kuala Lumpur',
            'company_phone' => '03-8888 1234',
            'company_email' => 'internship@petronas.test',
            'company_supervisor_name' => 'Encik Farid Hakim',
            'company_supervisor_position' => 'Tech Lead',
            'company_supervisor_phone' => '019-234 5678',
            'company_supervisor_email' => 'farid@petronas.test',
            'internship_start' => '2026-10-05',
            'internship_weeks' => 16,
            'working_days' => [1, 2, 3, 4, 5, 6],
        ])->assertCreated()
            ->assertJsonStructure([
                'token',
                'student' => [
                    'id',
                    'name',
                    'email',
                    'matric_no',
                    'course',
                    'company_name',
                    'organization_address',
                    'company_phone',
                    'company_email',
                ],
            ])
            ->assertJsonPath('student.name', 'Nurul Izzah Azman')
            ->assertJsonPath('student.email', 'izzah@example.test')
            ->assertJsonPath('student.lecturer', 'Dr. Aina Rahman')
            ->assertJsonPath('student.company_name', 'Petronas Digital Sdn Bhd')
            ->assertJsonPath('student.company_email', 'internship@petronas.test')
            ->assertJsonPath('student.company_supervisor_name', 'Encik Farid Hakim')
            ->assertJsonPath('student.internship_start', '2026-10-05')
            ->assertJsonPath('student.internship_weeks', 16)
            ->assertJsonPath('student.working_days', [1, 2, 3, 4, 5, 6]);

        $this->assertDatabaseHas('students', [
            'email' => 'izzah@example.test',
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC, 50088 Kuala Lumpur',
            'company_phone' => '03-8888 1234',
            'company_email' => 'internship@petronas.test',
            'company_supervisor_name' => 'Encik Farid Hakim',
            'company_supervisor_position' => 'Tech Lead',
            'company_supervisor_phone' => '019-234 5678',
            'company_supervisor_email' => 'farid@petronas.test',
            'internship_weeks' => 16,
            'working_days' => '1,2,3,4,5,6',
        ]);
        $this->assertSame(
            '2026-10-05',
            Student::where('email', 'izzah@example.test')->first()?->internship_start?->toDateString()
        );

        $this->withToken($registerRes->json('token'))
            ->getJson('/api/mobile/me')
            ->assertOk()
            ->assertJsonPath('student.matric_no', '2025110501');

        // Case-insensitive login works with newly registered credentials.
        $this->postJson('/api/mobile/login', [
            'email' => 'IZZAH@example.test',
            'password' => 'Secret123',
        ])->assertOk()
            ->assertJsonPath('student.name', 'Nurul Izzah Azman');

        // Reject duplicate emails across both student and lecturer tables.
        $this->postJson('/api/mobile/register', [
            'name' => 'Duplicate Student',
            'email' => 'izzah@example.test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110502',
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC',
            'company_phone' => '03-8888 1234',
            'company_email' => 'hr@petronas.test',
        ])->assertStatus(422)
            ->assertJsonPath('errors.email.0', 'This email is already used by another account.');

        $this->postJson('/api/mobile/register', [
            'name' => 'Lecturer Email Clash',
            'email' => 'aina.reg@example.test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110503',
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC',
            'company_phone' => '03-8888 1234',
            'company_email' => 'hr@petronas.test',
        ])->assertStatus(422)
            ->assertJsonPath('errors.email.0', 'This email is already used by another account.');
    }

    public function test_web_student_registration_persists_internship_dates_and_working_days(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Siti Aminah',
            'email' => 'siti.webreg@example.test',
            'password' => bcrypt('secret'),
            'faculty' => 'Computing',
        ]);

        $this->get('/register')
            ->assertOk()
            ->assertSee('Internship dates')
            ->assertSee('Internship start date')
            ->assertSee('Total weeks')
            ->assertSee('Working days');

        $this->post('/register', [
            'role' => 'student',
            'name' => 'Aiman Web',
            'email' => 'web.dates@example.test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110999',
            'phone_no' => '011-1234567',
            'course' => 'Information Systems',
            'lecturer_id' => $lecturer->lecturer_id,
            'company_name' => 'TM Research',
            'organization_address' => 'Cyberjaya',
            'company_phone' => '03-8318 0000',
            'company_email' => 'hr@tmresearch.test',
            'internship_start' => '2026-10-12',
            'internship_weeks' => 18,
            'working_days' => [1, 3, 5],
        ])->assertRedirect('/student/dashboard');

        $this->assertDatabaseHas('students', [
            'email' => 'web.dates@example.test',
            'internship_weeks' => 18,
            'working_days' => '1,3,5',
        ]);
        $this->assertSame(
            '2026-10-12',
            Student::where('email', 'web.dates@example.test')->first()?->internship_start?->toDateString()
        );
    }

    public function test_mobile_profile_returns_student_company_memories_and_updates_avatar_and_cover(): void
    {
        $student = $this->createStudent();
        $university = University::create([
            'name' => 'Universiti Teknologi MARA',
            'is_verified' => true,
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Encik Farid Hakim',
            'email' => 'farid@petronas.test',
            'password' => bcrypt('secret'),
            'company_name' => 'Petronas Digital Sdn Bhd',
            'position' => 'Tech Lead',
            'phone' => '019-234 5678',
            'must_change_password' => false,
        ]);
        $student->forceFill([
            'university_id' => $university->university_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'department' => 'Platform Engineering',
            'organization_address' => 'Tower 1, KLCC, 50088 Kuala Lumpur',
            'company_name' => 'Petronas Digital Sdn Bhd',
            'company_phone' => '03-8888 1234',
            'company_email' => 'internship@petronas.test',
            'company_supervisor_name' => 'Encik Farid Hakim',
            'company_supervisor_position' => 'Tech Lead',
            'company_supervisor_phone' => '019-234 5678',
            'company_supervisor_email' => 'farid@petronas.test',
            'internship_weeks' => 14,
        ])->save();

        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Onboarding & Architecture',
            'activity_date' => '2026-12-10',
            'description' => 'Set up workspace',
            'status' => 'Pending',
        ]);
        $logbook->attachments()->create([
            'file_name' => 'office.jpg',
            'file_path' => 'uploads/office-sample.jpg',
            'upload_date' => '2026-12-10',
        ]);
        $logbook->attachments()->create([
            'file_name' => 'report.pdf',
            'file_path' => 'uploads/report-sample.pdf',
            'upload_date' => '2026-12-10',
        ]);

        $note = CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-12-11',
            'body' => 'Team sync photo',
        ]);
        $note->images()->create([
            'file_name' => 'sync.png',
            'file_path' => 'uploads/sync-sample.png',
        ]);

        $conversation = Conversation::create([
            'student_id' => $student->student_id,
            'lecturer_id' => $student->lecturer_id,
        ]);
        $conversation->messages()->create([
            'sender_type' => Student::class,
            'sender_id' => $student->student_id,
            'message' => 'Whiteboard draft',
            'type' => 'image',
            'attachment_url' => 'uploads/whiteboard.jpg',
            'attachment_name' => 'whiteboard.jpg',
        ]);

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->getJson('/api/mobile/profile')
            ->assertOk()
            ->assertJsonPath('student.matric_no', 'MOBILE-API-001')
            ->assertJsonPath('student.university', 'Universiti Teknologi MARA')
            ->assertJsonPath('student.company.name', 'Petronas Digital Sdn Bhd')
            ->assertJsonPath('student.company.phone', '03-8888 1234')
            ->assertJsonPath('student.industry_supervisor.name', 'Encik Farid Hakim')
            ->assertJsonPath('stats.entries', 1)
            ->assertJsonPath('stats.photos', 3)
            ->assertJsonPath('stats.weeks', 14)
            ->assertJsonCount(3, 'memories');

        $avatar = UploadedFile::fake()->image('avatar.jpg', 100, 100);
        $cover = UploadedFile::fake()->image('cover.png', 400, 200);

        $mediaRes = $this->withToken($token)
            ->withHeaders(['Accept' => 'application/json'])
            ->post('/api/mobile/profile/media', [
                'avatar' => $avatar,
                'cover' => $cover,
            ])
            ->assertOk()
            ->assertJsonStructure(['profile_photo_url', 'cover_photo_url', 'student']);

        $this->assertNotEmpty($mediaRes->json('profile_photo_url'));
        $this->assertNotEmpty($mediaRes->json('cover_photo_url'));
        $fresh = $student->fresh();
        $this->assertNotNull($fresh->profile_photo_path);
        $this->assertNotNull($fresh->banner_image_path);

        // Mobile calendar note upload handles fake mobile filenames/image bytes cleanly.
        $noteUpload = UploadedFile::fake()->image('note-photo.jpg', 120, 120);
        $this->withToken($token)
            ->withHeaders(['Accept' => 'application/json'])
            ->post('/api/mobile/calendar/notes', [
                'note_date' => '2026-12-16',
                'body' => 'Mobile note with image',
                'images' => [$noteUpload],
            ])
            ->assertOk()
            ->assertJsonCount(1, 'note.images');
    }

    public function test_student_profile_photo_shows_on_mobile_dashboard_and_non_admin_web_portals_only(): void
    {
        $student = $this->createStudent();
        $lecturer = $student->lecturer;
        $supervisor = Supervisor::create([
            'name' => 'Encik Farid Hakim',
            'email' => 'farid.photo@petronas.test',
            'password' => bcrypt('secret'),
            'company_name' => 'Petronas Digital Sdn Bhd',
            'position' => 'Tech Lead',
            'phone' => '019-234 5678',
            'must_change_password' => false,
        ]);
        $admin = Admin::create([
            'name' => 'Demo Admin',
            'email' => 'admin.photo@uitm.test',
            'password' => bcrypt('secret'),
        ]);

        $photoPath = 'uploads/test-student-avatar.jpg';
        $photoUrl = '/'.$photoPath;
        $student->forceFill([
            'supervisor_id' => $supervisor->supervisor_id,
            'profile_photo_path' => $photoPath,
        ])->save();

        Conversation::create([
            'student_id' => $student->student_id,
            'lecturer_id' => $lecturer->lecturer_id,
        ]);

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;
        $this->withToken($token)
            ->getJson('/api/mobile/dashboard')
            ->assertOk()
            ->assertJsonPath('student.profile_photo_url', $photoUrl);

        $this->actingAs($student, 'student')
            ->get('/student/dashboard')
            ->assertOk()
            ->assertSee($photoUrl, false);

        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/dashboard')
            ->assertOk()
            ->assertSee($photoUrl, false);

        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/messages')
            ->assertOk()
            ->assertSee($photoUrl, false);

        $this->actingAs($supervisor, 'supervisor')
            ->get('/supervisor/dashboard')
            ->assertOk()
            ->assertSee($photoUrl, false);

        $this->actingAs($supervisor, 'supervisor')
            ->get('/supervisor/tasks')
            ->assertOk()
            ->assertSee($photoUrl, false);

        $this->actingAs($admin, 'admin')
            ->get('/admin/dashboard')
            ->assertOk()
            ->assertDontSee($photoUrl, false);
    }

    private function createStudent(): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Mobile API Lecturer',
            'email' => 'mobile.lecturer@example.test',
            'password' => bcrypt('test-password'),
            'faculty' => 'Test Faculty',
        ]);

        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'MOBILE-API-001',
            'name' => 'Mobile API Student',
            'email' => 'mobile.student@example.test',
            'password' => bcrypt('correct-password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
    }
}
