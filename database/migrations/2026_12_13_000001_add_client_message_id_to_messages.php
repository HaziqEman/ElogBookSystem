<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

class AddClientMessageIdToMessages extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('messages', 'client_message_id')) {
            Schema::table('messages', function (Blueprint $table) {
                $table->string('client_message_id', 36)->nullable();
                $table->unique(
                    ['conversation_id', 'sender_type', 'sender_id', 'client_message_id'],
                    'messages_client_message_idempotency_unique'
                );
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasColumn('messages', 'client_message_id')) {
            Schema::table('messages', function (Blueprint $table) {
                $table->dropUnique('messages_client_message_idempotency_unique');
                $table->dropColumn('client_message_id');
            });
        }
    }
}
