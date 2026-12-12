<?php

namespace Tests\Feature;

use App\Models\Attachment;
use App\Models\Attendance;
use App\Models\CalendarDailyNote;
use App\Models\Feedback;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\Todo;
use App\Models\University;
use App\Livewire\Lecturer\Dashboard as LivewireLecturerDashboard;
use App\Livewire\Student\Dashboard as LivewireStudentDashboard;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Livewire\Livewire;
use Tests\TestCase;

class DashboardUiTest extends TestCase
{
    use RefreshDatabase;

    public function test_student_dashboard_displays_compact_stats_with_livewire_navigation(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'student-dashboard-livewire@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20249999',
            'name' => 'Livewire Student',
            'email' => 'livewire-student@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
        ]);

        $dashboardResponse = $this->actingAs($student, 'student')
            ->get('/student/dashboard')
            ->assertOk()
            ->assertSee('id="student-dashboard-livewire"', false)
            ->assertSee('id="stats-grid"', false)
            ->assertSee('Logbook entries')
            ->assertSee('Attendance')
            ->assertSee('Open tasks')
            ->assertSee('Messages')
            ->assertSee('id="web-cal-today"', false)
            ->assertSee('data-web-view="month"', false)
            ->assertSee('data-web-view="week"', false)
            ->assertSee('data-calendar-all-events', false)
            ->assertSee('aria-label="Filter calendar events"', false)
            ->assertSee('data-calendar-deadlines', false)
            ->assertSee('#calendar-card:not(.is-week-view) [data-calendar-week-footer]', false)
            ->assertSee('#calendar-card:not(.is-week-view) [data-calendar-week-empty-attendance]', false)
            ->assertSee('#calendar-card:not(.is-week-view) [data-cal-more]', false)
            ->assertSee('right: 0.375rem;', false)
            ->assertSee('rounded-[22px] border border-[#E3E8F2]/60', false)
            ->assertSee('att-panel-enter flex flex-wrap items-center justify-between gap-2 rounded-xl', false)
            ->assertSee("font-family:'Plus Jakarta Sans'", false)
            ->assertSee('text-sm font-extrabold', false)
            ->assertSee('text-[11px] text-[#5B6478]', false)
            ->assertSee('Location is saved with your attendance for supervisor review.')
            ->assertSee('sm:overflow-visible', false)
            ->assertSee('data-pop-panel', false)
            ->assertSee('aria-label="Attach your MC certificate"', false)
            ->assertSee('id="day-off-file-name"', false)
            ->assertSee('att-panel-enter', false)
            ->assertSee('grid grid-cols-2 gap-3 xl:grid-cols-4', false)
            ->assertSee('px-3 py-2.5 text-left', false)
            ->assertSee('h-9 w-9 flex-none items-center justify-center rounded-xl', false)
            ->assertSee('href="/student/calendar"', false)
            ->assertSee('wire:navigate.hover', false);

        $this->assertMatchesRegularExpression(
            '~<span class="inline-flex items-center gap-1\.5">\s*<span class="relative inline-flex h-2\.5 w-2\.5 rotate-6[^>]*>.*?</span>\s*Note\s*</span>~s',
            $dashboardResponse->getContent()
        );

        foreach (['/student/logbooks', '/student/attendance', '/student/calendar', '/student/messages'] as $href) {
            $this->assertMatchesRegularExpression(
                '~<a\b(?=[^>]*href="'.preg_quote($href, '~').'")(?=[^>]*wire:navigate\.hover)[^>]*>~s',
                $dashboardResponse->getContent()
            );
        }
        $this->assertDoesNotMatchRegularExpression(
            '~<a\b[^>]*data-live-nav[^>]*>~s',
            $dashboardResponse->getContent()
        );

        $calendarResponse = $this->get('/student/calendar')
            ->assertOk()
            ->assertSee('href="/student/calendar?month=', false);

        $this->assertMatchesRegularExpression(
            '~<a\b(?=[^>]*href="/student/calendar\?month=)[^>]*wire:navigate\.hover[^>]*>~s',
            $calendarResponse->getContent()
        );
        $this->assertDoesNotMatchRegularExpression(
            '~<a\b[^>]*data-live-nav[^>]*>~s',
            $calendarResponse->getContent()
        );

        Livewire::test(LivewireStudentDashboard::class)
            ->assertSee('Calendar')
            ->assertViewHas('totalLogs', 0);
    }

    public function test_student_dashboard_calendar_prioritizes_open_tasks_and_includes_historical_overdue_tasks(): void
    {
        $this->travelTo(\Carbon\Carbon::parse('2026-12-09 16:30:00', 'UTC'));
        $today = \Carbon\Carbon::now(Attendance::TIMEZONE);
        $this->assertSame('2026-12-10', $today->toDateString());

        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'student-calendar-dashboard@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20249998',
            'name' => 'Calendar Student',
            'email' => 'calendar-dashboard@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
        ]);

        foreach ([
            ['Prior month overdue task', '2026-11-30', false],
            ['Yesterday task one', '2026-12-09', false],
            ['Yesterday task two', '2026-12-09', false],
            ['Yesterday task three', '2026-12-09', false],
            ['Due today task', '2026-12-10', false],
            ['Upcoming task', '2026-12-11', false],
            ['Completed task', '2026-12-10', true],
        ] as [$title, $dueDate, $isDone]) {
            Todo::create([
                'student_id' => $student->student_id,
                'title' => $title,
                'due_date' => $dueDate,
                'is_done' => $isDone,
            ]);
        }
        CalendarDailyNote::create([
            'student_id' => $student->student_id,
            'note_date' => '2026-12-10',
            'body' => 'Review the deployment plan.',
        ]);

        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 1,
            'title' => 'Yesterday logbook',
            'description' => 'A logbook entry beside overdue tasks.',
            'activity_date' => '2026-12-09',
            'status' => 'Pending',
        ]);
        Attendance::create([
            'student_id' => $student->student_id,
            'attendance_date' => '2026-12-09',
            'status' => Attendance::STATUS_PRESENT,
            'check_in' => $today->copy()->subDay()->setTime(9, 0),
        ]);
        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 2,
            'title' => 'Today logbook',
            'description' => 'A logbook entry beside today’s task.',
            'activity_date' => '2026-12-10',
            'status' => 'Pending',
        ]);
        Attendance::create([
            'student_id' => $student->student_id,
            'attendance_date' => '2026-12-10',
            'status' => Attendance::STATUS_PRESENT,
            'check_in' => $today->copy()->setTime(9, 0),
        ]);

        $response = $this->actingAs($student, 'student')->get('/student/dashboard');
        $response->assertOk()
            ->assertSee('data-today="2026-12-10"', false)
            ->assertSee('4 overdue')
            ->assertSee('6 open tasks')
            ->assertSee('data-dashboard-task-row', false)
            ->assertSee('Prior month overdue task')
            ->assertSee('data-task-status="overdue"', false)
            ->assertSee('data-task-status="today"', false)
            ->assertSee('data-task-status="upcoming"', false)
            ->assertSee('data-calendar-tasks-toggle', false)
            ->assertSee('data-task-filter-key="student-dashboard-calendar-tasks-only-'.$student->student_id.'"', false)
            ->assertSee('Overdue task')
            ->assertSee('Due today')
            ->assertSee('Upcoming task')
            ->assertSee('data-calendar-note-sticky', false)
            ->assertSee('data-calendar-dot-type="note"', false)
            ->assertSee('aria-label="Has daily note"', false)
            ->assertSee('w-2/3 bg-blue-700/30', false)
            ->assertSee('h-2 w-2 rounded-full', false)
            ->assertSee('data-calendar-task-marker', false)
            ->assertSee('Review the deployment plan.')
            ->assertDontSee('Completed task');

        $matched = preg_match(
            '~<button\\b(?=[^>]*data-cal-day="2026-12-09")[^>]*>(.*?)</button>~s',
            $response->getContent(),
            $dayCell
        );
        $this->assertSame(1, $matched);

        $this->assertStringContainsString('+1 tasks', $dayCell[1]);
        $this->assertStringNotContainsString('data-agenda-type="attendance"', $dayCell[1]);

        $matched = preg_match(
            '~<button\\b(?=[^>]*data-cal-day="2026-12-10")[^>]*>(.*?)</button>~s',
            $response->getContent(),
            $todayCell
        );
        $this->assertSame(1, $matched);
        $taskPosition = strpos($todayCell[1], 'data-agenda-type="task"');
        $logbookPosition = strpos($todayCell[1], 'data-agenda-type="log"');
        $this->assertNotFalse($taskPosition);
        $this->assertNotFalse($logbookPosition);
        $this->assertTrue($taskPosition < $logbookPosition);
    }

    public function test_dashboard_calendar_shows_each_upcoming_weekly_supervisor_deadline(): void
    {
        Schema::table('students', function (Blueprint $table): void {
            $table->date('internship_start')->nullable();
            $table->unsignedInteger('internship_weeks')->nullable();
        });

        $this->travelTo(\Carbon\Carbon::parse('2026-12-10 12:00:00', Attendance::TIMEZONE));

        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'weekly-calendar@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20249997',
            'name' => 'Weekly Calendar Student',
            'email' => 'weekly-calendar-student@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
            'internship_start' => '2026-10-12',
            'internship_weeks' => 14,
        ]);

        foreach (['First task on deadline day', 'Second task on deadline day'] as $title) {
            Todo::create([
                'student_id' => $student->student_id,
                'title' => $title,
                'due_date' => '2026-12-11',
            ]);
        }

        $response = $this->actingAs($student, 'student')->get('/student/dashboard');
        $response->assertOk()
            ->assertSee('Supervisor deadline')
            ->assertSee('data-agenda-type="week"', false)
            ->assertSee('data-week-one-start="2026-10-12"', false)
            ->assertSee('data-last-week-start="2027-01-11"', false)
            ->assertSee('data-total-weeks="14"', false)
            ->assertSee('data-calendar-month="2026-12"', false)
            ->assertSee('data-first-month="2026-10"', false)
            ->assertSee('data-last-month="2027-01"', false)
            ->assertSee('data-cal-day="2026-10-01"', false)
            ->assertSee('data-cal-day="2027-01-31"', false)
            ->assertSee('data-cal-day="2026-10-12"', false)
            ->assertSee('data-cal-day="2027-01-17"', false)
            ->assertSee('Week 9 sent to supervisor')
            ->assertSee('Week 10 sent to supervisor');

        foreach ([
            '2026-12-11' => 'Week 9 sent to supervisor',
            '2026-12-18' => 'Week 10 sent to supervisor',
        ] as $date => $title) {
            $matched = preg_match(
                '~<button\\b(?=[^>]*data-cal-day="'.preg_quote($date, '~').'")[^>]*>(.*?)</button>~s',
                $response->getContent(),
                $dayCell
            );
            $this->assertSame(1, $matched);
            $this->assertStringContainsString($title, $dayCell[1]);
        }
    }

    public function test_student_dashboard_renders_new_portal_shell(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20240000',
            'name' => 'Test Student',
            'email' => 'student@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
        ]);
        $today = now(Attendance::TIMEZONE);
        Attendance::create([
            'student_id' => $student->student_id,
            'attendance_date' => $today->toDateString(),
            'status' => Attendance::STATUS_PRESENT,
            'check_in' => $today->copy()->subHours(2),
            'check_out' => $today->copy()->subMinutes(30),
            'work_mode' => 'Workplace',
            'location_status' => 'shared',
            'latitude' => 3.139,
            'longitude' => 101.6869,
            'location_name' => 'Dashboard test workplace',
        ]);
        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 7,
            'title' => 'Weekly Internship Progress',
            'description' => 'Completed assigned tasks and attended the team meeting.',
            'activity_date' => $today->toDateString(),
            'status' => 'Pending',
            'supervisor_status' => 'Pending',
        ]);

        $response = $this->actingAs($student, 'student')->get('/student/dashboard');

        $response->assertStatus(200);
        $response->assertSee('Smart eLogBook');
        $response->assertSee('Student Portal');
        $response->assertSee('Logbook entries');
        $response->assertSee('Attendance');
        $response->assertSee('Open tasks');
        $response->assertSee('Messages');
        $response->assertSee('data-mobile-fold="planner"', false);
        $response->assertSee('data-calendar-mobile-summary', false);
        $response->assertSee('group-open:rotate-180', false);
        $response->assertDontSee('My calendar');
        $response->assertSee('id="reminder-popup"', false);
        $response->assertSee("Today's attendance", false);
        $response->assertSee('Upcoming deadlines');
        $response->assertSee('id="web-deadlines-toggle"', false);
        $response->assertSee('id="web-deadlines-list"', false);
        $response->assertSee('aria-controls="web-deadlines-list"', false);
        $response->assertSee('Quick actions');
        $response->assertSee('Recent activities');
        $response->assertSee('Dashboard test workplace');
        $response->assertSee('View map');
        $response->assertSee('data-dashboard-map-preview', false);
        $response->assertSee('Clock-in map preview');
        $response->assertDontSee('Map showing where you clocked in', false);
        $response->assertDontSee('accurate to about', false);
        $response->assertDontSee('Gemini');
        $response->assertSee('dashboard-calendar-popup', false);
        $response->assertSee('aria-modal="true"', false);
        $response->assertSee('data-popup-tail', false);
        $response->assertSee('lg:grid-cols-12', false);
        $response->assertSee('lg:divide-x', false);
        $response->assertSee('md:grid-cols-3', false);
        $response->assertSee('lg:absolute lg:inset-auto', false);
        $response->assertSee('Logbook Preview');
        $response->assertSee('data-popup-check-in', false);
        $response->assertSee('data-popup-check-out', false);
        $response->assertSee('data-popup-work-mode', false);
        $response->assertSee('data-popup-location-card class="rounded-2xl', false);
        $response->assertSee('paper-note-light', false);
        $response->assertSee('pushpin-3d', false);
        $response->assertSee('data-popup-note-num', false);
        $response->assertSee('data-popup-note class="min-w-0 max-w-full line-clamp-4', false);
        $response->assertSee('Weekly Internship Progress');
        $response->assertSee('View Full Calendar');
        $response->assertDontSee("Today's Events");
        $response->assertDontSee('To-do list');
        $response->assertSee("Today's attendance", false);
        $response->assertSee('Done for today');
        $response->assertSee('Calendar');
        $response->assertSee('Clock in');
        $response->assertSee('Clock out');
        $response->assertSee('Worked');
        $response->assertSee('Done for today');
    }

    public function test_logbook_partial_is_rendered_only_on_the_full_logbook_page(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Logbook Partial Lecturer',
            'email' => 'logbook-partial-lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'LOGBOOKPARTIAL001',
            'name' => 'Logbook Partial Student',
            'email' => 'logbook-partial-student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
        $this->actingAs($student, 'student');

        $this->get('/student/dashboard')
            ->assertOk()
            ->assertSee('Student Portal')
            ->assertSee('id="reminder-popup"', false)
            ->assertDontSee('Logbook by week');

        $this->get('/student/logbooks')
            ->assertOk()
            ->assertSee('Logbook by week')
            ->assertSee('data-logbook-attachment-input', false)
            ->assertSee('data-logbook-attachment-preview-section', false)
            ->assertSee('name="attachments[]"', false)
            ->assertSee('multiple', false)
            ->assertSee('id="logbook-image-lightbox"', false)
            ->assertSee('id="reminder-popup"', false)
            ->assertSee("font-family:'Plus Jakarta Sans',ui-sans-serif,system-ui,sans-serif", false);
    }

    public function test_university_form_lists_only_visible_universities_in_name_order(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'University Form Lecturer',
            'email' => 'university-form-lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'UNIVERSITYFORM001',
            'name' => 'University Form Student',
            'email' => 'university-form-student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
        $otherStudent = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'UNIVERSITYFORM002',
            'name' => 'Another Student',
            'email' => 'university-form-other@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);

        University::create(['name' => 'Zulu University', 'is_verified' => true]);
        University::create([
            'name' => 'Mango University',
            'created_by_student_id' => $student->student_id,
        ]);
        University::create(['name' => 'Alpha University', 'is_verified' => true]);
        University::create([
            'name' => 'Private University',
            'created_by_student_id' => $otherStudent->student_id,
        ]);

        $this->actingAs($student, 'student');

        $assertVisibleOptions = function (string $html): void {
            $alphaPosition = strpos($html, 'Alpha University');
            $mangoPosition = strpos($html, 'Mango University');
            $zuluPosition = strpos($html, 'Zulu University');

            $this->assertNotFalse($alphaPosition);
            $this->assertNotFalse($mangoPosition);
            $this->assertNotFalse($zuluPosition);
            $this->assertLessThan($mangoPosition, $alphaPosition);
            $this->assertLessThan($zuluPosition, $mangoPosition);
            $this->assertStringNotContainsString('Private University', $html);
        };

        $dashboard = $this->get('/student/dashboard')
            ->assertOk()
            ->assertSee('Student Portal');
        $assertVisibleOptions($dashboard->getContent());

        $logbooks = $this->get('/student/logbooks')
            ->assertOk()
            ->assertSee('Logbook by week');
        $assertVisibleOptions($logbooks->getContent());
    }

    public function test_student_layout_loads_lecturer_and_supervisor_with_two_relationship_queries(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Layout Test Lecturer',
            'email' => 'layout-test-lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Layout Test Supervisor',
            'email' => 'layout-test-supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => 'LAYOUTRELATIONS001',
            'name' => 'Layout Test Student',
            'email' => 'layout-test-student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);

        $connection = DB::connection();
        $connection->flushQueryLog();
        $connection->enableQueryLog();

        try {
            $response = $this->actingAs($student, 'student')->get('/student/dashboard');
            $queries = $connection->getQueryLog();
        } finally {
            $connection->disableQueryLog();
            $connection->flushQueryLog();
        }

        $response->assertOk()
            ->assertSee('Student Portal')
            ->assertSee('Layout Test Lecturer')
            ->assertSee('Layout Test Supervisor');

        $lecturerQueries = collect($queries)
            ->filter(fn (array $query): bool => str_contains(strtolower($query['query']), 'lecturers'))
            ->count();
        $supervisorQueries = collect($queries)
            ->filter(fn (array $query): bool => str_contains(strtolower($query['query']), 'supervisors'))
            ->count();

        $this->assertSame(1, $lecturerQueries);
        $this->assertSame(1, $supervisorQueries);
    }

    public function test_student_logbook_query_count_does_not_scale_with_twenty_entries(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Logbook Query Lecturer',
            'email' => 'logbook-query-lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'LOGBOOKQUERY001',
            'name' => 'Logbook Query Student',
            'email' => 'logbook-query-student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
        $this->actingAs($student, 'student');

        $createEntryWithRelations = function (int $sequence) use ($student, $lecturer): void {
            $entry = Logbook::create([
                'student_id' => $student->student_id,
                'week_no' => 1,
                'title' => 'Week 1',
                'description' => 'Query-count logbook entry '.$sequence,
                'activity_date' => '2026-11-16',
                'status' => 'Pending',
                'supervisor_status' => 'Pending',
            ]);
            Attachment::create([
                'logbook_id' => $entry->logbook_id,
                'file_name' => 'entry-'.$sequence.'.pdf',
                'file_path' => 'uploads/entry-'.$sequence.'.pdf',
                'upload_date' => '2026-11-16',
            ]);
            Feedback::create([
                'logbook_id' => $entry->logbook_id,
                'lecturer_id' => $lecturer->lecturer_id,
                'comment' => 'Reviewed entry '.$sequence,
                'feedback_date' => '2026-11-16',
            ]);
        };

        $createEntryWithRelations(1);
        $singleCount = $this->countDatabaseQueries(
            fn () => $this->get('/student/logbooks')->assertOk()
        );

        for ($sequence = 2; $sequence <= 20; $sequence++) {
            $createEntryWithRelations($sequence);
        }

        $multipleCount = $this->countDatabaseQueries(
            fn () => $this->get('/student/logbooks')->assertOk()
        );

        $this->assertLessThanOrEqual(
            $singleCount + 4,
            $multipleCount,
            "Student-logbook queries grew from {$singleCount} to {$multipleCount} for 20 entries."
        );
    }

    public function test_guest_auth_pages_render_without_dashboard_shell(): void
    {
        $loginResponse = $this->get('/');
        $loginResponse->assertStatus(200);
        $loginResponse->assertSee('UiTM E-Logbook Portal');
        $loginResponse->assertSee('Smart eLogBook');
        $loginResponse->assertDontSee('id="sidebar"', false);
        $loginResponse->assertDontSee('id="page-content"', false);

        $registerResponse = $this->get('/register');
        $registerResponse->assertStatus(200);
        $registerResponse->assertSee('Create your');
        $registerResponse->assertSee('Smart eLogBook');
        $registerResponse->assertDontSee('id="sidebar"', false);
        $registerResponse->assertDontSee('id="page-content"', false);
    }

    public function test_registration_page_renders_only_supported_roles(): void
    {
        $this->get('/register')
            ->assertOk()
            ->assertSee('Create your')
            ->assertSee('Student')
            ->assertSee('Lecturer')
            ->assertDontSee('Administrator');
    }

    public function test_guest_auth_form_labels_reference_their_controls(): void
    {
        $this->get('/')
            ->assertOk()
            ->assertSee('UiTM E-Logbook Portal')
            ->assertSee('for="email"', false)
            ->assertSee('id="email"', false)
            ->assertSee('for="password"', false)
            ->assertSee('id="password"', false);

        $this->get('/register')
            ->assertOk()
            ->assertSee('Create your')
            ->assertSee('name="role"', false)
            ->assertSee('value="student"', false);
    }

    public function test_lecturer_dashboard_shows_assigned_students_and_logbook_statuses(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lee',
            'email' => 'lee@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.com',
            'password' => Hash::make('password123'),
            'must_change_password' => false,
        ]);

        $assignedStudent = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => '20240001',
            'name' => 'Aina Aziz',
            'email' => 'aina@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
        ]);

        $otherStudent = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20240002',
            'name' => 'Nadia Rahman',
            'email' => 'nadia@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456788',
            'course' => 'ITT626',
        ]);

        Logbook::create([
            'student_id' => $assignedStudent->student_id,
            'week_no' => 1,
            'title' => 'Week 1',
            'description' => 'Submitted weekly report',
            'activity_date' => now()->subWeek()->toDateString(),
            'status' => 'Pending',
            'supervisor_status' => 'Pending',
        ]);

        Logbook::create([
            'student_id' => $otherStudent->student_id,
            'week_no' => 2,
            'title' => 'Week 2',
            'description' => 'Completed review',
            'activity_date' => now()->toDateString(),
            'status' => 'Approved',
        ]);

        $response = $this->actingAs($lecturer, 'lecturer')->get('/lecturer/dashboard');

        $response->assertStatus(200);
        $response->assertSee('Assigned students');
        $response->assertSee('<p class="mt-1 text-sm text-white/90">Here is how your assigned students are doing.</p>', false);
        $response->assertSee('class="mt-1 truncate text-[11px] leading-tight text-[#5B6478]"', false);
        $response->assertSee('class="grid grid-cols-2 gap-3 xl:grid-cols-5"', false);
        $response->assertSee('px-3 py-2.5 text-left', false);
        $response->assertSee('h-9 w-9 flex-none items-center justify-center rounded-xl', false);
        $response->assertSee('Showing', false);
        $response->assertSee('of <span x-text="totalMatches">2</span> students', false);
        $response->assertSee('Pending review');
        $response->assertSee('Aina Aziz');
        $response->assertSee('Nadia Rahman');
        $response->assertDontSee('Needs attention');
        $response->assertSee('id="lecturer-kpis"', false);
        $response->assertDontSee('wire:click="setFilter', false);
        $response->assertDontSee('wire:model.live', false);
        $response->assertSee('x-on:click="refreshLatest()"', false);
        $response->assertSee('$wire.setResults(this.search, this.filter, this.page)', false);
        $response->assertSee("document.querySelector('meta[name=csrf-token]')", false);
        $response->assertDontSee("'X-CSRF-TOKEN': document.querySelector('meta[name=\"csrf-token\"]')", false);
        $response->assertSee('Contact student');
        $response->assertSee('Ask about issue');
        $response->assertSee('Direct message');
        $response->assertSee('Attendance');
        $response->assertSee('Send');
        $response->assertDontSee('Review in chat');
        $response->assertSee('sendContactMessage()', false);
        $response->assertSee('openContact(JSON.parse($event.currentTarget.dataset.contactData), $event.currentTarget)', false);
        $response->assertSee('data-contact-popover', false);
        $response->assertSee('pointer-events-none fixed z-[100]', false);
        $response->assertSee('Math.min(340, window.innerWidth - margin * 2)', false);
        $response->assertSee('window.innerWidth < 640', false);
        $response->assertSee('this.contactTopBoundary = Math.max(margin, (topBar?.getBoundingClientRect().bottom || 0) + margin)', false);
        $response->assertSee('window.innerHeight - margin * 2', false);
        $response->assertSee('min-h-0 min-w-0 flex-1 space-y-[10px] overflow-y-auto', false);
        $response->assertSee('rows="3"', false);
        $response->assertSee('resize-y', false);
        $response->assertSee('actionCell?.getBoundingClientRect().left', false);
        $response->assertDontSee('bg-[#0F1B4D]/35', false);
        $response->assertSee('Refreshing student data...');
        $response->assertSee('data-student-row', false);
        $response->assertSee('x-show="isVisible(', false);
        $response->assertSee('id="lecturer-student-table-wrap"', false);
        $response->assertSee('container-type: inline-size', false);
        $response->assertSee('class="w-full table-fixed border-collapse text-left text-sm"', false);
        $response->assertDontSee('min-w-[1100px]', false);
        $response->assertDontSee('sticky right-0', false);
        $response->assertSee('width: calc(22% - 26.4px)', false);
        $response->assertSee('width: 120px', false);
        $response->assertSee('data-col="progress"', false);
        $response->assertSee('data-col="supervisor"', false);
        $response->assertSee('Last activity:', false);
        $response->assertSee('Logbook', false);
        $response->assertSee('Tasks', false);
        $response->assertSee('@container lecturer-students (max-width: 999px)', false);
        $response->assertSee('x-on:input="page = 1; updateQueue(); syncUrl(); scheduleResults()"', false);
        $response->assertSee('data-server-total-matches="2"', false);
        $response->assertSee('x-init="animate()"', false);
        $response->assertSee('role="progressbar"', false);
        $response->assertSee('livewire.js', false);
    }

    public function test_lecturer_dashboard_risk_kpi_filter_shows_only_at_risk_students(): void
    {
        Schema::table('students', function (Blueprint $table): void {
            $table->date('internship_start')->nullable();
            $table->unsignedInteger('internship_weeks')->nullable();
        });

        $lecturer = Lecturer::create([
            'name' => 'Dr. Farah',
            'email' => 'farah@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);

        Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20240010',
            'name' => 'At Risk Student',
            'email' => 'risk@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456700',
            'course' => 'ITT626',
            'internship_start' => now(Attendance::TIMEZONE)->subWeeks(3)->startOfWeek()->toDateString(),
            'internship_weeks' => 24,
        ]);

        Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20240011',
            'name' => 'No Dates Student',
            'email' => 'nodates@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456701',
            'course' => 'ITT626',
        ]);

        $response = $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/dashboard?filter=risk');

        $response->assertOk()
            ->assertSee('At Risk Student')
            ->assertDontSee('No Dates Student')
            ->assertSee('data-initial-filter="risk"', false);
    }

    public function test_lecturer_student_table_filters_and_paginates_asynchronously_with_livewire(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Farah',
            'email' => 'farah-livewire@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);

        foreach (range(1, 9) as $number) {
            $suffix = str_pad((string) $number, 2, '0', STR_PAD_LEFT);
            Student::create([
                'lecturer_id' => $lecturer->lecturer_id,
                'matric_no' => '202401'.$suffix,
                'name' => 'Queue Student '.$suffix,
                'email' => 'queue-student-'.$number.'@example.com',
                'password' => Hash::make('password123'),
                'phone_no' => '0123456700',
                'course' => 'ITT626',
            ]);
        }

        $response = $this->actingAs($lecturer, 'lecturer')
            ->get('/lecturer/dashboard');

        $response->assertOk()
            ->assertSee('Queue Student 08')
            ->assertDontSee('Queue Student 09')
            ->assertSee('perPage: 8', false)
            ->assertSee('pageCount > 1', false)
            ->assertSee('$wire.setResults(this.search, this.filter, this.page)', false)
            ->assertSee('x-on:click="page = Math.min(pageCount, page + 1); clientUpdatePending = true; syncUrl(); requestResults()"', false)
            ->assertDontSee('wire:model.live', false);

        Livewire::test(LivewireLecturerDashboard::class)
            ->assertSee('Queue Student 01')
            ->assertDontSee('Queue Student 09')
            ->call('setResults', 'Queue Student 09', 'all', 1)
            ->assertSet('q', 'Queue Student 09')
            ->assertSee('Queue Student 09')
            ->assertDontSee('Queue Student 01')
            ->call('setResults', '', 'all', 2)
            ->assertSet('page', 2)
            ->assertSee('Queue Student 09')
            ->assertDontSee('Queue Student 01');
    }

    public function test_lecturer_dashboard_shows_supervisor_revision_status(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Lim',
            'email' => 'lim@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.com',
            'password' => Hash::make('password123'),
            'must_change_password' => false,
        ]);

        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => '20240003',
            'name' => 'Sara Ali',
            'email' => 'sara@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456787',
            'course' => 'ITT626',
        ]);

        Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 3,
            'title' => 'Week 3',
            'description' => 'Needs revision',
            'activity_date' => now()->toDateString(),
            'status' => 'Rejected',
            'supervisor_status' => 'Revision Requested',
        ]);

        $response = $this->actingAs($lecturer, 'lecturer')->get('/lecturer/dashboard');

        $response->assertStatus(200);
        $response->assertSee('Revision requested');
        $response->assertSee('Sara Ali');
    }

    public function test_lecturer_dashboard_uses_newest_created_logbook_for_each_student(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Noor',
            'email' => 'noor@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);

        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '20240004',
            'name' => 'Hafiz Hamid',
            'email' => 'hafiz@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456786',
            'course' => 'ITT626',
        ]);

        $olderCreatedAt = now()->subDays(10)->setTime(8, 0);
        $latestCreatedAt = now()->subDay()->setTime(8, 0);

        $olderLogbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 4,
            'title' => 'Week 4',
            'description' => 'Older submission',
            'activity_date' => now()->addDay()->toDateString(),
            'status' => 'Approved',
        ]);
        $olderLogbook->forceFill(['created_at' => $olderCreatedAt])->save();

        $latestLogbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 5,
            'title' => 'Week 5',
            'description' => 'Newest submission',
            'activity_date' => now()->subDay()->toDateString(),
            'status' => 'Pending',
        ]);
        $latestLogbook->forceFill(['created_at' => $latestCreatedAt])->save();

        $response = $this->actingAs($lecturer, 'lecturer')->get('/lecturer/dashboard');

        $response->assertStatus(200);
        $response->assertSee($latestCreatedAt->format('d M Y'));
        $response->assertDontSee($olderCreatedAt->format('d M Y'));
    }

    public function test_student_dashboard_shows_updated_status_after_supervisor_review(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Noor',
            'email' => 'noor@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);
        $supervisor = Supervisor::create([
            'name' => 'Company Supervisor',
            'email' => 'supervisor@example.com',
            'password' => Hash::make('password123'),
            'must_change_password' => false,
        ]);

        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'matric_no' => '20240004',
            'name' => 'Hafiz Hamid',
            'email' => 'hafiz@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456786',
            'course' => 'ITT626',
        ]);

        $logbook = Logbook::create([
            'student_id' => $student->student_id,
            'week_no' => 4,
            'title' => 'Week 4',
            'description' => 'Needs approval',
            'activity_date' => now()->toDateString(),
            'status' => 'Pending',
        ]);

        $this->actingAs($supervisor, 'supervisor')
            ->post('/supervisor/logbook/'.$logbook->logbook_id.'/review', [
                'decision' => 'Validated',
            ])
            ->assertRedirect('/supervisor/dashboard');

        $this->assertDatabaseHas('logbooks', ['logbook_id' => $logbook->logbook_id, 'supervisor_status' => 'Validated']);

        $response = $this->actingAs($student, 'student')->get('/student/dashboard');

        $response->assertStatus(200);
        $response->assertSee('Validated');
    }
}
