<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\StudentProfileChangeRequest;
use App\Services\StudentProfileChangeService;
use Illuminate\Contracts\View\View;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class AdminProfileChangeController extends Controller
{
    public function index(Request $request, StudentProfileChangeService $service): View
    {
        $status = (string) $request->query('status', 'pending');
        if (! in_array($status, ['pending', 'approved', 'rejected', 'all'], true)) {
            $status = 'pending';
        }

        $query = StudentProfileChangeRequest::with('student')->latest('id');
        if ($status !== 'all') {
            $query->where('status', $status);
        }

        $counts = [
            'pending' => StudentProfileChangeRequest::where('status', 'pending')->count(),
            'approved' => StudentProfileChangeRequest::where('status', 'approved')->count(),
            'rejected' => StudentProfileChangeRequest::where('status', 'rejected')->count(),
            'all' => StudentProfileChangeRequest::count(),
        ];

        $requests = $query->limit(100)->get()->map(function (StudentProfileChangeRequest $item) use ($service) {
            return [
                'model' => $item,
                'payload' => $service->payload($item),
            ];
        });

        return view('admin.profile-requests.index', [
            'requests' => $requests,
            'status' => $status,
            'counts' => $counts,
        ]);
    }

    public function approve(int $id, StudentProfileChangeService $service): RedirectResponse
    {
        $changeRequest = StudentProfileChangeRequest::where('status', 'pending')->findOrFail($id);
        $student = $service->approve($changeRequest, Auth::guard('admin')->user());

        return back()->with('success', 'Changes confirmed for '.$student->name.'.');
    }

    public function reject(Request $request, int $id, StudentProfileChangeService $service): RedirectResponse
    {
        $data = $request->validate(['admin_note' => 'nullable|string|max:500']);
        $changeRequest = StudentProfileChangeRequest::with('student')->where('status', 'pending')->findOrFail($id);
        $service->reject($changeRequest, Auth::guard('admin')->user(), $data['admin_note'] ?? null);

        return back()->with('success', 'Changes declined for '.($changeRequest->student->name ?? 'student').'.');
    }
}
