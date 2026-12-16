<?php

namespace Tests\Feature;

use App\Models\Lecturer;
use App\Models\Student;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Http\UploadedFile;
use Tests\TestCase;

class LogbookAiHelpTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $lecturer = Lecturer::create([
            'name' => 'Test Lecturer',
            'email' => 'lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'STU001',
            'name' => 'Test Student',
            'email' => 'student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
        ]);

        $this->actingAs($student, 'student');
        config([
            'services.gemini.key' => 'test-key',
            'services.gemini.api_key' => 'test-key',
            'services.gemini.model' => 'gemini-2.5-flash',
        ]);
    }

    public function test_ai_help_returns_generated_text(): void
    {
        Http::fake(function ($request) {
            $prompt = $request->data()['contents'][0]['parts'][0]['text'];
            $this->assertStringContainsString('- Format of the notes: free', $prompt);

            return Http::response([
                'candidates' => [
                    [
                        'content' => [
                            'parts' => [
                                ['text' => "A polished logbook entry draft describing the student's completed work."],
                            ],
                        ],
                    ],
                ],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'week_no' => 3,
            'activity_date' => '2026-06-10',
            'description' => 'I worked on the student dashboard UI.',
            'format' => 'paragraph',
        ]);

        $response->assertOk();
        $response->assertJson([
            'text' => "A polished logbook entry draft describing the student's completed work.",
        ]);
    }

    public function test_ai_help_auto_detects_numbered_tasks_when_format_is_not_sent(): void
    {
        Http::fake(function ($request) {
            $prompt = $request->data()['contents'][0]['parts'][0]['text'];
            $instructions = $request->data()['systemInstruction']['parts'][0]['text'];

            $this->assertStringContainsString('- Format of the notes: numbered', $prompt);
            $this->assertStringContainsString('write one numbered item per task', $instructions);

            return Http::response([
                'candidates' => [
                    [
                        'content' => [
                            'parts' => [
                                ['text' => "1. I sorted the hydrant data in ArcGIS.\n2. I configured the FPV flight controller."],
                            ],
                        ],
                    ],
                ],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1. Sort water-hydrant point data in ArcGIS.\n2. Configure the FPV flight controller.",
        ]);

        $response->assertOk();
    }

    public function test_ai_help_auto_detects_numbered_tasks_without_spaces_after_markers(): void
    {
        Http::fake(function ($request) {
            $prompt = $request->data()['contents'][0]['parts'][0]['text'];
            $this->assertStringContainsString('- Format of the notes: numbered', $prompt);

            return Http::response([
                'candidates' => [
                    [
                        'content' => [
                            'parts' => [['text' => "1. And then.\n2. So today we make.\n3. JSPSP."]],
                        ],
                    ],
                ],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1.and then\n2.so today we make\n3.jspsp",
        ]);

        $response->assertOk();
    }

    public function test_ai_help_sends_multiple_files_in_one_request_with_task_labels(): void
    {
        $step = 0;
        Http::fake(function ($request) use (&$step) {
            $step++;
            $parts = $request->data()['contents'][0]['parts'];
            $textParts = array_values(array_filter($parts, static fn (array $part): bool => isset($part['text'])));

            if ($step === 1) {
                $joined = implode("\n", array_column($textParts, 'text'));
                $this->assertStringContainsString('Describe what this screenshot or photo shows in 2-3 factual sentences. Do not guess.', $joined);
                $this->assertStringContainsString('Attachment 1 (task-one.png) belongs to Task 1:', $joined);
                $this->assertStringContainsString('Attachment 2 (manual.pdf) is a general attachment', $joined);
                $this->assertSame(2, count(array_filter($parts, static fn (array $part): bool => isset($part['inline_data']))));

                return Http::response([
                    'candidates' => [[
                        'content' => [
                            'parts' => [['text' => 'Attachment 1 shows the task screen. Attachment 2 is a 2-page PDF manual.']],
                        ],
                    ]],
                ], 200);
            }

            $prompt = $textParts[0]['text'];
            $this->assertStringContainsString('- Format of the notes: numbered', $prompt);
            $this->assertStringContainsString(
                '- Attachment content (summary of what the files show): Attachment 1 shows the task screen. Attachment 2 is a 2-page PDF manual.',
                $prompt
            );

            return Http::response([
                'candidates' => [
                    [
                        'content' => [
                            'parts' => [['text' => "1. Prepared the task screenshot.\n2. Reviewed the manual."]],
                        ],
                    ],
                ],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1. Prepare the task screenshot.\n2. Review the manual.",
            'format' => 'numbered',
            'use_file' => '1',
            'attachments' => [
                UploadedFile::fake()->image('task-one.png'),
                UploadedFile::fake()->create('manual.pdf', 100, 'application/pdf'),
            ],
            'attachment_tasks' => ['1', ''],
        ]);

        $response->assertOk();
    }

    public function test_ai_help_profile_context_and_role_saving(): void
    {
        $student = auth('student')->user();
        $student->forceFill([
            'department' => 'IT Department',
            'course' => 'Software Engineering',
        ])->save();

        Http::fake(function ($request) {
            $prompt = $request->data()['contents'][0]['parts'][0]['text'];
            $this->assertStringContainsString('- Name: Test Student', $prompt);
            $this->assertStringContainsString('- Role: Junior Developer', $prompt);
            $this->assertStringContainsString('- Department: IT Department', $prompt);
            $this->assertStringContainsString('- Team / project background: Final-year project · Software Engineering', $prompt);

            return Http::response([
                'candidates' => [['content' => ['parts' => [['text' => 'Configured the test environment professionally.']]]]],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => 'Configured the test environment.',
            'role' => 'Junior Developer',
            'background' => 'Final-year project',
        ]);

        $response->assertOk();
        $this->assertSame('Junior Developer', $student->fresh()->internship_role);
    }

    public function test_ai_help_uses_current_draft_settings(): void
    {
        Http::fake(function ($request) {
            if (strpos((string) $request->url(), 'gemini-2.5-flash') === false) {
                return Http::response(['error' => 'Wrong model'], 400);
            }

            $body = $request->data();
            $prompt = $body['contents'][0]['parts'][0]['text'];
            $instructions = $body['systemInstruction']['parts'][0]['text'];

            $this->assertStringContainsString("- Student's notes:", $prompt);
            $this->assertStringContainsString('- Format of the notes: numbered', $prompt);
            $this->assertStringContainsString('- Style for this entry:', $prompt);
            $this->assertStringContainsString('write one numbered item per task', $instructions);
            $this->assertStringContainsString('Use ONLY facts found in the inputs. Never invent tools, clients, numbers, results or colleagues.', $instructions);
            $this->assertStringContainsString('Never start with "Today" or "I worked on".', $instructions);
            $this->assertStringContainsString('Elaborate on the attachment:', $instructions);
            $this->assertStringContainsString('3-4 sentences (40-70 words)', $instructions);
            $this->assertSame(1400, $body['generationConfig']['maxOutputTokens']);
            $this->assertSame(0.7, $body['generationConfig']['temperature']);
            $this->assertSame(0, $body['generationConfig']['thinkingConfig']['thinkingBudget']);

            return Http::response([
                'candidates' => [
                    [
                        'content' => [
                            'parts' => [
                                ['text' => "1. I sorted the hydrant data in ArcGIS.\n2. I configured the FPV flight controller."],
                            ],
                        ],
                    ],
                ],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1. Sort water-hydrant point data in ArcGIS.\n2. Configure the FPV flight controller.",
            'format' => 'numbered',
        ]);

        $response->assertOk();
        $this->assertStringContainsString("\n2.", $response->json('text'));
    }

    public function test_ai_help_uses_fallback_model_after_primary_model_failure(): void
    {
        config(['aihelp.fallback_model' => 'gemini-fallback']);

        Http::fake(function ($request) {
            if (str_contains((string) $request->url(), 'gemini-2.5-flash')) {
                return Http::response(['error' => 'Unavailable'], 503);
            }

            return Http::response([
                'candidates' => [['content' => ['parts' => [['text' => 'Reviewed the system configuration and documented the verified result.']]]]],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => 'Reviewed the system configuration.',
        ]);

        $response->assertOk();
        $this->assertSame('gemini-fallback', $response->json('source'));
    }

    public function test_ai_help_prompt_builds_directly_from_attachments_without_asking_questions_and_strips_today_openers(): void
    {
        $student = auth('student')->user();
        $student->forceFill([
            'company_name' => 'Petronas Digital Sdn Bhd',
            'company_supervisor_name' => 'Encik Farid Hakim',
        ])->save();

        $step = 0;
        Http::fake(function ($request) use (&$step) {
            $step++;
            $body = $request->data();
            $prompt = $body['contents'][0]['parts'][0]['text'];

            if ($step === 1) {
                $this->assertStringContainsString('Describe what this screenshot or photo shows in 2-3 factual sentences. Do not guess.', $prompt);

                return Http::response([
                    'candidates' => [[
                        'content' => [
                            'parts' => [['text' => 'Screenshot of the portal architecture diagram and login validation flow.']],
                        ],
                    ]],
                ], 200);
            }

            $instructions = $body['systemInstruction']['parts'][0]['text'];

            $this->assertStringContainsString('with no commentary, preamble, or clarifying questions', $instructions);
            $this->assertStringContainsString('Never start with "Today" or "I worked on".', $instructions);
            $this->assertStringContainsString('- Company: Petronas Digital Sdn Bhd', $prompt);
            $this->assertStringContainsString(
                '- Attachment content (summary of what the files show): Screenshot of the portal architecture diagram and login validation flow.',
                $prompt
            );

            return Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => "1. Today, reviewed the portal architecture diagram.\n2. Today tested login validation.",
                        ]],
                    ],
                ]],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => '',
            'format' => 'numbered',
            'use_file' => '1',
            'attachments' => [
                UploadedFile::fake()->image('architecture.png'),
            ],
        ]);

        $response->assertOk();
        $text = (string) $response->json('text');
        $this->assertSame("1. Reviewed the portal architecture diagram.\n2. Tested login validation.", $text);
        $this->assertStringNotContainsString('?', $text);
    }

    public function test_ai_help_skips_unsupported_and_over_budget_files(): void
    {
        config(['aihelp.fallback_model' => null]);

        Http::fake([
            '*' => Http::response([
                'candidates' => [['content' => ['parts' => [['text' => 'Reviewed the attached evidence and documented the result.']]]]],
            ], 200),
        ]);

        $service = app(\App\Services\GeminiDraftService::class);
        $unsupported = UploadedFile::fake()->create('notes.txt', 10, 'text/plain');
        $largeOne = UploadedFile::fake()->create('large.png', 4000, 'image/png');
        $largeTwo = UploadedFile::fake()->create('large-two.png', 4000, 'image/png');
        $largeThree = UploadedFile::fake()->create('large-three.png', 4000, 'image/png');
        $largeFour = UploadedFile::fake()->create('large-four.png', 4000, 'image/png');

        $result = $service->draft([
            'notes' => 'Reviewed the attached evidence.',
            'format' => 'paragraph',
        ], [
            ['file' => $unsupported, 'task' => null],
            ['file' => $largeOne, 'task' => 1],
            ['file' => $largeTwo, 'task' => 2],
            ['file' => $largeThree, 'task' => 3],
            ['file' => $largeFour, 'task' => null],
        ]);

        $this->assertContains('notes.txt', array_column($result['skipped_files'], 'name'));
        $this->assertNotEmpty($result['skipped_files']);
    }

    public function test_ai_help_falls_back_when_gemini_returns_quota_error(): void
    {
        Http::fake([
            'https://generativelanguage.googleapis.com/v1beta/models/*:generateContent*' => Http::response([
                'error' => [
                    'code' => 429,
                    'message' => 'You exceeded your current quota.',
                ],
            ], 429),
        ]);

        $response = $this->post('/student/logbook/ai-help', [
            'week_no' => 5,
            'activity_date' => '2026-06-15',
            'description' => 'I tested the fallback flow.',
        ]);

        $response->assertOk();
        $response->assertJson([
            'fallback' => true,
        ]);
        $this->assertStringContainsString('AI quota is used up for now, so your notes were kept in the selected format.', $response->json('message'));
        $this->assertSame('I tested the fallback flow.', $response->json('text'));
    }

    public function test_ai_help_falls_back_when_gemini_cannot_be_reached(): void
    {
        config(['aihelp.fallback_model' => null]);

        Http::fake(function () {
            throw new \Illuminate\Http\Client\ConnectionException('Connection unavailable.');
        });

        $response = $this->post('/student/logbook/ai-help', [
            'description' => 'I tested the offline fallback.',
        ]);

        $response->assertOk()
            ->assertJson([
                'fallback' => true,
                'text' => 'I tested the offline fallback.',
            ]);
        $this->assertStringContainsString(
            'AI is not available right now',
            $response->json('message')
        );
    }

    public function test_local_fallback_preserves_numbered_tasks(): void
    {
        config(['services.gemini.api_key' => '']);

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1. sort water hydrant point data in ArcGIS\n2. configure FPV flight controller",
            'format' => 'numbered',
        ]);

        $response->assertOk()
            ->assertJson([
                'fallback' => true,
                'text' => "1. Sort water hydrant point data in ArcGIS.\n2. Configure FPV flight controller.",
            ]);
    }

    public function test_local_fallback_combines_tasks_when_paragraph_is_selected(): void
    {
        config(['services.gemini.api_key' => '']);

        $response = $this->post('/student/logbook/ai-help', [
            'description' => "1. sort water hydrant point data in ArcGIS\n2. configure FPV flight controller",
            'format' => 'paragraph',
        ]);

        $response->assertOk()
            ->assertJson([
                'fallback' => true,
                'text' => 'Sort water hydrant point data in ArcGIS. Configure FPV flight controller.',
            ]);
    }

    public function test_ai_help_preserves_multi_paragraph_free_format_and_recent_entries(): void
    {
        $student = auth('student')->user();
        \App\Models\Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 9,
            'activity_date' => '2026-12-13',
            'description' => 'Reviewed database schema for student module.',
        ]);

        Http::fake(function ($request) {
            $prompt = $request->data()['contents'][0]['parts'][0]['text'];
            $this->assertStringContainsString('- Format of the notes: free', $prompt);
            $this->assertStringContainsString('Reviewed database schema for student module.', $prompt);

            return Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => "Investigated a redirect loop that sent users back to the sign-in screen.\n\nTested the corrected flow on a mobile browser and confirmed the dashboard loaded cleanly.",
                        ]],
                    ],
                ]],
            ], 200);
        });

        $response = $this->post('/student/logbook/ai-help', [
            'week_no' => 10,
            'activity_date' => '2026-12-14',
            'description' => 'fixed login redirect bug, tested on phone',
        ]);

        $response->assertOk();
        $this->assertSame(
            "Investigated a redirect loop that sent users back to the sign-in screen.\n\nTested the corrected flow on a mobile browser and confirmed the dashboard loaded cleanly.",
            $response->json('text')
        );
    }
}
