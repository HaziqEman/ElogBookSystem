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
            visibleCount: {{ $reviewQueue->count() }},
            firstVisibleId: null,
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
        x-on:keydown.escape.window="selectedReview = null"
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
            class="relative overflow-hidden rounded-3xl px-5 py-4 text-white shadow-[0_14px_34px_rgba(47,91,255,0.20)] sm:px-6"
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

            <div class="relative flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between sm:gap-6">
                <div class="min-w-0">
                    <h1 class="text-2xl font-extrabold leading-tight tracking-tight">
                        {{ $greeting }}, {{ $supervisor->name }}!
                    </h1>
                    <p class="mt-1 text-sm text-white/90">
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
            class="grid grid-cols-2 gap-3.5 xl:grid-cols-5"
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
                    class="{{ $kpi['surface'] }} {{ $loop->last ? 'col-span-2 xl:col-span-1' : '' }} group rounded-[20px] border px-3 py-3.5 text-left shadow-[0_6px_18px_rgba(15,27,77,0.05)] transition hover:-translate-y-0.5 hover:shadow-[0_10px_24px_rgba(15,27,77,0.10)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] focus-visible:ring-offset-2 motion-reduce:transform-none sm:px-[18px] sm:py-4"
                >
                    <div class="flex items-center gap-3">
                        <span
                            class="{{ $kpi['tile'] }} flex h-10 w-10 flex-none items-center justify-center rounded-2xl bg-white sm:h-11 sm:w-11"
                        >
                            <i
                                class="fa-solid {{ $kpi['icon'] }}"
                                aria-hidden="true"
                            ></i>
                        </span>
                        <div class="min-w-0">
                            <div class="line-clamp-2 text-[11px] font-semibold leading-tight text-[#334155] sm:text-xs">
                                {{ $kpi['label'] }}</div>
                            <div class="text-2xl font-extrabold leading-tight text-[#0F1B4D] sm:text-[28px]" x-text="displayed">
                                {{ $kpi['value'] }}
                            </div>
                        </div>
                    </div>
                    @if ($kpi['note'])
                        <p class="mt-1.5 text-[11px] leading-tight text-[#5B6478] sm:mt-2 sm:text-xs">{{ $kpi['note'] }}</p>
                    @endif
                    <div class="mt-3 h-2 overflow-hidden rounded-full bg-white/90">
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

            <div class="overflow-x-auto rounded-2xl border border-[#EDF0F7]">
                <table class="w-full min-w-[760px] text-left text-sm">
                    <caption class="sr-only">Supervisor review queue for assigned students</caption>
                    <thead
                        class="bg-[#F7F9FD] text-xs font-extrabold uppercase tracking-wider text-[#5B6478]"
                    >
                        <tr>
                            <th
                                scope="col"
                                class="px-4 py-3"
                            >Student</th>
                            <th
                                scope="col"
                                class="px-4 py-3"
                            >Validated</th>
                            <th
                                scope="col"
                                class="px-4 py-3"
                            >Status</th>
                            <th
                                scope="col"
                                class="px-4 py-3"
                            >Oldest</th>
                            <th
                                scope="col"
                                class="px-4 py-3 text-right"
                            >Review</th>
                        </tr>
                    </thead>
                    <tbody
                        x-ref="queueBody"
                        class="divide-y divide-[#EDF0F7]"
                    >
                        @foreach ($reviewQueue as $row)
                            @php $student = $row['student']; @endphp
                            @php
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
                                x-on:click="selectedReview = JSON.parse($el.dataset.queuePreview)"
                                x-on:keydown.enter.prevent="selectedReview = JSON.parse($el.dataset.queuePreview)"
                                x-on:keydown.space.prevent="selectedReview = JSON.parse($el.dataset.queuePreview)"
                                tabindex="0"
                                aria-haspopup="dialog"
                                aria-label="Quick review {{ $student->name }}"
                                class="cursor-pointer transition hover:bg-[#F9FAFE] focus:bg-[#F9FAFE] focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#2F5BFF]"
                            >
                                <td class="px-4 py-3">
                                    <div class="flex items-center gap-3">
                                        <span
                                            class="flex h-10 w-10 flex-none items-center justify-center rounded-full text-xs font-extrabold text-white"
                                            style="background: {{ $avatarColor($student) }}"
                                        >
                                            {{ $initials($student->name) }}
                                        </span>
                                        <div class="min-w-0">
                                            <div class="font-bold text-[#0F1B4D]">{{ $student->name }}
                                            </div>
                                            <div class="text-xs text-[#5B6478]">
                                                {{ $student->matric_no }} &middot;
                                                <span class="max-w-[200px] truncate align-bottom inline-block">{{ $student->course }}</span>
                                            </div>
                                        </div>
                                    </div>
                                </td>

                                {{-- Validation progress --}}
                                <td class="w-44 px-4 py-3">
                                    @if ($row['total'] > 0)
                                        <div
                                            class="flex items-center justify-between text-xs font-bold text-[#334155]">
                                            <span>{{ $row['validated'] }}/{{ $row['total'] }}</span>
                                            <span class="font-medium text-[#5B6478]">{{ $row['validated_rate'] ?? 0 }}%</span>
                                        </div>
                                        <div class="mt-1.5 h-1.5 overflow-hidden rounded-full bg-[#E3E8F2]">
                                            <div
                                                class="h-full rounded-full bg-[#20B879] transition-[width] duration-700 ease-out motion-reduce:transition-none"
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
                                        <span class="text-xs text-[#94A3B8]">No entries sent</span>
                                    @endif
                                </td>

                                {{-- Status chip follows the active KPI/dropdown filter --}}
                                <td class="px-4 py-3">
                                    <span
                                        x-bind:class="filter === 'overdue' ? 'bg-[#FFE4E6] text-[#9F1239]' : filter === 'waiting' ? 'bg-[#FEF3C7] text-[#7C2D12]' : filter === 'validated' ? 'bg-[#D1FAE5] text-[#065F46]' : filter === 'revision' ? 'bg-[#FFEDD5] text-[#9A3412]' : pendingCount > 0 ? 'bg-[#FEF3C7] text-[#7C2D12]' : revisionCount > 0 ? 'bg-[#FFEDD5] text-[#9A3412]' : totalCount > 0 ? 'bg-[#D1FAE5] text-[#065F46]' : 'bg-[#EEF1F7] text-[#5B6478]'"
                                        class="inline-block rounded-full px-2.5 py-1 text-xs font-bold"
                                        x-text="filter === 'overdue' ? 'Overdue' : filter === 'waiting' ? weeksWaiting + ' waiting' : filter === 'validated' ? validatedCount + ' validated' : filter === 'revision' ? revisionCount + ' revision' : pendingCount > 0 ? weeksWaiting + ' waiting' : revisionCount > 0 ? 'Revision requested' : totalCount > 0 ? 'Up to date' : 'Nothing sent'"
                                    >{{ $row['review_label'] }}</span>
                                </td>

                                {{-- Oldest waiting age --}}
                                <td class="px-4 py-3">
                                    <span
                                        @class([
                                            'inline-flex min-w-11 justify-center rounded-full px-2.5 py-1 text-xs font-bold',
                                            'bg-[#FFE4E6] text-[#9F1239]' => $row['priority'] === 'Overdue',
                                            'bg-[#FEF3C7] text-[#7C2D12]' => $row['priority'] === 'Waiting',
                                            'bg-[#EEF1F7] text-[#64748B]' => $row['priority'] === null,
                                        ])
                                    >
                                        {{ $row['oldest_days'] !== null ? $row['oldest_days'].'d' : '—' }}
                                    </span>
                                </td>

                                <td class="px-4 py-3 text-right">
                                    <a
                                        href="{{ route('supervisor.students.show', ['id' => $student->student_id, 'week' => $row['oldest_week']]) }}"
                                        data-no-ajax
                                        x-on:click.stop
                                        x-bind:class="firstVisibleId === @js((string) $student->student_id) ? 'bg-[#2F5BFF] text-white hover:bg-[#1F45D6]' : 'border border-[#CBD3E3] bg-white text-[#1F45D6] hover:bg-[#F3F5FC]'"
                                        class="inline-flex min-h-9 items-center gap-2 rounded-xl px-4 text-xs font-bold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF]"
                                    >
                                        {{ $row['pending'] > 0 ? 'Review' : 'Open' }}
                                        <i class="fa-solid fa-arrow-right text-[10px]" aria-hidden="true"></i>
                                    </a>
                                </td>
                            </tr>
                        @endforeach
                        <tr x-show="visibleCount === 0">
                            <td colspan="5" class="px-4 py-10 text-center text-sm text-[#5B6478]">
                                No students match this search or filter.
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </section>

        {{-- Supporting progress and task panels --}}
        <section class="grid gap-4 lg:grid-cols-5 lg:gap-5">
            <div class="{{ $card }} h-full p-4 sm:p-6 lg:col-span-5">
                <h2 class="flex items-center gap-2.5 text-base font-extrabold text-[#0F1B4D] sm:gap-3 sm:text-lg">
                    <span
                        class="flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-[#E8EFFF] text-[#1F45D6] sm:h-9 sm:w-9"
                    >
                        <i
                            class="fa-regular fa-clock text-sm"
                            aria-hidden="true"
                        ></i>
                    </span>
                    This week so far
                </h2>
                <p class="mb-3 mt-1 text-xs text-[#5B6478] sm:mb-4">
                    Not sent to you yet. Each week arrives after the student's last working day.
                </p>

                <div class="space-y-3 sm:space-y-4">
                    @forelse ($inProgress as $row)
                        <div>
                            <div class="flex items-center justify-between gap-2 text-[13px]">
                                <span class="min-w-0 truncate font-bold text-[#0F1B4D]">
                                    {{ $row['student']->name }}
                                    <span class="font-medium text-[#5B6478]">&middot;
                                        W{{ $row['week'] }}</span>
                                </span>
                                <span class="flex-none font-bold text-[#334155]">
                                    {{ $row['logged'] }}/{{ $row['required'] }} days
                                    @if ($row['extra'])
                                        <span
                                            class="font-medium text-[#5B6478]">+{{ $row['extra'] }}</span>
                                    @endif
                                </span>
                            </div>
                            <div
                                class="mt-1.5 h-2 overflow-hidden rounded-full bg-[#E3E8F2]"
                                role="progressbar"
                                aria-valuemin="0"
                                aria-valuemax="100"
                                aria-valuenow="{{ $row['percent'] }}"
                            >
                                <div
                                    class="h-full rounded-full bg-[#2F5BFF]"
                                    style="width: {{ min(100, max(0, (int) $row['percent'])) }}%"
                                ></div>
                            </div>
                            <div class="mt-1 text-[11px] text-[#94A3B8]">
                                Sent after {{ $row['closes']->format('D, d M') }}
                            </div>
                        </div>
                    @empty
                        <p class="text-sm text-[#5B6478]">No student is in an active internship week.
                        </p>
                    @endforelse
                </div>
            </div>

            {{-- Tasks you assigned --}}
            <div class="lg:col-span-3 [&>*]:h-full">
                @include('supervisor.dashboard.task-card')
            </div>

            {{-- Review progress --}}
            <div class="{{ $card }} h-full p-4 sm:p-6 lg:col-span-2">
                <h2 class="mb-3 flex items-center gap-2.5 text-base font-extrabold text-[#0F1B4D] sm:mb-4 sm:gap-3 sm:text-lg">
                    <span
                        class="flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-[#DDF5E8] text-[#047857] sm:h-9 sm:w-9"
                    >
                        <i
                            class="fa-solid fa-chart-line text-sm"
                            aria-hidden="true"
                        ></i>
                    </span>
                    Review progress
                </h2>

                <div class="space-y-3 sm:space-y-4">
                    @foreach ($trend as $row)
                        <div>
                            <div class="flex items-start justify-between gap-3">
                                <div>
                                    <div class="text-[13px] font-bold text-[#0F1B4D]">
                                        {{ $row['label'] }}</div>
                                    <div class="text-[11px] text-[#5B6478]">
                                        @if ($row['rate'] === null)
                                            No entries
                                        @else
                                            {{ $row['pending'] }} of {{ $row['total'] }} waiting
                                        @endif
                                    </div>
                                </div>
                                @if ($row['rate'] !== null)
                                    <span
                                        class="flex-none rounded-full bg-[#EEF1F7] px-2.5 py-0.5 text-xs font-extrabold text-[#334155]"
                                    >
                                        {{ $row['rate'] }}% reviewed
                                    </span>
                                @endif
                            </div>
                            <div class="mt-1.5 h-2 overflow-hidden rounded-full bg-[#E3E8F2]">
                                <div
                                    class="h-full rounded-full bg-[#10B981]"
                                    style="width: {{ min(100, max(0, (int) ($row['rate'] ?? 0))) }}%"
                                ></div>
                            </div>
                        </div>
                    @endforeach
                </div>
            </div>
        </section>

        <div
            x-cloak
            x-show="selectedReview"
            x-transition.opacity
            x-on:click.self="selectedReview = null"
            class="fixed inset-0 z-[120] flex items-center justify-center bg-slate-950/50 p-4"
            role="presentation"
        >
            <section
                x-show="selectedReview"
                x-transition
                role="dialog"
                aria-modal="true"
                aria-labelledby="quick-review-title"
                class="max-h-[85vh] w-full max-w-xl overflow-y-auto rounded-2xl bg-white p-5 shadow-2xl sm:p-6"
            >
                <div class="flex items-start justify-between gap-4">
                    <div class="min-w-0">
                        <p class="text-xs font-bold uppercase tracking-wide text-[#64748B]">Quick review</p>
                        <h2 id="quick-review-title" class="mt-1 truncate text-xl font-extrabold text-[#0F1B4D]" x-text="selectedReview?.studentName"></h2>
                        <p class="mt-1 text-sm text-[#5B6478]">
                            <span x-text="selectedReview?.matricNo"></span>
                            <span x-show="selectedReview?.course"> &middot; <span x-text="selectedReview?.course"></span></span>
                        </p>
                    </div>
                    <button
                        type="button"
                        x-on:click="selectedReview = null"
                        aria-label="Close quick review"
                        class="flex h-9 w-9 flex-none items-center justify-center rounded-lg text-[#64748B] transition hover:bg-[#F1F4F9] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF]"
                    >
                        <i class="fa-solid fa-xmark" aria-hidden="true"></i>
                    </button>
                </div>

                <div class="mt-5 grid grid-cols-2 gap-3 sm:grid-cols-4">
                    <div class="rounded-xl bg-[#F7F9FD] p-3">
                        <p class="text-xs text-[#64748B]">Validated</p>
                        <p class="mt-1 font-extrabold text-[#0F1B4D]"><span x-text="selectedReview?.validated"></span>/<span x-text="selectedReview?.total"></span></p>
                    </div>
                    <div class="rounded-xl bg-[#F7F9FD] p-3">
                        <p class="text-xs text-[#64748B]">Waiting</p>
                        <p class="mt-1 font-extrabold text-[#0F1B4D]" x-text="selectedReview?.pending"></p>
                    </div>
                    <div class="rounded-xl bg-[#F7F9FD] p-3">
                        <p class="text-xs text-[#64748B]">Revisions</p>
                        <p class="mt-1 font-extrabold text-[#0F1B4D]" x-text="selectedReview?.revision"></p>
                    </div>
                    <div class="rounded-xl bg-[#F7F9FD] p-3">
                        <p class="text-xs text-[#64748B]">Oldest waiting</p>
                        <p class="mt-1 font-extrabold text-[#0F1B4D]"><span x-text="selectedReview?.oldestDays ?? '—'"></span><span x-show="selectedReview?.oldestDays !== null">d</span></p>
                    </div>
                </div>

                <div class="mt-5">
                    <h3 class="text-sm font-extrabold text-[#0F1B4D]">
                        <span x-show="selectedReview?.oldestWeek">Week <span x-text="selectedReview?.oldestWeek"></span> pending entries</span>
                        <span x-show="!selectedReview?.oldestWeek">No week is waiting for review</span>
                    </h3>
                    <div class="mt-2 space-y-2">
                        <template x-for="entry in (selectedReview?.entries ?? [])" :key="entry.id">
                            <article class="rounded-xl border border-[#E6EAF2] bg-white p-3">
                                <div class="flex flex-wrap items-center justify-between gap-2">
                                    <h4 class="text-sm font-bold text-[#172554]" x-text="entry.title"></h4>
                                    <span class="text-xs text-[#64748B]" x-text="entry.date"></span>
                                </div>
                                <p class="mt-1 whitespace-pre-line text-sm text-[#475569]" x-text="entry.description"></p>
                            </article>
                        </template>
                        <p
                            x-show="selectedReview?.oldestWeek && !selectedReview?.entries?.length"
                            class="rounded-xl bg-[#F7F9FD] px-3 py-4 text-sm text-[#64748B]"
                        >No pending entry details are available for this week.</p>
                        <p
                            x-show="selectedReview?.moreEntries"
                            class="text-xs text-[#64748B]"
                        >And <span x-text="selectedReview?.moreEntries"></span> more pending entries.</p>
                        <p
                            x-show="!selectedReview?.oldestWeek"
                            class="rounded-xl bg-[#F7F9FD] px-3 py-4 text-sm text-[#64748B]"
                        >This student has no pending week right now.</p>
                    </div>
                </div>

                <div class="mt-6 flex justify-end gap-2">
                    <button
                        type="button"
                        x-on:click="selectedReview = null"
                        class="min-h-10 rounded-xl border border-[#CBD3E3] px-4 text-sm font-bold text-[#334155] transition hover:bg-[#F3F5FC]"
                    >Close</button>
                    <a
                        x-bind:href="selectedReview?.reviewUrl"
                        data-no-ajax
                        class="inline-flex min-h-10 items-center gap-2 rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6]"
                    >
                        Open review
                        <i class="fa-solid fa-arrow-right text-xs" aria-hidden="true"></i>
                    </a>
                </div>
            </section>
        </div>
    </div>
@endsection
