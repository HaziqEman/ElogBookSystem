<section
    id="week-summary"
    data-hard-load
    x-data="{ expanded: true }"
    x-on:lecturer-week-summary-generated="expanded = true"
    class="rounded-[18px] border border-[#DDD0FB] bg-gradient-to-br from-[#F7F3FF] to-white p-4 shadow-[0_10px_26px_rgba(80,70,180,0.12)] min-[900px]:sticky min-[900px]:top-[110px]"
>
    <div class="mb-2 flex items-center justify-between gap-2">
        <div class="flex min-w-0 items-center gap-2">
            <span class="flex h-8 w-8 flex-none items-center justify-center rounded-[10px] bg-[#F0EAFF] text-[#6D28D9]">
                <i class="fa-solid fa-wand-magic-sparkles text-sm"></i>
            </span>
            <h3 class="truncate text-sm font-extrabold">AI Weekly Summary</h3>
        </div>
        <div class="flex flex-none items-center gap-2">
            <span class="rounded-full bg-white/80 px-2.5 py-1 text-[10px] font-bold text-[#5145CD]">Week {{ $week }}</span>
            <button
                type="button"
                x-on:click="expanded = ! expanded"
                x-bind:aria-expanded="expanded.toString()"
                x-bind:aria-label="expanded ? 'Collapse AI weekly summary' : 'Expand AI weekly summary'"
                aria-controls="lecturer-week-summary-body"
                class="flex h-7 w-7 items-center justify-center rounded-lg text-[#6D28D9] transition hover:bg-white focus:outline-none focus-visible:ring-2 focus-visible:ring-[#6D28D9]"
            ><i class="fa-solid text-xs" x-bind:class="expanded ? 'fa-chevron-up' : 'fa-chevron-down'" aria-hidden="true"></i></button>
        </div>
    </div>

    <div id="lecturer-week-summary-body" x-show="expanded" x-transition>
        <div wire:loading wire:target="generateSummary" aria-live="polite" class="py-2 text-sm text-[#5B6478]">
            <i class="fa-solid fa-spinner fa-spin mr-1"></i> Writing the summary...
        </div>
        <div wire:loading.remove wire:target="generateSummary">
            @if ($error)
                <p role="alert" class="mb-3 rounded-xl border border-[#FBCFCB] bg-[#FFF1EF] px-3 py-2 text-sm text-[#9F1239]">{{ $error }}</p>
            @endif
            @include('lecturer.students.week-summary', [
                'summary' => $summary,
                'generatedAt' => $generatedAt,
                'studentId' => $studentId,
                'week' => $week,
                'canGenerateSummary' => $canGenerateSummary,
                'summaryUrl' => $summaryUrl,
                'livewire' => true,
            ])
        </div>
    </div>
</section>
