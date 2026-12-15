@php
    $card = 'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]';
    $cells = $calendar['cells'];
    $chatHref = (bool) optional($student)->supervisor_id ? '/student/messages/supervisor' : '/student/messages';
@endphp

<style>
    .material-symbols-outlined {
        display: inline-block;
        width: 1em;
        height: 1em;
        line-height: 1;
        box-sizing: content-box;
        overflow: hidden;
        white-space: nowrap;
        direction: ltr;
        vertical-align: middle;
    }

    .cal-shell-shadow {
        box-shadow:
            0 20px 40px -16px rgba(15, 23, 42, 0.10),
            0 6px 16px -6px rgba(22, 69, 203, 0.08),
            0 0 0 1px rgba(22, 69, 203, 0.06);
    }

    .cal-day-cell {
        box-shadow: 0 1px 2px rgba(15, 23, 42, 0.04);
        transition: transform 160ms cubic-bezier(0.22, 1, 0.36, 1), box-shadow 160ms ease, background-color 160ms ease, border-color 160ms ease;
    }

    .cal-day-cell:hover {
        z-index: 1;
        transform: translateY(-2px);
        box-shadow:
            0 10px 18px -6px rgba(22, 69, 203, 0.14),
            0 3px 6px -2px rgba(15, 23, 42, 0.06);
    }

    #calendar-card .cal-day-cell[data-cal-in-month="false"] {
        border-style: dashed;
        background-color: rgba(248, 250, 252, 0.55);
    }

    #calendar-card.is-week-view .cal-day-cell[data-cal-in-month="false"] {
        border-style: solid;
        background-color: #fff;
    }

    .cal-day-selected,
    #calendar-card .cal-day.is-sel {
        border-color: rgba(22, 69, 203, 0.5);
        background-color: rgba(22, 69, 203, 0.06);
        box-shadow:
            inset 0 0 0 2px rgba(22, 69, 203, 0.75),
            0 12px 22px -6px rgba(22, 69, 203, 0.20),
            0 4px 8px -2px rgba(15, 23, 42, 0.08);
    }

    #calendar-card [data-agenda-type="task"] .fa-list-check {
        display: none;
    }

    #calendar-card [data-calendar-task-marker] {
        display: inline-flex;
        width: 0.75rem;
        height: 0.75rem;
    }

    #calendar-card [data-agenda-type="task"] > span:first-child > span:last-child {
        padding-left: 0.95rem;
        font-size: 0.5rem;
        line-height: 1;
    }

    #calendar-card.is-week-view [data-calendar-week-footer],
    #calendar-card.is-week-view [data-calendar-week-empty-tasks],
    #calendar-card.is-week-view [data-calendar-week-empty-attendance] {
        display: flex;
    }

    #calendar-card:not(.is-week-view) [data-calendar-week-footer],
    #calendar-card:not(.is-week-view) [data-calendar-week-empty-attendance] {
        display: flex;
    }

    #calendar-card.is-week-view [data-calendar-agenda-item] {
        border-radius: 0.75rem;
        padding: 0.375rem 0.5rem;
        font-size: 0.6875rem;
    }

    #calendar-card.is-week-view [data-calendar-deadlines],
    #calendar-card.is-week-view [data-calendar-week-details] {
        display: none;
    }

    #calendar-card.is-week-view [data-agenda-type="task"] > span:first-child > span:last-child {
        padding-left: 1.25rem;
        font-size: 0.5625rem;
        letter-spacing: 0.05em;
        text-transform: uppercase;
    }

    #calendar-card.is-week-view [data-calendar-task-marker] {
        width: 1rem;
        height: 1rem;
    }

    #calendar-card.is-week-view [data-calendar-task-title] {
        overflow-wrap: anywhere;
        white-space: normal;
    }

    #calendar-card.is-week-view [data-calendar-week-meta] {
        display: block;
    }

    .cal-popover-shadow {
        box-shadow:
            0 24px 48px -12px rgba(15, 23, 42, 0.22),
            0 10px 22px -8px rgba(22, 69, 203, 0.14);
    }

    #dashboard-calendar-popup [data-popup-note] {
        overflow-wrap: anywhere;
    }

    #calendar-card.is-week-view [data-cal-day] {
        min-height: 8rem;
    }

    @media (min-width: 768px) {
        #calendar-card.is-week-view [data-cal-day] {
            min-height: 16rem;
        }
    }

    #calendar-card.is-week-view [data-calendar-day-content] {
        width: 100%;
    }

    #calendar-card.is-week-view [data-calendar-day-content][hidden] {
        display: block;
    }

    #calendar-card.is-week-view [data-cal-day] {
        border-radius: 0.375rem;
    }

    #calendar-card.is-week-view [data-calendar-mobile-dots] {
        display: none;
    }

    #calendar-card.is-week-view [data-calendar-dot-type="note"] {
        display: none;
    }

    #calendar-card .cal-day.is-today:not(.is-sel) {
        border-color: rgba(22, 69, 203, 0.5);
        background-color: rgba(22, 69, 203, 0.06);
    }

    @media (max-width: 767px) {
        #calendar-card:not(.is-week-view) [data-calendar-dot-type="note"] {
            position: absolute;
            top: 0.375rem;
            right: 0.375rem;
            left: auto;
            transform: rotate(6deg);
        }

        #calendar-card:not(.is-week-view) [data-calendar-mobile-detail] {
            display: none;
        }

        #calendar-card:not(.is-week-view) [data-calendar-week-footer],
        #calendar-card:not(.is-week-view) [data-calendar-week-empty-attendance] {
            display: none;
        }

        #calendar-card:not(.is-week-view) [data-cal-day] {
            justify-content: flex-start;
        }

        #calendar-card:not(.is-week-view) [data-cal-more] {
            display: none;
        }

        #calendar-card.is-week-view [data-calendar-grid] {
            grid-template-columns: minmax(0, 1fr);
        }

        #calendar-card.is-week-view [data-calendar-weekday-header] {
            display: none;
        }

        #calendar-card.is-week-view [data-cal-day]:not([hidden]) {
            display: flex;
            min-height: 8rem;
        }

        #calendar-card.is-week-view [data-calendar-weekday] {
            display: block;
        }
    }
</style>

