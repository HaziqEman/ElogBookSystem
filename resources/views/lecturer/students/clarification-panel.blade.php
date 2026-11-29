@php
    $draftIds = old('entry_ids', $draft['entry_ids'] ?? $flags->pluck('entry_id')->all());
    $draftIds = array_map('intval', is_array($draftIds) ? $draftIds : []);
    $attendance = old('attendance', $draft['attendance'] ?? true);
    $replyBy = old(
        'reply_by',
        $draft['reply_by'] ?? \Carbon\Carbon::now(\App\Models\Attendance::TIMEZONE)->addDays(5)->toDateString(),
    );
@endphp

<section
    id="clarification-panel"
    class="rounded-[22px] border border-[#C7D9FF] bg-[#F8FAFF] p-5"
>
    <div class="mb-1 flex flex-wrap items-start justify-between gap-2">
        <div>
            <h3 class="text-base font-extrabold">Request clarification</h3>
            <p class="text-sm text-[#5B6478]">To {{ $student->name }} · Week {{ $week }}</p>
        </div>
    </div>

    <form
        method="POST"
        action="{{ route('lecturer.weeks.clarification-draft', [$student->student_id, $week]) }}"
    >
        @csrf
        <div class="divide-y divide-[#E2E8F0] border-y border-[#E2E8F0]">
            @foreach ($flags as $flag)
                @php $entryId = (int) ($flag['entry_id'] ?? 0); @endphp
                <label class="flex cursor-pointer items-start gap-3 py-2.5">
                    <input
                        type="checkbox"
                        name="entry_ids[]"
                        value="{{ $entryId }}"
                        @checked(in_array($entryId, $draftIds, true))
                        class="mt-1 h-4 w-4 rounded border-[#94A3B8] text-[#2F5BFF] focus:ring-[#2F5BFF]"
                    >
                    <span class="min-w-0 flex-1 text-sm text-[#1E293B]">
                        <span class="mr-2 inline-block w-[54px] text-xs font-semibold text-[#64748B]">
                            {{ \Carbon\Carbon::parse($flag['date'])->format('D d M') }}
                        </span>
                        <span class="break-words">“{{ $flag['quote'] }}”</span>
                        <span class="mt-0.5 block pl-[62px] text-xs text-[#92400E]">{{ $flag['reason'] }}</span>
                    </span>
                </label>
            @endforeach
        </div>

        <div class="mt-3 flex flex-wrap items-end justify-between gap-4">
            <div class="space-y-3">
                <label class="flex items-center gap-2 text-sm text-[#334155]">
                    <input
                        type="checkbox"
                        name="attendance"
                        value="1"
                        @checked((bool) $attendance)
                        class="h-4 w-4 rounded border-[#94A3B8] text-[#2F5BFF] focus:ring-[#2F5BFF]"
                    >
                    Also ask about attendance
                </label>
                <label class="flex flex-wrap items-center gap-2 text-sm text-[#334155]">
                    <span class="font-semibold">Reply by</span>
                    <input
                        type="date"
                        name="reply_by"
                        value="{{ $replyBy }}"
                        min="{{ \Carbon\Carbon::now(\App\Models\Attendance::TIMEZONE)->toDateString() }}"
                        required
                        class="min-h-10 rounded-xl border border-[#CBD3E3] bg-white px-3 text-sm"
                    >
                </label>
            </div>
            <div class="flex gap-2">
                <a
                    href="#week-summary-body"
                    class="inline-flex min-h-10 items-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-4 text-sm font-bold text-[#334155]"
                ><i class="fa-solid fa-arrow-left"></i> Back</a>
                <button
                    type="submit"
                    class="inline-flex min-h-10 items-center gap-1.5 rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6]"
                >Review in chat <i class="fa-solid fa-arrow-right"></i></button>
            </div>
        </div>
    </form>
</section>
