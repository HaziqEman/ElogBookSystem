<?php

namespace Tests\Feature;

use App\Events\MessageSent;
use App\Models\Feedback;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Event;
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
