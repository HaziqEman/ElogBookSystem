<?php

namespace Tests\Feature;

use App\Services\WeekSummaryService;
use Carbon\Carbon;
use Illuminate\Http\Client\Request as ClientRequest;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class WeekSummaryServiceTest extends TestCase
{
    public function test_structured_review_uses_validated_flags_for_verdict_quotes_and_topics(): void
    {
        config([
            'services.gemini.key' => 'test-key',
            'services.gemini.model' => 'gemini-test',
        ]);

        $entries = collect([
            $this->entry(1, '2026-11-02', 'Test'),
            $this->entry(2, '2026-11-03', 'Created a database using company information.'),
            $this->entry(3, '2026-11-04', 'Developed a website page.'),
            $this->entry(4, '2026-11-05', 'Worked on the design of a small electronic device.'),
            $this->entry(5, '2026-11-06', 'Help design the website and Internet.'),
            $this->entry(6, '2026-11-07', 'So today i wrote'),
            $this->entry(7, '2026-11-08', 'Today i wrote'),
        ]);

        $aiResponse = [
            'verdict' => 'needs_detail',
            'flagged_entries' => [
                ['entry_index' => 5, 'quote' => 'Help design the website and Internet', 'reason' => 'The entry does not say what was designed.'],
                ['entry_index' => 6, 'quote' => 'So today i wrote', 'reason' => 'The entry does not say what was written.'],
                ['entry_index' => 7, 'quote' => 'Today i wrote', 'reason' => 'Repeats Saturday without describing the work.'],
            ],
            'topics' => [
                ['name' => 'Testing', 'entry_indexes' => [1], 'unclear' => false],
                ['name' => 'Database creation', 'entry_indexes' => [2], 'unclear' => false],
            ],
            'days' => [
                ['entry_index' => 1, 'summary' => 'Performed testing.'],
                ['entry_index' => 2, 'summary' => 'Created a database using company information.'],
            ],
        ];

        Http::fake([
            '*' => Http::response([
                'candidates' => [[
                    'content' => ['parts' => [['text' => json_encode($aiResponse, JSON_THROW_ON_ERROR)]]],
                ]],
            ], 200),
        ]);

        $summary = app(WeekSummaryService::class)->summarise($entries);

        $this->assertSame(4, $summary['verdict']['flagged_count']);
        $this->assertSame(7, $summary['verdict']['total_count']);
        $this->assertCount(4, $summary['flagged_entries']);
        $this->assertSame('Test', $summary['flagged_entries'][0]['quote']);
        $this->assertSame('Test', $summary['days'][0]['summary']);
        $this->assertStringContainsString('4 of 7 entries need more detail', $summary['overview']);
        $this->assertSame(1, $summary['topics'][0]['day_count']);
        $this->assertTrue($summary['topics'][0]['unclear']);

        Http::assertSent(function (ClientRequest $request): bool {
            $prompt = $request['contents'][0]['parts'][0]['text'];

            return str_contains($prompt, 'ENTRY 1 | DATE 2026-11-02')
                && str_contains($prompt, 'Do not cap the number of flagged entries.')
                && ! str_contains($prompt, 'Student name');
        });
    }

    public function test_fallback_does_not_present_unavailable_ai_review_as_a_clean_result(): void
    {
        config(['services.gemini.key' => '']);

        $summary = app(WeekSummaryService::class)->summarise(collect([
            $this->entry(1, '2026-11-02', 'Test'),
        ]));

        $this->assertTrue($summary['fallback']);
        $this->assertSame('unavailable', $summary['verdict']['label']);
        $this->assertNull($summary['verdict']['flagged_count']);
        $this->assertSame('Test', $summary['days'][0]['summary']);
    }

    private function entry(int $id, string $date, string $description): object
    {
        return (object) [
            'logbook_id' => $id,
            'description' => $description,
            'activity_date' => $date,
            'updated_at' => Carbon::parse($date.' 12:00:00'),
        ];
    }
}
