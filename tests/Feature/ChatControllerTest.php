<?php

namespace Tests\Feature;

use App\Events\MessageDeleted;
use App\Events\MessageSent;
use App\Events\MessagesRead;
use App\Models\Conversation;
use App\Models\Lecturer;
use App\Models\Message;
use App\Models\Student;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Tests\TestCase;

class ChatControllerTest extends TestCase
{
    use RefreshDatabase;

    public function test_student_can_send_a_text_message_to_their_conversation(): void
    {
        [$student, , $conversation] = $this->createConversation();
        Event::fake([MessageSent::class]);

        $this->actingAs($student, 'student')
            ->postJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages', [
                'message' => '  Hello there.  ',
            ])
            ->assertCreated()
            ->assertJsonPath('message.message', 'Hello there.')
            ->assertJsonPath('message.sender_type', Student::class)
            ->assertJsonPath('message.type', 'text');

        $this->assertDatabaseHas('messages', [
            'conversation_id' => $conversation->conversation_id,
            'sender_type' => Student::class,
            'sender_id' => $student->student_id,
            'message' => 'Hello there.',
        ]);
        Event::assertDispatched(MessageSent::class);
    }

    public function test_retrying_a_message_with_the_same_client_id_does_not_create_a_duplicate(): void
    {
        [$student, , $conversation] = $this->createConversation();
        Event::fake([MessageSent::class]);
        $clientMessageId = (string) Str::uuid();
        $payload = [
            'message' => 'This message should only be saved once.',
            'client_message_id' => $clientMessageId,
        ];
        $url = '/chat/student/conversations/'.$conversation->conversation_id.'/messages';

        $first = $this->actingAs($student, 'student')
            ->postJson($url, $payload)
            ->assertCreated();
        $messageId = $first->json('message.message_id');

        $this->postJson($url, $payload)
            ->assertOk()
            ->assertJsonPath('message.message_id', $messageId);

        $this->assertDatabaseCount('messages', 1);
        Event::assertDispatchedTimes(MessageSent::class, 1);
    }

    public function test_lecturer_can_send_a_dashboard_contact_message_to_an_assigned_student(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        Event::fake([MessageSent::class]);

        $this->actingAs($lecturer, 'lecturer')
            ->postJson('/lecturer/students/'.$student->student_id.'/message', [
                'message' => '  Please update your attendance.  ',
            ])
            ->assertCreated()
            ->assertJsonPath('message.message', 'Please update your attendance.')
            ->assertJsonPath('message.type', 'text')
            ->assertJsonPath('message.conversation_id', $conversation->conversation_id);

        $this->assertDatabaseHas('messages', [
            'conversation_id' => $conversation->conversation_id,
            'sender_type' => Lecturer::class,
            'sender_id' => $lecturer->lecturer_id,
            'message' => 'Please update your attendance.',
        ]);
        Event::assertDispatched(MessageSent::class);
    }

    public function test_lecturer_cannot_send_dashboard_contact_message_to_another_lecturers_student(): void
    {
        [$student] = $this->createConversation();
        $otherLecturer = Lecturer::create([
            'name' => 'Other Lecturer',
            'email' => 'other-lecturer-'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);

        $this->actingAs($otherLecturer, 'lecturer')
            ->postJson('/lecturer/students/'.$student->student_id.'/message', [
                'message' => 'Not allowed',
            ])
            ->assertNotFound();

        $this->assertDatabaseMissing('messages', ['message' => 'Not allowed']);
    }

    public function test_non_participant_cannot_read_or_send_messages(): void
    {
        [$student, , $conversation] = $this->createConversation();
        [$otherStudent] = $this->createConversation();

        $this->actingAs($otherStudent, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages')
            ->assertForbidden();

        $this->postJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages', [
            'message' => 'Not allowed',
        ])->assertForbidden();

        $this->assertDatabaseMissing('messages', [
            'conversation_id' => $conversation->conversation_id,
            'message' => 'Not allowed',
        ]);
        $this->assertNotSame($student->student_id, $otherStudent->student_id);
    }

    public function test_since_hides_only_messages_deleted_for_this_student(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $visible = $this->createMessage($conversation, $lecturer, 'Visible');
        $hidden = $this->createMessage($conversation, $lecturer, 'Hidden');
        $hidden->update(['deleted_for_student' => true]);
        $globallyDeleted = $this->createMessage($conversation, $lecturer, 'Removed');
        $globallyDeleted->update([
            'deleted_at' => now(),
            'deleted_for_student' => true,
            'deleted_for_lecturer' => true,
        ]);

        $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages')
            ->assertOk()
            ->assertJsonPath('messages.0.message_id', $visible->message_id)
            ->assertJsonPath('messages.1.message_id', $globallyDeleted->message_id)
            ->assertJsonPath('messages.1.deleted', true)
            ->assertJsonCount(2, 'messages');
    }

    public function test_history_uses_the_stable_message_id_cursor_for_latest_and_older_pages(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $messages = [];

        for ($sequence = 1; $sequence <= 65; $sequence++) {
            $messages[] = $this->createMessage($conversation, $lecturer, 'Message '.$sequence);
        }

        $baseUrl = '/chat/student/conversations/'.$conversation->conversation_id.'/messages';
        $this->actingAs($student, 'student');

        $this->getJson($baseUrl)
            ->assertOk()
            ->assertJsonCount(30, 'messages')
            ->assertJsonPath('messages.0.message_id', $messages[35]->message_id)
            ->assertJsonPath('messages.29.message_id', $messages[64]->message_id)
            ->assertJsonPath('has_more', true);

        $this->getJson($baseUrl.'?before='.$messages[35]->message_id)
            ->assertOk()
            ->assertJsonCount(30, 'messages')
            ->assertJsonPath('messages.0.message_id', $messages[5]->message_id)
            ->assertJsonPath('messages.29.message_id', $messages[34]->message_id)
            ->assertJsonPath('has_more', true);

        $this->getJson($baseUrl.'?before='.$messages[5]->message_id)
            ->assertOk()
            ->assertJsonCount(5, 'messages')
            ->assertJsonPath('messages.0.message_id', $messages[0]->message_id)
            ->assertJsonPath('messages.4.message_id', $messages[4]->message_id)
            ->assertJsonPath('has_more', false);

        $this->assertSame(
            ['conversation_id', 'message_id'],
            collect(Schema::getIndexes('messages'))->firstWhere('name', 'messages_conversation_message_cursor_idx')['columns']
        );
        $this->assertNull($messages[0]->refresh()->read_at);
        $this->assertNull($messages[64]->refresh()->read_at);
    }

    public function test_history_rejects_conflicting_cursors(): void
    {
        [$student, , $conversation] = $this->createConversation();

        $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages?after=1&before=2')
            ->assertUnprocessable();
    }

    public function test_after_cursor_returns_newer_messages_for_reconnection_catch_up(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $messages = [];

        for ($sequence = 1; $sequence <= 3; $sequence++) {
            $messages[] = $this->createMessage($conversation, $lecturer, 'Message '.$sequence);
        }

        $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages?after='.$messages[0]->message_id)
            ->assertOk()
            ->assertJsonCount(2, 'messages')
            ->assertJsonPath('messages.0.message_id', $messages[1]->message_id)
            ->assertJsonPath('messages.1.message_id', $messages[2]->message_id)
            ->assertJsonPath('has_more', false);

        $this->assertNull($messages[1]->refresh()->read_at);
    }

    public function test_status_refresh_returns_changed_payloads_and_ids_hidden_by_this_participant(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $read = $this->createMessage($conversation, $student, 'Read status');
        $read->update(['read_at' => now()]);
        $hidden = $this->createMessage($conversation, $lecturer, 'Hidden status');
        $hidden->update(['deleted_for_student' => true]);
        $deleted = $this->createMessage($conversation, $lecturer, 'Deleted for everyone');
        $deleted->update([
            'deleted_at' => now(),
            'deleted_for_student' => true,
            'deleted_for_lecturer' => true,
        ]);

        $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages?ids[]='.$read->message_id.'&ids[]='.$hidden->message_id.'&ids[]='.$deleted->message_id)
            ->assertOk()
            ->assertJsonPath('status_messages.0.message_id', $read->message_id)
            ->assertJsonPath('status_messages.0.read_at', $read->read_at->toIso8601String())
            ->assertJsonPath('status_messages.1.message_id', $deleted->message_id)
            ->assertJsonPath('status_messages.1.deleted', true)
            ->assertJsonPath('removed_ids.0', $hidden->message_id);
    }

    public function test_status_refresh_rejects_more_than_three_hundred_ids(): void
    {
        [$student, , $conversation] = $this->createConversation();

        $this->actingAs($student, 'student')
            ->getJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages?'.http_build_query([
                'ids' => range(1, 301),
            ]))
            ->assertUnprocessable();
    }

    public function test_chat_message_query_count_does_not_scale_with_twenty_messages(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $this->createMessage($conversation, $lecturer, 'Message 1');
        $this->actingAs($student, 'student');
        $url = '/chat/student/conversations/'.$conversation->conversation_id.'/messages';

        $singleCount = $this->countDatabaseQueries(fn () => $this->getJson($url)->assertOk());

        for ($sequence = 2; $sequence <= 20; $sequence++) {
            $sender = $sequence % 2 === 0 ? $student : $lecturer;
            $this->createMessage($conversation, $sender, 'Message '.$sequence);
        }

        $multipleCount = $this->countDatabaseQueries(
            fn () => $this->getJson($url)->assertOk()->assertJsonCount(20, 'messages')
        );

        $this->assertLessThanOrEqual(
            $singleCount + 4,
            $multipleCount,
            "Chat queries grew from {$singleCount} to {$multipleCount} for 20 messages."
        );
    }

    public function test_chat_contact_list_query_count_does_not_scale_with_twenty_students(): void
    {
        $lecturer = Lecturer::create([
            'name' => 'Chat List Lecturer',
            'email' => 'chat-list-lecturer@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $this->actingAs($lecturer, 'lecturer');

        $createConversation = function (int $sequence) use ($lecturer): void {
            $student = Student::create([
                'lecturer_id' => $lecturer->lecturer_id,
                'matric_no' => 'CHATLIST'.str_pad((string) $sequence, 4, '0', STR_PAD_LEFT),
                'name' => 'Chat List Student '.$sequence,
                'email' => 'chat-list-student-'.$sequence.'@example.test',
                'password' => Hash::make('password'),
                'phone_no' => '0000000000',
                'course' => 'Test Course',
            ]);
            $conversation = Conversation::create([
                'student_id' => $student->student_id,
                'lecturer_id' => $lecturer->lecturer_id,
            ]);
            $this->createMessage($conversation, $student, 'Message '.$sequence);
        };

        $createConversation(1);
        $singleCount = $this->countDatabaseQueries(
            fn () => $this->get('/lecturer/messages')->assertOk()
        );

        for ($sequence = 2; $sequence <= 20; $sequence++) {
            $createConversation($sequence);
        }

        $multipleCount = $this->countDatabaseQueries(
            fn () => $this->get('/lecturer/messages')->assertOk()
        );

        $this->assertLessThanOrEqual(
            $singleCount + 4,
            $multipleCount,
            "Chat-contact queries grew from {$singleCount} to {$multipleCount} for 20 students."
        );
    }

    public function test_read_marks_other_messages_and_broadcasts_the_read_cursor(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $theirMessage = $this->createMessage($conversation, $lecturer, 'From lecturer');
        $myMessage = $this->createMessage($conversation, $student, 'From student');
        Event::fake([MessagesRead::class]);

        $this->actingAs($student, 'student')
            ->postJson('/chat/student/conversations/'.$conversation->conversation_id.'/read')
            ->assertOk()
            ->assertJson(['ok' => true, 'up_to' => $theirMessage->message_id]);

        $this->assertNotNull($theirMessage->refresh()->read_at);
        $this->assertNull($myMessage->refresh()->read_at);
        Event::assertDispatched(MessagesRead::class);
    }

    public function test_message_can_be_hidden_by_a_participant_but_only_its_sender_can_delete_for_everyone(): void
    {
        [$student, $lecturer, $conversation] = $this->createConversation();
        $message = $this->createMessage($conversation, $student, 'Keep this private');

        $this->actingAs($lecturer, 'lecturer')
            ->postJson('/chat/lecturer/conversations/'.$conversation->conversation_id.'/messages/'.$message->message_id.'/delete-for-everyone')
            ->assertForbidden();

        $this->postJson('/chat/lecturer/conversations/'.$conversation->conversation_id.'/messages/'.$message->message_id.'/delete-for-me')
            ->assertOk()
            ->assertJson(['success' => true]);

        $this->assertTrue($message->refresh()->deleted_for_lecturer);
        $this->assertFalse($message->deleted_for_student);
        $this->assertNull($message->deleted_at);

        Event::fake([MessageDeleted::class]);
        $this->actingAs($student, 'student')
            ->postJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages/'.$message->message_id.'/delete-for-everyone')
            ->assertOk()
            ->assertJson(['success' => true]);

        $message->refresh();
        $this->assertNotNull($message->deleted_at);
        $this->assertTrue($message->deleted_for_student);
        $this->assertTrue($message->deleted_for_lecturer);
        Event::assertDispatched(MessageDeleted::class);
    }

    public function test_sending_message_succeeds_when_client_message_id_column_is_missing(): void
    {
        [$student, , $conversation] = $this->createConversation();
        Event::fake([MessageSent::class]);

        Schema::table('messages', function (Blueprint $table): void {
            $table->dropUnique('messages_client_message_idempotency_unique');
            $table->dropColumn('client_message_id');
        });

        $this->actingAs($student, 'student')
            ->postJson('/chat/student/conversations/'.$conversation->conversation_id.'/messages', [
                'message' => 'Sent without client_message_id column.',
                'client_message_id' => (string) Str::uuid(),
            ])
            ->assertCreated()
            ->assertJsonPath('message.message', 'Sent without client_message_id column.');

        $this->assertDatabaseHas('messages', [
            'conversation_id' => $conversation->conversation_id,
            'message' => 'Sent without client_message_id column.',
        ]);
    }

    private function createConversation(): array
    {
        $lecturer = Lecturer::create([
            'name' => 'Chat Lecturer',
            'email' => 'chat.lecturer.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'faculty' => 'Test Faculty',
        ]);
        $student = Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'CHAT'.uniqid(),
            'name' => 'Chat Student',
            'email' => 'chat.student.'.uniqid().'@example.test',
            'password' => Hash::make('password'),
            'phone_no' => '0000000000',
            'course' => 'Test Course',
        ]);
        $conversation = Conversation::create([
            'student_id' => $student->student_id,
            'lecturer_id' => $lecturer->lecturer_id,
        ]);

        return [$student, $lecturer, $conversation];
    }

    private function createMessage(Conversation $conversation, Student|Lecturer $sender, string $text): Message
    {
        return Message::create([
            'conversation_id' => $conversation->conversation_id,
            'sender_type' => $sender::class,
            'sender_id' => $sender->getKey(),
            'message' => $text,
        ]);
    }
}
