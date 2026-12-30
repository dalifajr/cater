<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('role_user')) {
            Schema::create('role_user', function (Blueprint $table) {
                $table->id();
                $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
                $table->foreignId('role_id')->constrained('roles')->cascadeOnDelete();
                $table->timestamps();

                $table->unique(['user_id', 'role_id']);
            });
        }

        // Backfill otomatis seluruh user yang sudah ada dari users.role_id -> role_user
        $now = now();
        $existingUsers = DB::table('users')
            ->whereNotNull('role_id')
            ->select('id', 'role_id')
            ->get();

        foreach ($existingUsers as $u) {
            DB::table('role_user')->insertOrIgnore([
                'user_id' => $u->id,
                'role_id' => $u->role_id,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('role_user');
    }
};
