<?php

use App\Http\Controllers\Admin\AdminController;
use App\Http\Controllers\Admin\AdminLecturerController;
use App\Http\Controllers\Admin\AdminLecturerImportController;
use App\Http\Controllers\Admin\AdminProfileChangeController;
use App\Http\Controllers\Admin\AdminStudentController;
use App\Http\Controllers\Admin\AdminStudentImportController;
use App\Http\Controllers\Admin\AdminSupervisorController;
use App\Http\Controllers\Admin\AdminSupervisorRubricController;
use App\Http\Controllers\Admin\AdminUniversityController;
use App\Http\Controllers\Admin\ReportsController;
use App\Http\Controllers\AttendanceMcController;
use App\Http\Controllers\AuthController;
use App\Http\Controllers\ChatController;
use App\Http\Controllers\CronController;
use App\Http\Controllers\EntryCheckController;
use App\Http\Controllers\EvaluationViewController;
use App\Http\Controllers\Lecturer\LecturerController;
use App\Http\Controllers\Lecturer\LecturerMessageController;
use App\Http\Controllers\Lecturer\LecturerStudentController;
use App\Http\Controllers\LogbookPdfController;
use App\Http\Controllers\MessageDeleteController;
use App\Http\Controllers\NotificationController;
use App\Http\Controllers\Student\LogbookController;
use App\Http\Controllers\Student\StudentAttendanceController;
use App\Http\Controllers\Student\StudentCalendarController;
use App\Http\Controllers\Student\StudentDashboardController;
use App\Http\Controllers\Student\StudentLogbookEditController;
use App\Http\Controllers\Student\StudentMessageController;
use App\Http\Controllers\Student\StudentProfileController;
use App\Http\Controllers\Student\StudentReminderController;
use App\Http\Controllers\Student\StudentScheduleController;
use App\Http\Controllers\Student\StudentTodoController;
use App\Http\Controllers\Student\StudentUniversityController;
use App\Http\Controllers\Supervisor\SupervisorController;
use App\Http\Controllers\Supervisor\SupervisorEvaluationController;
use App\Http\Controllers\Supervisor\SupervisorMessageController;
use App\Http\Controllers\Supervisor\SupervisorReviewController;
use App\Http\Controllers\Supervisor\SupervisorTaskController;
use App\Http\Controllers\Supervisor\SupervisorWeekController;
use App\Http\Middleware\EnsureSupervisorPasswordChanged;
use App\Http\Middleware\LimitAiHelp;
use Illuminate\Support\Facades\Route;

// Home Page
Route::get('/', function () {
    return view('auth.login');
})->name('login.home');

Route::get('/login', fn() => redirect()->route('login.home'))->name('login');

Route::post('/login', [AuthController::class, 'login'])
    ->middleware('throttle:10,1')
    ->name('login.store');

// Registration
Route::get('/register', [AuthController::class, 'showRegister'])->name('register');
Route::post('/register', [AuthController::class, 'register'])->name('register.store');

Route::post('/logout', [AuthController::class, 'logout'])->name('logout');

Route::get('/module/{role}', [AuthController::class, 'switchModule'])->name('module.switch');

