<?php

namespace Tests\Feature;

use App\Models\Admin;
use App\Models\Lecturer;
use App\Models\Student;
use App\Models\StudentProfileChangeRequest;
use App\Models\UserNotification;
use App\Services\AdminDashboardService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ProfileChangeApprovalTest extends TestCase
{
    use RefreshDatabase;

    private function createStudentAndAdmin(): array
    {
        $admin = Admin::create([
            'name' => 'System Admin',
            'email' => 'admin.profile@example.test',
            'password' => bcrypt('secret'),
        ]);

        $lecturer = Lecturer::create([
            'name' => 'Dr. Aina Rahman',
            'email' => 'aina.profile@example.test',
            'password' => bcrypt('secret'),
            'faculty' => 'Computing',
        ]);

        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => '2025110501',
            'name' => 'Alya Hassan',
            'email' => 'alya.profile@example.test',
            'password' => bcrypt('secret'),
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
            'internship_start' => '2026-10-05',
            'internship_weeks' => 14,
            'working_days' => '1,2,3,4,5',
            'company_name' => 'Old Co Sdn Bhd',
            'organization_address' => 'Kuala Lumpur',
            'company_phone' => '03-1111 2222',
            'company_email' => 'hr@oldco.test',
        ]);

        return [$student, $admin];
    }

    public function test_mobile_profile_edit_stays_pending_alerts_admin_and_confirms_on_accept(): void
    {
        [$student, $admin] = $this->createStudentAndAdmin();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->postJson('/api/mobile/profile/request-change', [
                'name' => 'Alya Hassan Updated',
                'phone_no' => '019-999 8888',
                'internship_start' => '2026-12-14',
                'internship_weeks' => 16,
                'working_days' => [1, 2, 3, 4, 5, 6],
                'company_name' => 'New Tech Sdn Bhd',
            ])
            ->assertOk()
            ->assertJsonPath('message', 'Changes submitted for admin approval.')
            ->assertJsonPath('pending_change_request.status', 'pending')
            ->assertJsonPath('pending_change_request.changes.internship_weeks', 16)
            ->assertJsonPath('pending_change_request.changes.working_days', '1,2,3,4,5,6');

        // Confirmed student profile must remain unchanged until admin accepts.
        $fresh = $student->fresh();
        $this->assertSame('Alya Hassan', $fresh->name);
        $this->assertSame(14, $fresh->internship_weeks);
        $this->assertSame('1,2,3,4,5', $fresh->working_days);

        // Mobile profile API returns pending change request banner data.
        $this->withToken($token)
            ->getJson('/api/mobile/profile')
            ->assertOk()
            ->assertJsonPath('pending_change_request.status', 'pending')
            ->assertJsonPath('student.name', 'Alya Hassan');

        // Admin receives UserNotification + Dashboard Needs Attention alert.
        $this->assertDatabaseHas('user_notifications', [
            'recipient_type' => Admin::class,
            'recipient_id' => $admin->admin_id,
            'type' => 'profile_change',
            'url' => '/admin/profile-requests',
        ]);

        $this->actingAs($admin, 'admin');
        $dashboard = app(AdminDashboardService::class)->dashboardData();
        $this->assertContains('Student profile changes pending', array_column($dashboard['attention'], 'title'));

        $this->get('/admin/profile-requests')
            ->assertOk()
            ->assertSee('Alya Hassan')
            ->assertSee('New Tech Sdn Bhd')
            ->assertSee('Mon, Tue, Wed, Thu, Fri, Sat');

        $changeRequest = StudentProfileChangeRequest::firstOrFail();

        // Admin confirms changes.
        $this->post('/admin/profile-requests/'.$changeRequest->id.'/approve')
            ->assertRedirect();

        $confirmed = $student->fresh();
        $this->assertSame('Alya Hassan Updated', $confirmed->name);
        $this->assertSame('019-999 8888', $confirmed->phone_no);
        $this->assertSame('2026-12-14', $confirmed->internship_start?->toDateString());
        $this->assertSame(16, $confirmed->internship_weeks);
        $this->assertSame('1,2,3,4,5,6', $confirmed->working_days);
        $this->assertSame('New Tech Sdn Bhd', $confirmed->company_name);

        $this->assertSame('approved', $changeRequest->fresh()->status);

        // Student receives approval notification + planner updates immediately.
        $this->assertTrue(
            UserNotification::where('recipient_type', Student::class)
                ->where('recipient_id', $student->student_id)
                ->where('title', 'Profile changes approved')
                ->exists()
        );

        \Illuminate\Support\Facades\Auth::forgetGuards();

        $this->withToken($token)
            ->getJson('/api/mobile/logbook/planner')
            ->assertOk()
            ->assertJsonPath('start_date', '2026-12-14')
            ->assertJsonPath('total_weeks', 16)
            ->assertJsonPath('working_days', [1, 2, 3, 4, 5, 6]);
    }

    public function test_admin_decline_keeps_student_profile_unchanged_and_notifies_student(): void
    {
        [$student, $admin] = $this->createStudentAndAdmin();
        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        $this->withToken($token)
            ->postJson('/api/mobile/profile/request-change', [
                'company_name' => 'Wrong Co',
            ])
            ->assertOk();

        $changeRequest = StudentProfileChangeRequest::firstOrFail();

        $this->actingAs($admin, 'admin')
            ->post('/admin/profile-requests/'.$changeRequest->id.'/reject', [
                'admin_note' => 'Please verify company SSM name.',
            ])
            ->assertRedirect();

        $this->assertSame('Old Co Sdn Bhd', $student->fresh()->company_name);
        $this->assertSame('rejected', $changeRequest->fresh()->status);

        $this->withToken($token)
            ->getJson('/api/mobile/profile')
            ->assertOk()
            ->assertJsonPath('pending_change_request', null)
            ->assertJsonPath('latest_change_request.status', 'rejected')
            ->assertJsonPath('latest_change_request.admin_note', 'Please verify company SSM name.');
    }

    public function test_web_student_profile_edit_submits_pending_request(): void
    {
        [$student] = $this->createStudentAndAdmin();

        $this->actingAs($student, 'student')
            ->get('/student/profile')
            ->assertOk()
            ->assertSee('Submit changes for approval');

        $this->actingAs($student, 'student')
            ->post('/student/profile/request-change', [
                'name' => 'Alya Web Edit',
                'internship_weeks' => 18,
                'working_days' => [1, 2, 3, 4, 5, 6],
            ])
            ->assertRedirect();

        $this->assertSame('Alya Hassan', $student->fresh()->name);
        $this->assertDatabaseHas('student_profile_change_requests', [
            'student_id' => $student->student_id,
            'status' => 'pending',
        ]);

        $this->actingAs($student, 'student')
            ->get('/student/profile')
            ->assertOk()
            ->assertSee('Pending admin approval')
            ->assertSee('Alya Web Edit');
    }
}
