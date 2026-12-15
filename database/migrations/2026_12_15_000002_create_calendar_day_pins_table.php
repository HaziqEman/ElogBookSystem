<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('calendar_day_pins', function (Blueprint $table): void {
            $table->id('calendar_day_pin_id');
            $table->unsignedBigInteger('student_id');
            $table->date('pin_date');
            $table->string('type', 16);
            $table->unsignedBigInteger('daily_note_image_id')->nullable();
            $table->timestamps();

            $table->unique(['student_id', 'pin_date']);
            $table->foreign('student_id')
                ->references('student_id')
                ->on('students')
                ->cascadeOnDelete();
            $table->foreign('daily_note_image_id')
                ->references('daily_note_image_id')
                ->on('calendar_daily_note_images')
                ->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('calendar_day_pins');
    }
};