Route::middleware('auth:student')->group(function () {
    Route::post('/student/logbook/ai-help', [LogbookController::class, 'aiHelp'])->middleware(['throttle:5,1', LimitAiHelp::class]);
    Route::get('/student/dashboard', [StudentDashboardController::class, 'index']);
    Route::get('/student/logbooks', [StudentDashboardController::class, 'logbooks']);
    Route::get('/student/logbooks/pdf', [LogbookPdfController::class, 'student'])->name('student.logbooks.pdf');
    Route::post('/logbook/check', EntryCheckController::class)
        ->middleware('throttle:20,1')
        ->name('logbook.check');
    Route::post('/student/logbook/store', [LogbookController::class, 'store']);
    Route::get('/student/logbook/edit/{id}', [StudentLogbookEditController::class, 'edit'])->whereNumber('id');
    Route::post('/student/logbook/update/{id}', [StudentLogbookEditController::class, 'update'])->whereNumber('id');
    Route::post('/student/logbook/{logbook}/attachments/{attachment}/delete', [StudentLogbookEditController::class, 'destroyAttachment'])
        ->whereNumber(['logbook', 'attachment']);
    Route::delete('/student/logbook/{id}', [LogbookController::class, 'destroy'])
        ->whereNumber('id')
        ->name('student.logbook.destroy');
    Route::redirect('/student/feedback', '/student/logbooks');

    Route::get('/student/calendar', [StudentCalendarController::class, 'index']);
    Route::post('/student/calendar/daily-notes', [StudentCalendarController::class, 'saveDailyNote']);
    Route::delete('/student/calendar/daily-note-images', [StudentCalendarController::class, 'deleteDailyNoteImages']);
    Route::delete('/student/calendar/daily-note-images/{image}', [StudentCalendarController::class, 'deleteDailyNoteImage'])
        ->whereNumber('image');

    Route::get('/student/attendance', [StudentAttendanceController::class, 'index']);
    Route::post('/student/attendance/clock-in', [StudentAttendanceController::class, 'clockIn']);
    Route::post('/student/attendance/clock-out', [StudentAttendanceController::class, 'clockOut']);
    Route::post('/student/attendance/reset-today', [StudentAttendanceController::class, 'resetToday']);
    Route::post('/student/attendance/day-off', [StudentAttendanceController::class, 'dayOff']);
    Route::post('/student/attendance/day-off/{id}/cancel', [StudentAttendanceController::class, 'cancelDayOff'])->whereNumber('id');

    Route::post('/student/todos', [StudentTodoController::class, 'store']);
    Route::post('/student/todos/{id}/toggle', [StudentTodoController::class, 'toggle'])->whereNumber('id');
    Route::delete('/student/todos/{id}', [StudentTodoController::class, 'destroy'])->whereNumber('id');

    Route::get('/student/messages', [StudentMessageController::class, 'index'])->name('student.messages.index');
    Route::post('/student/messages', [StudentMessageController::class, 'store'])->name('student.messages.store');
    Route::get('/student/messages/supervisor', [StudentMessageController::class, 'supervisorIndex'])->name('student.messages.supervisor');
    Route::post('/student/messages/supervisor', [StudentMessageController::class, 'supervisorStore'])->name('student.messages.supervisor.store');

    Route::get('/student/dashboard/reminders', [StudentReminderController::class, 'index']);
    Route::post('/student/dashboard/working-days', [StudentScheduleController::class, 'update']);

    Route::post('/student/university', [StudentUniversityController::class, 'update'])->middleware('throttle:10,1');
    Route::get('/student/university/search', [StudentUniversityController::class, 'search'])->middleware('throttle:30,1');

    Route::get('/student/profile', [StudentProfileController::class, 'show'])->name('student.profile');
    Route::post('/student/profile/request-change', [StudentProfileController::class, 'requestChange'])->name('student.profile.request');
});

