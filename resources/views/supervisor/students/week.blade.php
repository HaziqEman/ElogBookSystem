@extends('layouts.app')

@section('content')
    @include('partials.google-fonts', ['includeCaveat' => false])
    @php
        $chipClass = [
            'waiting' => 'bg-[#FEF3C7] text-[#7C2D12]',
            'reviewed' => 'bg-[#D1FAE5] text-[#065F46]',
            'revision' => 'bg-[#FFEDD5] text-[#9A3412]',
            'current' => 'bg-[#E8EFFF] text-[#1F45D6]',
            'empty' => 'bg-[#EEF1F7] text-[#94A3B8]',
            'locked' => 'bg-[#EEF1F7] text-[#CBD3E3]',
        ];
        $chipHint = [
            'waiting' => 'Waiting for your review',
            'reviewed' => 'Reviewed',
            'revision' => 'Sent back for revision',
            'current' => 'In progress, not sent yet',
            'empty' => 'No entries',
            'locked' => 'Not open yet',
        ];
        $statusBadge = [
            \App\Models\Logbook::SUPERVISOR_STATUS_PENDING => 'bg-[#FEF3C7] text-[#92400E]',
            \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED => 'bg-[#D1FAE5] text-[#065F46]',
            \App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED => 'bg-[#FFE4E6] text-[#9F1239]',
        ];
        $card =
            'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]';
        $entriesTotal = collect($selected['entries'] ?? [])->count();
        $workingDaysTotal = collect($selected['days'] ?? [])->where('working', true)->count();
        $entryPercent = $workingDaysTotal > 0
            ? min(100, (int) round($entriesTotal / $workingDaysTotal * 100))
            : 0;
        $waitingPercent = $entriesTotal > 0
            ? min(100, (int) round(($selected['pending'] ?? 0) / $entriesTotal * 100))
            : 0;
        $validatedPercent = $entriesTotal > 0
            ? min(100, (int) round(($selected['validated'] ?? 0) / $entriesTotal * 100))
            : 0;
        $revisionPercent = $entriesTotal > 0
            ? min(100, (int) round(($selected['revision'] ?? 0) / $entriesTotal * 100))
            : 0;
        $initials = \Illuminate\Support\Str::of($student->name)
            ->explode(' ')
            ->filter()
            ->take(2)
            ->map(fn($p) => mb_substr($p, 0, 1))
            ->implode('');
    @endphp

    <div
        class="space-y-5"
        style="font-family:'Plus Jakarta Sans',ui-sans-serif,system-ui,sans-serif"
    >
        <a
            href="/supervisor/dashboard"
            class="inline-flex items-center gap-2 text-sm font-bold text-[#1F45D6] hover:underline"
        ><i class="fa-solid fa-arrow-left"></i> Back to dashboard</a>

        @if (session('success'))
            <div
                class="rounded-2xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700">
                {{ session('success') }}</div>
        @endif
        @if (session('error'))
            <div
                class="rounded-2xl border border-[#FBCFCB] bg-[#FFF1EF] px-4 py-3 text-sm text-[#9F1239]">
                {{ session('error') }}</div>
        @endif
        @if ($errors->any())
            <div
                class="rounded-2xl border border-[#FBCFCB] bg-[#FFF1EF] px-4 py-3 text-sm text-[#9F1239]">
                <ul class="list-disc pl-5">
                    @foreach ($errors->all() as $error)
                        <li>{{ $error }}</li>
                    @endforeach
                </ul>
            </div>
        @endif

        {{-- Student + week picker --}}
        <section class="{{ $card }} px-6 py-5">
            <div class="flex flex-wrap items-center justify-between gap-4">
                <div class="flex items-center gap-3.5">
                    <span
                        class="flex h-12 w-12 flex-none items-center justify-center rounded-full bg-[#2F5BFF] text-sm font-extrabold text-white"
                    >{{ $initials }}</span>
                    <div>
                        <h1 class="text-xl font-extrabold leading-tight">{{ $student->name }}</h1>
                        <p class="text-[13px] text-[#5B6478]">{{ $student->matric_no }} &middot;
                            {{ $student->course }}</p>
                        <div class="mt-2 flex flex-wrap gap-2 text-xs">
                            <span class="rounded-full bg-[#EEF2FB] px-2.5 py-1 font-semibold text-[#334155]">
                                <i class="fa-solid fa-building-user mr-1"></i>Supervisor review
                            </span>
                            @if ($planner->hasStart())
                                <span class="rounded-full bg-[#EEF2FB] px-2.5 py-1 font-semibold text-[#334155]">
                                    <i class="fa-regular fa-calendar mr-1"></i>{{ $planner->start()->format('d M Y') }} to {{ $planner->weekStart($planner->totalWeeks())->addDays(6)->format('d M Y') }}
                                </span>
                                <span class="rounded-full bg-[#EEF2FB] px-2.5 py-1 font-semibold text-[#334155]">{{ $planner->workingDaysLabel() }}</span>
                            @endif
                        </div>
                    </div>
                </div>
                <div class="flex flex-wrap gap-2">
                    <a
                        href="{{ route('supervisor.student.logbooks.pdf', $student->student_id) }}"
                        class="flex min-h-10 items-center gap-2 rounded-xl border border-[#CBD3E3] bg-white px-4 text-sm font-bold text-[#1F45D6] transition hover:bg-[#F3F5FC]"
                    ><i class="fa-solid fa-file-pdf"></i> Export logbook PDF</a>
                    <a
                        href="/supervisor/messages/with/{{ $student->student_id }}"
                        class="flex min-h-10 items-center gap-2 rounded-xl border border-[#CBD3E3] bg-white px-4 text-sm font-bold text-[#1F45D6] transition hover:bg-[#F3F5FC]"
                    ><i class="fa-solid fa-comment"></i> Message</a>
                    <a
                        href="/supervisor/students/{{ $student->student_id }}/evaluation"
                        class="flex min-h-10 items-center gap-2 rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6]"
                    ><i class="fa-solid fa-clipboard-check"></i> Final evaluation</a>
                </div>
            </div>

            @if ($total > 0)
                <div class="mt-4 flex flex-wrap gap-2">
                    @foreach ($chips as $chip)
                        @php
                            $active = $selected && $selected['number'] === $chip['number'];
                            $chipTitle = $chipHint[$chip['state']]
                                . ($chip['pending'] ? ' ('.$chip['pending'].' waiting)' : '')
                                . ($chip['attendance_gap'] > 0
                                    ? ' · Attendance gap: '.$chip['attendance_gap'].' missing attendance '.\Illuminate\Support\Str::plural('day', $chip['attendance_gap'])
                                    : '');
                        @endphp
                        @if ($chip['state'] === 'locked')
                            <span
                                title="{{ $chipHint['locked'] }}"
                                class="{{ $chipClass['locked'] }} flex min-h-[40px] min-w-[50px] items-center justify-center rounded-xl px-3 text-sm font-extrabold"
                            >W{{ $chip['number'] }}</span>
                        @else
                            <a
                                href="/supervisor/students/{{ $student->student_id }}?week={{ $chip['number'] }}#logbook"
                                title="{{ $chipTitle }}"
                                class="{{ $chipClass[$chip['state']] }} {{ $active ? 'ring-2 ring-[#2F5BFF] ring-offset-2' : '' }} relative flex min-h-[40px] min-w-[50px] items-center justify-center gap-1 rounded-xl px-3 text-sm font-extrabold transition"
                            >W{{ $chip['number'] }}@if ($chip['state'] === 'waiting')
                                    <span class="h-1.5 w-1.5 rounded-full bg-[#C2410C]"></span>
                                @endif
                                @if ($chip['attendance_gap'] > 0)
                                    <span aria-hidden="true" class="absolute bottom-1 left-1/2 h-[3px] w-4 -translate-x-1/2 rounded-full bg-[#F43F5E]"></span>
                                @endif
                            </a>
                        @endif
                    @endforeach
                </div>
                <div
                    class="mt-3 flex flex-wrap gap-x-4 gap-y-1 text-[11px] font-semibold text-[#5B6478]">
                    <span><span
                            class="mr-1 inline-block h-2 w-2 rounded-full bg-[#FDBA3B]"></span>Waiting</span>
                    <span><span
                            class="mr-1 inline-block h-2 w-2 rounded-full bg-[#34D399]"></span>Reviewed</span>
                    <span><span
                            class="mr-1 inline-block h-2 w-2 rounded-full bg-[#FB923C]"></span>Revision</span>
                    <span><span class="mr-1 inline-block h-2 w-2 rounded-full bg-[#2F5BFF]"></span>In
                        progress (not sent yet)</span>
                    <span><span class="mr-1 inline-block h-[3px] w-4 rounded-full bg-[#F43F5E] align-middle"></span>Attendance gap (missing attendance)</span>
                </div>
            @endif
        </section>

        @if ($selected)
            <section class="grid grid-cols-2 gap-2.5 min-[900px]:grid-cols-4">
                <div class="rounded-[18px] border border-[#D3E0FF] bg-[#EEF3FF] p-3.5">
                    <div class="flex items-center gap-2 text-xs font-semibold text-[#334155]"><span class="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[#2F5BFF]"><i class="fa-solid fa-book-open"></i></span>Logbook entries</div>
                    <div class="mt-1 text-xl font-extrabold">{{ $selected['entries']->count() }}</div>
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/80"><span class="block h-full rounded-full bg-[#2F5BFF]" style="width:{{ $entryPercent }}%"></span></div>
                    <p class="mt-1 text-[10px] text-[#5B6478]">For {{ $workingDaysTotal }} working {{ \Illuminate\Support\Str::plural('day', $workingDaysTotal) }}</p>
                </div>
                <div class="rounded-[18px] border border-[#FDE2B8] bg-[#FFF7EA] p-3.5">
                    <div class="flex items-center gap-2 text-xs font-semibold text-[#334155]"><span class="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[#B45309]"><i class="fa-solid fa-hourglass-half"></i></span>Waiting</div>
                    <div class="mt-1 text-xl font-extrabold">{{ $selected['pending'] }}</div>
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/80"><span class="block h-full rounded-full bg-[#F0A020]" style="width:{{ $waitingPercent }}%"></span></div>
                    <p class="mt-1 text-[10px] text-[#5B6478]">Need your review</p>
                </div>
                <div class="rounded-[18px] border border-[#BFEBD3] bg-[#EEFAF3] p-3.5">
                    <div class="flex items-center gap-2 text-xs font-semibold text-[#334155]"><span class="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[#047857]"><i class="fa-solid fa-circle-check"></i></span>Validated</div>
                    <div class="mt-1 text-xl font-extrabold">{{ $selected['validated'] }}</div>
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/80"><span class="block h-full rounded-full bg-[#22B573]" style="width:{{ $validatedPercent }}%"></span></div>
                    <p class="mt-1 text-[10px] text-[#5B6478]">Approved entries</p>
                </div>
                <div class="rounded-[18px] border border-[#DDD0FB] bg-[#F5F0FF] p-3.5">
                    <div class="flex items-center gap-2 text-xs font-semibold text-[#334155]"><span class="flex h-7 w-7 items-center justify-center rounded-lg bg-white text-[#6D28D9]"><i class="fa-solid fa-rotate-left"></i></span>Needs revision</div>
                    <div class="mt-1 text-xl font-extrabold">{{ $selected['revision'] }}</div>
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/80"><span class="block h-full rounded-full bg-[#8B5CF6]" style="width:{{ $revisionPercent }}%"></span></div>
                    <p class="mt-1 text-[10px] text-[#5B6478]">Sent back to student</p>
                </div>
            </section>
        @endif

        @if (!$selected)
            <div
                class="rounded-[22px] border border-dashed border-[#C3CCEA] bg-[#F5F7FF] px-6 py-12 text-center text-sm text-[#5B6478]">
                This student's internship dates have not been set yet.</div>
        @else
            <form
                id="week-form"
                method="POST"
                action="/supervisor/students/{{ $student->student_id }}/weeks/{{ $selected['number'] }}/review"
                class="grid grid-cols-1 items-start gap-4 min-[900px]:grid-cols-[minmax(0,1.35fr)_minmax(360px,1fr)]"
            >
                @csrf

                <div class="space-y-4">
                    <div id="logbook" class="flex flex-wrap items-end justify-between gap-2">
                        <div class="min-w-0 flex-1">
                            <h2 class="text-2xl font-extrabold">Week {{ $selected['number'] }}</h2>
                            <p class="text-[13px] text-[#5B6478]">
                                {{ $selected['start']->format('d M') }} to
                                {{ $selected['end']->format('d M Y') }}
                                @if ($selected['sent'])
                                    &middot; sent
                                    {{ optional($selected['submission']->sent_at)->timezone(\App\Models\Attendance::TIMEZONE)->format('d M, H:i') }}
                                @endif
                            </p>
                        </div>
                        <div role="group" aria-label="Review status" class="flex flex-wrap items-center gap-1.5">
                            <span class="sr-only">Review status</span>
                            <span class="rounded-full bg-[#FEF3C7] px-2.5 py-1 text-[11px] font-bold text-[#7C2D12]">{{ $selected['pending'] }} Waiting</span>
                            <span class="rounded-full bg-[#D1FAE5] px-2.5 py-1 text-[11px] font-bold text-[#065F46]">{{ $selected['validated'] }} Validated</span>
                            <span class="rounded-full bg-[#FFEDD5] px-2.5 py-1 text-[11px] font-bold text-[#9A3412]">{{ $selected['revision'] }} Revision</span>
                            @if (!$selected['sent'])
                                <span class="rounded-full bg-[#E8EFFF] px-2.5 py-1 text-[11px] font-bold text-[#1F45D6]">In progress · sent after {{ $selected['closes']->format('d M') }}</span>
                            @endif
                        </div>
                    </div>

                    {{-- Day by day --}}
                    <div id="week-entries" class="space-y-2.5">
                        @foreach ($selected['days'] as $day)
                            <article
                                class="{{ $day['state'] === 'missing' ? 'border-[#FBCFCB] bg-[#FFF8F7]' : ($day['state'] === 'upcoming' ? 'border-[#E7ECF6] bg-[#F7F9FD]' : 'border-[#E7ECF6] bg-white') }} flex flex-wrap items-start gap-3 rounded-[18px] border p-3"
                            >
                                <div class="w-14 flex-none pt-0.5 text-center">
                                    <div class="text-xs font-extrabold tracking-wider text-[#5B6478]">
                                        {{ strtoupper($day['date']->format('D')) }}</div>
                                    <div class="text-[26px] font-extrabold leading-none">
                                        {{ $day['date']->format('d') }}</div>
                                    @if ($day['extra'])
                                        <div
                                            class="mx-auto mt-1 w-fit rounded bg-[#FEF3C7] px-1.5 text-[10px] font-extrabold text-[#7C2D12]">
                                            Extra day</div>
                                    @endif
                                </div>

                                <div class="min-w-0 flex-[1_1_300px] space-y-3">
                                    @if ($day['attendance'] && $day['attendance']->check_in)
                                        <div class="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs">
                                            <span class="inline-flex items-center gap-1.5 rounded-full bg-[#D1FAE5] px-2.5 py-1 font-bold text-[#065F46]">
                                                <i class="fa-solid fa-circle-check"></i> Attendance recorded
                                            </span>
                                            <span class="text-[#5B6478]">
                                                Clock in {{ $day['attendance']->checkInLocal() }}
                                                @if ($day['attendance']->check_out)
                                                    · Clock out {{ $day['attendance']->checkOutLocal() }}
                                                @endif
                                                @if ($day['attendance']->workModeLabel())
                                                    · {{ $day['attendance']->workModeLabel() }}
                                                @endif
                                            </span>
                                        </div>
                                    @elseif ($day['working'] && !in_array($day['state'], ['dayoff', 'today', 'upcoming'], true))
                                        <span class="inline-flex items-center gap-1.5 rounded-full bg-[#FFE4E6] px-2.5 py-1 text-xs font-bold text-[#9F1239]">
                                            <i class="fa-solid fa-circle-exclamation"></i> No attendance recorded
                                        </span>
                                    @elseif ($day['working'] && $day['state'] === 'today')
                                        <span class="inline-flex items-center gap-1.5 rounded-full bg-[#EEF2FF] px-2.5 py-1 text-xs font-bold text-[#3730A3]">
                                            <i class="fa-regular fa-clock"></i> Attendance not recorded yet
                                        </span>
                                    @endif

                                    @if ($day['state'] === 'entries')
                                        @foreach ($day['entries'] as $entry)
                                            @php
                                                $status = $entry->supervisor_status ?? \App\Models\Logbook::SUPERVISOR_STATUS_PENDING;
                                                $isPending = $status === \App\Models\Logbook::SUPERVISOR_STATUS_PENDING;
                                                $canDecide = $selected['sent'] && $isPending;
                                                $choice = old(
                                                    'decision.' . $entry->logbook_id,
                                                    \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED,
                                                );
                                                $lastFeedback = $entry->feedbacks
                                                    ->sortByDesc('feedback_id')
                                                    ->first();
                                            @endphp
                                            <div
                                                id="entry-{{ $entry->logbook_id }}"
                                                class="{{ $loop->first ? '' : 'border-t border-[#EDF0F7] pt-3' }}"
                                                data-entry
                                            >
                                                <div class="mb-1.5 flex flex-wrap items-center gap-2">
                                                    <span
                                                        class="{{ $statusBadge[$status] ?? $statusBadge[\App\Models\Logbook::SUPERVISOR_STATUS_PENDING] }} rounded-full px-2.5 py-1 text-xs font-bold"
                                                    >{{ $status === \App\Models\Logbook::SUPERVISOR_STATUS_PENDING && !$selected['sent'] ? 'Not sent yet' : $status }}</span>
                                                </div>

                                                <button
                                                    type="button"
                                                    data-entry-modal-open="{{ $entry->logbook_id }}"
                                                    data-entry-date="{{ $day['date']->format('l, d M Y') }}"
                                                    data-entry-status="{{ $status === \App\Models\Logbook::SUPERVISOR_STATUS_PENDING && !$selected['sent'] ? 'Not sent yet' : $status }}"
                                                    aria-haspopup="dialog"
                                                    aria-label="Open full logbook details for {{ $day['date']->format('l, d M') }}"
                                                    class="group w-full rounded-xl border border-transparent bg-[#F8FAFC] px-3 py-2 text-left transition hover:border-[#D3E0FF] hover:bg-[#F3F5FC] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF]"
                                                >
                                                    <span class="line-clamp-2 whitespace-pre-line break-words text-sm leading-relaxed text-[#334155]">{{ $entry->description }}</span>
                                                    <span class="mt-2 flex items-center justify-between gap-2 text-[11px] font-bold text-[#1F45D6]">
                                                        <span>Open full details</span>
                                                        <span class="flex items-center gap-2">
                                                            @if ($entry->attachments->isNotEmpty())
                                                                <span class="font-semibold text-[#64748B]">{{ $entry->attachments->count() }} {{ \Illuminate\Support\Str::plural('attachment', $entry->attachments->count()) }}</span>
                                                            @endif
                                                            <i class="fa-solid fa-arrow-up-right-from-square"></i>
                                                        </span>
                                                    </span>
                                                </button>

                                                <template id="entry-details-{{ $entry->logbook_id }}">
                                                    <div class="space-y-4">
                                                        <section class="rounded-2xl bg-[#F7F9FD] p-4">
                                                            <div class="mb-2 flex flex-wrap items-center gap-2">
                                                                <span class="rounded-full px-2.5 py-1 text-xs font-bold {{ $statusBadge[$status] ?? $statusBadge[\App\Models\Logbook::SUPERVISOR_STATUS_PENDING] }}">
                                                                    {{ $status === \App\Models\Logbook::SUPERVISOR_STATUS_PENDING && !$selected['sent'] ? 'Not sent yet' : $status }}
                                                                </span>
                                                                <span class="text-xs font-semibold text-[#64748B]">Week {{ $selected['number'] }}</span>
                                                            </div>
                                                            <h3 class="text-sm font-extrabold text-[#172554]">{{ $entry->title ?: 'Logbook entry' }}</h3>
                                                            <p class="mt-2 whitespace-pre-line break-words text-sm leading-relaxed text-[#334155]">{{ $entry->description }}</p>
                                                            <a
                                                                href="/supervisor/logbook/{{ $entry->logbook_id }}"
                                                                class="mt-3 inline-flex text-xs font-bold text-[#1F45D6] hover:underline"
                                                            >Open single entry</a>
                                                        </section>

                                                        @if ($day['attendance'] && $day['attendance']->check_in)
                                                            <section class="rounded-2xl border border-[#BFEBD3] bg-[#EEFAF3] p-4">
                                                                <h3 class="text-xs font-extrabold uppercase tracking-wide text-[#065F46]">Attendance</h3>
                                                                <p class="mt-1 text-sm text-[#334155]">
                                                                    Clock in {{ $day['attendance']->checkInLocal() }}
                                                                    @if ($day['attendance']->check_out)
                                                                        · Clock out {{ $day['attendance']->checkOutLocal() }}
                                                                    @endif
                                                                    @if ($day['attendance']->workModeLabel())
                                                                        · {{ $day['attendance']->workModeLabel() }}
                                                                    @endif
                                                                </p>
                                                            </section>
                                                        @endif

                                                        @if ($entry->attachments->isNotEmpty())
                                                            <section>
                                                                <h3 class="mb-2 text-xs font-extrabold uppercase tracking-wide text-[#64748B]">Attachments</h3>
                                                                @include('supervisor.students.attachment-previews', [
                                                                    'attachments' => $entry->attachments,
                                                                ])
                                                            </section>
                                                        @endif

                                                        @if ($lastFeedback)
                                                            <section class="rounded-2xl border border-[#E3E8F2] bg-white p-4">
                                                                <h3 class="text-xs font-extrabold uppercase tracking-wide text-[#64748B]">Your comment</h3>
                                                                <p class="mt-1 whitespace-pre-line break-words text-sm leading-relaxed text-[#334155]">{{ $lastFeedback->comment }}</p>
                                                            </section>
                                                        @endif
                                                    </div>
                                                </template>

                                                @if ($canDecide)
                                                    <div
                                                        class="mt-3"
                                                        data-decision-box
                                                    >
                                                        <div
                                                            class="inline-flex overflow-hidden rounded-xl border border-[#CBD3E3] text-xs font-bold">
                                                            <label class="cursor-pointer">
                                                                <input
                                                                    type="radio"
                                                                    class="peer sr-only"
                                                                    name="decision[{{ $entry->logbook_id }}]"
                                                                    value="{{ \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED }}"
                                                                    {{ $choice === \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED ? 'checked' : '' }}
                                                                >
                                                                <span
                                                                    class="flex min-h-9 items-center gap-1.5 px-3.5 text-[#334155] transition peer-checked:bg-[#10B981] peer-checked:text-white"
                                                                ><i class="fa-solid fa-check"></i>
                                                                    Validate</span>
                                                            </label>
                                                            <label
                                                                class="cursor-pointer border-l border-[#CBD3E3]"
                                                            >
                                                                <input
                                                                    type="radio"
                                                                    class="peer sr-only"
                                                                    name="decision[{{ $entry->logbook_id }}]"
                                                                    value="{{ \App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED }}"
                                                                    {{ $choice === \App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED ? 'checked' : '' }}
                                                                >
                                                                <span
                                                                    class="flex min-h-9 items-center gap-1.5 px-3.5 text-[#334155] transition peer-checked:bg-[#F59E0B] peer-checked:text-[#1F2937]"
                                                                ><i class="fa-solid fa-rotate-left"></i>
                                                                    Needs revision</span>
                                                            </label>
                                                        </div>
                                                        <div
                                                            data-comment-box
                                                            class="{{ $choice === \App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED ? '' : 'hidden' }} mt-2"
                                                        >
                                                            <textarea
                                                                name="comment[{{ $entry->logbook_id }}]"
                                                                rows="2"
                                                                maxlength="2000"
                                                                placeholder="What does the student need to change?"
                                                                class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
                                                            >{{ old('comment.' . $entry->logbook_id) }}</textarea>
                                                        </div>
                                                    </div>
                                                @endif
                                            </div>
                                        @endforeach
                                    @elseif($day['state'] === 'dayoff')
                                        <div class="flex flex-wrap items-center gap-2">
                                            <span
                                                class="rounded-full bg-[#FEF3C7] px-2.5 py-1 text-xs font-bold text-[#7C2D12]"
                                            >{{ $day['off']->dayOffLabel() }}</span>
                                            <span class="text-xs font-semibold text-[#5B6478]">No entry
                                                needed</span>
                                        </div>
                                        @if ($day['off']->note)
                                            <p class="break-words text-sm text-[#334155]">
                                                {{ $day['off']->note }}</p>
                                        @endif
                                        @if ($day['off']->hasMc())
                                            <a
                                                href="/attendance/{{ $day['off']->attendance_id }}/mc"
                                                target="_blank"
                                                rel="noopener"
                                                class="inline-flex min-h-8 items-center gap-1.5 rounded-[9px] bg-[#EEF2FB] px-2.5 text-xs font-medium text-[#1E293B] hover:bg-[#E1E8F8]"
                                            ><i class="fa-solid fa-file-medical text-[#BE123C]"></i>
                                                {{ $day['off']->mc_file_name }}</a>
                                        @endif
                                    @elseif($day['state'] === 'missing')
                                        <span
                                            class="rounded-full bg-[#FFE4E6] px-2.5 py-1 text-xs font-bold text-[#9F1239]"
                                        >No entry</span>
                                        <p class="text-sm text-[#5B6478]">The student did not write an
                                            entry for this day.</p>
                                    @elseif($day['state'] === 'today')
                                        <span
                                            class="rounded-full bg-[#E8EFFF] px-2.5 py-1 text-xs font-bold text-[#1F45D6]"
                                        >Today</span>
                                        <p class="text-sm text-[#5B6478]">Not written yet.</p>
                                    @else
                                        <span
                                            class="rounded-full bg-[#EEF1F7] px-2.5 py-1 text-xs font-bold text-[#5B6478]"
                                        >Upcoming</span>
                                    @endif
                                </div>
                            </article>
                        @endforeach

                        @if ($selected['days']->isEmpty())
                            <div
                                class="rounded-[20px] border border-dashed border-[#C3CCEA] bg-[#F5F7FF] p-8 text-center text-sm text-[#5B6478]">
                                Nothing to show for this week.</div>
                        @endif
                    </div>
                </div>

                <aside class="min-w-0 space-y-3 min-[900px]:sticky min-[900px]:top-[110px]">
                    @if ($selected['entries']->isNotEmpty())
                        <section
                            id="week-summary"
                            data-url="/supervisor/students/{{ $student->student_id }}/weeks/{{ $selected['number'] }}/summary"
                            data-auto="{{ $selected['summary'] || !$selected['sent'] ? '0' : '1' }}"
                            class="rounded-[18px] border border-[#DDD0FB] bg-gradient-to-br from-[#F7F3FF] to-white p-4 shadow-[0_10px_26px_rgba(80,70,180,0.12)]"
                        >
                            <div class="mb-2 flex items-center justify-between gap-2">
                                <div class="flex min-w-0 items-center gap-2">
                                    <span class="flex h-8 w-8 flex-none items-center justify-center rounded-[10px] bg-[#F0EAFF] text-[#6D28D9]"><i class="fa-solid fa-wand-magic-sparkles text-sm"></i></span>
                                    <h3 class="truncate text-sm font-extrabold">AI Weekly Summary</h3>
                                </div>
                                <div class="flex flex-none items-center gap-2">
                                    <span class="rounded-full bg-white/80 px-2.5 py-1 text-[10px] font-bold text-[#5145CD]">Week {{ $selected['number'] }}</span>
                                    <button
                                        type="button"
                                        data-summary-collapse
                                        aria-controls="week-summary-body"
                                        aria-expanded="true"
                                        aria-label="Collapse AI weekly summary"
                                        class="flex h-7 w-7 items-center justify-center rounded-lg text-[#6D28D9] transition hover:bg-white focus:outline-none focus-visible:ring-2 focus-visible:ring-[#6D28D9]"
                                    ><i class="fa-solid fa-chevron-up text-xs" aria-hidden="true"></i></button>
                                </div>
                            </div>
                            <div id="week-summary-body">
                                @if ($selected['summary'])
                                    @include('supervisor.students.week-summary', [
                                        'summary' => $selected['summary'],
                                        'missing' => $selected['missing'],
                                        'generatedAt' => optional($selected['submission'])->ai_generated_at,
                                        'canGenerateSummary' => $selected['sent'],
                                    ])
                                @elseif($selected['sent'])
                                    <p class="text-sm text-[#5B6478]"><i class="fa-solid fa-spinner fa-spin mr-1"></i> Writing the summary...</p>
                                @else
                                    @include('supervisor.students.week-summary', [
                                        'summary' => null,
                                        'missing' => [],
                                        'generatedAt' => null,
                                        'canGenerateSummary' => $selected['sent'],
                                    ])
                                @endif
                            </div>
                        </section>
                    @endif

                    <section class="{{ $card }} space-y-4 p-4">
                        <h3 class="text-base font-extrabold">Your review</h3>

                        <div class="grid grid-cols-3 gap-2 text-center">
                            <div class="rounded-xl bg-[#FEF3C7] px-2 py-2.5">
                                <div class="text-xl font-extrabold text-[#7C2D12]">{{ $selected['pending'] }}</div>
                                <div class="text-[11px] font-semibold text-[#7C2D12]">Waiting</div>
                            </div>
                            <div class="rounded-xl bg-[#D1FAE5] px-2 py-2.5">
                                <div class="text-xl font-extrabold text-[#065F46]">{{ $selected['validated'] }}</div>
                                <div class="text-[11px] font-semibold text-[#065F46]">Validated</div>
                            </div>
                            <div class="rounded-xl bg-[#FFEDD5] px-2 py-2.5">
                                <div class="text-xl font-extrabold text-[#9A3412]">{{ $selected['revision'] }}</div>
                                <div class="text-[11px] font-semibold text-[#9A3412]">Revision</div>
                            </div>
                        </div>

                        @if (!$selected['sent'])
                            <p class="rounded-xl bg-[#F7F9FD] px-3.5 py-3 text-[13px] text-[#5B6478]">This week is still open. It is sent to you automatically after {{ $selected['closes']->format('l, d M') }}, and you will get a notification.</p>
                        @elseif($selected['pending'] === 0)
                            <p class="rounded-xl bg-[#ECFDF5] px-3.5 py-3 text-[13px] text-[#065F46]"><i class="fa-solid fa-circle-check mr-1"></i> Every entry in this week has a decision. If the student revises an entry, it comes back here as waiting.</p>
                        @else
                            <p class="text-[13px] leading-relaxed text-[#5B6478]">Every waiting entry is set to <strong>Validate</strong>. Switch the ones that need changes to <strong>Needs revision</strong> and add a comment, then submit once.</p>
                            <p id="decision-tally" class="text-sm font-bold text-[#1E293B]"></p>
                            <button
                                id="submit-review"
                                type="submit"
                                class="min-h-11 w-full rounded-xl bg-[#10B981] px-4 text-sm font-bold text-white transition hover:bg-[#059669] disabled:opacity-60"
                            ></button>
                            <button
                                type="button"
                                id="reset-decisions"
                                class="w-full text-center text-xs font-bold text-[#5B6478] hover:underline"
                            >Reset all to Validate</button>
                        @endif
                    </section>
                </aside>
                <dialog
                    id="supervisor-entry-modal"
                    aria-labelledby="supervisor-entry-modal-title"
                    aria-describedby="supervisor-entry-modal-meta"
                    class="m-auto w-[calc(100%-2rem)] max-w-2xl overflow-hidden rounded-[24px] border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60 backdrop:backdrop-blur-sm"
                >
                    <div class="flex max-h-[90vh] flex-col">
                        <header class="flex items-start justify-between gap-4 border-b border-[#EDF0F7] px-5 py-4">
                            <div>
                                <h2 id="supervisor-entry-modal-title" class="text-lg font-extrabold text-[#172554]">Logbook details</h2>
                                <p id="supervisor-entry-modal-meta" class="mt-1 text-xs text-[#64748B]"></p>
                            </div>
                            <button
                                type="button"
                                data-close-entry-modal
                                aria-label="Close logbook details"
                                class="flex h-9 w-9 flex-none items-center justify-center rounded-xl text-[#64748B] transition hover:bg-[#F1F4FA] hover:text-[#172554] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF]"
                            ><i class="fa-solid fa-xmark"></i></button>
                        </header>
                        <div id="supervisor-entry-modal-body" class="min-h-0 overflow-y-auto p-5"></div>
                        <footer class="flex justify-end border-t border-[#EDF0F7] px-5 py-3">
                            <button
                                type="button"
                                data-close-entry-modal
                                class="min-h-9 rounded-xl border border-[#CBD3E3] px-4 text-sm font-bold text-[#334155] transition hover:bg-[#F7F9FD]"
                            >Close</button>
                        </footer>
                    </div>
                </dialog>
            </form>
        @endif
    </div>

    <script>
        (function() {
            var form = document.getElementById('week-form');
            if (!form) return;

            var entryModal = document.getElementById('supervisor-entry-modal');
            var entryModalBody = document.getElementById('supervisor-entry-modal-body');
            var entryModalMeta = document.getElementById('supervisor-entry-modal-meta');

            form.addEventListener('click', function(event) {
                var closeButton = event.target.closest ? event.target.closest('[data-close-entry-modal]') : null;
                if (closeButton && entryModal) {
                    entryModal.close();
                    return;
                }

                var button = event.target.closest ? event.target.closest('[data-entry-modal-open]') : null;
                if (button && entryModal && entryModalBody && entryModalMeta) {
                    var template = document.getElementById('entry-details-' + button.dataset.entryModalOpen);
                    if (!template) return;

                    entryModalBody.replaceChildren(template.content.cloneNode(true));
                    entryModalMeta.textContent = button.dataset.entryDate + ' · ' + button.dataset.entryStatus;
                    entryModal.showModal();
                }
            });

            if (entryModal) {
                entryModal.addEventListener('click', function(event) {
                    if (event.target === entryModal) entryModal.close();
                });
            }

            // Decisions: show the comment box, keep the tally and the button label up to date.
            var tally = document.getElementById('decision-tally');
            var submit = document.getElementById('submit-review');

            function refresh() {
                var boxes = form.querySelectorAll('[data-decision-box]');
                var revise = 0;

                boxes.forEach(function(box) {
                    var picked = box.querySelector('input[type="radio"]:checked');
                    var isRevise = picked && picked.value === @json(\App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED);
                    var comment = box.querySelector('[data-comment-box]');
                    if (isRevise) revise++;
                    if (comment) comment.classList.toggle('hidden', !isRevise);
                });

                if (!submit) return;
                var ok = boxes.length - revise;

                if (tally) tally.textContent = ok + ' to validate' + (revise ? ', ' + revise +
                    ' to revise' : '');
                submit.style.background = revise ? '#F59E0B' : '#10B981';
                submit.style.color = revise ? '#1F2937' : '#FFFFFF';
                submit.textContent = revise ?
                    'Submit review (' + ok + ' validate, ' + revise + ' revise)' :
                    (boxes.length === 1 ? 'Validate this entry' : 'Validate all ' + boxes.length +
                        ' entries');
            }

            form.addEventListener('change', function(event) {
                if (event.target.matches && event.target.matches('input[type="radio"]'))
                    refresh();
            });

            var reset = document.getElementById('reset-decisions');
            if (reset) reset.addEventListener('click', function() {
                form.querySelectorAll('input[type="radio"][value="{{ \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED }}"]').forEach(
                    function(radio) {
                        radio.checked = true;
                    });
                refresh();
            });

            form.addEventListener('submit', function(event) {
                var missing = null;

                form.querySelectorAll('[data-decision-box]').forEach(function(box) {
                    var picked = box.querySelector('input[type="radio"]:checked');
                    var area = box.querySelector('textarea');

                    if (picked && picked.value === @json(\App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED) && area &&
                        area.value.trim() === '' && !missing) missing = area;
                });

                if (missing) {
                    event.preventDefault();
                    missing.classList.add('border-rose-400');
                    missing.focus();
                    return;
                }

                if (submit) setTimeout(function() {
                    submit.disabled = true;
                }, 0);
            });

            window.addEventListener('pageshow', function() {
                if (submit) submit.disabled = false;
                refresh();
            });
            refresh();

            // AI summary: runs once automatically for a sent week, then on demand.
            var holder = document.getElementById('week-summary');
            var body = document.getElementById('week-summary-body');
            var collapseButton = document.querySelector('[data-summary-collapse]');
            var running = false;

            function setSummaryExpanded(expanded) {
                if (!body || !collapseButton) return;

                body.classList.toggle('hidden', !expanded);
                collapseButton.setAttribute('aria-expanded', expanded ? 'true' : 'false');
                collapseButton.setAttribute('aria-label', expanded ?
                    'Collapse AI weekly summary' : 'Expand AI weekly summary');

                var icon = collapseButton.querySelector('i');
                if (icon) {
                    icon.classList.toggle('fa-chevron-up', expanded);
                    icon.classList.toggle('fa-chevron-down', !expanded);
                }
            }

            if (collapseButton) {
                collapseButton.addEventListener('click', function() {
                    setSummaryExpanded(collapseButton.getAttribute('aria-expanded') !== 'true');
                });
            }

            async function runSummary(force) {
                if (!holder || !body || running) return;
                running = true;
                setSummaryExpanded(true);
                body.innerHTML =
                    '<p class="text-sm text-[#5B6478]"><i class="fa-solid fa-spinner fa-spin mr-1"></i> Writing the summary...</p>';

                try {
                    var token = form.querySelector('input[name="_token"]');
                    var data = new FormData();
                    if (force) data.append('force', '1');

                    var response = await fetch(holder.getAttribute('data-url'), {
                        method: 'POST',
                        body: data,
                        credentials: 'same-origin',
                        headers: {
                            'Accept': 'application/json',
                            'X-CSRF-TOKEN': token ? token.value : ''
                        }
                    });
                    var json = await response.json().catch(function() {
                        return {};
                    });

                    if (response.status === 429) throw new Error(
                        'Too many requests. Please wait a minute and try again.');
                    if (!response.ok || !json.html) throw new Error(json.message ||
                        'Could not write the summary.');

                    body.innerHTML = json.html;
                } catch (error) {
                    body.innerHTML = '<p class="text-sm text-[#9F1239]">' + (error.message ||
                            'Could not write the summary.') + '</p>' +
                        '<button type="button" data-summary-run class="mt-2 text-xs font-bold text-[#6D28D9] hover:underline">Try again</button>';
                } finally {
                    running = false;
                }
            }

            if (holder) {
                holder.addEventListener('click', function(event) {
                    var button = event.target.closest ? event.target.closest(
                        '[data-summary-run]') : null;
                    if (button) runSummary(button.getAttribute('data-force') === '1');
                });

                if (holder.getAttribute('data-auto') === '1') runSummary(false);
            }
        })();
    </script>
@endsection
