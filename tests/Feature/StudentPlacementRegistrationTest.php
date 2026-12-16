<?php

namespace Tests\Feature;

use App\Models\Admin;
use App\Models\Lecturer;
use App\Models\Student;
use App\Models\Supervisor;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class StudentPlacementRegistrationTest extends TestCase
{
    use RefreshDatabase;

    public function test_web_student_registration_requires_workplace_and_saves_placement_and_optional_supervisor(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Dr. Aina Rahman',
            'email' => 'aina.web@example.test',
            'password' => Hash::make('Secret123'),
            'faculty' => 'FSKM',
        ]);

        $supervisor = Supervisor::create([
            'name' => 'Encik Farid Hakim',
            'email' => 'farid@company.my',
            'password' => Hash::make('Secret123'),
            'company_name' => 'Petronas Digital Sdn Bhd',
            'position' => 'Tech Lead',
            'phone' => '019-234 5678',
            'must_change_password' => false,
        ]);

        // Missing workplace fields must fail validation and redirect back with errors.
        $this->from('/register')
            ->post('/register', [
                'role' => 'student',
                'name' => 'Alya Hassan',
                'email' => 'alya.web@example.test',
                'password' => 'Secret123',
                'password_confirmation' => 'Secret123',
                'matric_no' => '2025110501',
                'phone_no' => '0123456789',
                'course' => 'Computer Science',
                'lecturer_id' => $lecturer->lecturer_id,
            ])
            ->assertRedirect('/register')
            ->assertSessionHasErrors(['company_name', 'organization_address', 'company_phone', 'company_email']);

        $this->post('/register', [
            'role' => 'student',
            'name' => 'Alya Hassan',
            'email' => 'alya.web@example.test',
            'password' => 'Secret123',
            'password_confirmation' => 'Secret123',
            'matric_no' => '2025110501',
            'phone_no' => '0123456789',
            'course' => 'Computer Science',
            'lecturer_id' => $lecturer->lecturer_id,
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC, 50088 Kuala Lumpur',
            'company_phone' => '03-8888 1234',
            'company_email' => 'Internship@Company.My',
            'company_supervisor_name' => 'Encik Farid Hakim',
            'company_supervisor_position' => 'Tech Lead',
            'company_supervisor_phone' => '019-234 5678',
            'company_supervisor_email' => 'FARID@company.my',
        ])->assertRedirect('/student/dashboard');

        $this->assertDatabaseHas('students', [
            'email' => 'alya.web@example.test',
            'lecturer_id' => $lecturer->lecturer_id,
            'supervisor_id' => $supervisor->supervisor_id,
            'company_name' => 'Petronas Digital Sdn Bhd',
            'organization_address' => 'Tower 1, KLCC, 50088 Kuala Lumpur',
            'company_phone' => '03-8888 1234',
            'company_email' => 'internship@company.my',
            'company_supervisor_name' => 'Encik Farid Hakim',
            'company_supervisor_position' => 'Tech Lead',
            'company_supervisor_phone' => '019-234 5678',
            'company_supervisor_email' => 'farid@company.my',
        ]);
    }

    public function test_admin_can_create_and_update_student_with_workplace_and_optional_supervisor(): void
    {
        $admin = Admin::create([
            'name' => 'System Admin',
            'email' => 'admin.place@example.test',
            'password' => Hash::make('Secret123'),
        ]);

        $lecturer = Lecturer::create([
            'name' => 'Dr. Azman',
            'email' => 'azman.admin@example.test',
            'password' => Hash::make('Secret123'),
            'faculty' => 'Computing',
        ]);

        $supervisor = Supervisor::create([
            'name' => 'Puan Sara',
            'email' => 'sara@hostcorp.my',
            'password' => Hash::make('Secret123'),
            'company_name' => 'HostCorp Sdn Bhd',
            'position' => 'Engineering Manager',
            'phone' => '017-555 8899',
            'must_change_password' => false,
        ]);

        $this->actingAs($admin, 'admin')
            ->post('/admin/students', [
                'matric_no' => '2025220101',
                'name' => 'Harith Zainal',
                'email' => 'harith.admin@example.test',
                'password' => 'Secret123',
                'phone_no' => '0112233445',
                'course' => 'Software Engineering',
                'lecturer_id' => $lecturer->lecturer_id,
                'department' => 'Platform Team',
                'company_name' => 'HostCorp Sdn Bhd',
                'organization_address' => 'Level 9, Bangsar South, KL',
                'company_phone' => '03-2222 3344',
                'company_email' => 'hr@hostcorp.my',
                'company_supervisor_name' => 'Puan Sara',
                'company_supervisor_position' => 'Engineering Manager',
                'company_supervisor_phone' => '017-555 8899',
                'company_supervisor_email' => 'sara@hostcorp.my',
            ])
            ->assertRedirect('/admin/students');

        $student = Student::where('email', 'harith.admin@example.test')->firstOrFail();

        $this->assertSame($supervisor->supervisor_id, (int) $student->supervisor_id);
        $this->assertSame('HostCorp Sdn Bhd', $student->company_name);
        $this->assertSame('03-2222 3344', $student->company_phone);
        $this->assertSame('hr@hostcorp.my', $student->company_email);
        $this->assertSame('Puan Sara', $student->company_supervisor_name);

        $this->actingAs($admin, 'admin')
            ->put("/admin/students/{$student->student_id}", [
                'name' => 'Harith Zainal Updated',
                'phone_no' => '0112233445',
                'course' => 'Software Engineering',
                'lecturer_id' => $lecturer->lecturer_id,
                'supervisor_id' => '',
                'department' => 'Cloud Ops',
                'company_name' => 'HostCorp Cloud Sdn Bhd',
                'organization_address' => 'Level 12, Bangsar South, KL',
                'company_phone' => '03-9999 0000',
                'company_email' => 'cloud@hostcorp.my',
                'company_supervisor_name' => 'Encik Amir',
                'company_supervisor_position' => 'Cloud Architect',
                'company_supervisor_phone' => '018-777 6655',
                'company_supervisor_email' => '',
            ])
            ->assertRedirect('/admin/students');

        $this->assertDatabaseHas('students', [
            'student_id' => $student->student_id,
            'name' => 'Harith Zainal Updated',
            'department' => 'Cloud Ops',
            'company_name' => 'HostCorp Cloud Sdn Bhd',
            'organization_address' => 'Level 12, Bangsar South, KL',
            'company_phone' => '03-9999 0000',
            'company_email' => 'cloud@hostcorp.my',
            'company_supervisor_name' => 'Encik Amir',
            'company_supervisor_position' => 'Cloud Architect',
            'company_supervisor_phone' => '018-777 6655',
            'company_supervisor_email' => null,
        ]);
    }
}
