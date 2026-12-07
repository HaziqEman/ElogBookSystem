<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class EntryCheckController extends Controller
{
    public function __invoke(Request $request)
    {
        $data = $request->validate([
            'text' => 'required|string|max:5000',
        ]);

        try {
            $res = Http::timeout(5)
                ->post(rtrim(config('services.checker.url'), '/') . '/check', [
                    'text' => $data['text'],
                ]);

            if ($res->successful()) {
                return response()->json($res->json());
            }
        } catch (\Throwable $e) {
            Log::warning('Entry checker unavailable: ' . $e->getMessage());
        }

        // Never block the student: return an empty result if the checker is down
        return response()->json(['error' => true, 'suggestions' => []], 200);
    }
}