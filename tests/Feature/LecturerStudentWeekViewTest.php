<?php

namespace Tests\Feature;

use App\Events\ClarificationEntryUpdated;
use App\Events\MessageSent;
use App\Livewire\Lecturer\WeekSummary as LivewireLecturerWeekSummary;
use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Message;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\WeekSubmission;
use App\Services\WeekSummaryService;
use Carbon\Carbon;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Schema;
use Livewire\Livewire;
use Tests\TestCase;

class LecturerStudentWeekViewTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        Schema::table('students', function (Blueprint $table): void {
            $table->date('internship_start')->nullable();
            $table->unsignedInteger('internship_weeks')->nullable();
            $table->string('working_days')->nullable();
            $table->json('working_schedule')->nullable();
        });

        $this->travelTo(Carbon::parse('2026-11-17 12:00:00', 'Asia/Kuala_Lumpur'));
    }

    public function test_lecturer_week_view_can_generate_summary_and_send_structured_clarification(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Week Lecturer',
            'email' => 'lecturer.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => 'LECTURER-WEEK-001',
            'name' => 'Week View Student',
            'email' => 'student.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
            'internship_start' => '2026-11-16',
            'internship_weeks' => 3,
            'working_days' => '1,2,3,4,5',
        ]);
        $entry = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Week 1',
            'description' => 'Completed the planned implementation and testing.',
            'activity_date' => '2026-11-16',
            'status' => 'Pending',
        ]);
        $thinEntry = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Week 1',
            'description' => 'Test',
            'activity_date' => '2026-11-17',
            'status' => 'Pending',
        ]);
        Attachment::create([
            'logbook_id' => $entry->logbook_id,
            'file_name' => 'weekly-report.pdf',
            'file_path' => 'uploads/weekly-report.pdf',
            'upload_date' => '2026-11-16',
        ]);
        Attachment::create([
            'logbook_id' => $entry->logbook_id,
            'file_name' => 'implementation-photo.jpg',
            'file_path' => 'uploads/implementation-photo.jpg',
            'upload_date' => '2026-11-16',
        ]);
        $summary = [
            'verdict' => ['label' => 'needs_detail', 'flagged_count' => 1, 'total_count' => 2],
            'flagged_entries' => [[
                'entry_id' => $thinEntry->logbook_id,
                'entry_index' => 2,
                'date' => '2026-11-17',
                'quote' => 'Test',
                'reason' => 'One word only; the activity and outcome are not specified.',
            ]],
            'topics' => [['name' => 'Testing', 'day_count' => 1, 'unclear' => true]],
            'overview' => '1 of 2 entries need more detail across 2 days.',
            'days' => [
                [
                    'entry_id' => $entry->logbook_id,
                    'entry_index' => 1,
                    'date' => '2026-11-16',
                    'summary' => 'Completed the planned implementation and testing.',
                    'flagged' => false,
                    'reason' => null,
                ],
                [
                    'entry_id' => $thinEntry->logbook_id,
                    'entry_index' => 2,
                    'date' => '2026-11-17',
                    'summary' => 'Test',
                    'flagged' => true,
                    'reason' => 'One word only; the activity and outcome are not specified.',
                ],
            ],
            'skills' => ['Testing'],
            'flags' => ['“Test” — One word only; the activity and outcome are not specified.'],
            'fallback' => false,
        ];
        $submission = WeekSubmission::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'sent_at' => '2026-11-17 09:00:00',
            'ai_summary' => $summary,
            'ai_hash' => app(WeekSummaryService::class)->hash(collect([$entry, $thinEntry])),
            'ai_generated_at' => '2026-11-17 10:00:00',
        ]);
        Attendance::create([
            'student_id' => $student->student_id,
            'attendance_date' => '2026-11-17',
            'check_in' => '2026-11-17 01:00:00',
            'status' => Attendance::STATUS_PRESENT,
        ]);

        $submission->update(['ai_summary' => null]);
        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/students/'.$student->student_id.'?week=1')
            ->assertOk()
            ->assertSee('AI Weekly Summary')
            ->assertSee('Generate summary with AI')
            ->assertSeeInOrder(['Review status', 'AI Weekly Summary']);
        $submission->update(['ai_summary' => $summary]);

        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/students/'.$student->student_id.'?week=1')
            ->assertOk()
            ->assertSee('AI Weekly Summary')
            ->assertSeeInOrder(['Review status', 'AI Weekly Summary'])
            ->assertSee('data-hard-load', false)
            ->assertSee('wire:navigate.hover', false)
            ->assertSee('data-live-nav', false)
            ->assertSee('x-on:week-navigation-start.window', false)
            ->assertSee('week-navigation-complete', false)
            ->assertSee('Loading Week', false)
            ->assertSee('livewire:navigating', false)
            ->assertSee('pointer-events-none fixed inset-0', false)
            ->assertSee('href="/lecturer/students/'.$student->student_id.'?week=1"', false)
            ->assertSee('min-[900px]:grid-cols-[minmax(0,1.35fr)_minmax(360px,1fr)]', false)
            ->assertSee('min-[900px]:grid-cols-4', false)
            ->assertSee('role="group" aria-label="Review status"', false)
            ->assertSee('x-on:click="expanded = ! expanded"', false)
            ->assertSee('aria-controls="lecturer-week-summary-body"', false)
            ->assertSee('wire:click="generateSummary(true)"', false)
            ->assertSee('min-[900px]:sticky min-[900px]:top-[110px]', false)
            ->assertDontSee('min-[900px]:overflow-y-auto', false)
            ->assertSee('Needs attention')
            ->assertSee('1 missing attendance day (last 5 working days)')
            ->assertSee('Attendance gap: 1 missing attendance day', false)
            ->assertSee('Attendance gap (missing attendance)')
            ->assertSee('bg-[#F43F5E]', false)
            ->assertSee('/lecturer/students/'.$student->student_id.'?week=1#day-2026-11-16', false)
            ->assertSee('id="day-2026-11-16"', false)
            ->assertSee('id="lecturer-entry-modal"', false)
            ->assertSee('data-entry-modal-open="'.$thinEntry->logbook_id.'"', false)
            ->assertSee('aria-haspopup="dialog"', false)
            ->assertSee('Open full details')
            ->assertSee('No attendance recorded')
            ->assertSee('Attendance recorded')
            ->assertSee('Clock in 09:00')
            ->assertSee('1 of 2 entries need more detail')
            ->assertSee('“Test”')
            ->assertSee('Tue 17 Nov')
            ->assertSee('Testing · 1 day')
            ->assertSee('· unclear')
            ->assertSee('Request clarification')
            ->assertSee('Show these entries')
            ->assertSee('href="#entry-'.$thinEntry->logbook_id.'"', false)
            ->assertSee('x-on:click.prevent=', false)
            ->assertSee('href="#entry-'.$thinEntry->logbook_id.'"', false)
            ->assertSee('Show day-by-day summary')
            ->assertSee('Files are not read')
            ->assertSee('Completed the planned implementation and testing.')
            ->assertSee('weekly-report.pdf')
            ->assertSee('implementation-photo.jpg')
            ->assertSee('data-attachment-carousel', false)
            ->assertSee('Regenerate summary')
            ->assertSee('data-summary-run', false)
            ->assertDontSee('name="decision[', false)
            ->assertDontSee('/supervisor/', false);

        Livewire::test(LivewireLecturerWeekSummary::class, [
            'studentId' => $student->student_id,
            'week' => 1,
            'summary' => $summary,
            'generatedAt' => $submission->ai_generated_at->toIso8601String(),
            'canGenerateSummary' => true,
        ])
            ->call('generateSummary', false)
            ->assertSet('summary', $summary)
            ->assertDispatched('lecturer-week-summary-generated');

        $unrelatedLecturer = Lecturer::create([
            'name' => 'Unrelated Lecturer',
            'email' => 'unrelated.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Other Faculty',
        ]);
        $this->actingAs($unrelatedLecturer, 'lecturer');
        Livewire::test(LivewireLecturerWeekSummary::class, [
            'studentId' => $student->student_id,
            'week' => 1,
        ])->assertNotFound();

        $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/students/'.$student->student_id.'?week=1&clarify=1')
            ->assertOk()
            ->assertSee('id="clarification-panel"', false)
            ->assertSee('name="entry_ids[]"', false)
            ->assertSee('Also ask about attendance')
            ->assertSee('name="reply_by"', false);

        config([
            'services.gemini.key' => 'test-key',
            'services.gemini.model' => 'gemini-test',
        ]);
        Http::fake([
            '*' => Http::response([
                'candidates' => [[
                    'content' => ['parts' => [[
                        'text' => json_encode([
                            'verdict' => 'needs_detail',
                            'flagged_entries' => [],
                            'topics' => [],
                            'days' => [
                                ['entry_index' => 1, 'summary' => 'Completed the planned implementation and testing.'],
                                ['entry_index' => 2, 'summary' => 'Test'],
                            ],
                        ], JSON_THROW_ON_ERROR),
                    ]]],
                ]],
            ], 200),
        ]);
        $this->actingAs($lecturer, 'lecturer')
            ->postJson('/lecturer/students/'.$student->student_id.'/weeks/1/summary', ['force' => 1])
            ->assertOk()
            ->assertJsonStructure(['html']);

        $draftResponse = $this->actingAs($lecturer, 'lecturer')
            ->post('/lecturer/students/'.$student->student_id.'/weeks/1/clarification-draft', [
                'entry_ids' => [$thinEntry->logbook_id],
                'attendance' => '1',
                'reply_by' => '2026-11-22',
            ]);
        $draftResponse->assertRedirect();
        $conversationPath = parse_url($draftResponse->headers->get('Location'), PHP_URL_PATH);
        $this->assertMatchesRegularExpression('#/lecturer/messages/\d+$#', $conversationPath);
        $conversationId = (int) basename($conversationPath);

        $this->get($conversationPath)
            ->assertOk()
            ->assertSee('Clarification request · Week 1')
            ->assertSee('entry')
            ->assertSee('Add an optional personal note...')
            ->assertSee('editClarification=1', false);
        $this->get('/lecturer/students/'.$student->student_id.'?week=1&clarify=1&editClarification=1')
            ->assertOk()
            ->assertSee('id="clarification-panel"', false)
            ->assertSee('value="'.$thinEntry->logbook_id.'"', false)
            ->assertSee('checked', false);

        Event::fake([MessageSent::class]);
        $sent = $this->actingAs($lecturer, 'lecturer')
            ->postJson('/lecturer/messages/'.$conversationId.'/clarification', [
                'message' => 'Please explain what you tested.',
            ])
            ->assertCreated()
            ->assertJsonPath('message.type', 'clarification')
            ->assertJsonPath('message.clarification.week', 1)
            ->assertJsonPath('message.clarification.attendance', true)
            ->assertJsonPath('message.clarification.entries.0.entry_id', $thinEntry->logbook_id)
            ->assertJsonPath('message.clarification.entries.0.status', 'open');

        $messageId = (int) $sent->json('message.message_id');
        $this->assertDatabaseHas('messages', [
            'message_id' => $messageId,
            'type' => 'clarification',
            'message' => 'Please explain what you tested.',
        ]);

        $studentMessages = $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversationId.'/messages?after=0')
            ->assertOk()
            ->assertJsonPath('messages.0.type', 'clarification')
            ->assertJsonPath('messages.0.clarification.entries.0.status', 'open');
        $this->assertArrayNotHasKey(
            'description_hash',
            $studentMessages->json('messages.0.clarification.entries.0')
        );
        $this->postJson('/chat/student/conversations/'.$conversationId.'/read', [])
            ->assertOk();
        $this->assertNotNull(Message::findOrFail($messageId)->read_at);

        Event::fake([ClarificationEntryUpdated::class]);
        $this->actingAs($student, 'student')
            ->post('/student/logbook/update/'.$thinEntry->logbook_id, [
                'week_no' => 1,
                'description' => 'Tested a responsive web page and documented the results.',
                'activity_date' => '2026-11-17',
            ])
            ->assertSessionHas('success');
        Event::assertDispatched(ClarificationEntryUpdated::class, function ($event) use ($messageId): bool {
            return ($event->broadcastWith()['statuses'][$messageId] ?? null) === 'updated';
        });

        $lecturerMessages = $this->actingAs($lecturer, 'lecturer')
            ->getJson('/chat/lecturer/conversations/'.$conversationId.'/messages?after=0')
            ->assertOk()
            ->assertJsonPath('messages.0.clarification.entries.0.status', 'updated');
        $this->assertNotEmpty($lecturerMessages->json('messages.0.read_at'));
    }
}
