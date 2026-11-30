<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    private const INDEX_NAME = 'messages_conversation_message_cursor_idx';

    public function up(): void
    {
        Schema::table('messages', function (Blueprint $table): void {
            $table->index(['conversation_id', 'message_id'], self::INDEX_NAME);
        });
    }

    public function down(): void
    {
        Schema::table('messages', function (Blueprint $table): void {
            $table->dropIndex(self::INDEX_NAME);
        });
    }
};
