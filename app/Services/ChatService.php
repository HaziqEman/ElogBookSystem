<?php

namespace App\Services;

use App\Events\MessageDeleted;
use App\Events\MessageSent;
use App\Events\MessagesRead;
use App\Models\Conversation;
use App\Models\Lecturer;
use App\Models\Message;
use App\Models\Student;
use App\Models\Supervisor;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Schema;

class ChatService
{
    private const HISTORY_PAGE_SIZE = 30;
    private const CATCH_UP_PAGE_SIZE = 100;

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    public function send(
        Request $request,
        Conversation $conversation,
        array $participant,
        ChatUploader $uploader
    ): JsonResponse
    {
        $text = trim((string) $request->input('message', ''));
        $file = $request->file('attachment');
        $clientMessageId = $request->input('client_message_id');
        if ($clientMessageId && ! Schema::hasColumn('messages', 'client_message_id')) {
            $clientMessageId = null;
        }

        if ($clientMessageId) {
            $existing = Message::query()
                ->where('conversation_id', $conversation->conversation_id)
                ->where('sender_type', $participant['type'])
                ->where('sender_id', $participant['id'])
                ->where('client_message_id', $clientMessageId)
                ->first();

            if ($existing) {
                return response()->json(['message' => $existing->toChatPayload()]);
            }
        }

        if ($text === '' && ! $file) {
            return response()->json(['message' => 'Type a message or attach a file.'], 422);
        }

        $data = [
            'sender_type' => $participant['type'],
            'sender_id' => $participant['id'],
            'message' => $text,
            'type' => 'text',
        ];
        if ($clientMessageId) {
            $data['client_message_id'] = $clientMessageId;
        }

        if ($file) {
            try {
                $upload = $uploader->upload($file, (int) $conversation->conversation_id, $request->boolean('voice'));
            } catch (\Throwable $e) {
                report($e);

                return response()->json(['message' => 'Upload failed. Please try again.'], 502);
            }

            $data = array_merge($data, [
                'type' => $upload['type'],
                'attachment_url' => $upload['url'],
                'attachment_public_id' => $upload['public_id'],
                'attachment_resource_type' => $upload['resource_type'],
                'attachment_name' => $upload['name'],
                'attachment_mime' => $upload['mime'],
                'attachment_size' => $upload['size'],
                'attachment_duration' => $upload['type'] === 'audio' ? (int) $request->input('duration', 0) : null,
            ]);
        }

        try {
            $message = $conversation->messages()->create($data);
        } catch (QueryException $exception) {
            if (! $clientMessageId) {
                throw $exception;
            }

            $existing = Message::query()
                ->where('conversation_id', $conversation->conversation_id)
                ->where('sender_type', $participant['type'])
                ->where('sender_id', $participant['id'])
                ->where('client_message_id', $clientMessageId)
                ->first();

            if (! $existing) {
                throw $exception;
            }

            return response()->json(['message' => $existing->toChatPayload()]);
        }

        // Only the Cloudinary URL goes through Pusher (10 KB event limit).
        broadcast(new MessageSent($message))->toOthers();

        return response()->json(['message' => $message->toChatPayload()], 201);
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    public function since(Request $request, Conversation $conversation, array $participant): JsonResponse
    {
        $validated = $request->validate([
            'after' => ['sometimes', 'integer', 'min:0'],
            'before' => ['sometimes', 'integer', 'min:1'],
            'ids' => ['sometimes', 'array'],
            'ids.*' => ['integer', 'min:1'],
        ]);

        if (count($validated['ids'] ?? []) > 300) {
            return response()->json(['message' => 'Refresh at most 300 message statuses at a time.'], 422);
        }

        if (isset($validated['after'], $validated['before'])) {
            return response()->json(['message' => 'Use either after or before, not both.'], 422);
        }

        $after = $validated['after'] ?? null;
        $before = $validated['before'] ?? null;
        $isCatchUp = $after !== null;
        $limit = $isCatchUp ? self::CATCH_UP_PAGE_SIZE : self::HISTORY_PAGE_SIZE;
        $query = $this->visibleMessages($conversation, $participant)
            ->with(['sender', 'conversation']);

        if ($isCatchUp) {
            $query->where('message_id', '>', (int) $after)
                ->orderBy('message_id');
        } else {
            if ($before !== null) {
                $query->where('message_id', '<', (int) $before);
            }

            $query->orderByDesc('message_id');
        }

        $page = $query->limit($limit + 1)->get();
        $hasMore = $page->count() > $limit;
        $messages = $page->take($limit);

        if (! $isCatchUp) {
            $messages = $messages->reverse();
        }

        $messages = $messages->values();

        $myReadUpTo = $conversation->messages()
            ->where('sender_type', $participant['type'])
            ->where('sender_id', $participant['id'])
            ->whereNotNull('read_at')
            ->max('message_id');

        $statusMessages = collect();
        $removedIds = [];
        if (! empty($validated['ids'])) {
            $requestedIds = collect($validated['ids'])->map(fn ($id) => (int) $id)->unique()->values();
            $conversationMessages = $conversation->messages()->whereIn('message_id', $requestedIds);
            $statusMessages = (clone $conversationMessages)
                ->where(function ($query) use ($participant) {
                    $query->where($participant['flag'], false)
                        ->orWhereNotNull('deleted_at');
                })
                ->with(['sender', 'conversation'])
                ->get()
                ->keyBy('message_id')
                ->map(fn (Message $message) => $message->toChatPayload())
                ->values();
            $removedIds = (clone $conversationMessages)
                ->where($participant['flag'], true)
                ->whereNull('deleted_at')
                ->pluck('message_id')
                ->map(fn ($id) => (int) $id)
                ->values()
                ->all();
        }

        return response()->json([
            'messages' => $messages->map(fn (Message $message) => $message->toChatPayload()),
            'status_messages' => $statusMessages,
            'removed_ids' => $removedIds,
            'has_more' => $hasMore,
            'oldest_id' => $messages->first()?->message_id,
            'newest_id' => $messages->last()?->message_id,
            'my_read_up_to' => $myReadUpTo ? (int) $myReadUpTo : null,
        ]);
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     * @return array{messages: Collection<int, Message>, has_more: bool}
     */
    public function initialHistory(Conversation $conversation, array $participant): array
    {
        $page = $this->visibleMessages($conversation, $participant)
            ->with(['sender', 'conversation'])
            ->orderByDesc('message_id')
            ->limit(self::HISTORY_PAGE_SIZE + 1)
            ->get();
        $hasMore = $page->count() > self::HISTORY_PAGE_SIZE;

        return [
            'messages' => $page->take(self::HISTORY_PAGE_SIZE)->reverse()->values(),
            'has_more' => $hasMore,
        ];
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     * @return array{messages: Collection<int, Message>, has_more: bool}
     */
    public function olderHistory(Conversation $conversation, array $participant, int $beforeId): array
    {
        $page = $this->visibleMessages($conversation, $participant)
            ->with(['sender', 'conversation'])
            ->where('message_id', '<', $beforeId)
            ->orderByDesc('message_id')
            ->limit(self::HISTORY_PAGE_SIZE + 1)
            ->get();
        $hasMore = $page->count() > self::HISTORY_PAGE_SIZE;

        return [
            'messages' => $page->take(self::HISTORY_PAGE_SIZE)->reverse()->values(),
            'has_more' => $hasMore,
        ];
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    private function visibleMessages(Conversation $conversation, array $participant)
    {
        return $conversation->messages()
            ->where(function ($query) use ($participant) {
                $query->where($participant['flag'], false)
                    ->orWhereNotNull('deleted_at');
            });
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    public function markRead(Conversation $conversation, array $participant): JsonResponse
    {
        $theirs = fn ($query) => $query->where(function ($where) use ($participant) {
            $where->where('sender_type', '!=', $participant['type'])
                ->orWhere('sender_id', '!=', $participant['id']);
        });

        $upTo = (int) $theirs($conversation->messages())->max('message_id');

        if ($upTo > 0) {
            $theirs($conversation->messages())
                ->whereNull('read_at')
                ->where('message_id', '<=', $upTo)
                ->update(['read_at' => now()]);

            broadcast(new MessagesRead(
                (int) $conversation->conversation_id,
                $participant['type'],
                $participant['id'],
                $upTo
            ))->toOthers();
        }

        return response()->json(['ok' => true, 'up_to' => $upTo]);
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    public function deleteForMe(Message $message, array $participant): JsonResponse
    {
        $message->update([$participant['flag'] => true]);

        return response()->json(['success' => true]);
    }

    /**
     * @param array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string} $participant
     */
    public function deleteForEveryone(Message $message, array $participant, ChatUploader $uploader): JsonResponse
    {
        if ($message->sender_type !== get_class($participant['user'])
            || (int) $message->sender_id !== $participant['id']
        ) {
            abort(403);
        }

        $message->update([
            'deleted_at' => now(),
            'deleted_for_student' => true,
            'deleted_for_lecturer' => true,
            'deleted_for_supervisor' => true,
        ]);

        $uploader->destroy($message);
        broadcast(new MessageDeleted($message))->toOthers();

        return response()->json(['success' => true]);
    }

    public function roleFromUrl(Request $request): ?string
    {
        $role = $request->segment(1) === 'chat' ? $request->segment(2) : null;

        return in_array($role, ['student', 'lecturer', 'supervisor'], true) ? $role : null;
    }

    /**
     * @return array{user: Student|Lecturer|Supervisor, type: string, id: int, flag: string}|null
     */
    public function participant(Conversation $conversation, ?string $role = null): ?array
    {
        $student = (! $role || $role === 'student') ? Auth::guard('student')->user() : null;

        if ($student && (int) $student->student_id === (int) $conversation->student_id) {
            return [
                'user' => $student,
                'type' => get_class($student),
                'id' => (int) $student->student_id,
                'flag' => 'deleted_for_student',
            ];
        }

        $lecturer = (! $role || $role === 'lecturer') ? Auth::guard('lecturer')->user() : null;

        if ($lecturer && $conversation->lecturer_id && (int) $lecturer->lecturer_id === (int) $conversation->lecturer_id) {
            return [
                'user' => $lecturer,
                'type' => get_class($lecturer),
                'id' => (int) $lecturer->lecturer_id,
                'flag' => 'deleted_for_lecturer',
            ];
        }

        $supervisor = (! $role || $role === 'supervisor') ? Auth::guard('supervisor')->user() : null;

        if ($supervisor && $conversation->supervisor_id && (int) $supervisor->supervisor_id === (int) $conversation->supervisor_id) {
            return [
                'user' => $supervisor,
                'type' => get_class($supervisor),
                'id' => (int) $supervisor->supervisor_id,
                'flag' => 'deleted_for_supervisor',
            ];
        }

        return null;
    }
}
