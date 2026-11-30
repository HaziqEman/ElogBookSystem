<?php

namespace App\Http\Controllers\Lecturer;

use App\Http\Controllers\Controller;
use App\Models\Attendance;
use App\Services\LecturerBriefService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Auth;
use Illuminate\View\View;

class LecturerController extends Controller
{
    public function brief(): JsonResponse
    {
        $lecturer = Auth::guard('lecturer')->user();
        $now = Carbon::now(Attendance::TIMEZONE);
        $items = (new LecturerBriefService($lecturer, $now))->items();

        return response()
            ->json(['today' => $now->toDateString(), 'items' => $items])
            ->header('Cache-Control', 'no-store');
    }

    public function dashboard(): View
    {
        return view('lecturer.dashboard');
    }
}
