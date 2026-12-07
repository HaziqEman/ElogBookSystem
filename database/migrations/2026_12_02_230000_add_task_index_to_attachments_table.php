<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('attachments', function (Blueprint $table) {
            $table->unsignedSmallInteger('task_index')->nullable()->after('logbook_id');
            $table->index(['logbook_id', 'task_index']);
        });
    }

    public function down(): void
    {
        Schema::table('attachments', function (Blueprint $table) {
            $table->dropIndex(['logbook_id', 'task_index']);
            $table->dropColumn('task_index');
        });
    }
};
