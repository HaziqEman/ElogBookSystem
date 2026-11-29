<?php

namespace App\Http\Controllers\Lecturer;

use App\Events\MessageSent;
use App\Http\Controllers\Controller;
use App\Models\Attendance;
use App\Models\Conversation;
use App\Models\Lecturer;
use App\Models\Logbook;
use App\Models\Message;
use App\Models\Student;
use App\Services\ChatContacts;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class LecturerMessageController extends Controller
{
    public function index()
    {
        $lecturer = Auth::guard('lecturer')->user();

        if (! $lecturer) {
            abort(403);
        }

        $contacts = app(ChatContacts::class)->forLecturer($lecturer);

        return view('lecturer.messages.index', compact('contacts', 'lecturer'));
    }

    public function show(Request $request, $conversationId)
    {
        $lecturer = Auth::guard('lecturer')->user();

        if (! $lecturer) {
            abort(403);
        }

        $conversation = Conversation::with('student', 'messages.sender')
            ->where('conversation_id', $conversationId)
            ->where('lecturer_id', $lecturer->lecturer_id)
            ->firstOrFail();

        $conversation->messages()
            ->where('sender_type', Student::class)
            ->whereNull('read_at')
            ->update(['read_at' => now()]);

        $conversation->load(['messages' => function ($query) {
            $query->with(['sender', 'conversation'])->orderBy('created_at');
        }]);

        $conversation->setRelation('messages', $conversation->messages->reject(function ($message) {
            return $message->deleted_for_lecturer && ! $message->deleted_at;
        }));

        $contacts = app(ChatContacts::class)->forLecturer($lecturer, (int) $conversation->conversation_id);
        $draft = session('lecturer_clarification_drafts.'.$conversation->conversation_id);
        $clarificationDraft = is_array($draft)
            && (int) ($draft['lecturer_id'] ?? 0) === (int) $lecturer->lecturer_id
            && (int) ($draft['student_id'] ?? 0) === (int) $conversation->student_id
            && (int) ($draft['conversation_id'] ?? 0) === (int) $conversation->conversation_id
            ? $draft
            : null;
        $clarificationEditUrl = $clarificationDraft
            ? '/lecturer/students/'.$conversation->student_id
                .'?week='.$clarificationDraft['week'].'&clarify=1&editClarification=1#clarification-panel'
            : null;

        return view('lecturer.messages.conversation', compact(
            'conversation',
            'lecturer',
            'contacts',
            'clarificationDraft',
            'clarificationEditUrl'
        ));
    }

    public function store(Request $request, $conversationId)
    {
        $lecturer = Auth::guard('lecturer')->user();

        if (! $lecturer) {
            abort(403);
        }

        $conversation = Conversation::where('conversation_id', $conversationId)
            ->where('lecturer_id', $lecturer->lecturer_id)
            ->firstOrFail();

        $data = $request->validate([
            'message' => 'required|string|max:1000',
        ]);

        $message = $conversation->messages()->create([
            'sender_type' => Lecturer::class,
            'sender_id' => $lecturer->lecturer_id,
            'message' => trim($data['message']),
        ]);

        broadcast(new MessageSent($message))->toOthers();

        // If the request is AJAX/JSON (fetch from the chat UI), return JSON to avoid a full page redirect
        if ($request->ajax() || $request->wantsJson()) {
            $payload = [
                'message_id' => $message->message_id,
                'conversation_id' => $message->conversation_id,
                'sender_type' => $message->sender_type,
                'sender_id' => $message->sender_id,
                'sender_name' => $message->sender->name ?? null,
                'message' => $message->message,
                'created_at' => optional($message->created_at)->format('d M Y H:i'),
            ];

            return response()->json(['message' => $payload], 201);
        }

        return redirect()->route('lecturer.messages.show', $conversation->conversation_id)->with('success', 'Message sent successfully.');
    }

    public function sendClarification(Request $request, $conversationId): JsonResponse
    {
        $lecturer = Auth::guard('lecturer')->user();

        if (! $lecturer) {
            abort(403);
        }

        $conversation = Conversation::where('conversation_id', $conversationId)
            ->where('lecturer_id', $lecturer->lecturer_id)
            ->firstOrFail();
        $data = $request->validate([
            'message' => ['nullable', 'string', 'max:1000'],
        ]);
        $draft = session('lecturer_clarification_drafts.'.$conversation->conversation_id);

        if (! is_array($draft)
            || (int) ($draft['lecturer_id'] ?? 0) !== (int) $lecturer->lecturer_id
            || (int) ($draft['student_id'] ?? 0) !== (int) $conversation->student_id
            || (int) ($draft['conversation_id'] ?? 0) !== (int) $conversation->conversation_id
        ) {
            return response()->json(['message' => 'This clarification request has expired. Reopen the week and try again.'], 422);
        }

        $week = (int) ($draft['week'] ?? 0);
        $draftEntries = collect($draft['entries'] ?? []);
        $entryIds = $draftEntries->pluck('entry_id')->map(fn ($id) => (int) $id)->unique();
        $currentEntries = Logbook::where('student_id', $conversation->student_id)
            ->where('week_no', $week)
            ->whereIn('logbook_id', $entryIds)
            ->get()
            ->keyBy('logbook_id');

        if ($week < 1 || $draftEntries->isEmpty() || $entryIds->count() !== $draftEntries->count()) {
            return response()->json(['message' => 'The clarification request is incomplete. Reopen the week and try again.'], 422);
        }

        $entries = $draftEntries->map(function ($entry) use ($currentEntries) {
            $current = $currentEntries->get((int) ($entry['entry_id'] ?? 0));

            if (! $current || ! hash_equals(
                (string) ($entry['description_hash'] ?? ''),
                hash('sha256', (string) $current->description)
            )) {
                return null;
            }

            return [
                'entry_id' => (int) $current->logbook_id,
                'date' => Carbon::parse($current->activity_date)->toDateString(),
                'quote' => (string) ($entry['quote'] ?? ''),
                'reason' => (string) ($entry['reason'] ?? ''),
                'description_hash' => hash('sha256', (string) $current->description),
            ];
        });

        if ($entries->contains(null)) {
            return response()->json(['message' => 'One or more selected entries have changed. Reopen the week and review the current entries.'], 409);
        }

        $replyBy = Carbon::createFromFormat('Y-m-d', (string) ($draft['reply_by'] ?? ''), Attendance::TIMEZONE);

        if (! $replyBy || $replyBy->startOfDay()->lt(Carbon::now(Attendance::TIMEZONE)->startOfDay())) {
            return response()->json(['message' => 'Choose a reply date that is today or later. Reopen the request and try again.'], 422);
        }

        $clarification = [
            'week' => $week,
            'entries' => $entries->values()->all(),
            'attendance' => (bool) ($draft['attendance'] ?? false),
            'reply_by' => $replyBy->toDateString(),
            'reply_by_label' => $replyBy->format('D j F'),
        ];
        $message = $conversation->messages()->create([
            'sender_type' => Lecturer::class,
            'sender_id' => $lecturer->lecturer_id,
            'message' => trim((string) ($data['message'] ?? '')),
            'type' => 'clarification',
            'clarification_data' => $clarification,
        ]);

        $message->load(['sender', 'conversation']);
        broadcast(new MessageSent($message))->toOthers();
        session()->forget('lecturer_clarification_drafts.'.$conversation->conversation_id);

        return response()->json(['message' => $message->toChatPayload()], 201);
    }
}
