<?php

namespace Tests\Feature;

use App\Models\Lecturer;
use App\Models\Student;
use App\Models\WeekSubmission;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class LecturerBriefTest extends TestCase
{
    use RefreshDatabase;

    public function test_brief_shows_the_latest_assigned_student_summary_and_clarification_action(): void
    {
        $lecturer = $this->createLecturer('brief-lecturer@example.test', 'Brief Lecturer');
        $otherLecturer = $this->createLecturer('other-brief-lecturer@example.test', 'Other Lecturer');
        $student = $this->createStudent($lecturer, 'brief-student@example.test', 'Brief Student');
        $otherStudent = $this->createStudent($otherLecturer, 'other-brief-student@example.test', 'Other Brief Student');
        $now = now();

        WeekSubmission::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'sent_at' => $now->copy()->subWeek(),
            'ai_summary' => ['verdict' => ['flagged_count' => 0, 'total_count' => 1]],
        ]);
        WeekSubmission::create([
            'student_id' => $student->student_id,
            'week_no' => 2,
            'sent_at' => $now,
            'ai_generated_at' => $now,
            'ai_summary' => [
                'verdict' => ['flagged_count' => 1, 'total_count' => 2],
                'days' => [
                    ['date' => '2026-11-25', 'flagged' => true],
                    ['date' => '2026-11-26', 'flagged' => false],
                ],
                'flagged_entries' => [
                    [
                        'entry_id' => 123,
                        'date' => '2026-11-25',
                        'quote' => 'Test',
                        'reason' => 'Too brief to explain the work.',
                    ],
                ],
            ],
        ]);
        WeekSubmission::create([
            'student_id' => $otherStudent->student_id,
            'week_no' => 8,
            'sent_at' => $now,
            'ai_summary' => [
                'flagged_entries' => [
                    ['entry_id' => 999, 'quote' => 'PRIVATE OUTSIDE STUDENT', 'reason' => 'Not assigned'],
                ],
            ],
        ]);

        $response = $this->actingAs($lecturer, 'lecturer')->get('/lecturer/dashboard/brief');

        $response->assertOk()
            ->assertJsonPath('items.0.kind', 'ai_summary')
            ->assertJsonPath('items.0.title', '1 of 2 entries need more detail')
            ->assertJsonPath('items.0.text', 'Brief Student · Week 2')
            ->assertJsonPath('items.0.flags.0.quote', 'Test')
            ->assertJsonPath('items.0.clarification_url', '/lecturer/students/'.$student->student_id.'?week=2&clarify=1#clarification-panel')
            ->assertJsonPath('items.0.url', '/lecturer/students/'.$student->student_id.'?week=2#week-summary')
            ->assertJsonMissing(['PRIVATE OUTSIDE STUDENT']);
    }

    protected function createLecturer(string $email, string $name): Lecturer
    {
        return Lecturer::create([
            'name' => $name,
            'email' => $email,
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
    }

    protected function createStudent(Lecturer $lecturer, string $email, string $name): Student
    {
        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => strtoupper(str_replace(['@', '.'], '', $email)),
            'name' => $name,
            'email' => $email,
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
    }
}
