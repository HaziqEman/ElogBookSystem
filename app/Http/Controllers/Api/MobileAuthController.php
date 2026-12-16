<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Lecturer;
use App\Models\Student;
use App\Models\Supervisor;
use App\Services\WeekPlanner;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Laravel\Sanctum\PersonalAccessToken;

class MobileAuthController extends Controller
{
    public function login(Request $request): JsonResponse
    {
        $credentials = $request->validate([
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string'],
        ]);

        $email = strtolower(trim($credentials['email']));
        $student = Student::whereRaw('lower(email) = ?', [$email])->first();

        if (! $student || ! Hash::check($credentials['password'], $student->getAuthPassword())) {
            return response()->json(['message' => 'Invalid email or password.'], 401);
        }

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        return response()->json([
            'token' => $token,
            'student' => $this->studentPayload($student),
        ]);
    }

    public function lecturers(): JsonResponse
    {
        $lecturers = Lecturer::orderBy('name')
            ->get(['lecturer_id', 'name', 'faculty'])
            ->map(fn (Lecturer $lecturer) => [
                'id' => (int) $lecturer->lecturer_id,
                'name' => $lecturer->name,
                'faculty' => $lecturer->faculty,
            ])
            ->values();

        return response()->json(['lecturers' => $lecturers]);
    }

