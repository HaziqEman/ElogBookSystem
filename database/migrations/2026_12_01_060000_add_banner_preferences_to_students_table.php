<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('students', function (Blueprint $table) {
            $table->string('banner_theme', 20)->default('blue');
            $table->string('banner_motto', 60)->nullable();
            $table->string('banner_image_path')->nullable();
            $table->boolean('banner_sticker_style')->default(false);
            $table->boolean('banner_image_has_alpha')->default(false);
        });
    }

    public function down(): void
    {
        Schema::table('students', function (Blueprint $table) {
            $table->dropColumn([
                'banner_theme',
                'banner_motto',
                'banner_image_path',
                'banner_sticker_style',
                'banner_image_has_alpha',
            ]);
        });
    }
};
