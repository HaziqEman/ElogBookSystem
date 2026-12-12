<?php

namespace App\Services;

class LocalDraftBuilder
{
    /**
     * @param  array{notes?: string, format?: string}  $context
     */
    public function build(array $context): string
    {
        $notes = trim((string) ($context['notes'] ?? ''));
        $format = (string) ($context['format'] ?? 'paragraph');
        $items = $this->items($notes);

        if ($format === 'numbered') {
            $lines = [];
            foreach ($items as $index => $item) {
                $lines[] = ($index + 1).'. '.$this->sentence($item);
            }

            return implode("\n", $lines);
        }

        if ($format === 'task') {
            return $this->sentence(implode(' ', $items));
        } else {
            return implode(' ', array_map(fn (string $item): string => $this->sentence($item), $items));
        }
    }

    /** Keep the student's wording and only normalize list markers and sentence endings. */
    protected function items(string $notes): array
    {
        if ($notes === '') {
            return [];
        }

        $lines = preg_split('/\R/u', $notes) ?: [];
        $items = [];

        foreach ($lines as $line) {
            $line = trim($line);
            if ($line === '') {
                continue;
            }

            if (preg_match('/^(?:\d+[.)]|[-*•])\s*(.*)$/u', $line, $match)) {
                $items[] = trim($match[1]);
            } elseif ($items) {
                $items[count($items) - 1] .= ' '.$line;
            } else {
                $items[] = $line;
            }
        }

        return array_values(array_filter($items, static fn (string $item): bool => $item !== ''));
    }

    protected function sentence(string $text): string
    {
        $text = trim((string) preg_replace('/\s+/u', ' ', $text));
        if ($text === '') {
            return '';
        }

        $first = mb_substr($text, 0, 1);
        $text = mb_strtoupper($first).mb_substr($text, 1);

        return preg_match('/[.!?]["\')]?$/u', $text) ? $text : $text.'.';
    }
}
