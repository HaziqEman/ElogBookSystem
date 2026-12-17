<?php

use App\Http\Controllers\Api\MobileAuthController;
use App\Http\Controllers\Api\MobileStudentController;
use App\Http\Controllers\LogbookPdfController;
use App\Http\Controllers\Student\LogbookController;
use App\Http\Controllers\Student\StudentAttendanceController;
use App\Http\Controllers\Student\StudentCalendarController;
use App\Http\Controllers\Student\StudentCalendarPinController;
use App\Http\Controllers\Student\StudentCalendarScheduleController;
use App\Http\Controllers\Student\StudentLogbookEditController;
use App\Http\Controllers\Student\StudentScheduleController;
use App\Http\Controllers\Student\StudentTodoController;
use App\Http\Middleware\BindMobileStudentGuard;
use App\Http\Middleware\LimitAiHelp;
use Illuminate\Support\Facades\Route;

Route::prefix('mobile')->group(function (): void {
    Route::post('/login', [MobileAuthController::class, 'login'])->middleware('throttle:10,1');
    Route::get('/lecturers', [MobileAuthController::class, 'lecturers'])->middleware('throttle:30,1');
    Route::post('/register', [MobileAuthController::class, 'register'])->middleware('throttle:10,1');

    Route::middleware(['auth:sanctum', BindMobileStudentGuard::class])->group(function (): void {
        Route::get('/me', [MobileAuthController::class, 'me']);
        Route::post('/logout', [MobileAuthController::class, 'logout']);
        Route::get('/profile', [MobileStudentController::class, 'profile']);
        Route::post('/profile/media', [MobileStudentController::class, 'updateProfileMedia']);
        Route::post('/profile/request-change', [MobileStudentController::class, 'requestProfileChange']);
        Route::get('/dashboard', [MobileStudentController::class, 'dashboard']);
        Route::get('/logbooks', [MobileStudentController::class, 'logbooks']);
        Route::get('/logbooks/pdf', [LogbookPdfController::class, 'student']);
        Route::get('/logbook/planner', [MobileStudentController::class, 'logbookPlanner']);
        Route::post('/logbook/schedule', [StudentScheduleController::class, 'update']);
        Route::post('/logbooks', [LogbookController::class, 'store']);
        Route::post('/logbooks/{id}', [StudentLogbookEditController::class, 'update'])->whereNumber('id');
        Route::delete('/logbooks/{id}/attachments/{attachmentId}', [StudentLogbookEditController::class, 'destroyAttachment'])
            ->whereNumber(['id', 'attachmentId']);
        Route::delete('/logbooks/{id}', [LogbookController::class, 'destroy'])->whereNumber('id');
        Route::post('/logbook/ai-help', [LogbookController::class, 'aiHelp'])
            ->middleware(['throttle:5,1', LimitAiHelp::class]);
        Route::get('/calendar/day', [StudentCalendarController::class, 'dayData']);
        Route::get('/calendar', [StudentCalendarController::class, 'index']);
        Route::post('/calendar/notes', [StudentCalendarController::class, 'saveDailyNote']);
        Route::put('/calendar/pin', [StudentCalendarPinController::class, 'store']);
        Route::delete('/calendar/pin', [StudentCalendarPinController::class, 'destroy']);
        Route::post('/calendar/schedule', [StudentCalendarScheduleController::class, 'store']);
        Route::put('/calendar/schedule/{id}', [StudentCalendarScheduleController::class, 'update'])
            ->whereNumber('id');
        Route::delete('/calendar/schedule/{id}', [StudentCalendarScheduleController::class, 'destroy'])
            ->whereNumber('id');
        Route::delete('/calendar/notes/images', [StudentCalendarController::class, 'deleteDailyNoteImages']);
        Route::delete('/calendar/notes/images/{image}', [StudentCalendarController::class, 'deleteDailyNoteImage'])
            ->whereNumber('image');
        Route::get('/attendance', [MobileStudentController::class, 'attendance']);
        Route::post('/attendance/clock-in', [StudentAttendanceController::class, 'clockIn']);
        Route::post('/attendance/clock-out', [StudentAttendanceController::class, 'clockOut']);
        Route::post('/attendance/day-off', [StudentAttendanceController::class, 'dayOff']);
        Route::get('/tasks', [MobileStudentController::class, 'todos']);
        Route::post('/tasks', [StudentTodoController::class, 'store']);
        Route::put('/tasks/{id}', [StudentTodoController::class, 'update'])->whereNumber('id');
        Route::post('/tasks/{id}/toggle', [StudentTodoController::class, 'toggle'])->whereNumber('id');
        Route::delete('/tasks/{id}', [StudentTodoController::class, 'destroy'])->whereNumber('id');
        Route::get('/messages/{partnerRole}', [MobileStudentController::class, 'messages'])
            ->whereIn('partnerRole', ['lecturer', 'supervisor']);
        Route::post('/messages/{conversationId}/messages', [MobileStudentController::class, 'sendMessage'])
            ->whereNumber('conversationId');
        Route::post('/messages/{conversationId}/read', [MobileStudentController::class, 'readMessages'])
            ->whereNumber('conversationId');
        Route::get('/notifications', [MobileStudentController::class, 'notifications']);
        Route::post('/notifications/read-all', [MobileStudentController::class, 'readAllNotifications']);
        Route::post('/notifications/{id}/read', [MobileStudentController::class, 'readNotification'])
            ->whereNumber('id');
        Route::delete('/notifications/{id}', [MobileStudentController::class, 'dismissNotification'])
            ->whereNumber('id');
        Route::get('/university', [MobileStudentController::class, 'university']);
        Route::post('/university', [MobileStudentController::class, 'saveUniversity']);
    });
});
