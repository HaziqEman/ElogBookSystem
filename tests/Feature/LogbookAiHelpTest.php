<?php

namespace Tests\Feature;

use App\Models\Lecturer;
use App\Models\Student;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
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
            $this->assertStringContainsString('Requested output format: paragraph', $prompt);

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

    public function test_ai_help_uses_current_draft_settings(): void
    {
        Http::fake(function ($request) {
            if (strpos((string) $request->url(), 'gemini-2.5-flash') === false) {
                return Http::response(['error' => 'Wrong model'], 400);
            }

            $body = $request->data();
            $prompt = $body['contents'][0]['parts'][0]['text'];
            $instructions = $body['systemInstruction']['parts'][0]['text'];

            $this->assertStringContainsString("Student's notes:", $prompt);
            $this->assertStringContainsString('Requested output format: numbered', $prompt);
            $this->assertStringContainsString('Return exactly one numbered line per task', $instructions);
            $this->assertStringContainsString('Never invent a tool, method, result', $instructions);
            $this->assertSame(450, $body['generationConfig']['maxOutputTokens']);
            $this->assertSame(0.5, $body['generationConfig']['temperature']);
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
}
