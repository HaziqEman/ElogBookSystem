<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Lecturer;
use App\Models\Student;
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

        $student = Student::create([
            'name' => trim($data['name']),
            'email' => $email,
            'password' => Hash::make($data['password']),
            'matric_no' => trim($data['matric_no']),
            'phone_no' => $phoneNo !== '' ? $phoneNo : 'N/A',
            'course' => $course !== '' ? $course : 'Unknown',
            'lecturer_id' => (int) $lecturerId,
        ]);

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
            'course' => $student->course,
            'internship_role' => $student->internship_role,
            'internship_start' => $student->internship_start?->toDateString(),
            'internship_weeks' => $student->internship_weeks,
            'lecturer' => $student->lecturer?->name,
            'supervisor' => $student->supervisor?->name,
            'university' => $student->university?->name,
        ];
    }
}
