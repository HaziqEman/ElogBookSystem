<?php

namespace App\Http\Controllers\Student;

use App\Http\Controllers\Controller;
use App\Services\StudentProfileChangeService;
use App\Services\WeekPlanner;
use Illuminate\Contracts\View\View;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class StudentProfileController extends Controller
{
    public function show(StudentProfileChangeService $service): View
    {
        $student = Auth::guard('student')->user();

        return view('student.profile.show', [
            'student' => $student,
            'pending' => $service->payload($service->pendingFor($student)),
            'latest' => $service->payload($service->latestDecidedFor($student)),
            'currentDays' => WeekPlanner::parseDays($student->working_days),
        ]);
    }

    public function requestChange(Request $request, StudentProfileChangeService $service): RedirectResponse
    {
        $student = Auth::guard('student')->user();
        $validated = $request->validate($service->validationRules());
        $changeRequest = $service->submit($student, $validated);

        if (! $changeRequest) {
            return back()->with('error', 'No changes detected.');
        }

        return back()->with('success', 'Your profile changes are pending admin approval.');
    }
}
