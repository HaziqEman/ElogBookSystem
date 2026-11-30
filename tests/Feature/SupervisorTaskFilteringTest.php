<?php

namespace Tests\Feature;

use App\Livewire\Supervisor\DashboardTasks as LivewireSupervisorDashboardTasks;
use App\Models\Attendance;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Student;
use App\Models\Supervisor;
use App\Models\Todo;
use App\Models\WeekSubmission;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Livewire\Livewire;
use Tests\TestCase;

class SupervisorTaskFilteringTest extends TestCase
{
    use RefreshDatabase;

    private Supervisor $supervisor;

    private Student $student;

    protected function setUp(): void
    {
        parent::setUp();

        $lecturer = Lecturer::create([
            'name' => 'Test Lecturer',
            'email' => 'lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Computer Science',
        ]);
        $this->supervisor = Supervisor::create([
            'name' => 'Test Supervisor',
            'email' => 'supervisor@example.test',
            'password' => Hash::make('password'),
            'must_change_password' => false,
        ]);
        $this->student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $this->supervisor->supervisor_id,
            'matric_no' => 'STU001',
            'name' => 'Test Student',
            'email' => 'student@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
        ]);
    }

    public function test_task_page_filters_open_overdue_and_done_separately(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE);
        $this->createTask('Current task', $today->copy()->addDay()->toDateString());
        $this->createTask('Overdue task', $today->copy()->subDay()->toDateString());
        $this->createTask('Completed task', $today->copy()->subDay()->toDateString(), true);

        $this->actingAs($this->supervisor, 'supervisor')
            ->get(route('supervisor.tasks.index', ['filter' => 'open']))
            ->assertOk()
            ->assertSee('Current task')
            ->assertDontSee('Overdue task')
            ->assertDontSee('Completed task')
            ->assertSee('data-live-nav', false)
            ->assertSee('Updating tasks...')
            ->assertSee('x-bind:aria-busy="loading.toString()"', false)
            ->assertSee('#task-list nav a', false);

        $this->get(route('supervisor.tasks.index', ['filter' => 'overdue']))
            ->assertOk()
            ->assertSee('Overdue task')
            ->assertDontSee('Current task')
            ->assertDontSee('Completed task');

        $this->get(route('supervisor.tasks.index', ['filter' => 'done']))
            ->assertOk()
            ->assertSee('Completed task')
            ->assertDontSee('Current task')
            ->assertDontSee('Overdue task');
    }

    public function test_dashboard_task_tiles_filter_the_preview_to_the_selected_status(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE);
        $this->createTask('Current task', $today->copy()->addDay()->toDateString());
        $this->createTask('Overdue task', $today->copy()->subDays(4)->toDateString());
        $this->createTask('Overdue task two', $today->copy()->subDays(3)->toDateString());
        $this->createTask('Overdue task three', $today->copy()->subDays(2)->toDateString());
        $this->createTask('Overdue task four', $today->copy()->subDay()->toDateString());
        $this->createTask('Completed task', $today->copy()->subDay()->toDateString(), true);

        $this->actingAs($this->supervisor, 'supervisor')
            ->get(route('supervisor.dashboard'))
            ->assertOk()
            ->assertSee('Overdue task')
            ->assertSee('Overdue task two')
            ->assertSee('Overdue task three')
            ->assertDontSee('Overdue task four')
            ->assertSee('Current task')
            ->assertSee('Completed task')
            ->assertSee('data-task-filter="overdue"', false)
            ->assertSee('task_filter=overdue', false);

        $this->get(route('supervisor.dashboard', ['task_filter' => 'open']))
            ->assertOk()
            ->assertSee('Current task')
            ->assertSee('data-task-filter="open"', false);

        $this->get(route('supervisor.dashboard', ['task_filter' => 'overdue']))
            ->assertOk()
            ->assertSee('Overdue task')
            ->assertSee('data-task-filter="overdue"', false);

        $this->get(route('supervisor.dashboard', ['task_filter' => 'done']))
            ->assertOk()
            ->assertSee('Completed task')
            ->assertSee('data-task-filter="done"', false);
    }

    public function test_dashboard_defaults_to_open_when_no_tasks_are_overdue(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE);
        $this->createTask('Current only task', $today->copy()->addDay()->toDateString());

        $this->actingAs($this->supervisor, 'supervisor')
            ->get(route('supervisor.dashboard'))
            ->assertOk()
            ->assertSee('Current only task')
            ->assertSee('data-task-filter="open"', false);
    }

    public function test_supervisor_task_filters_refresh_only_the_livewire_card(): void
    {
        $today = Carbon::now(Attendance::TIMEZONE);
        $this->createTask('Current task', $today->copy()->addDay()->toDateString());
        $this->createTask('Overdue task', $today->copy()->subDay()->toDateString());
        $this->createTask('Completed task', $today->copy()->subDay()->toDateString(), true);

        $this->actingAs($this->supervisor, 'supervisor');

        Livewire::test(LivewireSupervisorDashboardTasks::class)
            ->assertSet('taskFilter', 'overdue')
            ->assertSee('Overdue task')
            ->assertDontSee('Review queue')
            ->assertSee('x-bind:aria-label="refreshing ? \'Refreshing tasks\' : \'Refresh tasks\'"', false)
            ->assertSee('await this.$wire.refreshTasks(this.activeFilter)', false)
            ->assertSee('x-on:click.prevent="setFilter(\'open\')"', false)
            ->assertDontSee('wire:click=', false)
            ->call('refreshTasks', 'open')
            ->assertSet('taskFilter', 'open')
            ->assertSee('Current task')
            ->assertDispatched('supervisor-task-card-refreshed')
            ->assertDontSee('Review queue')
            ->call('refreshTasks', 'done')
            ->assertSet('taskFilter', 'done')
            ->assertSee('Completed task')
            ->assertDontSee('Review queue');
    }

    public function test_dashboard_shows_an_animated_filterable_review_queue_with_quick_preview(): void
    {
        $now = Carbon::now(Attendance::TIMEZONE);
        WeekSubmission::create([
            'student_id' => $this->student->student_id,
            'week_no' => 1,
            'sent_at' => $now->copy()->subDays(9),
        ]);
        WeekSubmission::create([
            'student_id' => $this->student->student_id,
            'week_no' => 2,
            'sent_at' => $now->copy()->subDays(8),
        ]);
        $activityDate = $now->copy()->startOfWeek()->addDay()->toDateString();
        Logbook::create([
            'student_id' => $this->student->student_id,
            'week_no' => 1,
            'title' => 'Pending dashboard entry',
            'description' => 'Preview details for a pending entry.',
            'activity_date' => $activityDate,
            'status' => 'Pending',
            'supervisor_status' => null,
        ]);
        Logbook::create([
            'student_id' => $this->student->student_id,
            'week_no' => 1,
            'title' => 'Second pending entry',
            'description' => 'Another pending entry for the oldest waiting week.',
            'activity_date' => $activityDate,
            'status' => 'Pending',
            'supervisor_status' => null,
        ]);
        Logbook::create([
            'student_id' => $this->student->student_id,
            'week_no' => 2,
            'title' => 'Pending entry in week two',
            'description' => 'Pending entry in the second waiting week.',
            'activity_date' => $activityDate,
            'status' => 'Pending',
            'supervisor_status' => null,
        ]);
        Logbook::create([
            'student_id' => $this->student->student_id,
            'week_no' => 2,
            'title' => 'Validated dashboard entry',
            'description' => 'Validated entry for the review progress chart.',
            'activity_date' => $activityDate,
            'status' => 'Approved',
            'supervisor_status' => Logbook::SUPERVISOR_STATUS_VALIDATED,
        ]);

        $response = $this->actingAs($this->supervisor, 'supervisor')
            ->get(route('supervisor.dashboard'))
            ->assertOk()
            ->assertSee('Review queue')
            ->assertDontSee('Student progress')
            ->assertSee('data-kpi-filter="waiting"', false)
            ->assertSee('data-kpi-filter="validated"', false)
            ->assertSee('data-queue-row', false)
            ->assertSee('data-queue-preview', false)
            ->assertSee('Pending dashboard entry')
            ->assertSee('Select a student row for a quick preview')
            ->assertSee('Weeks waiting')
            ->assertSee('Pending entries')
            ->assertSee('aria-modal="true"', false)
            ->assertSee('View')
            ->assertSee('Quick preview')
            ->assertSee('1/4 validated')
            ->assertSee('25%');

        preg_match('/data-queue-preview="([^"]+)"/', $response->getContent(), $previewMatch);
        $this->assertNotEmpty($previewMatch[1] ?? null);
        $preview = json_decode(html_entity_decode($previewMatch[1], ENT_QUOTES | ENT_HTML5), true);

        $this->assertSame(2, $preview['weeksWaiting']);
        $this->assertSame(3, $preview['pending']);
        $this->assertSame(1, $preview['validated']);
        $this->assertSame(4, $preview['total']);
        $this->assertSame(2, count($preview['entries']));
        $previewTitles = array_column($preview['entries'], 'title');
        sort($previewTitles);
        $this->assertSame(['Pending dashboard entry', 'Second pending entry'], $previewTitles);
    }

    private function createTask(string $title, ?string $dueDate, bool $isDone = false): Todo
    {
        return Todo::create([
            'student_id' => $this->student->student_id,
            'supervisor_id' => $this->supervisor->supervisor_id,
            'title' => $title,
            'due_date' => $dueDate,
            'is_done' => $isDone,
        ]);
    }
}
