<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Student;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\PersonalAccessToken;

class MobileAuthController extends Controller
{
    public function login(Request $request): JsonResponse
    {
        $credentials = $request->validate([
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string'],
        ]);

        $student = Student::where('email', trim($credentials['email']))->first();

        if (! $student || ! Hash::check($credentials['password'], $student->getAuthPassword())) {
            return response()->json(['message' => 'Invalid email or password.'], 401);
        }

        $token = $student->createToken('mobile', ['mobile'])->plainTextToken;

        return response()->json([
            'token' => $token,
            'student' => $this->studentPayload($student),
        ]);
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
