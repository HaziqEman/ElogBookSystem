@extends('layouts.app')

@section('content')
    @include('supervisor.shared.portal-font')

    @php
        use Illuminate\Support\Str;

        // ---- View helpers (move to a ViewModel / model accessors if reused elsewhere) ----
        $palette = ['#0F9D8A', '#2F5BFF', '#BE123C', '#6B7280', '#7C3AED', '#C2410C'];
        $avatarColor = fn($student) => $palette[
            crc32((string) $student->student_id) % count($palette)
        ];
        $initials = fn(string $name) => Str::of($name)
            ->explode(' ')
            ->filter()
            ->take(2)
            ->map(fn($part) => mb_substr($part, 0, 1))
            ->implode('');

        $card =
            'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]';

        $queueFilter = match ($filter) {
            'pending' => 'waiting',
            'uptodate' => 'all',
            default => $filter,
        };

        // Full class strings so Tailwind's JIT can detect them.
        $kpiCards = [
            [
                'label' => 'Assigned students',
                'value' => $kpis['students'],
                'icon' => 'fa-user-group',
                'surface' => 'border-[#D3E0FF] bg-[#EEF3FF]',
                'tile' => 'text-[#1F45D6]',
                'bar' => $kpis['students'] > 0 ? 100 : 0,
                'barColor' => 'bg-[#3B6DF6]',
                'filter' => 'all',
                'note' => null,
            ],
            [
                'label' => 'Weeks waiting for you',
                'value' => $kpis['weeks_waiting'],
                'icon' => 'fa-hourglass-half',
                'surface' => 'border-[#FDE2B8] bg-[#FFF7EA]',
                'tile' => 'text-[#B45309]',
                'bar' => $kpis['weeks_sent'] > 0 ? (int) round($kpis['weeks_waiting'] / $kpis['weeks_sent'] * 100) : 0,
                'barColor' => 'bg-[#F59E0B]',
                'filter' => 'waiting',
                'note' =>
                    $kpis['pending'] .
                    ' ' .
                    Str::plural('entry', $kpis['pending']) .
                    ' across ' .
                    $kpis['students_waiting'] .
                    ' ' .
                    Str::plural('student', $kpis['students_waiting']),
            ],
            [
                'label' => 'Validated',
                'value' => $kpis['validated'],
                'icon' => 'fa-circle-check',
                'surface' => 'border-[#BFEBD3] bg-[#EEFAF3]',
                'tile' => 'text-[#047857]',
                'bar' => $kpis['reviewed_rate'] ?? 0,
                'barColor' => 'bg-[#10B981]',
                'filter' => 'validated',
                'note' =>
                    $kpis['reviewed_rate'] !== null
                        ? $kpis['reviewed_rate'] . '% of sent entries'
                        : 'Nothing sent yet',
            ],
            [
                'label' => 'Revision requested',
                'value' => $kpis['revision'],
                'icon' => 'fa-rotate-left',
                'surface' => 'border-[#FBCFCB] bg-[#FFF1EF]',
                'tile' => 'text-[#BE123C]',
                'bar' => $kpis['sent_entries'] > 0 ? (int) round($kpis['revision'] / $kpis['sent_entries'] * 100) : 0,
                'barColor' => 'bg-[#F43F5E]',
                'filter' => 'revision',
                'note' => 'sent back to students',
            ],
            [
                'label' => 'Overdue weeks',
                'value' => $kpis['overdue'],
                'icon' => 'fa-triangle-exclamation',
                'surface' => 'border-[#DDD0FB] bg-[#F5F0FF]',
                'tile' => 'text-[#6D28D9]',
                'bar' => $kpis['weeks_waiting'] > 0 ? (int) round($kpis['overdue'] / $kpis['weeks_waiting'] * 100) : 0,
                'barColor' => 'bg-[#8B5CF6]',
                'filter' => 'overdue',
                'note' => 'waiting more than 7 days',
            ],
        ];
    @endphp

    <style>
        [x-cloak] { display: none !important; }
    </style>

    <div
        class="portal-font space-y-4 sm:space-y-6"
        x-data="{
            filter: @js($queueFilter),
            search: @js($q),
            selectedReview: null,
            reviewTrigger: null,
            visibleCount: {{ $reviewQueue->count() }},
            firstVisibleId: null,
            openReview(row) {
                if (!row) return;
                this.reviewTrigger = row;
                this.selectedReview = JSON.parse(row.dataset.queuePreview);
                this.$nextTick(() => this.$refs.reviewClose?.focus());
            },
            closeReview() {
                if (!this.selectedReview) return;
                this.selectedReview = null;
                const trigger = this.reviewTrigger;
                this.reviewTrigger = null;
                this.$nextTick(() => trigger?.focus());
            },
            refreshQueue() {
                this.$nextTick(() => {
                    const rows = Array.from(this.$refs.queueBody.querySelectorAll('[data-queue-row]'));
                    const visibleRows = rows.filter((row) => row.getAttribute('data-queue-match') === 'true');
                    this.visibleCount = visibleRows.length;
                    this.firstVisibleId = visibleRows.length ? visibleRows[0].dataset.studentId : null;
                });
            }
        }"
        x-init="refreshQueue()"
        x-on:keydown.escape.window="closeReview()"
    >

        {{-- Flash messages --}}
        @if (session('success'))
            <div
                role="status"
                class="rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700"
            >
                {{ session('success') }}
            </div>
        @endif
        @if (session('error'))
            <div
                role="alert"
                class="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700"
            >
                {{ session('error') }}
            </div>
        @endif

        {{-- Supervisor greeting banner --}}
        <section
            class="relative overflow-hidden rounded-3xl px-4 py-3 text-white shadow-[0_14px_34px_rgba(47,91,255,0.20)] sm:px-5 sm:py-3.5"
            style="font-family:'Plus Jakarta Sans',ui-sans-serif,system-ui,sans-serif; background: linear-gradient(120deg, #3B5BFF 0%, #5C7CFF 40%, #A9BAFF 75%, #D6DEFF 100%);"
        >
            <div
                class="pointer-events-none absolute -right-16 -top-24 h-64 w-64 rounded-full bg-white/10"
                aria-hidden="true"
            ></div>
            <div
                class="pointer-events-none absolute -bottom-24 left-1/3 h-56 w-56 rounded-full bg-white/5"
                aria-hidden="true"
            ></div>

            <div class="relative flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between sm:gap-6">
                <div class="min-w-0">
                    <h1 class="text-xl font-extrabold leading-tight tracking-tight sm:text-2xl">
                        {{ $greeting }}, {{ $supervisor->name }}!
                    </h1>
                    <p class="mt-0.5 text-xs text-white/90 sm:text-sm">
                        {{ $supervisor->company_name }} &middot; {{ $supervisor->position }}
                    </p>
                </div>
                <div class="flex flex-none flex-col items-start gap-1 sm:items-end">
                    @if ($kpis['weeks_waiting'] > 0)
                        <a
                            href="{{ route('supervisor.weeks.next') }}"
                            data-no-ajax
                            class="inline-flex min-h-9 items-center gap-2 rounded-xl bg-white px-4 text-sm font-bold text-[#1F45D6] transition hover:bg-[#F1F4FF] focus:outline-none focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#5C7CFF] sm:px-5"
                        >
                            <i
                                class="fa-solid fa-clipboard-check"
                                aria-hidden="true"
                            ></i>
                            Review oldest pending week
                        </a>
                        @if ($needsReview->isNotEmpty())
                            <span class="text-[11px] font-semibold text-white/90 sm:text-right">
                                {{ $needsReview->first()['student']->name }}
                                &middot; Week {{ $needsReview->first()['oldest_week'] }}
                                &middot; waiting {{ $needsReview->first()['wait_days'] }} days
                            </span>
                        @endif
                    @endif
                </div>
            </div>
        </section>

        {{-- KPIs --}}
        <section
            aria-label="Key figures"
            class="grid grid-cols-2 gap-3 xl:grid-cols-5"
        >
            @foreach ($kpiCards as $kpi)
                <button
                    type="button"
                    data-kpi-filter="{{ $kpi['filter'] }}"
                    aria-label="Filter review queue: {{ $kpi['label'] }}"
                    x-bind:aria-pressed="filter === @js($kpi['filter'])"
                    x-on:click="filter = @js($kpi['filter']); refreshQueue(); $dispatch('queue-filter-changed')"
                    x-on:queue-filter-changed.window="animate()"
                    x-data="{
                        displayed: {{ (int) $kpi['value'] }},
                        progress: {{ (int) $kpi['bar'] }},
                        target: {{ (int) $kpi['value'] }},
                        barTarget: {{ (int) $kpi['bar'] }},
                        frame: null,
                        animate() {
                            if (this.frame) cancelAnimationFrame(this.frame);
                            if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
                                this.displayed = this.target;
                                this.progress = this.barTarget;
                                return;
                            }
                            this.displayed = 0;
                            this.progress = 0;
                            const start = performance.now();
                            const tick = (now) => {
                                const amount = Math.min(1, (now - start) / 650);
                                const eased = 1 - Math.pow(1 - amount, 3);
                                this.displayed = Math.round(this.target * eased);
                                this.progress = this.barTarget * eased;
                                if (amount < 1) {
                                    this.frame = requestAnimationFrame(tick);
                                } else {
                                    this.frame = null;
                                }
                            };
                            this.frame = requestAnimationFrame(tick);
                        }
                    }"
                    x-init="animate()"
                    x-bind:class="filter === @js($kpi['filter']) ? 'ring-2 ring-[#2F5BFF] ring-offset-2' : ''"
                    class="{{ $kpi['surface'] }} {{ $loop->last ? 'col-span-2 xl:col-span-1' : '' }} group rounded-[20px] border px-3 py-2.5 text-left shadow-[0_6px_18px_rgba(15,27,77,0.05)] transition hover:-translate-y-0.5 hover:shadow-[0_10px_24px_rgba(15,27,77,0.10)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] focus-visible:ring-offset-2 motion-reduce:transform-none sm:px-4 sm:py-3"
                >
                    <div class="flex items-center gap-3">
                        <span
                            class="{{ $kpi['tile'] }} flex h-9 w-9 flex-none items-center justify-center rounded-xl bg-white sm:h-10 sm:w-10"
                        >
                            <i
                                class="fa-solid {{ $kpi['icon'] }}"
                                aria-hidden="true"
                            ></i>
                        </span>
                        <div class="min-w-0">
                            <div class="line-clamp-2 text-[11px] font-semibold leading-tight text-[#334155] sm:text-xs">
                                {{ $kpi['label'] }}</div>
                            <div class="text-2xl font-extrabold leading-tight text-[#0F1B4D]" x-text="displayed">
                                {{ $kpi['value'] }}
                            </div>
                        </div>
                    </div>
                    @if ($kpi['note'])
                        <p class="mt-1 text-[11px] leading-tight text-[#5B6478]">{{ $kpi['note'] }}</p>
                    @endif
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/90">
                        <div
                            class="{{ $kpi['barColor'] }} h-full rounded-full transition-[width] duration-700 ease-out motion-reduce:transition-none"
                            role="progressbar"
                            aria-valuemin="0"
                            aria-valuemax="100"
                            aria-valuenow="{{ (int) $kpi['bar'] }}"
                            aria-label="{{ $kpi['label'] }} proportion"
                            x-bind:style="'width: ' + progress + '%'"
                        ></div>
                    </div>
                </button>
            @endforeach
        </section>

        {{-- Review queue --}}
        <section
            id="review-queue"
            class="{{ $card }} scroll-mt-6 p-4 sm:p-5 md:p-6"
        >
            <div class="mb-4 flex flex-wrap items-end justify-between gap-3">
                <div>
                    <h2 class="text-xl font-extrabold text-[#0F1B4D]">Review queue</h2>
                    <p class="text-[13px] text-[#5B6478]" aria-live="polite">
                        <span x-text="filter === 'all' ? 'All students' : filter === 'waiting' ? 'Weeks waiting' : filter === 'overdue' ? 'Overdue weeks' : filter === 'validated' ? 'Validated entries' : 'Revision requested'">All students</span>
                        &middot; <span x-text="visibleCount">{{ $reviewQueue->count() }}</span> of {{ $reviewQueue->count() }} students
                    </p>
                </div>

                <div class="flex flex-wrap items-center gap-2">
                    <label
                        for="review-queue-search"
                        class="sr-only"
                    >Search name or matric</label>
                    <input
                        type="text"
                        id="review-queue-search"
                        x-model.debounce.120ms="search"
                        x-on:input.debounce.150ms="refreshQueue()"
                        value="{{ $q }}"
                        placeholder="Search name or matric no."
                        class="min-h-10 rounded-xl border border-[#CBD3E3] px-3 text-sm focus:border-[#2F5BFF] focus:outline-none focus:ring-2 focus:ring-[#2F5BFF]/20"
                    >

                    <label
                        for="review-queue-filter"
                        class="sr-only"
                    >Filter students</label>
                    <select
                        id="review-queue-filter"
                        x-model="filter"
                        x-on:change="refreshQueue()"
                        class="min-h-10 rounded-xl border border-[#CBD3E3] bg-white px-3 text-sm focus:border-[#2F5BFF] focus:outline-none focus:ring-2 focus:ring-[#2F5BFF]/20"
                    >
                        <option value="all">All students</option>
                        <option value="waiting">Weeks waiting</option>
                        <option value="overdue">Overdue weeks</option>
                        <option value="validated">Validated</option>
                        <option value="revision">Revision requested</option>
                    </select>

                    <button
                        type="button"
                        x-on:click="search = ''; filter = 'all'; refreshQueue()"
                        class="min-h-10 rounded-xl border border-[#CBD3E3] bg-white px-4 text-sm font-bold text-[#334155] transition hover:bg-[#F3F5FC]"
                    >
                        Clear
                    </button>
                </div>
            </div>

            <div class="mb-3 flex flex-wrap items-center justify-between gap-2">
                <p class="text-xs text-[#64748B]">Select a student row for a quick preview.</p>
                <div class="flex flex-wrap items-center gap-x-3 gap-y-1 text-[10px] font-semibold text-[#64748B]" aria-label="Waiting age legend">
                    <span class="inline-flex items-center gap-1"><i class="h-2 w-2 rounded-full bg-slate-400" aria-hidden="true"></i>7 days or less</span>
                    <span class="inline-flex items-center gap-1"><i class="h-2 w-2 rounded-full bg-amber-500" aria-hidden="true"></i>8 to 60 days</span>
                    <span class="inline-flex items-center gap-1"><i class="h-2 w-2 rounded-full bg-red-500" aria-hidden="true"></i>Over 60 days</span>
                </div>
            </div>

            <div class="overflow-x-auto rounded-2xl border border-[#EDF0F7]">
                <table class="w-full min-w-[760px] text-left text-sm">
                    <caption class="sr-only">Supervisor review queue for assigned students</caption>
                    <thead class="bg-[#F7F9FD] text-xs font-extrabold uppercase tracking-wider text-[#5B6478]">
                        <tr>
                            <th scope="col" class="px-3 py-3">Student</th>
                            <th scope="col" class="px-3 py-3">Weeks waiting</th>
                            <th scope="col" class="px-3 py-3">Pending entries</th>
                            <th scope="col" class="px-3 py-3">Validated</th>
                            <th scope="col" class="px-3 py-3">Oldest</th>
                            <th scope="col" class="px-3 py-3 text-right">Action</th>
                        </tr>
                    </thead>
                    <tbody x-ref="queueBody" class="divide-y divide-[#EDF0F7]">
                        @foreach ($reviewQueue as $row)
                            @php
                                $student = $row['student'];
                                $urgencyColor = $row['oldest_days'] > 60
                                    ? '#EF4444'
                                    : ($row['oldest_days'] >= 8 ? '#F59E0B' : '#CBD5E1');
                                $queuePreview = [
                                    'studentName' => $student->name,
                                    'matricNo' => $student->matric_no,
                                    'course' => $student->course,
                                    'weeksWaiting' => $row['weeks_waiting'],
                                    'pending' => $row['pending'],
                                    'validated' => $row['validated'],
                                    'revision' => $row['revision'],
                                    'total' => $row['total'],
                                    'oldestDays' => $row['oldest_days'],
                                    'oldestWeek' => $row['oldest_week'],
                                    'entries' => $row['quick_review_entries'],
                                    'moreEntries' => $row['quick_review_more'],
                                    'reviewUrl' => route('supervisor.students.show', [
                                        'id' => $student->student_id,
                                        'week' => $row['oldest_week'],
                                    ]),
                                ];
                            @endphp
                            <tr
                                data-queue-row
                                data-student-id="{{ $student->student_id }}"
                                data-queue-preview="{{ json_encode($queuePreview, JSON_HEX_APOS | JSON_HEX_AMP | JSON_HEX_QUOT | JSON_HEX_TAG) }}"
                                x-data="{
                                    searchText: @js(mb_strtolower($student->name.' '.$student->matric_no)),
                                    pendingCount: {{ (int) $row['pending'] }},
                                    validatedCount: {{ (int) $row['validated'] }},
                                    revisionCount: {{ (int) $row['revision'] }},
                                    totalCount: {{ (int) $row['total'] }},
                                    weeksWaiting: {{ (int) $row['weeks_waiting'] }},
                                    isOverdue: @js($row['priority'] === 'Overdue'),
                                    validatedRate: {{ (int) ($row['validated_rate'] ?? 0) }},
                                    progress: 0,
                                    frame: null,
                                    matchesRow() {
                                        const term = String(this.search ?? '').trim().toLowerCase();
                                        const searchMatches = !term || this.searchText.includes(term);
                                        const filterMatches = this.filter === 'waiting' ? this.pendingCount > 0
                                            : this.filter === 'overdue' ? this.isOverdue
                                            : this.filter === 'validated' ? this.validatedCount > 0
                                            : this.filter === 'revision' ? this.revisionCount > 0
                                            : true;
                                        return searchMatches && filterMatches;
                                    },
                                    animateProgress() {
                                        if (this.frame) cancelAnimationFrame(this.frame);
                                        const target = Math.min(100, Math.max(0, this.validatedRate));
                                        if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
                                            this.progress = target;
                                            return;
                                        }
                                        this.progress = 0;
                                        const start = performance.now();
                                        const tick = (now) => {
                                            const amount = Math.min(1, (now - start) / 650);
                                            this.progress = target * (1 - Math.pow(1 - amount, 3));
                                            if (amount < 1) {
                                                this.frame = requestAnimationFrame(tick);
                                            } else {
                                                this.frame = null;
                                            }
                                        };
                                        this.frame = requestAnimationFrame(tick);
                                    }
                                }"
                                x-init="animateProgress()"
                                x-on:queue-filter-changed.window="animateProgress()"
                                x-show="matchesRow()"
                                x-bind:data-queue-match="matchesRow() ? 'true' : 'false'"
                                x-on:click="openReview($el)"
                                x-on:keydown.enter.self.prevent="openReview($el)"
                                x-on:keydown.space.self.prevent="openReview($el)"
                                tabindex="0"
                                aria-haspopup="dialog"
                                aria-label="Quick preview {{ $student->name }}"
                                class="cursor-pointer transition duration-150 hover:bg-[#F9FAFE] focus:bg-[#F9FAFE] focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#2F5BFF] motion-reduce:transition-none"
                            >
                                <td class="px-3 py-3" style="box-shadow: inset 4px 0 {{ $urgencyColor }}">
                                    <div class="flex items-center gap-2.5">
                                        <x-student-avatar
                                            :student="$student"
                                            :initials="$initials($student->name)"
                                            size-class="h-10 w-10"
                                            shape-class="rounded-xl"
                                            fallback-class="text-xs font-extrabold text-white"
                                            :fallback-style="'background: ' . $avatarColor($student)"
                                        />
                                        <div class="min-w-0">
                                            <div class="font-bold text-[#0F1B4D]">{{ $student->name }}</div>
                                            <div class="truncate text-xs text-[#5B6478]">{{ $student->matric_no }} &middot; {{ $student->course }}</div>
                                            <span
                                                x-bind:class="filter === 'overdue' ? 'bg-[#FFE4E6] text-[#9F1239]' : filter === 'waiting' ? 'bg-[#FEF3C7] text-[#7C2D12]' : filter === 'validated' ? 'bg-[#D1FAE5] text-[#065F46]' : filter === 'revision' ? 'bg-[#FFEDD5] text-[#9A3412]' : pendingCount > 0 ? 'bg-[#FEF3C7] text-[#7C2D12]' : revisionCount > 0 ? 'bg-[#FFEDD5] text-[#9A3412]' : totalCount > 0 ? 'bg-[#D1FAE5] text-[#065F46]' : 'bg-[#EEF1F7] text-[#5B6478]'"
                                                class="mt-1 inline-block rounded-full px-2 py-0.5 text-[10px] font-bold"
                                                x-text="filter === 'overdue' ? 'Overdue' : filter === 'waiting' ? weeksWaiting + ' waiting' : filter === 'validated' ? validatedCount + ' validated' : filter === 'revision' ? revisionCount + ' revision' : pendingCount > 0 ? weeksWaiting + ' waiting' : revisionCount > 0 ? 'Revision requested' : totalCount > 0 ? 'Up to date' : 'Nothing sent'"
                                            >{{ $row['review_label'] }}</span>
                                        </div>
                                    </div>
                                </td>
                                <td class="px-3 py-3">
                                    <div class="flex flex-wrap items-center gap-1" aria-label="{{ $row['weeks_waiting'] }} weeks waiting">
                                        @forelse (array_slice($row['waiting_week_numbers'], 0, 8) as $weekNumber)
                                            <span title="Week {{ $weekNumber }}" class="inline-flex h-6 min-w-6 items-center justify-center rounded-md bg-amber-100 px-1 text-[11px] font-extrabold text-amber-800">{{ $weekNumber }}</span>
                                        @empty
                                            <span class="text-xs text-[#94A3B8]">None</span>
                                        @endforelse
                                        @if ($row['weeks_waiting'] > 8)
                                            <span class="text-[11px] font-bold text-amber-800">+{{ $row['weeks_waiting'] - 8 }}</span>
                                        @endif
                                    </div>
                                </td>
                                <td class="px-3 py-3">
                                    <span class="inline-flex min-w-8 justify-center rounded-lg bg-rose-50 px-2 py-1 text-sm font-extrabold text-rose-700">{{ $row['pending'] }}</span>
                                </td>
                                <td class="px-3 py-3">
                                    @if ($row['total'] > 0)
                                        <div class="flex items-center justify-between gap-2 text-xs font-bold text-[#334155]">
                                            <span>{{ $row['validated'] }}/{{ $row['total'] }}</span>
                                            <span class="font-medium text-[#5B6478]">{{ $row['validated_rate'] ?? 0 }}%</span>
                                        </div>
                                        <div class="mt-1.5 h-1.5 overflow-hidden rounded-full bg-[#E3E8F2]">
                                            <div
                                                class="h-full rounded-full bg-violet-500 transition-[width] duration-700 ease-out motion-reduce:transition-none"
                                                role="progressbar"
                                                aria-valuemin="0"
                                                aria-valuemax="100"
                                                aria-valuenow="{{ min(100, max(0, (int) ($row['validated_rate'] ?? 0))) }}"
                                                aria-label="{{ $student->name }} validated entry progress"
                                                x-bind:aria-valuenow="Math.round(progress)"
                                                x-bind:style="'width: ' + progress + '%'"
                                            ></div>
                                        </div>
                                    @else
                                        <span class="text-xs text-[#94A3B8]">No entries</span>
                                    @endif
                                </td>
                                <td class="px-3 py-3">
                                    <span class="inline-flex min-w-11 justify-center rounded-full px-2.5 py-1 text-xs font-bold {{ $row['oldest_days'] !== null && $row['oldest_days'] > 60 ? 'bg-rose-100 text-rose-700' : ($row['oldest_days'] !== null && $row['oldest_days'] >= 8 ? 'bg-amber-100 text-amber-800' : 'bg-slate-100 text-slate-600') }}">
                                        {{ $row['oldest_days'] !== null ? $row['oldest_days'].'d' : '—' }}
                                    </span>
                                </td>
                                <td class="px-3 py-3 text-right">
                                    <div class="flex items-center justify-end gap-2">
                                        <button
                                            type="button"
                                            x-on:click.stop="openReview($el.closest('tr'))"
                                            aria-label="View {{ $student->name }} quick preview"
                                            class="inline-flex min-h-9 cursor-pointer items-center gap-1.5 rounded-lg border border-[#CBD3E3] bg-white px-2.5 text-xs font-bold text-[#334155] transition hover:bg-[#F3F5FC] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] motion-reduce:transition-none"
                                        >
                                            <i class="fa-regular fa-eye" aria-hidden="true"></i>
                                            View
                                        </button>
                                        <a
                                            href="{{ route('supervisor.students.show', ['id' => $student->student_id, 'week' => $row['oldest_week']]) }}"
                                            data-no-ajax
                                            x-on:click.stop
                                            x-bind:class="firstVisibleId === @js((string) $student->student_id) ? 'bg-[#2F5BFF] text-white hover:bg-[#1F45D6]' : 'border border-[#CBD3E3] bg-white text-[#1F45D6] hover:bg-[#F3F5FC]'"
                                            class="inline-flex min-h-9 items-center gap-1 rounded-lg px-2.5 text-xs font-bold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] motion-reduce:transition-none"
                                        >
                                            {{ $row['pending'] > 0 ? 'Review' : 'Open' }}
                                            <i class="fa-solid fa-arrow-right text-[10px]" aria-hidden="true"></i>
                                        </a>
                                    </div>
                                </td>
                            </tr>
                        @endforeach
                        <tr x-show="visibleCount === 0">
                            <td colspan="6" class="px-4 py-10 text-center text-sm text-[#5B6478]">
                                No students match this search or filter.
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </section>

        {{-- Supporting progress and task panels --}}
        <section class="grid items-stretch gap-4 min-[1100px]:grid-cols-3 min-[1100px]:gap-5">
            <div class="{{ $card }} flex h-full min-w-0 flex-col p-4 sm:p-5">
                <h2 class="flex items-center gap-2.5 text-base font-extrabold text-[#0F1B4D] sm:text-lg">
                    <span class="flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-[#E8F7F4] text-[#0F9D8A]">
                        <i class="fa-regular fa-clock text-sm" aria-hidden="true"></i>
                    </span>
                    This week so far
                </h2>
                <p class="mb-3 mt-1 text-xs text-[#5B6478]">One teal slot for each working day with activity logged.</p>

                <div class="flex-1 space-y-3">
                    @forelse ($inProgress as $row)
                        @php $slotCount = max(1, count($row['slots'])); @endphp
                        <div class="rounded-xl border border-[#E8F1F0] bg-[#FBFEFD] p-2.5">
                            <div class="flex items-center gap-2">
                                <x-student-avatar
                                    :student="$row['student']"
                                    :initials="$initials($row['student']->name)"
                                    size-class="h-8 w-8"
                                    shape-class="rounded-lg"
                                    fallback-class="text-[10px] font-extrabold text-white"
                                    :fallback-style="'background: ' . $avatarColor($row['student'])"
                                />
                                <div class="min-w-0 flex-1">
                                    <div class="truncate text-[13px] font-bold text-[#0F1B4D]">{{ $row['student']->name }}</div>
                                    <div class="text-[11px] text-[#64748B]">Week {{ $row['week'] }} &middot; {{ $row['logged'] }}/{{ $row['required'] }} days</div>
                                </div>
                                @if ($row['extra'])
                                    <span class="flex-none rounded-full bg-teal-50 px-2 py-1 text-[10px] font-bold text-teal-700">+{{ $row['extra'] }} extra</span>
                                @endif
                            </div>
                            <div class="mt-2 grid gap-1" style="grid-template-columns: repeat({{ $slotCount }}, minmax(0, 1fr));" role="group" aria-label="Week {{ $row['week'] }} activity by working day">
                                @forelse ($row['slots'] as $slot)
                                    <span
                                        title="{{ $slot['label'] }}, {{ $slot['date'] }}{{ $slot['completed'] ? ': activity logged' : ': no activity logged' }}"
                                        aria-label="{{ $slot['label'] }}, {{ $slot['date'] }}: {{ $slot['completed'] ? 'activity logged' : 'no activity logged' }}"
                                        class="flex h-7 items-center justify-center rounded-md text-[9px] font-bold {{ $slot['completed'] ? 'bg-[#0F9D8A] text-white' : 'border border-dashed border-teal-200 bg-teal-50 text-teal-700' }}"
                                    >{{ $slot['label'] }}</span>
                                @empty
                                    <span class="col-span-full text-center text-[11px] text-[#94A3B8]">No working days this week.</span>
                                @endforelse
                            </div>
                            <div class="mt-1 text-right text-[10px] text-[#94A3B8]">Sent after {{ $row['closes']->format('D, d M') }}</div>
                        </div>
                    @empty
                        <p class="rounded-xl border border-dashed border-[#B8E6DD] bg-[#F3FBF9] px-3 py-5 text-center text-sm text-[#5B6478]">No student is in an active internship week.</p>
                    @endforelse
                </div>
            </div>

            {{-- Tasks you assigned --}}
            <livewire:supervisor.dashboard-tasks :page-query="request()->except('task_filter')" />

            {{-- Review progress --}}
            @php $overallValidatedRate = min(100, max(0, (int) ($kpis['reviewed_rate'] ?? 0))); @endphp
            <div class="{{ $card }} flex h-full min-w-0 flex-col p-4 sm:p-5">
                <div class="flex items-center justify-between gap-2">
                    <h2 class="flex items-center gap-2.5 text-base font-extrabold text-[#0F1B4D] sm:text-lg">
                        <span class="flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-[#F1ECFF] text-violet-700">
                            <i class="fa-solid fa-chart-line text-sm" aria-hidden="true"></i>
                        </span>
                        Review progress
                    </h2>
                    <div
                        role="img"
                        aria-label="{{ $overallValidatedRate }} percent of sent entries validated"
                        class="relative flex h-14 w-14 flex-none items-center justify-center rounded-full"
                        style="background: conic-gradient(#8B5CF6 0 {{ $overallValidatedRate }}%, #EDE9FE {{ $overallValidatedRate }}% 100%)"
                    >
                        <span class="flex h-10 w-10 items-center justify-center rounded-full bg-white text-xs font-extrabold text-violet-700">{{ $overallValidatedRate }}%</span>
                    </div>
                </div>
                <p class="mb-3 mt-1 text-xs text-[#5B6478]">Validated entries in the latest four weeks.</p>

                <div class="flex-1 divide-y divide-violet-50">
                    @foreach ($trend as $row)
                        <div class="py-2 first:pt-0 last:pb-0">
                            <div class="flex items-center justify-between gap-2">
                                <span class="text-xs font-bold text-[#0F1B4D]">{{ $row['label'] }}</span>
                                @if ($row['rate'] === null)
                                    <span class="text-[11px] text-[#94A3B8]">No entries</span>
                                @else
                                    <span class="text-[11px] font-semibold text-violet-700">{{ $row['validated'] }}/{{ $row['total'] }} validated</span>
                                @endif
                            </div>
                            <div class="mt-1.5 h-1.5 overflow-hidden rounded-full bg-violet-100">
                                <div class="h-full rounded-full bg-violet-500 transition-[width] duration-500 ease-out motion-reduce:transition-none" style="width: {{ min(100, max(0, (int) ($row['rate'] ?? 0))) }}%"></div>
                            </div>
                        </div>
                    @endforeach
                </div>
            </div>
        </section>

        <div
            x-cloak
            x-show="selectedReview"
            x-transition:enter="transition-opacity ease-out duration-200 motion-reduce:transition-none"
            x-transition:enter-start="opacity-0"
            x-transition:enter-end="opacity-100"
            x-transition:leave="transition-opacity ease-in duration-150 motion-reduce:transition-none"
            x-transition:leave-start="opacity-100"
            x-transition:leave-end="opacity-0"
            x-on:click.self="closeReview()"
            class="fixed inset-0 z-[120] bg-slate-950/50"
            role="presentation"
        >
            <section
                x-show="selectedReview"
                x-transition:enter="transform transition ease-out duration-300 motion-reduce:transition-none"
                x-transition:enter-start="translate-x-full"
                x-transition:enter-end="translate-x-0"
                x-transition:leave="transform transition ease-in duration-200 motion-reduce:transition-none"
                x-transition:leave-start="translate-x-0"
                x-transition:leave-end="translate-x-full"
                x-on:click.stop
                role="dialog"
                aria-modal="true"
                aria-labelledby="quick-review-title"
                class="absolute inset-y-0 right-0 flex w-full max-w-[440px] flex-col overflow-hidden bg-white shadow-2xl md:w-[440px]"
                style="height: 100dvh;"
            >
                <header class="shrink-0 bg-gradient-to-br from-[#2449D8] via-[#4668EE] to-[#8297FA] p-4 text-white sm:p-5">
                    <div class="flex items-start justify-between gap-3">
                        <div class="flex min-w-0 items-center gap-3">
                            <span class="flex h-11 w-11 flex-none items-center justify-center rounded-xl bg-white/20 text-sm font-extrabold text-white" x-text="selectedReview?.studentName?.split(' ').map(name => name[0]).slice(0, 2).join('')"></span>
                            <div class="min-w-0">
                                <p class="text-[10px] font-bold uppercase tracking-[0.16em] text-white/80">Quick preview</p>
                                <h2 id="quick-review-title" class="mt-0.5 truncate text-lg font-extrabold" x-text="selectedReview?.studentName"></h2>
                                <p class="truncate text-xs text-white/85">
                                    <span x-text="selectedReview?.matricNo"></span>
                                    <span x-show="selectedReview?.course"> &middot; <span x-text="selectedReview?.course"></span></span>
                                </p>
                            </div>
                        </div>
                        <button
                            x-ref="reviewClose"
                            type="button"
                            x-on:click="closeReview()"
                            aria-label="Close quick review"
                            class="flex h-10 w-10 flex-none items-center justify-center rounded-xl text-white transition hover:bg-white/15 focus:outline-none focus-visible:ring-2 focus-visible:ring-white motion-reduce:transition-none"
                        >
                            <i class="fa-solid fa-xmark" aria-hidden="true"></i>
                        </button>
                    </div>
                </header>

                <div class="shrink-0 grid grid-cols-3 gap-2 border-b border-[#EDF0F7] p-3 sm:gap-3 sm:p-4">
                    <div class="rounded-xl bg-amber-50 p-2.5 sm:p-3">
                        <p class="text-[10px] font-semibold text-amber-800 sm:text-xs">Weeks waiting</p>
                        <p class="mt-1 text-xl font-extrabold text-amber-900" x-text="selectedReview?.weeksWaiting"></p>
                        <p class="mt-0.5 text-[9px] leading-tight text-amber-700">Sent weeks with pending entries</p>
                    </div>
                    <div class="rounded-xl bg-rose-50 p-2.5 sm:p-3">
                        <p class="text-[10px] font-semibold text-rose-800 sm:text-xs">Pending entries</p>
                        <p class="mt-1 text-xl font-extrabold text-rose-900" x-text="selectedReview?.pending"></p>
                        <p class="mt-0.5 text-[9px] leading-tight text-rose-700">Individual entries to review</p>
                    </div>
                    <div class="rounded-xl bg-violet-50 p-2.5 sm:p-3">
                        <p class="text-[10px] font-semibold text-violet-800 sm:text-xs">Validated</p>
                        <p class="mt-1 text-xl font-extrabold text-violet-900"><span x-text="selectedReview?.validated"></span>/<span x-text="selectedReview?.total"></span></p>
                        <p class="mt-0.5 text-[9px] leading-tight text-violet-700">Of all sent entries</p>
                    </div>
                </div>

                <div class="flex min-h-0 flex-1 flex-col px-4 pt-4">
                    <h3 class="shrink-0 text-sm font-extrabold text-[#0F1B4D]">
                        <span x-show="selectedReview?.oldestWeek">Week <span x-text="selectedReview?.oldestWeek"></span> pending entries</span>
                        <span x-show="!selectedReview?.oldestWeek">No week is waiting for review</span>
                    </h3>
                    <div class="mt-2 min-h-0 flex-1 space-y-2 overflow-y-auto pb-4">
                        <template x-for="entry in (selectedReview?.entries ?? [])" :key="entry.id">
                            <article class="rounded-xl border border-[#E6EAF2] bg-white p-3">
                                <div class="flex flex-wrap items-center justify-between gap-2">
                                    <h4 class="text-sm font-bold text-[#172554]" x-text="entry.title"></h4>
                                    <span class="text-xs text-[#64748B]" x-text="entry.date"></span>
                                </div>
                                <p class="mt-1 whitespace-pre-line text-sm text-[#475569]" x-text="entry.description"></p>
                            </article>
                        </template>
                        <p x-show="selectedReview?.oldestWeek && !selectedReview?.entries?.length" class="rounded-xl bg-[#F7F9FD] px-3 py-4 text-sm text-[#64748B]">No pending entry details are available for this week.</p>
                        <p x-show="selectedReview?.moreEntries" class="px-1 text-xs text-[#64748B]">And <span x-text="selectedReview?.moreEntries"></span> more pending entries.</p>
                        <p x-show="!selectedReview?.oldestWeek" class="rounded-xl bg-[#F7F9FD] px-3 py-4 text-sm text-[#64748B]">This student has no pending week right now.</p>
                    </div>
                </div>

                <footer class="shrink-0 border-t border-[#EDF0F7] bg-white p-4 pb-[max(1rem,env(safe-area-inset-bottom))]">
                    <a
                        x-bind:href="selectedReview?.reviewUrl"
                        data-no-ajax
                        class="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] focus-visible:ring-offset-2 motion-reduce:transition-none"
                    >
                        Open review
                        <i class="fa-solid fa-arrow-right text-xs" aria-hidden="true"></i>
                    </a>
                </footer>
            </section>
        </div>
    </div>
@endsection