    public function register(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string', 'min:6', 'confirmed'],
            'matric_no' => ['required', 'string', 'max:255'],
            'phone_no' => ['nullable', 'string', 'max:50'],
            'course' => ['nullable', 'string', 'max:255'],
            'lecturer_id' => ['nullable', 'integer', 'exists:lecturers,lecturer_id'],
            'company_name' => ['required', 'string', 'max:255'],
            'organization_address' => ['required', 'string', 'max:500'],
            'company_phone' => ['required', 'string', 'max:50'],
            'company_email' => ['required', 'email', 'max:255'],
            'company_supervisor_name' => ['nullable', 'string', 'max:255'],
            'company_supervisor_position' => ['nullable', 'string', 'max:255'],
            'company_supervisor_phone' => ['nullable', 'string', 'max:50'],
            'company_supervisor_email' => ['nullable', 'email', 'max:255'],
            'internship_start' => ['nullable', 'date', 'after_or_equal:2020-01-01', 'before_or_equal:2100-12-31'],
            'internship_weeks' => ['nullable', 'integer', 'between:1,52'],
            'working_days' => ['nullable', 'array'],
            'working_days.*' => ['integer', 'between:1,7'],
        ]);

        $email = strtolower(trim($data['email']));
        if ($this->emailInUse($email)) {
            $message = 'This email is already used by another account.';

            return response()->json([
                'message' => $message,
                'errors' => ['email' => [$message]],
            ], 422);
        }

        $lecturerId = $data['lecturer_id'] ?? Lecturer::orderBy('lecturer_id')->value('lecturer_id');
        if (! $lecturerId) {
            $message = 'A lecturer must be available or selected before registering a student.';

            return response()->json([
                'message' => $message,
                'errors' => ['lecturer_id' => [$message]],
            ], 422);
        }

        $phoneNo = trim((string) ($data['phone_no'] ?? ''));
        $course = trim((string) ($data['course'] ?? ''));
        $optionalTrim = fn (mixed $value): ?string => ($v = trim((string) ($value ?? ''))) !== '' ? $v : null;
        $svoEmail = $optionalTrim($data['company_supervisor_email'] ?? null);
        $supervisorId = $svoEmail !== null
            ? Supervisor::whereRaw('lower(email) = ?', [strtolower($svoEmail)])->value('supervisor_id')
            : null;

        $attributes = [
            'name' => trim($data['name']),
            'email' => $email,
            'password' => Hash::make($data['password']),
            'matric_no' => trim($data['matric_no']),
            'phone_no' => $phoneNo !== '' ? $phoneNo : 'N/A',
            'course' => $course !== '' ? $course : 'Unknown',
            'lecturer_id' => (int) $lecturerId,
            'supervisor_id' => $supervisorId ? (int) $supervisorId : null,
            'organization_address' => trim((string) $data['organization_address']),
        ];

        if (Schema::hasColumn('students', 'company_name')) {
            $attributes += [
                'company_name' => trim((string) $data['company_name']),
                'company_phone' => trim((string) $data['company_phone']),
                'company_email' => strtolower(trim((string) $data['company_email'])),
                'company_supervisor_name' => $optionalTrim($data['company_supervisor_name'] ?? null),
                'company_supervisor_position' => $optionalTrim($data['company_supervisor_position'] ?? null),
                'company_supervisor_phone' => $optionalTrim($data['company_supervisor_phone'] ?? null),
                'company_supervisor_email' => $svoEmail !== null ? strtolower($svoEmail) : null,
            ];
        }

        $days = collect($data['working_days'] ?? [])
            ->map(fn ($day) => (int) $day)
            ->filter(fn ($day) => $day >= 1 && $day <= 7)
            ->unique()
            ->sort()
            ->values()
            ->all();
        $workingDaysCsv = implode(',', $days ?: WeekPlanner::DEFAULT_DAYS);

        if (Schema::hasColumn('students', 'internship_start')) {
            $attributes['internship_start'] = $data['internship_start'] ?? null;
        }
        if (Schema::hasColumn('students', 'internship_weeks')) {
            $attributes['internship_weeks'] = (int) ($data['internship_weeks'] ?? 14);
        }
        if (Schema::hasColumn('students', 'working_days')) {
            $attributes['working_days'] = $workingDaysCsv;
        }
        if (Schema::hasColumn('students', 'working_schedule')) {
            $attributes['working_schedule'] = json_encode([['from' => '1970-01-01', 'days' => $workingDaysCsv]]);
        }

        $student = Student::create($attributes);

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        return response()->json([
            'token' => $token,
            'student' => $this->studentPayload($student),
        ], 201);
    }

    protected function emailInUse(string $email): bool
    {
        $normalized = strtolower(trim($email));

        foreach (['students', 'lecturers', 'admins', 'supervisors'] as $table) {
            if (Schema::hasTable($table) && DB::table($table)->whereRaw('lower(email) = ?', [$normalized])->exists()) {
                return true;
            }
        }

        return false;
    }

    public function me(Request $request): JsonResponse
    {
        $student = $request->user();
        abort_unless($student instanceof Student, 403);

        return response()->json(['student' => $this->studentPayload($student)]);
    }

    public function logout(Request $request): JsonResponse
    {
        $token = $request->user()?->currentAccessToken();

        if ($token instanceof PersonalAccessToken) {
            $token->delete();
        }

        return response()->json(['message' => 'Signed out.']);
    }

    /**
     * @return array<string, mixed>
     */
    private function studentPayload(Student $student): array
    {
        $student->loadMissing(['lecturer', 'supervisor', 'university']);

        return [
            'id' => (int) $student->student_id,
            'name' => $student->name,
            'email' => $student->email,
            'matric_no' => $student->matric_no,
            'phone_no' => $student->phone_no,
            'course' => $student->course,
            'internship_role' => $student->internship_role,
            'internship_start' => $student->internship_start?->toDateString(),
            'internship_weeks' => $student->internship_weeks,
            'working_days' => WeekPlanner::parseDays($student->working_days),
            'lecturer' => $student->lecturer?->name,
            'supervisor' => $student->supervisor?->name,
            'university' => $student->university?->name,
            'profile_photo_url' => $student->profile_photo_path
                ? (\Illuminate\Support\Str::startsWith($student->profile_photo_path, ['http://', 'https://'])
                    ? $student->profile_photo_path
                    : '/'.ltrim($student->profile_photo_path, '/'))
                : null,
            'cover_photo_url' => $student->banner_image_path
                ? (\Illuminate\Support\Str::startsWith($student->banner_image_path, ['http://', 'https://'])
                    ? $student->banner_image_path
                    : '/'.ltrim($student->banner_image_path, '/'))
                : null,
            'company_name' => $student->company_name,
            'organization_address' => $student->organization_address,
            'company_phone' => $student->company_phone,
            'company_email' => $student->company_email,
            'company_supervisor_name' => $student->company_supervisor_name,
            'company_supervisor_position' => $student->company_supervisor_position,
            'company_supervisor_phone' => $student->company_supervisor_phone,
            'company_supervisor_email' => $student->company_supervisor_email,
        ];
    }
}
