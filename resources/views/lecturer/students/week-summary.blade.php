{{-- Variables: $summary (array|null), $generatedAt (Carbon|null), $studentId (int), $week (int), $canGenerateSummary (bool), $summaryUrl (string) --}}
@if (!$summary)
    <div class="flex flex-wrap items-center justify-between gap-2">
        <p class="text-sm text-[#5B6478]">No saved summary is available for this week yet.</p>
        @if ($canGenerateSummary)
            <button
                type="button"
                data-summary-run
                data-url="{{ $summaryUrl }}"
                @if ($livewire ?? false)
                    wire:click="generateSummary(true)"
                    wire:loading.attr="disabled"
                    wire:target="generateSummary"
                @endif
                class="inline-flex min-h-9 items-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#334155] transition hover:bg-[#F7F9FD]"
            ><i class="fa-solid fa-wand-magic-sparkles"></i> Generate summary with AI</button>
        @else
            <p class="text-xs text-[#64748B]">AI summary is available after this week is sent for review.</p>
        @endif
    </div>
@else
    @php
        $fallback = !empty($summary['fallback']);
        $verdict = $summary['verdict'] ?? ['flagged_count' => count($summary['flagged_entries'] ?? []), 'total_count' => count($summary['days'] ?? [])];
        $flaggedCount = (int) ($verdict['flagged_count'] ?? 0);
        $totalCount = (int) ($verdict['total_count'] ?? 0);
        $entryWord = \Illuminate\Support\Str::plural('entry', $totalCount);
        $verdictVerb = $totalCount === 1 ? 'needs' : 'need';
        $flags = collect($summary['flagged_entries'] ?? [])->filter(fn ($flag) => is_array($flag))->values();
        $days = collect($summary['days'] ?? [])->filter(fn ($day) => is_array($day))->values();
        $topics = collect($summary['topics'] ?? [])->filter(fn ($topic) => is_array($topic))->values();
    @endphp

    @if ($fallback)
        <p class="rounded-xl border border-[#CBD3E3] bg-[#F7F9FD] px-3.5 py-2.5 text-sm text-[#475569]">
            AI review is unavailable. The original entries are shown below without a quality score.
        </p>
    @else
        <div>
            <p class="text-base font-extrabold text-[#1E293B]">
                {{ $flaggedCount }} of {{ $totalCount }} {{ $entryWord }} {{ $verdictVerb }} more detail
            </p>
            @if ($days->isNotEmpty())
                <div class="mt-2 overflow-x-auto pb-1">
                    <div class="flex min-w-max gap-1.5">
                        @foreach ($days as $day)
                            @php
                                $date = \Carbon\Carbon::parse($day['date']);
                                $segmentTone = $fallback
                                    ? 'bg-[#CBD3E3]'
                                    : (!empty($day['flagged']) ? 'bg-[#B45309]' : 'bg-[#15803D]');
                                $segmentLabel = $date->format('D d M').(!empty($day['flagged']) ? ', needs more detail' : ', no issue flagged');
                            @endphp
                            <a
                                href="#entry-{{ $day['entry_id'] }}"
                                x-on:click.prevent="document.getElementById('entry-{{ $day['entry_id'] }}')?.scrollIntoView({ behavior: 'smooth', block: 'center' })"
                                aria-label="{{ $segmentLabel }}"
                                title="{{ $segmentLabel }}"
                                class="min-w-[58px] flex-1 text-center"
                            >
                                <span class="block h-2 rounded-full {{ $segmentTone }}"></span>
                                <span class="mt-1 block whitespace-nowrap text-[10px] font-medium text-[#64748B]">{{ $date->format('D d M') }}</span>
                            </a>
                        @endforeach
                    </div>
                </div>
            @endif

            <div class="mt-3 flex justify-end">
                @if ($canGenerateSummary)
                    <button
                        type="button"
                        data-summary-run
                        data-url="{{ $summaryUrl }}"
                        @if ($livewire ?? false)
                            wire:click="generateSummary(true)"
                            wire:loading.attr="disabled"
                            wire:target="generateSummary"
                        @endif
                        class="inline-flex min-h-9 items-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#334155] transition hover:bg-[#F7F9FD]"
                    >
                        <i class="fa-solid {{ !$summary ? 'fa-wand-magic-sparkles' : 'fa-rotate' }}"></i>
                        {{ !$summary ? 'Generate summary with AI' : (!empty($summary['fallback']) ? 'Try AI summary again' : 'Regenerate summary') }}
                    </button>
                @else
                    <p class="text-xs text-[#64748B]">AI summary is available after this week is sent for review.</p>
                @endif
            </div>
        </div>

        @if ($flags->isNotEmpty())
            <section class="mt-4 rounded-xl border border-[#FDE68A] bg-[#FFFBEB] px-3.5 py-3">
                <h4 class="mb-1.5 text-xs font-extrabold uppercase tracking-wide text-[#92400E]">
                    <i class="fa-solid fa-triangle-exclamation mr-1"></i> Worth a look · in the student's own words
                </h4>
                <ul class="divide-y divide-[#FDE68A]">
                    @foreach ($flags as $flag)
                        <li class="flex flex-wrap items-start gap-x-3 gap-y-1 py-2">
                            <a
                                href="#entry-{{ $flag['entry_id'] }}"
                                x-on:click.prevent="document.getElementById('entry-{{ $flag['entry_id'] }}')?.scrollIntoView({ behavior: 'smooth', block: 'center' })"
                                class="whitespace-nowrap pt-0.5 text-xs font-bold text-[#475569] hover:text-[#1F45D6] hover:underline"
                            >{{ \Carbon\Carbon::parse($flag['date'])->format('D d M') }}</a>
                            <div class="min-w-0 flex-1">
                                <blockquote class="break-words text-sm text-[#1E293B]">“{{ $flag['quote'] }}”</blockquote>
                                <p class="mt-0.5 text-xs text-[#92400E]">{{ $flag['reason'] }}</p>
                            </div>
                        </li>
                    @endforeach
                </ul>

                <div class="mt-3 flex flex-wrap gap-2">
                    <a
                        href="/lecturer/students/{{ $studentId }}?week={{ $week }}&amp;clarify=1#clarification-panel"
                        class="inline-flex min-h-9 items-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#334155] transition hover:bg-[#F7F9FD]"
                    ><i class="fa-regular fa-comment-dots"></i> Request clarification</a>
                    <a
                        href="#entry-{{ $flags->first()['entry_id'] }}"
                        x-on:click.prevent="document.getElementById('entry-{{ $flags->first()['entry_id'] }}')?.scrollIntoView({ behavior: 'smooth', block: 'center' })"
                        class="inline-flex min-h-9 items-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#334155] transition hover:bg-[#F7F9FD]"
                    ><i class="fa-solid fa-arrow-down"></i> Show these entries</a>
                </div>
            </section>
        @else
            <p class="mt-3 text-sm text-[#475569]">No entries were flagged for more detail.</p>
        @endif

        @if ($topics->isNotEmpty())
            <section class="mt-4">
                <h4 class="mb-1.5 text-xs font-semibold text-[#64748B]">Work covered</h4>
                <div class="flex flex-wrap gap-1.5">
                    @foreach ($topics as $topic)
                        <span class="{{ !empty($topic['unclear']) ? 'border border-dashed border-[#94A3B8] bg-white text-[#475569]' : 'bg-[#EAE7FF] text-[#5145CD]' }} inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[11px] font-semibold">
                            {{ $topic['name'] }} · {{ $topic['day_count'] }} {{ \Illuminate\Support\Str::plural('day', $topic['day_count']) }}
                            @if (!empty($topic['unclear']))
                                <span class="font-bold">· unclear</span>
                            @endif
                        </span>
                    @endforeach
                </div>
            </section>
        @endif

        @if ($days->isNotEmpty())
            <details class="mt-4 border-t border-[#E2E8F0] pt-3">
                <summary class="cursor-pointer text-sm font-semibold text-[#1F45D6] hover:underline">Show day-by-day summary</summary>
                <ul class="mt-2 divide-y divide-[#EDF0F7]">
                    @foreach ($days as $day)
                        <li class="flex flex-wrap items-start gap-x-3 gap-y-1 py-2 text-[13px]">
                            <a
                                href="#entry-{{ $day['entry_id'] }}"
                                x-on:click.prevent="document.getElementById('entry-{{ $day['entry_id'] }}')?.scrollIntoView({ behavior: 'smooth', block: 'center' })"
                                class="whitespace-nowrap font-bold text-[#5B6478] hover:text-[#1F45D6] hover:underline"
                            >{{ \Carbon\Carbon::parse($day['date'])->format('D d M') }}</a>
                            <span class="min-w-0 flex-1 break-words text-[#334155]">{{ $day['summary'] }}</span>
                            @if (!empty($day['flagged']))
                                <span class="whitespace-nowrap rounded-full bg-[#FEF3C7] px-2 py-0.5 text-[10px] font-bold text-[#92400E]">Needs detail</span>
                            @endif
                        </li>
                    @endforeach
                </ul>
            </details>
        @endif
    @endif

    <div class="mt-4 flex flex-wrap items-center justify-between gap-2 border-t border-[#E2E8F0] pt-2 text-[11px] text-[#64748B]">
        <span>
            @if ($fallback)
                AI review unavailable; files are not read.
            @else
                Written by AI from the student's text only. Files are not read. Check the original entries below.
            @endif
            @if (!empty($generatedAt))
                &middot; {{ \Carbon\Carbon::parse($generatedAt)->timezone(\App\Models\Attendance::TIMEZONE)->format('d M, H:i') }}
            @endif
        </span>
    </div>
@endif