Route::middleware('auth:lecturer')->group(function () {
    Route::get('/lecturer/dashboard', [LecturerController::class, 'dashboard']);
    Route::get('/lecturer/dashboard/brief', [LecturerController::class, 'brief'])->name('lecturer.dashboard.brief');
    Route::get('/lecturer/evaluations', [EvaluationViewController::class, 'lecturerIndex']);
    Route::get('/lecturer/evaluations/{id}', [EvaluationViewController::class, 'lecturerShow'])->whereNumber('id');
    Route::get('/lecturer/students/{id}', [LecturerStudentController::class, 'show'])->whereNumber('id');
    Route::post('/lecturer/students/{id}/weeks/{week}/summary', [LecturerStudentController::class, 'summary'])
        ->whereNumber(['id', 'week'])->middleware('throttle:8,1')->name('lecturer.weeks.summary');
    Route::post('/lecturer/students/{id}/weeks/{week}/clarification-draft', [LecturerStudentController::class, 'clarificationDraft'])
        ->whereNumber(['id', 'week'])->name('lecturer.weeks.clarification-draft');
    Route::get('/lecturer/students/{id}/logbooks/pdf', [LogbookPdfController::class, 'lecturer'])->whereNumber('id')->name('lecturer.student.logbooks.pdf');
    Route::get('/lecturer/students/{id}/message', [LecturerStudentController::class, 'message'])->whereNumber('id');
    Route::redirect('/lecturer/logbook', '/lecturer/dashboard');
    Route::get('/lecturer/logbook/{id}', [LecturerStudentController::class, 'entry'])->whereNumber('id');
    Route::get('/lecturer/messages', [LecturerMessageController::class, 'index'])->name('lecturer.messages.index');
    Route::get('/lecturer/messages/{conversation}', [LecturerMessageController::class, 'show'])->name('lecturer.messages.show');
    Route::post('/lecturer/messages/{conversation}', [LecturerMessageController::class, 'store'])->name('lecturer.messages.store');
    Route::post('/lecturer/students/{id}/message', [LecturerMessageController::class, 'sendDashboardMessage'])
        ->whereNumber('id')->middleware('throttle:20,1')->name('lecturer.students.message');
    Route::post('/lecturer/messages/{conversation}/clarification', [LecturerMessageController::class, 'sendClarification'])
        ->whereNumber('conversation')->middleware('throttle:20,1')->name('lecturer.messages.clarification');
});

// Company supervisor: the password page must stay reachable while the password is still temporary.
Route::middleware('auth:supervisor')->group(function () {
    Route::get('/supervisor/password', [SupervisorController::class, 'showPassword']);
    Route::post('/supervisor/password', [SupervisorController::class, 'updatePassword']);
});

Route::middleware(['auth:supervisor', EnsureSupervisorPasswordChanged::class])->group(function () {
    Route::get('/supervisor/dashboard', [SupervisorController::class, 'dashboard'])->name('supervisor.dashboard');
    Route::get('/supervisor/logbook', [SupervisorReviewController::class, 'next'])->name('supervisor.logbook.next');

    // Weekly batches: one page per student and week, with the AI summary and one-submit review.
    Route::get('/supervisor/weeks/next', [SupervisorWeekController::class, 'next'])->name('supervisor.weeks.next');
    Route::get('/supervisor/students/{id}', [SupervisorWeekController::class, 'show'])->whereNumber('id')->name('supervisor.students.show');
    Route::get('/supervisor/students/{id}/evaluation', [SupervisorEvaluationController::class, 'show'])->whereNumber('id')->name('supervisor.evaluation.show');
    Route::post('/supervisor/students/{id}/evaluation', [SupervisorEvaluationController::class, 'store'])->whereNumber('id')->name('supervisor.evaluation.store');
    Route::get('/supervisor/students/{id}/logbooks/pdf', [LogbookPdfController::class, 'supervisor'])->whereNumber('id')->name('supervisor.student.logbooks.pdf');
    Route::post('/supervisor/students/{id}/weeks/{week}/summary', [SupervisorWeekController::class, 'summary'])->whereNumber(['id', 'week'])->middleware('throttle:8,1')->name('supervisor.weeks.summary');
    Route::post('/supervisor/students/{id}/weeks/{week}/review', [SupervisorWeekController::class, 'review'])->whereNumber(['id', 'week'])->name('supervisor.weeks.review');

    Route::get('/supervisor/logbook/{id}', [SupervisorReviewController::class, 'show'])->whereNumber('id')->name('supervisor.logbook.show');
    Route::post('/supervisor/logbook/{id}/review', [SupervisorReviewController::class, 'store'])->whereNumber('id')->name('supervisor.logbook.review');
    Route::get('/supervisor/messages', [SupervisorMessageController::class, 'index'])->name('supervisor.messages.index');
    Route::get('/supervisor/messages/with/{student}', [SupervisorMessageController::class, 'start'])->whereNumber('student')->name('supervisor.messages.start');
    Route::get('/supervisor/messages/{conversation}', [SupervisorMessageController::class, 'show'])->whereNumber('conversation')->name('supervisor.messages.show');
    Route::post('/supervisor/messages/{conversation}', [SupervisorMessageController::class, 'store'])->whereNumber('conversation')->name('supervisor.messages.store');
    Route::get('/supervisor/tasks', [SupervisorTaskController::class, 'index'])->name('supervisor.tasks.index');
    Route::post('/supervisor/tasks', [SupervisorTaskController::class, 'store'])->name('supervisor.tasks.store');
    Route::put('/supervisor/tasks/{id}', [SupervisorTaskController::class, 'update'])->whereNumber('id')->name('supervisor.tasks.update');
    Route::delete('/supervisor/tasks/{id}', [SupervisorTaskController::class, 'destroy'])->whereNumber('id')->name('supervisor.tasks.destroy');
});

