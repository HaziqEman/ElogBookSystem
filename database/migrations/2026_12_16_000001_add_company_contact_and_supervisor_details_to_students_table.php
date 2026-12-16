<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('students', function (Blueprint $table) {
            if (! Schema::hasColumn('students', 'company_name')) {
                $table->string('company_name', 255)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_phone')) {
                $table->string('company_phone', 50)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_email')) {
                $table->string('company_email', 255)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_supervisor_name')) {
                $table->string('company_supervisor_name', 255)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_supervisor_position')) {
                $table->string('company_supervisor_position', 255)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_supervisor_phone')) {
                $table->string('company_supervisor_phone', 50)->nullable();
            }
            if (! Schema::hasColumn('students', 'company_supervisor_email')) {
                $table->string('company_supervisor_email', 255)->nullable();
            }
        });
    }

    public function down(): void
    {
        $columns = [
            'company_name',
            'company_phone',
            'company_email',
            'company_supervisor_name',
            'company_supervisor_position',
            'company_supervisor_phone',
            'company_supervisor_email',
        ];

        $existing = array_values(array_filter(
            $columns,
            fn (string $col) => Schema::hasColumn('students', $col)
        ));

        if ($existing !== []) {
            Schema::table('students', function (Blueprint $table) use ($existing) {
                $table->dropColumn($existing);
            });
        }
    }
};
