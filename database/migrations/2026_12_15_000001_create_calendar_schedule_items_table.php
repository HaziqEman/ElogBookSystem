<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('calendar_schedule_items', function (Blueprint $table): void {
            $table->id('calendar_schedule_item_id');
            $table->unsignedBigInteger('student_id');
            $table->date('scheduled_date');
            $table->string('kind', 16);
            $table->string('title', 150);
            $table->text('body')->nullable();
            $table->time('start_time');
            $table->time('end_time');
            $table->unsignedBigInteger('todo_id')->nullable();
            $table->unsignedBigInteger('daily_note_image_id')->nullable();
            $table->timestamps();

            $table->index(['student_id', 'scheduled_date']);
            $table->foreign('student_id')
                ->references('student_id')
                ->on('students')
                ->cascadeOnDelete();
            $table->foreign('todo_id')
                ->references('todo_id')
                ->on('todos')
                ->cascadeOnDelete();
            $table->foreign('daily_note_image_id')
                ->references('daily_note_image_id')
                ->on('calendar_daily_note_images')
                ->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('calendar_schedule_items');
    }
};