<section class="relative flex min-w-0 flex-col gap-4">
    <div class="grid min-w-0 grid-cols-1 overflow-hidden rounded-[22px] border border-[#E3E8F2]/60 divide-y divide-[#E3E8F2]/50 bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)] sm:overflow-visible lg:grid-cols-12 lg:divide-x lg:divide-y-0">
        <div class="min-w-0 lg:col-span-8 xl:col-span-8">
            @if ($extrasReady)
                @include('student.attendance.card')
            @else
                <div class="rounded-[22px] border border-amber-200 bg-amber-50 p-4 text-sm text-amber-800">
                    Attendance and to-do tables are not set up yet. Ask the administrator to run the database update.
                </div>
            @endif
        </div>
        <section class="flex min-w-0 flex-col gap-3 bg-white p-4 sm:p-5 lg:col-span-4 xl:col-span-4">
            <h2 class="flex items-center gap-2 text-base font-extrabold">
                <i class="fa-solid fa-bolt text-[#3158D8]"></i>
                Quick actions
            </h2>
            <div class="grid min-w-0 flex-1 grid-cols-2 gap-2.5">
                <a href="#new-entry" data-write-date="{{ $todayKey }}" class="group flex flex-col items-center justify-center gap-1.5 rounded-xl bg-[#E5EEFF] p-3 text-center text-[12px] font-semibold text-[#0029B9] transition duration-120 hover:-translate-y-0.5 hover:bg-[#DCE9FF] active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#0029B9]">
                    <span class="material-symbols-outlined text-[20px] transition-transform duration-120 group-hover:scale-110" aria-hidden="true">menu_book</span>
                    <span>New logbook entry</span>
                </a>
                <a href="/student/calendar" wire:navigate.hover class="group flex flex-col items-center justify-center gap-1.5 rounded-xl bg-[#82F5C1]/35 p-3 text-center text-[12px] font-semibold text-[#006C4A] transition duration-120 hover:-translate-y-0.5 hover:bg-[#82F5C1]/50 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#006C4A]">
                    <span class="material-symbols-outlined text-[20px] transition-transform duration-120 group-hover:scale-110" aria-hidden="true">calendar_month</span>
                    <span>View calendar</span>
                </a>
                <a href="#new-entry" data-focus="attachment" class="group flex flex-col items-center justify-center gap-1.5 rounded-xl bg-[#DCE9FF] p-3 text-center text-[12px] font-semibold text-[#2824B7] transition duration-120 hover:-translate-y-0.5 hover:bg-[#D3E4FE] active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#2824B7]">
                    <span class="material-symbols-outlined text-[20px] transition-transform duration-120 group-hover:scale-110" aria-hidden="true">cloud_upload</span>
                    <span>Upload files</span>
                </a>
                <a href="{{ $chatHref }}" wire:navigate.hover class="group flex flex-col items-center justify-center gap-1.5 rounded-xl bg-[#E1E1F4]/65 p-3 text-center text-[12px] font-semibold text-[#444655] transition duration-120 hover:-translate-y-0.5 hover:bg-[#E1E1F4] active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#444655]">
                    <span class="material-symbols-outlined text-[20px] transition-transform duration-120 group-hover:scale-110" aria-hidden="true">chat_bubble</span>
                    <span>Chat with supervisor</span>
                </a>
            </div>
        </section>
    </div>

        <details open data-mobile-fold="planner" class="group rounded-2xl bg-white p-4 sm:p-5 cal-shell-shadow">
            <summary data-calendar-mobile-summary class="mb-3 flex cursor-pointer list-none items-center gap-3 py-2 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] md:hidden">
                <span class="flex h-11 w-11 flex-none items-center justify-center rounded-xl bg-gradient-to-br from-[#3158D8] to-[#5677E8] text-white shadow-md">
                    <i class="fa-solid fa-calendar-days text-lg" aria-hidden="true"></i>
                </span>
                <span class="min-w-0 flex-1">
                    <span class="block text-xl font-extrabold text-[#1E293B]">Calendar</span>
                    <span class="block text-xs text-[#64748B]">Entries, attendance &amp; deadlines · Click a date to inspect</span>
                </span>
                <i class="fa-solid fa-chevron-down flex-none text-xs text-[#5B6478] transition-transform group-open:rotate-180" aria-hidden="true"></i>
            </summary>

            <div
                id="calendar-card"
                data-live
                data-today="{{ $todayKey }}"
                data-calendar-month="{{ $calendar['month'] }}"
                data-first-month="{{ $calendar['first_month'] }}"
                data-last-month="{{ $calendar['last_month'] }}"
                data-week-one-start="{{ $calendar['week_one_start'] }}"
                data-last-week-start="{{ $calendar['last_week_start'] }}"
                data-total-weeks="{{ $calendar['total_weeks'] }}"
                data-task-filter-key="student-dashboard-calendar-tasks-only-{{ $student->student_id }}"
                class="min-w-0"
            >
                <div class="mb-4 space-y-4">
                    <div class="flex flex-wrap items-center justify-between gap-4">
                        <div class="hidden min-w-0 items-center gap-3.5 md:flex">
                            <span class="flex h-11 w-11 flex-none items-center justify-center rounded-xl bg-gradient-to-br from-[#3158D8] to-[#5677E8] text-white shadow-md">
                                <i class="fa-solid fa-calendar-days text-lg" aria-hidden="true"></i>
                            </span>
                            <div class="min-w-0">
                                <h2 class="text-xl font-extrabold text-[#1E293B]">Calendar</h2>
                                <p class="text-xs text-[#64748B]">Entries, attendance &amp; deadlines · Click a date to inspect</p>
                            </div>
                        </div>

                        <div class="flex flex-wrap items-center gap-2 rounded-full border border-[#E3E8F2] bg-[#F7F9FD] p-1">
                            <button id="web-cal-prev" data-calendar-nav="prev" data-calendar-month="{{ $calendar['prev'] }}" type="button" aria-label="Previous month or week" class="flex h-8 w-8 items-center justify-center rounded-full bg-white text-[#1E293B] shadow-sm transition hover:bg-[#EEF2FA]">
                                <i class="fa-solid fa-chevron-left text-xs"></i>
                            </button>
                            <div data-calendar-title data-calendar-month-title="{{ $calendar['title'] }}" class="min-w-[116px] px-2 text-center text-sm font-extrabold text-[#1E293B]">{{ $calendar['title'] }}</div>
                            <button id="web-cal-next" data-calendar-nav="next" data-calendar-month="{{ $calendar['next'] }}" type="button" aria-label="Next month or week" class="flex h-8 w-8 items-center justify-center rounded-full bg-white text-[#1E293B] shadow-sm transition hover:bg-[#EEF2FA]">
                                <i class="fa-solid fa-chevron-right text-xs"></i>
                            </button>
                            <button id="web-cal-today" data-calendar-today type="button" class="min-h-8 rounded-full bg-[#3158D8] px-3.5 py-1.5 text-xs font-bold text-white shadow-sm transition-opacity hover:opacity-95">Today</button>
                        </div>
                    </div>

                    <section data-calendar-deadlines class="border-y border-[#E3E8F2]/45 py-3">
                        <div class="mb-2.5 flex items-center justify-between gap-2">
                            <div class="flex items-center gap-1.5">
                                <i class="fa-regular fa-calendar text-[18px] text-[#3158D8]" aria-hidden="true"></i>
                                <h3 class="text-sm font-extrabold text-[#1E293B]">Upcoming deadlines</h3>
                                <span class="tabular-nums rounded-full bg-[#F1F3F8] px-1.5 py-0.5 text-[10px] font-bold text-[#3158D8] md:hidden">{{ count($deadlines) }}</span>
                            </div>
                            <button
                                id="web-deadlines-toggle"
                                type="button"
                                aria-expanded="false"
                                aria-controls="web-deadlines-list"
                                class="inline-flex items-center gap-1 rounded-full border border-[#E3E8F2] bg-[#F7F9FD] px-2.5 py-1 text-xs font-bold text-[#3158D8] transition hover:bg-[#EEF2FA] md:hidden"
                            >
                                <span id="web-deadlines-toggle-text">Show</span>
                                <i id="web-deadlines-toggle-icon" class="fa-solid fa-chevron-down text-[10px] transition-transform" aria-hidden="true"></i>
                            </button>
                            <a href="/student/calendar" wire:navigate.hover class="hidden whitespace-nowrap text-xs font-bold text-[#1F45D6] hover:underline md:inline-block">View all</a>
                        </div>
                        @if (count($deadlines) === 0)
                            <div id="web-deadlines-list" class="hidden md:block">
                                <p class="text-sm text-[#5B6478]">No upcoming deadlines.</p>
                            </div>
                        @else
                            <div id="web-deadlines-list" class="hidden grid-cols-1 gap-2.5 md:grid md:grid-cols-3">
                                @foreach (array_slice($deadlines, 0, 3) as $deadline)
                                    @php
                                        $isSoon = $deadline['days'] <= 1;
                                        $tone = $isSoon ? 'bg-[#FEF3C7] text-[#7C2D12]' : 'bg-[#E8EFFF] text-[#1F45D6]';
                                        $when = $deadline['days'] <= 0
                                            ? 'Today'
                                            : ($deadline['days'] === 1 ? 'Tomorrow' : 'In '.$deadline['days'].' days');
                                    @endphp
                                    <div class="flex min-w-0 items-center gap-3 rounded-lg border border-[#E3E8F2]/70 bg-[#FAFBFE] px-3 py-2.5">
                                        <div class="flex h-11 w-11 flex-none flex-col items-center justify-center rounded-lg {{ $tone }}">
                                            <span class="text-[10px] font-bold uppercase">{{ $deadline['date']->format('M') }}</span>
                                            <span class="text-base font-extrabold leading-none">{{ $deadline['date']->format('d') }}</span>
                                        </div>
                                        <div class="min-w-0 flex-1">
                                            <div class="truncate text-sm font-bold text-[#1E293B]" title="{{ $deadline['title'] }}">{{ $deadline['title'] }}</div>
                                            <span class="mt-1 inline-block whitespace-nowrap rounded-full px-2 py-0.5 text-[10px] font-bold {{ $tone }}">{{ $when }}</span>
                                        </div>
                                        <i class="fa-solid fa-chevron-right text-xs text-[#94A3B8]"></i>
                                    </div>
                                @endforeach
                            </div>
                        @endif
                    </section>

                    <div data-calendar-toolbar class="flex flex-wrap items-center justify-between gap-2">
                        <div class="flex flex-wrap items-center gap-1.5" role="group" aria-label="Filter calendar events">
                            <button
                                type="button"
                                data-calendar-all-events
                                aria-pressed="true"
                                class="inline-flex min-h-8 items-center rounded-full bg-[#0029B9] px-3 text-xs font-bold text-white shadow-sm transition-colors"
                            >All events</button>
                            <button
                                type="button"
                                data-task-list-toggle="overdue"
                                aria-controls="dashboard-calendar-task-panel"
                                aria-expanded="false"
                                class="inline-flex min-h-8 items-center gap-1.5 rounded-full border border-[#BF0715]/20 bg-[#FFDAD6]/60 px-3 text-xs font-bold text-[#93000B] transition hover:bg-[#FFDAD6]"
                            >
                                <span class="h-1.5 w-1.5 rounded-full bg-[#BF0715]" aria-hidden="true"></span>
                                {{ $overdueCount }} overdue
                            </button>
                            <button
                                type="button"
                                data-task-list-toggle="open"
                                aria-controls="dashboard-calendar-task-panel"
                                aria-expanded="false"
                                class="inline-flex min-h-8 items-center gap-1.5 rounded-full border border-[#C5C5D7]/60 bg-[#EFF4FF] px-3 text-xs font-bold text-[#0029B9] transition hover:bg-[#E5EEFF]"
                            >
                                <span class="h-1.5 w-1.5 rounded-full bg-[#0029B9]" aria-hidden="true"></span>
                                {{ $openCount }} open tasks
                            </button>
                            <button
                                type="button"
                                data-calendar-tasks-toggle
                                aria-pressed="false"
                                class="inline-flex min-h-8 items-center rounded-full border border-[#C5C5D7]/60 bg-white px-3 text-xs font-medium text-[#444655] transition hover:bg-[#EFF4FF]"
                            >Tasks only</button>
                        </div>

                        <div class="flex items-center gap-3">
                            <a href="/student/calendar" wire:navigate.hover class="whitespace-nowrap text-xs font-bold text-[#1F45D6] hover:underline">View all</a>
                            <div class="inline-flex items-center gap-1 rounded-full border border-[#E3E8F2] bg-[#F7F9FD] p-1" role="group" aria-label="Calendar view mode">
                                <button type="button" data-web-view="month" aria-pressed="true" class="web-cal-view rounded-full bg-white px-3 py-1 text-xs font-bold text-[#3158D8] shadow-sm transition-all">Month</button>
                                <button type="button" data-web-view="week" aria-pressed="false" class="web-cal-view rounded-full px-3 py-1 text-xs font-bold text-[#64748B] transition-all hover:text-[#1E293B]">Week</button>
                            </div>
                        </div>
                    </div>

                    <section
                        id="dashboard-calendar-task-panel"
                        data-dashboard-task-panel
                        aria-live="polite"
                        class="hidden rounded-xl border border-[#E7ECF5] bg-[#FAFBFE] p-3"
                    >
                        <h3 data-dashboard-task-heading class="mb-2 text-sm font-extrabold text-[#1E293B]">Open tasks</h3>
                        <div class="max-h-56 space-y-1.5 overflow-y-auto">
                            @foreach ($openTodos as $todo)
                                @php
                                    $todoDueKey = $todo->due_date?->toDateString();
                                    $todoIsOverdue = $todoDueKey !== null && $todoDueKey < $todayKey;
                                    $todoIsDueToday = $todoDueKey === $todayKey;
                                    $todoDueLabel = $todoIsOverdue
                                        ? 'Overdue · '.$todo->due_date->format('M j')
                                        : ($todoIsDueToday
                                            ? 'Due today'
                                            : ($todoDueKey
                                                ? 'Due '.$todo->due_date->format('M j')
                                                : 'No due date'));
                                    $todoDueTone = $todoIsOverdue
                                        ? 'bg-rose-50 text-rose-700'
                                        : ($todoIsDueToday
                                            ? 'bg-amber-50 text-amber-800'
                                            : 'bg-blue-50 text-blue-700');
                                @endphp
                                <div
                                    data-dashboard-task-row
                                    data-overdue="{{ $todoIsOverdue ? 'true' : 'false' }}"
                                    class="flex items-center justify-between gap-3 rounded-lg bg-white px-3 py-2"
                                >
                                    <span class="min-w-0 flex-1 truncate text-xs font-semibold text-[#334155]" title="{{ $todo->title }}">{{ $todo->title }}</span>
                                    <span class="flex-none whitespace-nowrap rounded-full px-2 py-1 text-[10px] font-bold {{ $todoDueTone }}">{{ $todoDueLabel }}</span>
                                </div>
                            @endforeach
                            <p data-dashboard-task-empty class="hidden text-xs text-[#64748B]">No open tasks.</p>
                        </div>
                    </section>
                </div>

                <div class="flex flex-col gap-2 rounded-2xl border border-[#3158D8]/15 bg-[#F7F9FD]/80 p-2 sm:p-3">
                    <div data-calendar-weekday-header class="grid grid-cols-7 gap-1.5 rounded-xl border border-[#3158D8]/15 bg-[#EEF2FA] py-2 text-center text-[10px] font-bold uppercase tracking-wider text-[#3158D8] sm:gap-2 sm:text-xs">
                        @foreach (['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'] as $weekday)
                            <div class="py-0.5 {{ in_array($weekday, ['Sat', 'Sun'], true) ? 'text-[#3158D8]/75' : '' }}">{{ $weekday }}</div>
                        @endforeach
                    </div>

                    <div data-calendar-grid class="grid grid-cols-7 gap-1.5 md:gap-2">
                    @foreach ($cells as $cell)
                        @php
                            $agendaItems = $calendar['agenda'][$cell['key']] ?? [];
                            $taskItems = array_values(array_filter($agendaItems, fn ($item) => $item['type'] === 'due'));
                            $weekItems = array_values(array_filter($agendaItems, fn ($item) => $item['type'] === 'week'));
                            $otherItems = array_values(array_filter($agendaItems, fn ($item) => ! in_array($item['type'], ['due', 'note', 'week'], true)));
                            $visibleWeekItems = array_slice($weekItems, 0, 1);
                            $visibleTaskItems = array_slice($taskItems, 0, $weekItems ? 1 : 2);
                            $visibleOtherItems = array_slice($otherItems, 0, max(2 - count($visibleTaskItems) - count($visibleWeekItems), 0));
                            $visibleItems = array_merge($visibleTaskItems, $visibleWeekItems, $visibleOtherItems);
                            $remainingTasks = count($taskItems) - count($visibleTaskItems);
                            $remainingOtherItems = count($weekItems) - count($visibleWeekItems) + count($otherItems) - count($visibleOtherItems);
                            $dayDetails = $calendar['day_details'][$cell['key']] ?? [];
                            $dayTasks = $dayDetails['tasks'] ?? [];
                            $dayTaskPreview = array_slice($dayTasks, 0, 2);
                            $dayAttendance = $dayDetails['attendance'] ?? null;
                            $dailyNote = $calendar['day_details'][$cell['key']]['note'] ?? null;
                            $hasDailyNote = (bool) ($dailyNote && (filled($dailyNote['body'] ?? '') || ! empty($dailyNote['images'])));
                            $dailyNoteBody = trim((string) ($dailyNote['body'] ?? ''));
                            $dailyNotePreview = $dailyNoteBody !== ''
                                ? \Illuminate\Support\Str::limit($dailyNoteBody, 24)
                                : (! empty($dailyNote['images']) ? 'Image attached' : 'Note saved');
                            $dailyNoteWeekPreview = $dailyNoteBody !== ''
                                ? \Illuminate\Support\Str::limit($dailyNoteBody, 120)
                                : ($hasDailyNote ? 'Image attached' : '');
                            $taskDotTone = in_array('overdue', array_column($taskItems, 'status'), true)
                                ? 'bg-rose-600'
                                : (in_array('today', array_column($taskItems, 'status'), true) ? 'bg-amber-500' : 'bg-blue-600');
                        @endphp
                        <button
                            type="button"
                            data-cal-day="{{ $cell['key'] }}"
                            data-cal-in-month="{{ $cell['in_month'] ? 'true' : 'false' }}"
                            data-cal-in-month-grid="{{ $cell['in_month_grid'] ? 'true' : 'false' }}"
                            @unless ($cell['in_month_grid']) hidden @endunless
                            aria-label="{{ $cell['long'] }}"
                            aria-pressed="false"
                            class="cal-day cal-day-cell {{ $cell['is_today'] ? 'is-today' : '' }} {{ $cell['in_month'] ? 'bg-white' : 'bg-slate-50/60' }} relative flex min-h-14 flex-col justify-between gap-1 rounded-md border border-[#E5EAF3] p-1.5 text-left transition hover:border-blue-200 hover:bg-blue-50/70 md:min-h-24 md:gap-1.5 md:p-2.5"
                        >
                            <span data-calendar-day-heading class="flex w-full items-center justify-between">
                                <span class="cal-date {{ $cell['is_today'] ? 'inline-flex h-6 w-6 items-center justify-center rounded-full bg-gradient-to-br from-[#3158D8] to-[#5677E8] text-white shadow-sm' : ($cell['in_month'] ? 'text-slate-700' : 'text-slate-400') }} text-xs font-extrabold tabular-nums sm:text-sm">
                                    {{ $cell['label'] }}
                                </span>
                                <span data-calendar-weekday class="hidden text-[10px] font-bold uppercase tracking-wide text-slate-500">{{ \Carbon\Carbon::parse($cell['key'])->format('D') }}</span>
                                @if ($cell['is_today'])
                                    <span class="rounded-full bg-blue-50 px-1.5 py-0.5 text-[10px] font-bold uppercase text-blue-700">Today</span>
                                @endif
                            </span>
                            @if ($hasDailyNote)
                                <span
                                    data-calendar-dot-type="note"
                                    aria-label="Has daily note"
                                    title="Has daily note"
                                    class="absolute right-1.5 top-1.5 z-10 inline-flex h-3 w-3 rotate-6 flex-col justify-center gap-[1.5px] rounded-[2px] border border-blue-700/35 bg-[#E5EEFF] px-[2px] shadow-sm md:hidden"
                                >
                                    <span class="absolute -top-0.5 left-1/2 h-1 w-1 -translate-x-1/2 rounded-full bg-blue-700" aria-hidden="true"></span>
                                    <span class="block h-px w-full bg-blue-700/40" aria-hidden="true"></span>
                                    <span class="block h-px w-2/3 bg-blue-700/30" aria-hidden="true"></span>
                                </span>
                            @endif
                            <div data-calendar-day-content @unless ($cell['in_month']) hidden @endunless>
                                @if ($hasDailyNote)
                                    <span data-calendar-note-sticky data-calendar-mobile-detail class="relative mt-2 block rotate-2 border border-blue-200/80 bg-[#EAF1FF] px-1 pt-2.5 pb-1 text-center text-[#1E293B] paper-note paper-note-light transition-transform hover:rotate-0">
                                        <span aria-hidden="true" class="absolute -top-2 left-1/2 z-10 flex h-4 w-4 -translate-x-1/2 items-center justify-center rounded-full pushpin-3d">
                                            <span class="h-1 w-1 -translate-x-0.5 -translate-y-0.5 rounded-full bg-white/75"></span>
                                        </span>
                                        <span class="fa-regular fa-note-sticky text-[12px] text-blue-700" aria-hidden="true"></span>
                                        <span class="block w-full truncate text-[9px] font-extrabold leading-tight">Daily note</span>
                                        <span class="block w-full truncate text-[8px] leading-tight text-blue-800">{{ $dailyNotePreview }}</span>
                                    </span>
                                @endif
                                @if ($visibleItems)
                                    <div data-calendar-agenda-list data-calendar-mobile-detail class="mt-1 space-y-1">
                                        @foreach ($visibleItems as $item)
                                            @php
                                                $isTask = $item['type'] === 'due';
                                                $eventStyle = match ($item['type']) {
                                                    'log' => ['bg-slate-50 text-slate-500 ring-slate-100', 'fa-book'],
                                                    'leave' => ['bg-amber-50 text-amber-700 ring-amber-100', 'fa-umbrella-beach'],
                                                    'attendance' => ['bg-slate-50 text-slate-500 ring-slate-100', 'fa-circle-check'],
                                                    'note' => ['bg-violet-50 text-violet-600 ring-violet-100', 'fa-note-sticky'],
                                                    'week' => ['bg-indigo-50 text-indigo-700 ring-indigo-100', 'fa-paper-plane'],
                                                    default => ['bg-slate-50 text-slate-500 ring-slate-100', 'fa-circle-exclamation'],
                                                };
                                            @endphp
                                            @if ($isTask)
                                                @php
                                                    $taskTone = match ($item['status']) {
                                                        'overdue' => 'bg-rose-50 text-rose-800 ring-rose-200',
                                                        'today' => 'bg-amber-50 text-amber-900 ring-amber-200',
                                                        default => 'bg-blue-50 text-blue-800 ring-blue-200',
                                                    };
                                                    $taskLabel = match ($item['status']) {
                                                        'overdue' => 'Late',
                                                        'today' => 'Due today',
                                                        default => 'Upcoming',
                                                    };
                                                @endphp
                                                <span
                                                    data-calendar-agenda-item
                                                    data-agenda-type="task"
                                                    data-task-status="{{ $item['status'] }}"
                                                    title="{{ ucfirst($item['status']) }}: {{ $item['title'] }}"
                                                    class="block overflow-hidden rounded-md px-1.5 py-1 text-[10px] font-semibold ring-1 ring-inset sm:px-2 sm:py-1.5 sm:text-[11px] {{ $taskTone }}"
                                                >
                                                    <span class="flex items-center gap-1 font-extrabold leading-tight">
                                                        <i class="fa-solid fa-list-check flex-none"></i>
                                                        <span>{{ $taskLabel }}</span>
                                                    </span>
                                                    <span class="mt-0.5 flex min-w-0 items-center gap-1.5 font-semibold leading-tight">
                                                        <span data-calendar-task-marker class="hidden h-4 w-4 flex-none rounded-full border border-current bg-white" aria-hidden="true"></span>
                                                        <span data-calendar-task-title class="min-w-0 flex-1 truncate">{{ $item['title'] }}</span>
                                                    </span>
                                                </span>
                                            @else
                                                <span
                                                    data-calendar-agenda-item
                                                    data-agenda-type="{{ $item['type'] }}"
                                                    title="{{ $item['title'] }}{{ ! empty($item['meta']) ? ' · '.$item['meta'] : '' }}"
                                                    class="flex items-center gap-1 overflow-hidden rounded-md px-1 py-0.5 text-[8px] font-medium ring-1 ring-inset sm:text-[9px] {{ $eventStyle[0] }}"
                                                >
                                                    <i class="fa-solid {{ $eventStyle[1] }} flex-none"></i>
                                                    <span class="min-w-0 truncate">
                                                        <span class="block truncate">{{ $item['title'] }}</span>
                                                        @if (! empty($item['meta']))
                                                            <span data-calendar-week-meta class="hidden truncate text-[9px] font-normal opacity-80">{{ $item['meta'] }}</span>
                                                        @endif
                                                    </span>
                                                </span>
                                            @endif
                                        @endforeach
                                    </div>
                                @endif
                                @if ($hasDailyNote || $dayTaskPreview)
                                    <div data-calendar-week-details class="hidden mt-2 flex-col gap-2">
                                        @if ($hasDailyNote)
                                            <p class="line-clamp-2 rounded-md border border-[#E3E8F2]/80 bg-slate-50/80 px-2 py-1.5 text-[11px] leading-snug text-slate-600">
                                                {{ $dailyNoteWeekPreview }}
                                            </p>
                                        @endif
                                        @if ($dayTaskPreview)
                                            <div class="flex flex-col gap-1 pt-0.5">
                                                @foreach ($dayTaskPreview as $dayTask)
                                                    <div class="flex min-w-0 items-center gap-1.5 text-[11px] font-semibold {{ $dayTask['done'] ? 'text-slate-400 line-through' : 'text-slate-700' }}">
                                                        <i class="{{ $dayTask['done'] ? 'fa-solid fa-circle-check text-emerald-600' : 'fa-regular fa-circle text-blue-600' }} flex-none text-[12px]" aria-hidden="true"></i>
                                                        <span class="truncate">{{ $dayTask['title'] }}</span>
                                                    </div>
                                                @endforeach
                                                @if (count($dayTasks) > count($dayTaskPreview))
                                                    <span class="text-[10px] font-semibold text-slate-500">+{{ count($dayTasks) - count($dayTaskPreview) }} more tasks</span>
                                                @endif
                                            </div>
                                        @endif
                                    </div>
                                @endif
                                @if ($remainingTasks > 0)
                                    <span data-cal-more="tasks" class="mt-1 block truncate text-[9px] font-extrabold text-rose-700">+{{ $remainingTasks }} tasks</span>
                                @endif
                                @if ($remainingOtherItems > 0 && $remainingTasks === 0)
                                    <span data-cal-more="other" class="mt-1 block truncate text-[9px] font-semibold text-[#64748B]">+{{ $remainingOtherItems }} more</span>
                                @endif
                                @if (empty($dayTaskPreview))
                                    <p data-calendar-week-empty-tasks class="hidden pt-1 text-[11px] text-[#64748B]">No tasks</p>
                                @endif
                            </div>
                            <div data-calendar-mobile-dots class="mt-1 flex min-h-2 w-full flex-wrap items-center justify-center gap-0.5 pt-0.5 md:hidden" aria-hidden="true">
                                @if ($taskItems)
                                    <span data-calendar-dot-type="task" class="h-2 w-2 rounded-full {{ $taskDotTone }}" title="Task"></span>
                                @endif
                                @if ($weekItems)
                                    <span data-calendar-dot-type="week" class="h-2 w-2 rounded-full bg-indigo-600" title="Supervisor deadline"></span>
                                @endif
                                @if ($cell['has_log'])
                                    <span data-calendar-dot-type="log" class="h-2 w-2 rounded-full bg-slate-500" title="Logbook"></span>
                                @endif
                                @foreach ($otherItems as $otherItem)
                                    @if (in_array($otherItem['type'], ['leave', 'attendance'], true))
                                        <span data-calendar-dot-type="{{ $otherItem['type'] }}" class="h-2 w-2 rounded-full {{ $otherItem['type'] === 'leave' ? 'bg-amber-500' : 'bg-emerald-600' }}" title="{{ $otherItem['type'] === 'leave' ? 'Leave' : 'Attendance' }}"></span>
                                    @endif
                                @endforeach
                            </div>
                            @if ($dayAttendance && (! empty($dayAttendance['check_in']) || ! empty($dayAttendance['check_out'])))
                                <div data-calendar-week-footer class="hidden mt-auto items-center gap-1 border-t border-[#E3E8F2]/80 pt-2 text-[11px] font-semibold tabular-nums text-indigo-700">
                                    <i class="fa-regular fa-clock text-[12px]" aria-hidden="true"></i>
                                    <span>{{ $dayAttendance['check_in'] ?? '--:--' }}–{{ $dayAttendance['check_out'] ?? '--:--' }}</span>
                                </div>
                            @else
                                <div data-calendar-week-empty-attendance class="hidden mt-auto items-center border-t border-[#E3E8F2]/80 pt-2 text-[11px] font-semibold text-[#64748B]">
                                    No clock-in
                                </div>
                            @endif
                        </button>
                    @endforeach
                    </div>
                </div>

                <div class="mt-4 flex flex-wrap items-center gap-x-5 gap-y-2 text-[11px] font-semibold text-[#64748B] sm:text-xs">
                    <span class="inline-flex items-center gap-1.5"><span class="h-2.5 w-2.5 rounded-full bg-rose-600 shadow-sm"></span>Overdue task</span>
                    <span class="inline-flex items-center gap-1.5"><span class="h-2.5 w-2.5 rounded-full bg-amber-500 shadow-sm"></span>Due today</span>
                    <span class="inline-flex items-center gap-1.5"><span class="h-2.5 w-2.5 rounded-full bg-blue-600 shadow-sm"></span>Upcoming task</span>
                    <span class="inline-flex items-center gap-1.5"><span class="h-2.5 w-2.5 rounded-full bg-slate-500 shadow-sm"></span>Logbook</span>
                    <span class="inline-flex items-center gap-1.5">
                        <span class="relative inline-flex h-2.5 w-2.5 rotate-6 items-center justify-center rounded-[2px] border border-blue-700/35 bg-[#E5EEFF]">
                            <span class="absolute -top-0.5 left-1/2 h-1 w-1 -translate-x-1/2 rounded-full bg-blue-700" aria-hidden="true"></span>
                        </span>
                        Note
                    </span>
                    <span class="inline-flex items-center gap-1.5 text-indigo-700"><span class="h-2.5 w-2.5 rounded-full bg-indigo-600 shadow-sm"></span>Supervisor deadline</span>
                    <span class="inline-flex items-center gap-1.5 text-emerald-700"><span class="h-2.5 w-2.5 rounded-full bg-emerald-600 shadow-sm"></span>Attendance</span>
                    <span class="inline-flex items-center gap-1.5"><span class="h-2.5 w-2.5 rounded-full bg-amber-500 shadow-sm"></span>Leave</span>
                </div>

                <div class="hidden" aria-hidden="true">
                    @foreach ($cells as $cell)
                        <div
                            data-cal-panel="{{ $cell['key'] }}"
                            data-cal-short="{{ \Carbon\Carbon::parse($cell['key'])->format('D j') }}"
                            data-cal-count="{{ count($calendar['agenda'][$cell['key']] ?? []) }}"
                            data-day-details="{{ json_encode($calendar['day_details'][$cell['key']] ?? []) }}"
                        ></div>
                    @endforeach
                </div>
            </div>
        </details>

        <div
            id="dashboard-calendar-popup"
            role="dialog"
            aria-modal="true"
            aria-labelledby="dashboard-calendar-popup-title"
            tabindex="-1"
            class="fixed inset-0 z-[70] hidden items-center justify-center bg-slate-950/45 p-3 backdrop-blur-sm lg:absolute lg:inset-auto lg:w-80 lg:items-stretch lg:justify-start lg:bg-transparent lg:p-0 lg:backdrop-blur-none"
            style="max-height:calc(100vh - 24px);max-height:calc(100dvh - 24px)"
        >
            <span data-popup-tail aria-hidden="true" class="pointer-events-none absolute hidden lg:block"></span>
            <div class="cal-popover-shadow flex max-h-full w-full max-w-[500px] flex-col overflow-hidden rounded-3xl border border-[#E0E7F2] bg-white lg:max-w-none">
                <div class="flex items-start justify-between gap-3 border-b border-[#EDF0F7] px-4 py-3.5 sm:px-5">
                    <div class="flex min-w-0 items-center gap-3">
                        <span class="flex h-11 w-11 flex-none items-center justify-center rounded-xl bg-[#E8EFFF] text-[#2F5BFF]">
                            <i class="fa-regular fa-calendar text-xl"></i>
                        </span>
                        <div class="min-w-0">
                            <h2 id="dashboard-calendar-popup-title" data-popup-title class="text-base font-extrabold text-[#1E293B]"></h2>
                            <p data-popup-subtitle class="mt-0.5 text-xs text-[#64748B]"></p>
                        </div>
                    </div>
                    <button type="button" data-popup-close aria-label="Close day details" class="flex h-9 w-9 flex-none items-center justify-center rounded-full text-slate-400 transition hover:bg-slate-100 hover:text-slate-700">
                        <i class="fa-solid fa-xmark text-lg"></i>
                    </button>
                </div>

                <div class="min-h-0 flex-1 space-y-3 overflow-y-auto p-4 sm:p-5">
                    <div class="grid grid-cols-4 divide-x divide-[#D9DDF0] rounded-2xl bg-[#F6F7FF] px-2 py-3.5 text-center">
                        <div class="px-1">
                            <i class="fa-solid fa-book-open text-lg text-blue-600"></i>
                            <b data-popup-logs class="mt-1 block text-base leading-none text-[#1E293B]">0</b>
                            <span class="mt-1 block text-[10px] text-[#64748B]">Logbook</span>
                        </div>
                        <div class="px-1">
                            <i class="fa-solid fa-circle-check text-lg text-emerald-600"></i>
                            <b data-popup-attendance-count class="mt-1 block text-base leading-none text-[#1E293B]">0</b>
                            <span class="mt-1 block text-[10px] text-[#64748B]">Attendance</span>
                        </div>
                        <div class="px-1">
                            <i class="fa-solid fa-umbrella-beach text-lg text-amber-600"></i>
                            <b data-popup-leave class="mt-1 block text-base leading-none text-[#1E293B]">0</b>
                            <span class="mt-1 block text-[10px] text-[#64748B]">Leave</span>
                        </div>
                        <div class="px-1">
                            <i class="fa-solid fa-list-check text-lg text-violet-600"></i>
                            <b data-popup-tasks-count class="mt-1 block text-base leading-none text-[#1E293B]">0</b>
                            <span class="mt-1 block text-[10px] text-[#64748B]">Tasks</span>
                        </div>
                    </div>

                    <section data-popup-week-deadlines class="hidden rounded-2xl border border-indigo-100 bg-indigo-50/70 p-3">
                        <h3 class="mb-2 text-sm font-extrabold text-indigo-900"><i class="fa-solid fa-paper-plane mr-1.5 text-indigo-600"></i>Supervisor deadline</h3>
                        <div data-popup-week-deadline-items class="space-y-1.5"></div>
                    </section>

                    <section data-popup-location-card class="rounded-2xl border border-[#E7ECF5] bg-white p-3">
                        <div class="mb-3 flex items-center justify-between gap-2">
                            <h3 class="text-sm font-extrabold text-[#1E293B]"><i class="fa-solid fa-location-dot mr-1.5 text-blue-600"></i>Attendance Details</h3>
                            <span data-popup-attendance-status class="rounded-full bg-emerald-100 px-2.5 py-1 text-[11px] font-bold text-emerald-700"></span>
                        </div>
                        <div class="mb-3 flex flex-wrap items-end gap-x-5 gap-y-2">
                            <div>
                                <p class="text-[10px] font-semibold uppercase tracking-wide text-[#64748B]">Clock in</p>
                                <p data-popup-check-in class="text-sm font-extrabold text-[#1E293B]"></p>
                            </div>
                            <div>
                                <p class="text-[10px] font-semibold uppercase tracking-wide text-[#64748B]">Clock out</p>
                                <p data-popup-check-out class="text-sm font-extrabold text-[#1E293B]"></p>
                            </div>
                            <span data-popup-work-mode class="hidden rounded-full bg-[#E8EFFF] px-2.5 py-1 text-[11px] font-bold text-[#1F45D6]"></span>
                        </div>
                        <div class="grid gap-3 sm:grid-cols-[1.2fr_1fr] sm:items-center">
                            <iframe data-popup-map title="Attendance location map" loading="lazy" referrerpolicy="no-referrer" class="hidden h-32 w-full rounded-xl border border-[#E3E8F2] sm:h-36"></iframe>
                            <div class="min-w-0">
                                <h4 class="mb-1 text-xs font-bold text-[#334155]"><i class="fa-solid fa-location-dot mr-1 text-blue-600"></i>Location</h4>
                                <p data-popup-location-name class="break-words text-xs leading-5 text-[#64748B]"></p>
                                <a data-popup-map-link target="_blank" rel="noopener" class="mt-2 inline-flex items-center gap-1 text-[11px] font-bold text-[#3158D8] hover:underline">
                                    <i class="fa-solid fa-arrow-up-right-from-square"></i> Open map
                                </a>
                            </div>
                        </div>
                    </section>

                    <section class="grid min-w-0 gap-3 sm:grid-cols-2">
                        <div class="relative min-w-0 pt-2.5">
                            <div class="relative flex min-w-0 w-full max-w-full rotate-1 flex-col gap-2 rounded-none border border-blue-200/80 bg-[#EAF1FF] p-3.5 pt-5 text-[#1E293B] paper-note paper-note-light transition-transform hover:rotate-0">
                                <span aria-hidden="true" class="absolute -top-2.5 left-1/2 z-10 flex h-5 w-5 -translate-x-1/2 items-center justify-center rounded-full pushpin-3d">
                                    <span class="h-1.5 w-1.5 -translate-x-0.5 -translate-y-0.5 rounded-full bg-white/70"></span>
                                </span>
                                <div class="flex items-center justify-between gap-2">
                                    <h3 class="flex items-center gap-1.5 text-xs font-extrabold">
                                        <i class="fa-regular fa-note-sticky text-sm text-blue-700" aria-hidden="true"></i>Daily Notes
                                    </h3>
                                    <span data-popup-note-num class="font-mono text-[10px] tabular-nums text-blue-700"></span>
                                </div>
                                <p data-popup-note class="min-w-0 max-w-full line-clamp-4 whitespace-pre-wrap break-words text-xs leading-5 text-[#334155]"></p>
                                <div data-popup-note-images class="grid min-w-0 grid-cols-5 gap-1.5 pt-0.5"></div>
                            </div>
                        </div>
                        <div class="rounded-2xl border border-[#E7ECF5] bg-[#FAFBFE] p-3">
                            <div class="mb-2 flex items-center justify-between gap-2">
                                <h3 class="text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-list-check mr-1.5 text-sm text-blue-600"></i>Tasks for the Day</h3>
                                <span data-popup-task-progress class="text-[11px] font-bold text-[#64748B]"></span>
                            </div>
                            <div data-popup-tasks class="space-y-1.5"></div>
                        </div>
                    </section>

                    <section class="rounded-2xl border border-[#DDE5F2] bg-gradient-to-r from-[#F8FAFF] to-[#F3F6FF] p-3">
                        <div class="mb-2 flex items-center justify-between gap-2">
                            <h3 class="text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-book-open mr-1.5 text-sm text-[#3158D8]"></i>Logbook Preview</h3>
                            <a data-popup-logbook-link wire:navigate.hover class="whitespace-nowrap text-[11px] font-bold text-[#3158D8] hover:underline">View Details <i class="fa-solid fa-arrow-right ml-0.5"></i></a>
                        </div>
                        <div data-popup-logbook class="space-y-2"></div>
                    </section>
                </div>

                <div class="border-t border-[#EDF0F7] bg-[#FAFBFE] p-3 sm:px-5">
                    <div class="flex flex-wrap items-center justify-between gap-3 rounded-2xl bg-[#EEF3FF] px-3 py-2.5">
                        <p class="min-w-0 flex-1 text-xs leading-4 text-[#475569]">
                            <i class="fa-solid fa-lightbulb mr-1 text-blue-600"></i>
                            Need to manage this date? Go to the full calendar for more options.
                        </p>
                        <a data-popup-full-calendar wire:navigate.hover class="inline-flex min-h-9 items-center gap-2 rounded-xl bg-[#3158D8] px-3.5 text-xs font-bold text-white transition hover:bg-blue-700">
                            View Full Calendar <i class="fa-solid fa-arrow-right"></i>
                        </a>
                    </div>
                </div>
            </div>
        </div>

    <section class="rounded-md border border-[#E3E8F2]/60 bg-white p-4 shadow-sm sm:p-5">
        <div class="mb-3 flex items-center justify-between gap-3">
            <h2 class="flex items-center gap-2 text-base font-extrabold">
                <i class="fa-solid fa-wave-square text-[#2A47B8]"></i>
                Recent activities
            </h2>
            <a href="/student/logbooks" wire:navigate.hover class="whitespace-nowrap text-xs font-bold text-[#3B63E0] hover:underline">View all</a>
        </div>
        <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
            @forelse ($recentActivities as $activity)
                <a href="{{ $activity['href'] }}" wire:navigate.hover class="flex min-w-0 items-center gap-3 rounded-xl border border-[#EDF0F7] px-3 py-2.5 transition hover:bg-[#FAFBFE]">
                    <span class="flex h-9 w-9 flex-none items-center justify-center rounded-xl {{ $activity['tone'] }}">
                        <i class="fa-solid {{ $activity['icon'] }}"></i>
                    </span>
                    <span class="min-w-0 flex-1">
                        <span class="block truncate text-xs font-bold text-[#1E293B]">{{ $activity['label'] }}</span>
                        <span class="mt-0.5 block text-[10px] text-[#64748B]">
                            {{ $activity['date']->isToday() ? 'Today, '.$activity['date']->format('g:i A') : $activity['date']->format('M j, Y') }}
                        </span>
                    </span>
                </a>
            @empty
                <p class="text-sm text-[#5B6478]">Your recent activity will appear here.</p>
            @endforelse
        </div>
    </section>
</section>
