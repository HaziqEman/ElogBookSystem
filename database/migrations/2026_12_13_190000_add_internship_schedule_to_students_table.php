<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('students', function (Blueprint $table) {
            if (! Schema::hasColumn('students', 'internship_start')) {
                $table->date('internship_start')->nullable();
            }
            if (! Schema::hasColumn('students', 'internship_weeks')) {
                $table->unsignedInteger('internship_weeks')->nullable();
            }
            if (! Schema::hasColumn('students', 'working_days')) {
                $table->string('working_days')->nullable();
            }
            if (! Schema::hasColumn('students', 'working_schedule')) {
                $table->text('working_schedule')->nullable();
            }
        });
    }

    public function down(): void
    {
        Schema::table('students', function (Blueprint $table) {
            $columns = array_filter([
                Schema::hasColumn('students', 'internship_start') ? 'internship_start' : null,
                Schema::hasColumn('students', 'internship_weeks') ? 'internship_weeks' : null,
                Schema::hasColumn('students', 'working_days') ? 'working_days' : null,
                Schema::hasColumn('students', 'working_schedule') ? 'working_schedule' : null,
            ]);

            if ($columns !== []) {
                $table->dropColumn($columns);
            }
        });
    }
};
