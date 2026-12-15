<?php

namespace App\Http\Middleware;

use App\Models\Student;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Symfony\Component\HttpFoundation\Response;

class BindMobileStudentGuard
{
    public function handle(Request $request, Closure $next): Response
    {
        $student = $request->user();

        if (! $student instanceof Student) {
            return response()->json(['message' => 'A student account is required.'], 403);
        }

        $guard = Auth::guard('student');
        $guard->setUser($student);

        try {
            return $next($request);
        } finally {
            $guard->forgetUser();
        }
    }
}