// Chat endpoints per role. The role is part of the URL so a browser that is logged in as
// student AND lecturer (or supervisor) at the same time always acts as the portal it is on.
foreach (['student', 'lecturer', 'supervisor'] as $chatRole) {
    Route::middleware("auth:$chatRole")->prefix("chat/$chatRole")->group(function () {
        Route::post('/conversations/{conversation}/messages/{message}/delete-for-me', [MessageDeleteController::class, 'deleteForMe'])->whereNumber(['conversation', 'message']);
        Route::post('/conversations/{conversation}/messages/{message}/delete-for-everyone', [MessageDeleteController::class, 'deleteForEveryone'])->whereNumber(['conversation', 'message']);
        Route::post('/conversations/{conversation}/messages', [ChatController::class, 'store'])->whereNumber('conversation')->middleware('throttle:60,1');
        Route::get('/conversations/{conversation}/messages', [ChatController::class, 'since'])->whereNumber('conversation');
        Route::post('/conversations/{conversation}/read', [ChatController::class, 'read'])->whereNumber('conversation');
    });
}

Route::middleware('auth:student,lecturer,supervisor')->group(function () {
    Route::post('/conversations/{conversation}/messages/{message}/delete-for-me', [MessageDeleteController::class, 'deleteForMe'])->name('messages.delete.for.me');
    Route::post('/conversations/{conversation}/messages/{message}/delete-for-everyone', [MessageDeleteController::class, 'deleteForEveryone'])->name('messages.delete.for.everyone');
    Route::post('/conversations/{conversation}/messages', [ChatController::class, 'store'])
        ->whereNumber('conversation')->middleware('throttle:60,1')->name('chat.store');
    Route::get('/conversations/{conversation}/messages', [ChatController::class, 'since'])
        ->whereNumber('conversation')->name('chat.since');
    Route::post('/conversations/{conversation}/read', [ChatController::class, 'read'])
        ->whereNumber('conversation')->name('chat.read');
});

