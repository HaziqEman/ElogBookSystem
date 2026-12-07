<?php

namespace App\Services;

class LogbookTaskParser
{
    /**
     * Parse a numbered list into ordered tasks. The index is the task's position
     * in the list and is used to associate attachments independently of its label.
     *
     * @return array<int, array{index: int, marker: string, text: string}>
     */
    public function parse(string $description): array
    {
        $lines = preg_split('/\R/u', $description) ?: [];
        $tasks = [];

        foreach ($lines as $line) {
            if (preg_match('/^\s*(\d+[.)])\s*(.*)$/u', $line, $matches)) {
                $tasks[] = [
                    'index' => count($tasks) + 1,
                    'marker' => $matches[1],
                    'text' => trim($matches[2]),
                ];

                continue;
            }

            if ($tasks && trim($line) !== '') {
                $lastIndex = count($tasks) - 1;
                $tasks[$lastIndex]['text'] .= "\n".trim($line);

                continue;
            }

            if (trim($line) !== '') {
                return [];
            }
        }

        return $tasks;
    }
}
