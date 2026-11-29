<?php

namespace App\Events;

use App\Models\Conversation;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;
use Illuminate\Queue\SerializesModels;

class ClarificationEntryUpdated implements ShouldBroadcastNow
{
    use InteractsWithSockets, SerializesModels;

    private readonly array $statuses;

    public function __construct(
        private readonly int $conversationId,
        private readonly int $entryId,
        string $description
    ) {
        $descriptionHash = hash('sha256', $description);
        $conversation = Conversation::with(['messages' => function ($query) {
            $query->where('type', 'clarification');
        }])->find($conversationId);

        $this->statuses = $conversation
            ? $conversation->messages->filter(function ($message) {
                return collect($message->clarification_data['entries'] ?? [])
                    ->contains(fn ($entry) => (int) ($entry['entry_id'] ?? 0) === $this->entryId);
            })
            ->mapWithKeys(function ($message) use ($descriptionHash) {
                $entry = collect($message->clarification_data['entries'] ?? [])
                    ->first(fn ($item) => (int) ($item['entry_id'] ?? 0) === $this->entryId);
                $status = hash_equals(
                    (string) ($entry['description_hash'] ?? ''),
                    $descriptionHash
                ) ? 'open' : 'updated';

                return [$message->message_id => $status];
            })
                ->all()
            : [];
    }

    public function broadcastOn(): PrivateChannel
    {
        return new PrivateChannel('private-conversation.'.$this->conversationId);
    }

    public function broadcastWith(): array
    {
        return [
            'entry_id' => $this->entryId,
            'statuses' => $this->statuses,
        ];
    }
}