Route::middleware('auth:admin')->group(function () {
    Route::get('/admin/dashboard', [AdminController::class, 'dashboard']);
    Route::get('/admin/supervisor-rubric', [AdminSupervisorRubricController::class, 'index']);
    Route::get('/admin/supervisor-rubric/template', [AdminSupervisorRubricController::class, 'template']);
    Route::post('/admin/supervisor-rubric/import', [AdminSupervisorRubricController::class, 'import']);
    Route::get('/admin/evaluations', [EvaluationViewController::class, 'adminIndex']);
    Route::get('/admin/evaluations/{id}', [EvaluationViewController::class, 'adminShow'])->whereNumber('id');

    // Extra admin tools. These must come BEFORE the resource routes below,
    // otherwise /admin/students/export would be read as /admin/students/{id}.
    Route::get('/admin/students/export', [AdminStudentController::class, 'export']);
    Route::get('/admin/profile-requests', [AdminProfileChangeController::class, 'index']);
    Route::post('/admin/profile-requests/{id}/approve', [AdminProfileChangeController::class, 'approve'])->whereNumber('id');
    Route::post('/admin/profile-requests/{id}/reject', [AdminProfileChangeController::class, 'reject'])->whereNumber('id');
    Route::get('/admin/students/import', [AdminStudentImportController::class, 'show']);
    Route::get('/admin/students/import/template', [AdminStudentImportController::class, 'template']);
    Route::post('/admin/students/import', [AdminStudentImportController::class, 'store']);
    Route::post('/admin/students/bulk', [AdminStudentController::class, 'bulk']);
    Route::post('/admin/students/{id}/reset-password', [AdminStudentController::class, 'resetPassword'])->whereNumber('id');

    Route::get('/admin/lecturers/import', [AdminLecturerImportController::class, 'show']);
    Route::get('/admin/lecturers/import/template', [AdminLecturerImportController::class, 'template']);
    Route::post('/admin/lecturers/import', [AdminLecturerImportController::class, 'store']);
    Route::post('/admin/lecturers/bulk', [AdminLecturerController::class, 'bulk']);
    Route::post('/admin/lecturers/{id}/reset-password', [AdminLecturerController::class, 'resetPassword'])->whereNumber('id');

    Route::post('/admin/supervisors/bulk', [AdminSupervisorController::class, 'bulk']);
    Route::post('/admin/supervisors/{id}/reset-password', [AdminSupervisorController::class, 'resetPassword'])->whereNumber('id');

    Route::post('/admin/universities/{id}/verify', [AdminUniversityController::class, 'verify'])->whereNumber('id');
    Route::post('/admin/universities/{id}/merge', [AdminUniversityController::class, 'merge'])->whereNumber('id');
    Route::resource('admin/universities', AdminUniversityController::class)->except(['show']);

    Route::resource('admin/students', AdminStudentController::class);
    Route::resource('admin/lecturers', AdminLecturerController::class);
    Route::resource('admin/supervisors', AdminSupervisorController::class);
    Route::get('/admin/reports', [ReportsController::class, 'index']);
    Route::get('/admin/reports/export/excel', [ReportsController::class, 'exportExcel']);
    Route::get('/admin/reports/export/pdf', [ReportsController::class, 'exportPdf']);
    Route::get('/admin/reports/export/dashboard', [ReportsController::class, 'exportDashboard']);
    Route::get('/admin/reports/export/csv/{type}', [ReportsController::class, 'exportCsv'])->whereIn('type', ['progress', 'marks', 'weekly', 'attention', 'lecturers', 'supervisors', 'companies']);
});

// Notifications for students, lecturers and company supervisors.
foreach (['student', 'lecturer', 'supervisor'] as $notificationRole) {
    $guards = $notificationRole === 'supervisor'
        ? ['auth:supervisor', EnsureSupervisorPasswordChanged::class]
        : ['auth:' . $notificationRole];

    Route::middleware($guards)->group(function () use ($notificationRole) {
        Route::get("/{$notificationRole}/notifications", [NotificationController::class, 'index']);
        Route::get("/{$notificationRole}/notifications/unread-count", [NotificationController::class, 'unreadCount']);
        Route::get("/{$notificationRole}/notifications/{id}/open", [NotificationController::class, 'open'])->whereNumber('id');
        Route::post("/{$notificationRole}/notifications/read", [NotificationController::class, 'readMany']);
        Route::post("/{$notificationRole}/notifications/read-all", [NotificationController::class, 'readAll']);
        Route::post("/{$notificationRole}/notifications/dismiss", [NotificationController::class, 'dismiss']);
        Route::post("/{$notificationRole}/notifications/dismiss-read", [NotificationController::class, 'dismissRead']);
        Route::post("/{$notificationRole}/notifications/dismiss-all", [NotificationController::class, 'dismissAll']);
    });
}

// Cron-job.org endpoints use the X-Cron-Token header; no Laravel scheduler is required.
Route::get('/internal/run-reminders', [CronController::class, 'reminders'])->middleware('throttle:10,1');
Route::get('/internal/run-weekly-batches', [CronController::class, 'weeklyBatches'])->middleware('throttle:10,1');

// Private MC certificates: the controller checks who may open each file.
Route::get('/attendance/{id}/mc', [AttendanceMcController::class, 'show'])
    ->whereNumber('id')
    ->middleware('auth:student,lecturer,supervisor,admin');
