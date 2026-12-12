<?php

namespace Tests\Feature;

use App\Models\Attendance;
use App\Models\Lecturer;
use App\Models\Student;
use Carbon\Carbon;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class StudentAttendanceControllerTest extends TestCase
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
    }

    public function test_index_summarizes_the_current_month_and_lists_recent_records(): void
    {
        $today = Carbon::parse('2026-11-17 12:00:00', Attendance::TIMEZONE);
        $this->travelTo($today);
        $student = $this->authenticateStudent();
        $present = $this->createAttendance($student, $today->toDateString(), [
            'status' => 'Present',
            'check_in' => $today->copy()->subHours(2),
            'check_out' => $today->copy()->subMinutes(30),
        ]);
        $this->createAttendance($student, $today->copy()->subDay()->toDateString(), [
            'status' => 'Leave',
            'day_off_type' => 'Leave',
        ]);

        $this->get('/student/attendance')
            ->assertOk()
            ->assertSee('x-on:submit.prevent', false)
            ->assertSee('window.submitAttendanceFilter($el)', false)
            ->assertViewHas('attendance', fn ($attendance) => $attendance->attendance_id === $present->attendance_id)
            ->assertViewHas('monthPresent', 1)
            ->assertViewHas('monthLeave', 1)
            ->assertViewHas('monthMinutes', 90)
            ->assertViewHas('presentCount', 1)
            ->assertViewHas('offCount', 1)
            ->assertViewHas('records', fn ($records) => $records->count() === 2);
    }

    public function test_attendance_history_query_count_does_not_scale_with_twenty_records(): void
    {
        $today = Carbon::parse('2026-11-17 12:00:00', Attendance::TIMEZONE);
        $this->travelTo($today);
        $student = $this->authenticateStudent();
        $this->createAttendance($student, $today->toDateString());

        $singleCount = $this->countDatabaseQueries(
            fn () => $this->get('/student/attendance')->assertOk()
        );

        for ($offset = 1; $offset < 20; $offset++) {
            $this->createAttendance($student, $today->copy()->subDays($offset)->toDateString());
        }

        $multipleCount = $this->countDatabaseQueries(
            fn () => $this->get('/student/attendance')->assertOk()
        );

        $this->assertLessThanOrEqual(
            $singleCount + 3,
            $multipleCount,
            "Attendance queries grew from {$singleCount} to {$multipleCount} for 20 records."
        );
    }

    public function test_clock_in_rounds_shared_coordinates_and_rejects_a_duplicate(): void
    {
        $this->travelTo(Carbon::parse('2026-11-17 09:00:00', Attendance::TIMEZONE));
        $student = $this->authenticateStudent();
        Http::fake(['*' => Http::response(['display_name' => 'Test location'], 200)]);

        $this->postJson('/student/attendance/clock-in', [
            'work_mode' => 'Workplace',
            'location_status' => 'shared',
            'latitude' => 3.141592,
            'longitude' => 101.686912,
            'accuracy' => 12.6,
        ])->assertOk();

        $attendance = Attendance::where('student_id', $student->student_id)->firstOrFail();
        $this->assertSame(3.1416, $attendance->latitude);
        $this->assertSame(101.6869, $attendance->longitude);
        $this->assertSame(13, $attendance->location_accuracy);
        $this->assertSame('Test location', $attendance->location_name);
        Http::assertSentCount(1);

        $duplicate = $this->postJson('/student/attendance/clock-in', ['work_mode' => 'Home']);
        $duplicate
            ->assertStatus(422)
            ->assertJsonFragment([
                'message' => 'You already clocked in today at '.$attendance->checkInLocal().'.',
            ]);
    }

    public function test_week_and_date_filters_show_missing_days_location_and_live_hours(): void
    {
        $today = Carbon::parse('2026-11-17 12:00:00', Attendance::TIMEZONE);
        $this->travelTo($today);
        $student = $this->authenticateStudent();
        $student->update([
            'internship_start' => '2026-11-16',
            'internship_weeks' => 3,
            'working_days' => '1,2,3,4,5',
            'working_schedule' => json_encode([['from' => '1970-01-01', 'days' => '1,2,3,4,5']]),
        ]);
        $attendance = $this->createAttendance($student, $today->toDateString(), [
            'check_in' => now()->subHours(2),
            'work_mode' => 'Workplace',
            'location_status' => 'shared',
            'latitude' => 3.139,
            'longitude' => 101.6869,
            'location_name' => 'Test workplace',
        ]);
        $this->createAttendance($student, '2026-11-02', [
            'check_in' => $today->copy()->subDays(15)->subHours(2),
        ]);

        $this->get('/student/attendance?week=1')
            ->assertOk()
            ->assertSee('Missing')
            ->assertSee('View map')
            ->assertSee('Test workplace')
            ->assertSee('Clock-in map preview')
            ->assertSee('© OpenStreetMap contributors')
            ->assertSee('Open clock-in map in OpenStreetMap')
            ->assertSee('Worked so far')
            ->assertSeeInOrder([
                'Tuesday',
                '17 Nov',
                'Clock in',
                'Clock out',
                'Worked so far',
                'Clock-in map preview',
                'Test workplace',
                'Clock out',
                'Attendance history',
            ])
            ->assertViewHas('monthMinutes', 120)
            ->assertViewHas('monthMissing', 1)
            ->assertViewHas('records', fn ($records) => $records->count() === 2
                && $records->where('status', Attendance::STATUS_MISSING)->count() === 1
                && $records->contains(fn ($record) => $record->attendance_id === $attendance->attendance_id
                    && $record->hasLocation()));

        $this->get('/student/attendance?date=2026-11-16')
            ->assertOk()
            ->assertViewHas('historyLabel', 'Monday, 16 Nov 2026')
            ->assertViewHas('missingCount', 1)
            ->assertViewHas('records', fn ($records) => $records->count() === 1
                && $records->first()->status === Attendance::STATUS_MISSING);
    }

    public function test_clock_out_requires_clock_in_and_records_worked_time(): void
    {
        $today = Carbon::parse('2026-11-17 09:00:00', Attendance::TIMEZONE);
        $this->travelTo($today);
        $this->authenticateStudent();

        $this->postJson('/student/attendance/clock-out')
            ->assertStatus(422)
            ->assertExactJson(['message' => 'Please clock in first.']);

        $clockIn = $this->postJson('/student/attendance/clock-in', ['work_mode' => 'Home']);
        $clockIn->assertOk();
        $this->travelTo($today->copy()->addMinutes(30));

        $this->postJson('/student/attendance/clock-out')
            ->assertOk()
            ->assertJsonFragment(['message' => 'Clocked out at 09:30. Worked 0h 30m.']);
    }

    public function test_local_demo_reset_clears_only_today_attendance_and_allows_clocking_in_again(): void
    {
        $today = Carbon::parse('2026-11-17 09:00:00', Attendance::TIMEZONE);
        $this->travelTo($today);
        $student = $this->authenticateStudent();
        $todayAttendance = $this->createAttendance($student, $today->toDateString(), [
            'check_in' => $today->copy()->subHours(2),
            'check_out' => $today->copy()->subMinutes(30),
            'work_mode' => 'Workplace',
            'location_status' => 'shared',
            'latitude' => 3.139,
            'longitude' => 101.6869,
        ]);
        $yesterdayAttendance = $this->createAttendance($student, $today->copy()->subDay()->toDateString(), [
            'check_in' => $today->copy()->subDay()->setTime(9, 0),
        ]);

        $this->get('/student/dashboard')
            ->assertOk()
            ->assertSee('data-demo-attendance-reset', false);

        $this->postJson('/student/attendance/reset-today')
            ->assertOk()
            ->assertExactJson(['message' => 'Today\'s attendance was reset. You can clock in again.']);

        $this->assertDatabaseMissing('attendances', ['attendance_id' => $todayAttendance->attendance_id]);
        $this->assertDatabaseHas('attendances', ['attendance_id' => $yesterdayAttendance->attendance_id]);

        $this->postJson('/student/attendance/clock-in', ['work_mode' => 'Home'])
            ->assertOk();
    }

    public function test_demo_attendance_reset_is_hidden_and_blocked_outside_local_and_testing(): void
    {
        $student = $this->authenticateStudent();
        $today = Carbon::now(Attendance::TIMEZONE);
        $attendance = $this->createAttendance($student, $today->toDateString(), [
            'check_in' => $today->copy()->subHour(),
        ]);
        $this->app->detectEnvironment(fn () => 'production');

        $this->get('/student/dashboard')
            ->assertOk()
            ->assertDontSee('data-demo-attendance-reset', false);

        $csrfToken = 'demo-reset-test-token';
        $this->withSession(['_token' => $csrfToken])
            ->postJson('/student/attendance/reset-today', [], ['X-CSRF-TOKEN' => $csrfToken])
            ->assertNotFound();
        $this->assertDatabaseHas('attendances', ['attendance_id' => $attendance->attendance_id]);
    }

    public function test_leave_note_and_mc_certificate_are_required_with_current_messages(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE)->toDateString();
        $this->authenticateStudent();
        $this->post('/student/attendance/day-off', [
            'day_off_type' => 'Leave',
            'leave_date' => $today,
        ])->assertRedirect()->assertSessionHasErrors(['note']);

        $this->post('/student/attendance/day-off', [
            'day_off_type' => 'MC',
            'leave_date' => $today,
        ])->assertRedirect()->assertSessionHasErrors(['mc_file']);
    }

    public function test_day_off_cannot_replace_a_day_with_a_clock_in(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE)->toDateString();
        $student = $this->authenticateStudent();
        $this->createAttendance($student, $today, [
            'status' => 'Present',
            'check_in' => now(),
        ]);

        $this->post('/student/attendance/day-off', [
            'day_off_type' => 'Leave',
            'leave_date' => $today,
            'note' => 'Personal leave',
        ])->assertRedirect()->assertSessionHasErrors(['leave_date']);
    }

    public function test_day_off_note_is_trimmed_and_today_can_be_cancelled(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE)->toDateString();
        $student = $this->authenticateStudent();

        $this->post('/student/attendance/day-off', [
            'day_off_type' => 'Leave',
            'leave_date' => $today,
            'note' => '  Personal leave  ',
        ])->assertRedirect()->assertSessionHas('success');

        $attendance = Attendance::where('student_id', $student->student_id)->firstOrFail();
        $this->assertSame('Personal leave', $attendance->note);

        $this->postJson('/student/attendance/day-off/'.$attendance->attendance_id.'/cancel')
            ->assertOk()
            ->assertJsonFragment(['message' => 'The day off was removed.']);

        $this->assertDatabaseMissing('attendances', ['attendance_id' => $attendance->attendance_id]);
    }

    public function test_past_day_off_cannot_be_cancelled(): void
    {
        $student = $this->authenticateStudent();
        $past = $this->createAttendance($student, Carbon::now(Attendance::TIMEZONE)->subDay()->toDateString(), [
            'status' => 'Leave',
            'day_off_type' => 'Leave',
        ]);

        $this->postJson('/student/attendance/day-off/'.$past->attendance_id.'/cancel')
            ->assertStatus(422)
            ->assertJsonFragment(['message' => 'Days that have already passed cannot be changed.']);

        $this->assertDatabaseHas('attendances', ['attendance_id' => $past->attendance_id]);
    }

    private function authenticateStudent(): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Attendance Lecturer',
            'email' => 'attendance.lecturer@example.test',
            'password' => bcrypt('secret'),
            'faculty' => 'Test Faculty',
        ]);

        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'ATTENDANCE001',
            'name' => 'Attendance Student',
            'email' => 'attendance.student@example.test',
            'password' => bcrypt('secret'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);

        $this->actingAs($student, 'student');

        return $student;
    }

    private function createAttendance(Student $student, string $date, array $attributes = []): Attendance
    {
        return Attendance::create(array_merge([
            'student_id' => $student->student_id,
            'attendance_date' => $date,
            'status' => 'Present',
        ], $attributes));
    }
}
