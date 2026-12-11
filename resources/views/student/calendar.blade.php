@extends('layouts.app')

@section('content')
    @php
        use Illuminate\Support\Str;
    @endphp

    <div class="space-y-5">
        @if (session('success'))
            <div class="rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700">
                {{ session('success') }}
            </div>
        @endif
        @if (session('error'))
            <div class="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700">
                {{ session('error') }}
            </div>
        @endif
        @if ($errors->any())
            <div class="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700">
                <ul class="list-disc pl-5">
                    @foreach ($errors->all() as $error)
                        <li>{{ $error }}</li>
                    @endforeach
                </ul>
            </div>
        @endif

        <div class="grid items-start gap-5 lg:grid-cols-[minmax(0,1fr)_340px] 2xl:grid-cols-[minmax(0,1fr)_360px]">
            <main class="min-w-0 space-y-4">
                <section
                    class="relative overflow-hidden rounded-3xl px-5 py-4 text-white shadow-[0_14px_34px_rgba(47,91,255,0.18)] sm:px-7"
                    style="background: linear-gradient(120deg, #3B5BFF 0%, #5C7CFF 42%, #A9BAFF 78%, #D6DEFF 100%);"
                >
                    <span aria-hidden="true" class="pointer-events-none absolute -right-10 -top-14 h-44 w-44 rounded-full bg-white/10"></span>
                    <div class="relative flex flex-wrap items-center justify-between gap-4">
                        <div>
                            <h1 class="text-xl font-extrabold sm:text-2xl">
                                <i class="fa-regular fa-calendar mr-1"></i>
                                {{ $month->format('F Y') }}
                            </h1>
                            <p class="mt-1 text-xs text-[#E4EAFF] sm:text-sm">
                                Your logbook entries, attendance and tasks at a glance.
                            </p>
                        </div>
                        <div class="flex items-center gap-2">
                            <div class="hidden gap-2 sm:flex">
                                <div class="rounded-xl bg-white/15 px-3 py-2 text-center">
                                    <b class="block text-lg leading-none">{{ $monthLogs }}</b>
                                    <span class="text-[10px]">Entries</span>
                                </div>
                                <div class="rounded-xl bg-white/15 px-3 py-2 text-center">
                                    <b class="block text-lg leading-none">{{ $monthPresent }}</b>
                                    <span class="text-[10px]">Days present</span>
                                </div>
                                <div class="rounded-xl bg-white/15 px-3 py-2 text-center">
                                    <b class="block text-lg leading-none">{{ $monthTasks }}</b>
                                    <span class="text-[10px]">Open tasks</span>
                                </div>
                            </div>
                            <a
                                href="/student/calendar?month={{ $prevMonth }}"
                                wire:navigate.hover
                                aria-label="Previous month"
                                class="flex h-9 w-9 items-center justify-center rounded-xl bg-white/15 transition hover:bg-white/25"
                            ><i class="fa-solid fa-chevron-left"></i></a>
                            @unless ($isCurrentMonth)
                                <a href="/student/calendar" wire:navigate.hover class="rounded-xl bg-white px-3 py-2 text-xs font-bold text-blue-700">Today</a>
                            @endunless
                            <a
                                href="/student/calendar?month={{ $nextMonth }}"
                                wire:navigate.hover
                                aria-label="Next month"
                                class="flex h-9 w-9 items-center justify-center rounded-xl bg-white/15 transition hover:bg-white/25"
                            ><i class="fa-solid fa-chevron-right"></i></a>
                        </div>
                    </div>
                </section>

                <section class="rounded-2xl border border-[#E3E8F2] bg-white p-3 shadow-sm sm:p-4">
                    <div class="flex flex-wrap items-end gap-2.5">
                        <label class="min-w-[130px] flex-1 text-[11px] font-bold text-[#5B6478]">
                            Type
                            <select data-calendar-type class="mt-1 min-h-9 w-full rounded-xl border border-[#D8DFEC] bg-white px-3 text-xs font-semibold text-[#25324B]">
                                <option value="all">All Types</option>
                                <option value="logbook">Logbook</option>
                                <option value="task">Tasks</option>
                                <option value="leave">Leave</option>
                                <option value="attendance">Attendance</option>
                                <option value="note">Notes</option>
                                <option value="week">Weekly submissions</option>
                            </select>
                        </label>
                        <label class="min-w-[130px] flex-1 text-[11px] font-bold text-[#5B6478]">
                            Status
                            <select data-calendar-status class="mt-1 min-h-9 w-full rounded-xl border border-[#D8DFEC] bg-white px-3 text-xs font-semibold text-[#25324B]">
                                <option value="all">All Status</option>
                                <option value="open">Open</option>
                                <option value="completed">Completed</option>
                            </select>
                        </label>
                        <label class="min-w-[130px] flex-1 text-[11px] font-bold text-[#5B6478]">
                            Search
                            <input
                                type="search"
                                data-calendar-search
                                placeholder="Search notes and tasks..."
                                class="mt-1 min-h-9 w-full rounded-xl border border-[#D8DFEC] px-3 text-xs font-medium text-[#25324B] placeholder:text-slate-400"
                            >
                        </label>
                        <button
                            type="button"
                            data-calendar-clear
                            class="min-h-9 rounded-xl border border-[#D8DFEC] px-3 text-xs font-bold text-[#3158D8] hover:bg-blue-50"
                        ><i class="fa-solid fa-rotate-left mr-1"></i> Clear</button>
                    </div>
                </section>

                <section class="overflow-hidden rounded-2xl border border-[#DCE3F0] bg-white shadow-sm">
                    <div class="grid grid-cols-7 border-b border-[#E7ECF5] bg-[#F7F9FD] text-center text-[10px] font-bold text-[#64748B] sm:text-xs">
                        @foreach (['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'] as $dayName)
                            <div class="py-2.5 sm:py-3">{{ $dayName }}</div>
                        @endforeach
                    </div>

                    <div class="grid grid-cols-7">
                        @foreach ($weeks as $week)
                            @foreach ($week as $day)
                                @php
                                    $attendance = $day['attendance'];
                                    $payload = $day['payload'];
                                    $cellClass = ! $day['in_month']
                                        ? 'bg-slate-50/60'
                                        : ($day['is_today'] ? 'bg-blue-50/70' : ($day['is_weekend'] ? 'bg-slate-50/50' : 'bg-white'));
                                    $isLeave = $attendance && $attendance->status === \App\Models\Attendance::STATUS_LEAVE;
                                    $checkInTime = $attendance?->checkInLocal();
                                    $checkOutTime = $attendance?->checkOutLocal();
                                    $hasClockTime = $checkInTime !== null || $checkOutTime !== null;
                                    $logPreview = $payload['logs'][0]['summary'] ?? 'Logbook entry saved';
                                    $notePreview = filled($payload['note'])
                                        ? Str::limit($payload['note'], 28)
                                        : (count($payload['images']) ? 'Image attached' : 'Note saved');
                                @endphp
                                <button
                                    type="button"
                                    @if ($day['in_month'])
                                        data-calendar-day
                                        data-date="{{ $day['date']->toDateString() }}"
                                        data-day="{{ json_encode($payload) }}"
                                        aria-label="Open {{ $payload['label'] }}"
                                    @else
                                        disabled
                                    @endif
                                    class="{{ $cellClass }} {{ $day['in_month'] ? 'hover:bg-blue-50/70' : 'cursor-default' }} relative flex min-h-[5rem] flex-col border-b border-r border-[#E9EDF5] p-1.5 text-left align-top transition sm:min-h-[6.75rem] sm:p-2"
                                >
                                    @if ($day['is_today'])
                                        <span class="absolute inset-x-0 top-0 h-0.5 bg-blue-600" aria-hidden="true"></span>
                                    @endif
                                    <span class="{{ $day['is_today'] ? 'bg-blue-600 text-white' : ($day['in_month'] ? 'text-slate-700' : 'text-slate-300') }} inline-flex h-6 w-6 items-center justify-center rounded-full text-[10px] font-extrabold sm:h-7 sm:w-7 sm:text-xs">
                                        {{ $day['date']->day }}
                                    </span>

                                    @if ($day['in_month'])
                                        <div class="mt-1 w-full space-y-1" data-calendar-events>
                                            @if ($day['weekly_deadline'])
                                                <span
                                                    data-calendar-event
                                                    data-event-type="week"
                                                    data-event-state="open"
                                                    data-event-search="{{ $day['weekly_deadline']['title'] }} {{ $day['weekly_deadline']['meta'] }}"
                                                    title="{{ $day['weekly_deadline']['meta'] }}"
                                                    class="flex items-center gap-1 overflow-hidden rounded-md bg-indigo-50 px-1 py-1 text-[9px] font-bold text-indigo-700 ring-1 ring-inset ring-indigo-100 sm:px-1.5 sm:text-[10px]"
                                                ><i class="fa-solid fa-paper-plane flex-none"></i><span class="truncate">{{ $day['weekly_deadline']['title'] }}</span></span>
                                            @endif
                                            @if ($day['logs'] > 0)
                                                <span
                                                    data-calendar-event
                                                    data-event-type="logbook"
                                                    data-event-state="{{ collect($payload['logs'])->every(fn ($log) => $log['locked']) ? 'completed' : 'open' }}"
                                                    data-event-search="{{ implode(' ', array_column($payload['logs'], 'summary')) }}"
                                                    class="flex min-w-0 flex-col gap-0.5 overflow-hidden rounded-md bg-blue-50 px-1 py-1 text-[9px] font-bold text-blue-700 ring-1 ring-inset ring-blue-100 sm:px-1.5 sm:text-[10px]"
                                                >
                                                    <span class="flex min-w-0 items-center gap-1">
                                                        <i class="fa-solid fa-book flex-none"></i>
                                                        <span class="truncate">Logbook{{ $day['logs'] > 1 ? ' · '.$day['logs'].' entries' : '' }}</span>
                                                    </span>
                                                    <span class="truncate text-[8px] font-medium sm:text-[9px]">{{ $logPreview }}</span>
                                                </span>
                                            @endif
                                            @if (filled($payload['note']) || count($payload['images']))
                                                <span
                                                    data-calendar-event
                                                    data-event-type="note"
                                                    data-event-state="completed"
                                                    data-event-search="{{ ($payload['note'] ?? '').' '.implode(' ', array_column($payload['images'], 'name')) }}"
                                                    data-calendar-note-sticky
                                                    class="relative mt-2 block rotate-2 border border-blue-200/80 bg-[#EAF1FF] px-1 pt-2.5 pb-1 text-center text-[#1E293B] paper-note paper-note-light transition-transform hover:rotate-0"
                                                >
                                                    <span aria-hidden="true" class="absolute -top-2 left-1/2 z-10 flex h-4 w-4 -translate-x-1/2 items-center justify-center rounded-full pushpin-3d">
                                                        <span class="h-1 w-1 -translate-x-0.5 -translate-y-0.5 rounded-full bg-white/75"></span>
                                                    </span>
                                                    <i class="fa-regular fa-note-sticky text-[10px] text-blue-700" aria-hidden="true"></i>
                                                    <span class="block w-full truncate text-[8px] font-extrabold leading-tight">Daily note</span>
                                                    <span data-calendar-note-preview class="line-clamp-2 block w-full text-[8px] leading-tight text-blue-800">{{ $notePreview }}</span>
                                                </span>
                                            @endif
                                            @if ($attendance)
                                                <span
                                                    data-calendar-event
                                                    data-event-type="{{ $isLeave ? 'leave' : 'attendance' }}"
                                                    data-event-state="completed"
                                                    data-event-search="{{ ($attendance->note ?? '').' '.($isLeave ? 'leave' : 'present') }}"
                                                    class="flex items-center gap-1 overflow-hidden rounded-md {{ $isLeave ? 'bg-amber-50 text-amber-700 ring-amber-100' : 'bg-emerald-50 text-emerald-700 ring-emerald-100' }} px-1 py-1 text-[9px] font-bold ring-1 ring-inset sm:px-1.5 sm:text-[10px]"
                                                ><i class="fa-solid {{ $isLeave ? 'fa-umbrella-beach' : 'fa-circle-check' }} flex-none"></i><span class="truncate">{{ $isLeave ? 'Leave' : 'Present' }}</span></span>
                                            @endif
                                            @foreach ($payload['tasks'] as $task)
                                                @php
                                                    $taskStatus = $task['status'] ?? ($task['done'] ? 'completed' : 'upcoming');
                                                    $taskStatusLabel = match ($taskStatus) {
                                                        'overdue' => 'Late',
                                                        'today' => 'Due today',
                                                        'completed' => 'Completed',
                                                        default => 'Upcoming',
                                                    };
                                                    $taskTone = match ($taskStatus) {
                                                        'overdue' => 'bg-rose-50 text-rose-700 ring-rose-100',
                                                        'today' => 'bg-amber-50 text-amber-800 ring-amber-100',
                                                        'completed' => 'bg-slate-100 text-slate-500 ring-slate-200',
                                                        default => 'bg-indigo-50 text-indigo-700 ring-indigo-100',
                                                    };
                                                @endphp
                                                <span
                                                    data-calendar-event
                                                    data-event-type="task"
                                                    data-event-state="{{ $task['done'] ? 'completed' : 'open' }}"
                                                    data-event-search="{{ $task['title'] }}"
                                                    class="flex min-w-0 flex-col gap-0.5 overflow-hidden rounded-md {{ $taskTone }} px-1 py-1 text-[9px] font-bold ring-1 ring-inset sm:px-1.5 sm:text-[10px]"
                                                >
                                                    <span class="pl-3 text-[7px] uppercase leading-none tracking-wide sm:pl-4 sm:text-[8px]">{{ $taskStatusLabel }}</span>
                                                    <span class="flex min-w-0 items-center gap-1">
                                                        @if ($task['done'])
                                                            <i class="fa-solid fa-circle-check flex-none text-[10px]" aria-hidden="true"></i>
                                                        @else
                                                            <span data-calendar-task-marker class="h-3 w-3 flex-none rounded-full border border-current bg-white" aria-hidden="true"></span>
                                                        @endif
                                                        <span class="min-w-0 flex-1 truncate">{{ $task['title'] }}</span>
                                                    </span>
                                                </span>
                                            @endforeach
                                        </div>
                                    @endif
                                    @if ($day['in_month'])
                                        <div
                                            data-calendar-attendance-footer
                                            title="{{ $hasClockTime ? 'Clock in '.($checkInTime ?? '--:--').' · Clock out '.($checkOutTime ?? '--:--') : 'No clock-in' }}"
                                            class="mt-auto hidden min-w-0 items-center gap-1 border-t border-[#E9EDF5] pt-1 text-[8px] font-semibold tabular-nums {{ $hasClockTime ? 'text-emerald-700' : 'text-slate-400' }} sm:flex sm:text-[10px]"
                                        >
                                            <i class="fa-regular fa-clock flex-none" aria-hidden="true"></i>
                                            <span class="min-w-0 truncate">
                                                {{ $hasClockTime ? ($checkInTime ?? '--:--').'–'.($checkOutTime ?? '--:--') : 'No clock-in' }}
                                            </span>
                                        </div>
                                    @endif
                                </button>
                            @endforeach
                        @endforeach
                    </div>

                    <div class="flex flex-wrap items-center gap-x-4 gap-y-2 border-t border-[#E9EDF5] bg-[#FAFBFE] px-3 py-2.5 text-[10px] font-semibold text-[#64748B] sm:px-5 sm:text-xs">
                        <span class="inline-flex items-center gap-1.5"><i class="fa-solid fa-book text-blue-600"></i> Logbook</span>
                        <span class="inline-flex items-center gap-1.5"><i class="fa-solid fa-circle-check text-emerald-600"></i> Attendance</span>
                        <span class="inline-flex items-center gap-1.5"><i class="fa-solid fa-umbrella-beach text-amber-600"></i> Leave</span>
                        <span class="inline-flex items-center gap-1.5"><i class="fa-solid fa-list-check text-indigo-600"></i> Task</span>
                        <span class="inline-flex items-center gap-1.5 text-indigo-700"><i class="fa-solid fa-paper-plane"></i> Supervisor deadline</span>
                    </div>
                </section>
            </main>

            <aside
                id="calendar-daily-panel"
                class="min-w-0 overflow-hidden rounded-2xl border border-[#E0E7F2] bg-white shadow-[0_10px_28px_rgba(30,58,138,0.10)] lg:sticky lg:top-4"
            >
                <div class="flex max-h-[calc(100vh-2rem)] min-h-[42rem] flex-col">
                    <div class="flex items-start justify-between border-b border-[#EDF0F7] px-4 py-4">
                        <div class="min-w-0">
                            <h2 id="calendar-day-title" class="text-sm font-extrabold text-[#1E293B]"></h2>
                            <p class="mt-1 text-[11px] text-[#64748B]">Add your notes, tasks and attachments for this day.</p>
                        </div>
                        <button
                            type="button"
                            data-calendar-close
                            aria-label="Close daily details"
                            class="ml-2 flex h-7 w-7 flex-none items-center justify-center rounded-lg text-slate-400 hover:bg-slate-100"
                        ><i class="fa-solid fa-xmark"></i></button>
                    </div>

                    <div class="min-h-0 flex-1 space-y-4 overflow-y-auto p-4">
                        <livewire:student.calendar-note-form :selected-date="$selectedDate" />

                        <section>
                            <h3 class="mb-2 text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-book-open mr-1.5 text-blue-600"></i>Logbook Entries</h3>
                            <div data-daily-logs class="space-y-1.5"></div>
                        </section>

                        <section>
                            <h3 class="mb-2 text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-calendar-check mr-1.5 text-emerald-600"></i>Attendance</h3>
                            <div data-daily-attendance></div>
                        </section>

                        <section>
                            <div class="mb-2 flex items-center justify-between">
                                <h3 class="text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-list-check mr-1.5 text-blue-600"></i>Tasks</h3>
                                <span data-task-count class="rounded-lg bg-blue-50 px-2 py-1 text-[10px] font-bold text-blue-700"></span>
                            </div>
                            <div data-daily-tasks class="space-y-1.5"></div>
                            <form action="/student/todos" method="POST" class="mt-2 flex gap-2">
                                @csrf
                                <input type="hidden" name="due_date" data-task-date value="{{ $selectedDate }}">
                                <input
                                    name="title"
                                    required
                                    maxlength="150"
                                    placeholder="Add a task for this date"
                                    class="min-w-0 flex-1 rounded-lg border border-[#DCE3F0] px-2.5 py-2 text-[11px] focus:border-blue-400 focus:outline-none"
                                >
                                <button type="submit" class="flex-none rounded-lg bg-[#3158D8] px-3 text-xs font-bold text-white hover:bg-blue-700"><i class="fa-solid fa-plus mr-1"></i>Add</button>
                            </form>
                        </section>

                        <section>
                            <h3 class="mb-2 text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-chart-column mr-1.5 text-blue-600"></i>Day Summary</h3>
                            <div class="grid grid-cols-3 gap-2 text-center">
                                <div class="rounded-xl bg-blue-50 px-2 py-3">
                                    <i class="fa-solid fa-book-open text-sm text-blue-600"></i>
                                    <b data-summary-logs class="mt-1 block text-lg leading-none text-blue-700">0</b>
                                    <span class="text-[9px] text-slate-500">Logbook Entry</span>
                                </div>
                                <div class="rounded-xl bg-emerald-50 px-2 py-3">
                                    <i class="fa-regular fa-circle-check text-sm text-emerald-600"></i>
                                    <b data-summary-tasks class="mt-1 block text-lg leading-none text-emerald-700">0</b>
                                    <span class="text-[9px] text-slate-500">Tasks</span>
                                </div>
                                <div class="rounded-xl bg-amber-50 px-2 py-3">
                                    <i class="fa-solid fa-umbrella-beach text-sm text-amber-600"></i>
                                    <b data-summary-leave class="mt-1 block text-lg leading-none text-amber-700">0</b>
                                    <span class="text-[9px] text-slate-500">Leave</span>
                                </div>
                            </div>
                        </section>

                        <section>
                            <h3 class="mb-2 text-xs font-extrabold text-[#1E293B]"><i class="fa-solid fa-filter mr-1.5 text-blue-600"></i>Filter View</h3>
                            <div class="grid grid-cols-4 gap-1.5 text-[10px] font-bold">
                                <button type="button" data-calendar-type-short="all" class="rounded-lg bg-[#3158D8] px-2 py-2 text-white">All</button>
                                <button type="button" data-calendar-type-short="logbook" class="rounded-lg bg-slate-100 px-2 py-2 text-slate-600">Logbook</button>
                                <button type="button" data-calendar-type-short="task" class="rounded-lg bg-slate-100 px-2 py-2 text-slate-600">Task</button>
                                <button type="button" data-calendar-type-short="leave" class="rounded-lg bg-slate-100 px-2 py-2 text-slate-600">Leave</button>
                            </div>
                        </section>
                    </div>
                    <div class="flex gap-2 border-t border-[#EDF0F7] bg-[#FAFBFE] p-3">
                        <button type="button" data-calendar-close class="min-h-10 flex-1 rounded-xl border border-[#CBD3E3] bg-white text-xs font-bold text-slate-600 hover:bg-slate-50">Close</button>
                        <button
                            type="submit"
                            form="calendar-note-form"
                            data-calendar-note-save
                            class="min-h-10 flex-1 rounded-xl bg-[#3158D8] text-xs font-bold text-white hover:bg-blue-700 disabled:cursor-wait disabled:opacity-60"
                        >Save Changes</button>
                    </div>
                </div>
            </aside>
        </div>
    </div>

    <div
        id="calendar-image-lightbox"
        role="dialog"
        aria-modal="true"
        aria-label="Image preview"
        tabindex="-1"
        class="fixed inset-0 z-[80] hidden items-center justify-center bg-slate-950/80 p-4 backdrop-blur-sm"
    >
        <div class="relative flex max-h-full max-w-full flex-col items-center">
            <button
                type="button"
                data-lightbox-close
                aria-label="Close image preview"
                class="absolute -right-2 -top-2 z-10 flex h-8 w-8 items-center justify-center rounded-full bg-white/90 text-sm text-slate-600 shadow-md transition hover:bg-white hover:text-slate-900 sm:-right-3 sm:-top-3"
            ><i class="fa-solid fa-xmark"></i></button>
            <img data-lightbox-image src="" alt="" class="max-h-[82vh] max-w-[92vw] rounded-xl object-contain shadow-2xl">
            <p data-lightbox-caption class="mt-2 max-w-[92vw] truncate rounded-full bg-black/45 px-3 py-1 text-xs text-white"></p>
        </div>
    </div>

    <div
        id="calendar-delete-confirmation"
        role="dialog"
        aria-modal="true"
        aria-labelledby="calendar-delete-title"
        aria-describedby="calendar-delete-message"
        tabindex="-1"
        class="fixed inset-0 z-[90] hidden items-center justify-center bg-slate-950/55 p-4 backdrop-blur-sm"
    >
        <div class="w-full max-w-md overflow-hidden rounded-2xl bg-white shadow-2xl ring-1 ring-slate-900/10">
            <div class="flex items-start gap-3 p-5">
                <span class="flex h-10 w-10 flex-none items-center justify-center rounded-full bg-rose-50 text-rose-600">
                    <i class="fa-regular fa-trash-can"></i>
                </span>
                <div class="min-w-0 flex-1">
                    <h2 id="calendar-delete-title" class="text-sm font-extrabold text-slate-900">Delete image?</h2>
                    <p id="calendar-delete-message" class="mt-1 text-xs leading-5 text-slate-600"></p>
                </div>
                <button type="button" data-delete-cancel aria-label="Cancel deletion" class="flex h-7 w-7 flex-none items-center justify-center rounded-lg text-slate-400 hover:bg-slate-100 hover:text-slate-700">
                    <i class="fa-solid fa-xmark"></i>
                </button>
            </div>
            <div data-delete-preview-list class="grid grid-cols-4 gap-2 px-5 pb-5"></div>
            <div class="flex justify-end gap-2 border-t border-slate-100 bg-slate-50 px-5 py-3">
                <button type="button" data-delete-cancel class="rounded-lg border border-slate-200 bg-white px-3 py-2 text-xs font-bold text-slate-600 hover:bg-slate-100 disabled:opacity-60">Cancel</button>
                <button type="button" data-delete-confirm class="rounded-lg bg-rose-600 px-3 py-2 text-xs font-bold text-white hover:bg-rose-700 disabled:cursor-wait disabled:opacity-60">Delete image</button>
            </div>
        </div>
    </div>

    <script>
        (() => {
            const panel = document.getElementById('calendar-daily-panel');
            const title = document.getElementById('calendar-day-title');
            const noteInput = panel.querySelector('[data-daily-note]');
            const noteDate = panel.querySelector('[data-selected-date]');
            const noteForm = panel.querySelector('#calendar-note-form');
            const imageInput = noteForm.querySelector('input[name="images[]"]');
            const calendarNoteSaveButton = document.querySelector('[data-calendar-note-save]');
            const taskDate = panel.querySelector('[data-task-date]');
            const tasksBox = panel.querySelector('[data-daily-tasks]');
            const imagesBox = panel.querySelector('[data-daily-images]');
            const imageCount = panel.querySelector('[data-image-count]');
            const imageError = panel.querySelector('[data-image-selection-error]');
            const logsBox = panel.querySelector('[data-daily-logs]');
            const attendanceBox = panel.querySelector('[data-daily-attendance]');
            const lightbox = document.getElementById('calendar-image-lightbox');
            const lightboxImage = lightbox.querySelector('[data-lightbox-image]');
            const lightboxCaption = lightbox.querySelector('[data-lightbox-caption]');
            const deleteDialog = document.getElementById('calendar-delete-confirmation');
            const deleteDialogTitle = deleteDialog.querySelector('#calendar-delete-title');
            const deleteDialogMessage = deleteDialog.querySelector('#calendar-delete-message');
            const deleteDialogPreviewList = deleteDialog.querySelector('[data-delete-preview-list]');
            const deleteDialogCancelButtons = deleteDialog.querySelectorAll('[data-delete-cancel]');
            const deleteDialogConfirm = deleteDialog.querySelector('[data-delete-confirm]');
            const csrf = document.querySelector('meta[name="csrf-token"]')?.content || '';
            const esc = value => String(value ?? '').replace(/[&<>"']/g, char =>
                ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
            let pendingImages = [];
            let savedImages = [];
            let selectedSavedImageIds = new Set();
            let activeDate = null;
            let pendingImageDeletion = null;

            function updateImageHint() {
                imageCount.textContent = pendingImages.length
                    ? `${pendingImages.length} image${pendingImages.length === 1 ? '' : 's'} selected · up to 5, max 10 MB each`
                    : 'Select up to 5 images, max 10 MB each';
            }

            function syncPendingFiles() {
                if (typeof DataTransfer === 'undefined') {
                    imageError.textContent = 'Your browser cannot manage image previews. Please use a recent browser.';
                    imageError.classList.remove('hidden');

                    return false;
                }

                const transfer = new DataTransfer();
                pendingImages.forEach(image => transfer.items.add(image.file));
                imageInput.files = transfer.files;

                return true;
            }

            function clearPendingImages() {
                pendingImages.forEach(image => URL.revokeObjectURL(image.previewUrl));
                pendingImages = [];
                imageInput.value = '';
                imageError.textContent = '';
                imageError.classList.add('hidden');
                updateImageHint();
            }

            function updateNoteEvent(cell, body, images) {
                const events = cell.querySelector('[data-calendar-events]');
                if (!events) return;

                const existing = events.querySelector('[data-event-type="note"]');
                const hasNote = Boolean(body.trim()) || images.length > 0;

                if (!hasNote) {
                    existing?.remove();

                    return;
                }

                const event = existing || document.createElement('span');
                event.dataset.calendarEvent = '';
                event.dataset.eventType = 'note';
                event.dataset.eventState = 'completed';
                event.dataset.eventSearch = `${body} ${images.map(image => image.name).join(' ')}`.trim();
                event.dataset.calendarNoteSticky = '';
                event.className = 'relative mt-2 block rotate-2 border border-blue-200/80 bg-[#EAF1FF] px-1 pt-2.5 pb-1 text-center text-[#1E293B] paper-note paper-note-light transition-transform hover:rotate-0';

                const pin = document.createElement('span');
                pin.setAttribute('aria-hidden', 'true');
                pin.className = 'absolute -top-2 left-1/2 z-10 flex h-4 w-4 -translate-x-1/2 items-center justify-center rounded-full pushpin-3d';
                const pinHighlight = document.createElement('span');
                pinHighlight.className = 'h-1 w-1 -translate-x-0.5 -translate-y-0.5 rounded-full bg-white/75';
                pin.append(pinHighlight);

                const icon = document.createElement('i');
                icon.className = 'fa-regular fa-note-sticky text-[10px] text-blue-700';
                icon.setAttribute('aria-hidden', 'true');
                const label = document.createElement('span');
                label.className = 'block w-full truncate text-[8px] font-extrabold leading-tight';
                label.textContent = 'Daily note';

                const preview = document.createElement('span');
                preview.dataset.calendarNotePreview = '';
                preview.className = 'line-clamp-2 block w-full text-[8px] leading-tight text-blue-800';
                preview.textContent = body.trim()
                    ? body.trim()
                    : (images.length ? 'Image attached' : 'Note saved');
                event.replaceChildren(pin, icon, label, preview);

                if (!existing) events.prepend(event);
            }

            function registerNoteSavedListener() {
                if (!window.Livewire || window.__calendarNoteSavedListener) return;

                window.__calendarNoteSavedListener = true;
                window.Livewire.on('calendar-note-saved', payload => {
                    const cell = Array.from(document.querySelectorAll('[data-calendar-day]'))
                        .find(dayCell => dayCell.dataset.date === payload.date);

                    if (cell) {
                        const day = JSON.parse(cell.dataset.day);
                        day.note = payload.body;
                        day.images = payload.images;
                        cell.dataset.day = JSON.stringify(day);
                        updateNoteEvent(cell, payload.body, payload.images);
                        filterEvents();
                    }

                    if (activeDate === payload.date) {
                        pendingImages.forEach(image => URL.revokeObjectURL(image.previewUrl));
                        pendingImages = [];
                        savedImages = payload.images;
                        selectedSavedImageIds.clear();
                        imageInput.value = '';
                        imageError.textContent = '';
                        imageError.classList.add('hidden');
                        noteInput.value = payload.body;
                        updateImageHint();
                        renderImages(savedImages, activeDate);
                    }

                    if (window.asyncToast) window.asyncToast('Daily note saved.', 'success');
                });
            }

            function renderTasks(tasks) {
                tasksBox.innerHTML = tasks.length ? tasks.map(task => `
                    <div class="flex items-center gap-2 rounded-lg border border-slate-100 px-2.5 py-2 ${task.done ? 'bg-slate-50' : 'bg-white'}">
                        <form action="/student/todos/${task.id}/toggle" method="POST" class="flex-none">
                            <input type="hidden" name="_token" value="${esc(csrf)}">
                            <button type="submit" aria-label="${task.done ? 'Reopen' : 'Complete'} task ${esc(task.title)}" class="flex h-4 w-4 items-center justify-center rounded border ${task.done ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 bg-white'}">
                                ${task.done ? '<i class="fa-solid fa-check text-[9px]"></i>' : ''}
                            </button>
                        </form>
                        <span class="min-w-0 flex-1 break-words text-[11px] ${task.done ? 'text-slate-400 line-through' : 'font-semibold text-slate-700'}">${esc(task.title)}${task.assigned ? '<small class="ml-1 text-[9px] text-indigo-500">Supervisor</small>' : ''}</span>
                        ${task.assigned ? '' : `<form action="/student/todos/${task.id}" method="POST" class="flex-none">
                            <input type="hidden" name="_token" value="${esc(csrf)}">
                            <input type="hidden" name="_method" value="DELETE">
                            <button type="submit" aria-label="Delete task ${esc(task.title)}" class="px-1 text-rose-500 hover:text-rose-700"><i class="fa-regular fa-trash-can"></i></button>
                        </form>`}
                    </div>`).join('') : '<p class="rounded-lg bg-slate-50 px-3 py-3 text-center text-[10px] text-slate-400">No tasks for this day.</p>';
                panel.querySelector('[data-task-count]').textContent = tasks.length + (tasks.length === 1 ? ' task' : ' tasks');
            }

            function renderImages(images, date) {
                const selectedCount = selectedSavedImageIds.size;
                const savedMarkup = images.map(image => `
                    <div class="relative aspect-square overflow-hidden rounded-lg border border-slate-200">
                        <button type="button" data-image-preview="${esc(image.url)}" data-image-name="${esc(image.name)}" aria-label="Preview ${esc(image.name)}" class="block h-full w-full text-left">
                            <img src="${esc(image.url)}" alt="${esc(image.name)}" loading="lazy" class="h-full w-full object-cover">
                            <span class="absolute inset-x-0 bottom-0 truncate bg-slate-900/65 px-1.5 py-1 text-[9px] text-white">${esc(image.name)}</span>
                        </button>
                        <label class="absolute left-1 top-1 z-10 flex h-5 w-5 cursor-pointer items-center justify-center rounded bg-white/90 shadow-sm" aria-label="Select ${esc(image.name)} for deletion">
                            <input type="checkbox" data-select-saved-image="${image.id}" ${selectedSavedImageIds.has(String(image.id)) ? 'checked' : ''} class="h-3.5 w-3.5 rounded border-slate-300 text-blue-600 focus:ring-blue-500">
                        </label>
                        <form action="/student/calendar/daily-note-images/${image.id}" method="POST" class="absolute right-1 top-1">
                            <input type="hidden" name="_token" value="${esc(csrf)}">
                            <input type="hidden" name="_method" value="DELETE">
                            <input type="hidden" name="note_date" value="${esc(date)}">
                            <button type="submit" data-delete-saved-image aria-label="Delete saved image ${esc(image.name)}" title="Delete saved image" class="flex h-5 w-5 items-center justify-center rounded-full bg-white/75 text-[9px] text-slate-500 shadow-sm transition hover:bg-white hover:text-rose-500"><i class="fa-solid fa-xmark"></i></button>
                        </form>
                    </div>`).join('');
                const toolbarMarkup = images.length ? `
                    <div class="col-span-3 flex items-center justify-between gap-2 rounded-lg bg-slate-50 px-2 py-1.5">
                        <label class="flex cursor-pointer items-center gap-1.5 text-[10px] font-semibold text-slate-600">
                            <input type="checkbox" data-select-all-saved-images ${selectedCount === images.length ? 'checked' : ''} class="h-3.5 w-3.5 rounded border-slate-300 text-blue-600 focus:ring-blue-500">
                            Select all
                        </label>
                        <button type="button" data-delete-selected-images ${selectedCount ? '' : 'disabled'} class="rounded-md bg-rose-600 px-2 py-1 text-[10px] font-bold text-white hover:bg-rose-700 disabled:cursor-not-allowed disabled:opacity-50">
                            Delete selected${selectedCount ? ` (${selectedCount})` : ''}
                        </button>
                    </div>` : '';
                const pendingMarkup = pendingImages.map((image, index) => `
                    <div class="relative aspect-square overflow-hidden rounded-lg border border-blue-300 ring-1 ring-blue-100">
                        <button type="button" data-image-preview="${esc(image.previewUrl)}" data-image-name="${esc(image.file.name)}" aria-label="Preview ${esc(image.file.name)}" class="block h-full w-full text-left">
                            <img src="${esc(image.previewUrl)}" alt="Pending upload: ${esc(image.file.name)}" class="h-full w-full object-cover">
                            <span class="absolute inset-x-0 bottom-0 truncate bg-slate-900/65 px-1.5 py-1 text-[9px] text-white">${esc(image.file.name)}</span>
                        </button>
                        <span class="absolute left-1 top-1 rounded bg-blue-600 px-1.5 py-0.5 text-[8px] font-bold text-white">Pending</span>
                        <button type="button" data-remove-pending-image="${index}" aria-label="Remove ${esc(image.file.name)} from pending uploads" title="Remove image" class="absolute right-1 top-1 flex h-5 w-5 items-center justify-center rounded-full bg-white/75 text-[9px] text-slate-500 shadow-sm transition hover:bg-white hover:text-rose-500"><i class="fa-solid fa-xmark"></i></button>
                    </div>`).join('');
                imagesBox.innerHTML = toolbarMarkup + savedMarkup + pendingMarkup;
            }

            function applyDeletedImages(deleted) {
                if (!Array.isArray(deleted) || deleted.length === 0) return;

                deleted.forEach(item => selectedSavedImageIds.delete(String(item.id)));
                savedImages = savedImages.filter(image =>
                    !deleted.some(item => String(item.id) === String(image.id)));
                renderImages(savedImages, activeDate);

                const affectedDates = new Set(deleted.map(item => item.date));
                affectedDates.forEach(date => {
                    const cell = Array.from(document.querySelectorAll('[data-calendar-day]'))
                        .find(dayCell => dayCell.dataset.date === date);
                    if (!cell) return;

                    const day = JSON.parse(cell.dataset.day);
                    day.images = day.images.filter(image =>
                        !deleted.some(item => item.date === date && String(item.id) === String(image.id)));
                    cell.dataset.day = JSON.stringify(day);
                    updateNoteEvent(cell, day.note || '', day.images);
                });
                filterEvents();
            }

            async function sendImageDelete(url, ids) {
                const response = await fetch(url, {
                    method: 'DELETE',
                    headers: {
                        'Accept': 'application/json',
                        'Content-Type': 'application/json',
                        'X-CSRF-TOKEN': csrf
                    },
                    body: url.endsWith('/daily-note-images')
                        ? JSON.stringify({ image_ids: ids })
                        : undefined
                });
                const result = await response.json().catch(() => ({}));
                applyDeletedImages(result.deleted);

                if (!response.ok) {
                    throw new Error(result.message || 'The selected images could not be removed.');
                }

                if (window.asyncToast) {
                    window.asyncToast(ids.length === 1 ? 'Image removed.' : 'Selected images removed.', 'success');
                }
            }

            function showImageDeleteError(error) {
                renderImages(savedImages, activeDate);
                if (window.asyncToast) {
                    window.asyncToast(error.message, 'error');
                } else {
                    imageError.textContent = error.message;
                    imageError.classList.remove('hidden');
                }
            }

            function openImageDeleteDialog(url, ids, trigger) {
                const images = savedImages.filter(image =>
                    ids.some(id => String(id) === String(image.id)));
                if (!images.length) return;

                pendingImageDeletion = { url, ids, trigger, images, deleting: false };
                deleteDialogTitle.textContent = ids.length === 1
                    ? 'Delete this image?'
                    : `Delete ${ids.length} images?`;
                deleteDialogMessage.textContent = ids.length === 1
                    ? 'This image will be permanently removed from your daily note.'
                    : `These ${ids.length} images will be permanently removed from your daily note.`;
                deleteDialogConfirm.textContent = ids.length === 1
                    ? 'Delete image'
                    : `Delete ${ids.length} images`;
                deleteDialogPreviewList.innerHTML = images.slice(0, 4).map(image => `
                    <div class="min-w-0 overflow-hidden rounded-lg border border-slate-200 bg-slate-50">
                        <img src="${esc(image.url)}" alt="" class="aspect-square w-full object-cover">
                        <p class="truncate px-1.5 py-1 text-[9px] font-semibold text-slate-600">${esc(image.name)}</p>
                    </div>`).join('');
                if (images.length > 4) {
                    deleteDialogPreviewList.insertAdjacentHTML('beforeend', `
                        <button
                            type="button"
                            data-delete-preview-more
                            aria-label="Show the remaining ${images.length - 4} images"
                            class="flex aspect-square flex-col items-center justify-center rounded-lg bg-slate-100 text-xs font-bold text-slate-600 transition hover:bg-blue-50 hover:text-blue-700 focus:outline-none focus:ring-2 focus:ring-blue-400"
                        >+${images.length - 4} more<span class="mt-1 text-[9px] font-semibold">View</span></button>`);
                }

                deleteDialog.classList.replace('hidden', 'flex');
                document.body.classList.add('overflow-hidden');
                deleteDialogCancelButtons[0].focus();
            }

            function closeImageDeleteDialog() {
                if (pendingImageDeletion?.deleting) return;

                const trigger = pendingImageDeletion?.trigger;
                pendingImageDeletion = null;
                deleteDialog.classList.replace('flex', 'hidden');
                deleteDialogPreviewList.innerHTML = '';
                deleteDialogConfirm.disabled = false;
                deleteDialogConfirm.textContent = 'Delete image';
                deleteDialogCancelButtons.forEach(button => {
                    button.disabled = false;
                });
                document.body.classList.remove('overflow-hidden');
                if (trigger?.isConnected) trigger.focus();
            }

            async function confirmImageDeletion() {
                if (!pendingImageDeletion || pendingImageDeletion.deleting) return;

                pendingImageDeletion.deleting = true;
                deleteDialogConfirm.disabled = true;
                deleteDialogConfirm.textContent = 'Deleting...';
                deleteDialogCancelButtons.forEach(button => {
                    button.disabled = true;
                });

                try {
                    await sendImageDelete(pendingImageDeletion.url, pendingImageDeletion.ids);
                    pendingImageDeletion.deleting = false;
                    closeImageDeleteDialog();
                } catch (error) {
                    pendingImageDeletion.deleting = false;
                    closeImageDeleteDialog();
                    showImageDeleteError(error);
                }
            }

            function closeLightbox() {
                lightbox.classList.replace('flex', 'hidden');
                lightboxImage.src = '';
                document.body.classList.remove('overflow-hidden');
            }

            function openLightbox(src, name) {
                lightboxImage.src = src;
                lightboxImage.alt = name;
                lightboxCaption.textContent = name;
                lightbox.classList.replace('hidden', 'flex');
                document.body.classList.add('overflow-hidden');
                lightbox.focus();
            }

            function renderLogs(logs) {
                logsBox.innerHTML = logs.length ? logs.map(log => `
                    <a href="/student/logbooks" wire:navigate.hover class="block rounded-lg border border-blue-100 bg-blue-50/70 px-2.5 py-2 hover:bg-blue-50">
                        <span class="text-[11px] font-bold text-blue-700">${esc(log.title)}</span>
                        <span class="ml-1 text-[9px] font-semibold ${log.locked ? 'text-emerald-600' : 'text-amber-600'}">${log.locked ? 'Validated' : 'In progress'}</span>
                        <span class="mt-1 block break-words text-[10px] leading-4 text-slate-600">${esc(log.summary)}</span>
                    </a>`).join('') : '<p class="rounded-lg bg-slate-50 px-3 py-2 text-[10px] text-slate-400">No logbook entries for this day.</p>';
            }

            function openDay(day, scrollToPanel = false) {
                if (activeDate !== day.date) {
                    clearPendingImages();
                    selectedSavedImageIds.clear();
                }
                activeDate = day.date;
                title.textContent = day.label;
                noteDate.value = day.date;
                taskDate.value = day.date;
                noteInput.value = day.note || '';
                renderLogs(day.logs || []);
                renderTasks(day.tasks || []);
                savedImages = day.images || [];
                renderImages(savedImages, day.date);
                attendanceBox.innerHTML = day.attendance
                    ? `<div class="rounded-lg ${day.attendance.is_leave ? 'bg-amber-50 text-amber-800' : 'bg-emerald-50 text-emerald-800'} px-3 py-2 text-[11px] font-semibold">
                        ${esc(day.attendance.status)}${day.attendance.in ? ` · Clocked in ${esc(day.attendance.in)}` : ''}
                        ${day.attendance.out ? ` · Clocked out ${esc(day.attendance.out)}` : ''}
                        ${day.attendance.note ? `<span class="mt-1 block font-normal text-slate-600">${esc(day.attendance.note)}</span>` : ''}
                    </div>`
                    : '<p class="rounded-lg bg-slate-50 px-3 py-2 text-[10px] text-slate-400">No attendance record for this day.</p>';
                panel.querySelector('[data-summary-logs]').textContent = (day.logs || []).length;
                panel.querySelector('[data-summary-tasks]').textContent = (day.tasks || []).length;
                panel.querySelector('[data-summary-leave]').textContent = day.attendance?.is_leave ? 1 : 0;
                document.querySelectorAll('[data-calendar-day]').forEach(cell => {
                    cell.classList.toggle('ring-2', cell.dataset.date === day.date);
                    cell.classList.toggle('ring-inset', cell.dataset.date === day.date);
                    cell.classList.toggle('ring-blue-500', cell.dataset.date === day.date);
                });
                const url = new URL(window.location.href);
                url.searchParams.set('selected', day.date);
                window.history.replaceState({}, '', url);
                panel.classList.remove('hidden');
                if (scrollToPanel && window.innerWidth < 1024) {
                    panel.scrollIntoView({ behavior: 'smooth', block: 'start' });
                }
            }

            document.querySelectorAll('[data-calendar-day]').forEach(cell => {
                const select = () => openDay(JSON.parse(cell.dataset.day), true);
                cell.addEventListener('click', select);
                cell.addEventListener('keydown', event => {
                    if (event.key === 'Enter' || event.key === ' ') {
                        event.preventDefault();
                        select();
                    }
                });
            });

            document.querySelectorAll('[data-calendar-close]').forEach(button => {
                button.addEventListener('click', () => panel.classList.toggle('hidden'));
            });

            imageInput.addEventListener('change', () => {
                const chosen = Array.from(imageInput.files || []);
                const existing = new Set(pendingImages.map(image =>
                    `${image.file.name}:${image.file.size}:${image.file.lastModified}`));
                const errors = [];

                chosen.forEach(file => {
                    const key = `${file.name}:${file.size}:${file.lastModified}`;
                    if (existing.has(key)) return;
                    if (!file.type.startsWith('image/')) {
                        errors.push(`${file.name}: choose an image file.`);
                        return;
                    }
                    if (file.size > 10 * 1024 * 1024) {
                        errors.push(`${file.name}: image must be 10 MB or smaller.`);
                        return;
                    }
                    if (pendingImages.length >= 5) {
                        errors.push('You can select up to 5 images at a time.');
                        return;
                    }

                    existing.add(key);
                    pendingImages.push({
                        file,
                        previewUrl: URL.createObjectURL(file)
                    });
                });

                if (!syncPendingFiles()) return;
                imageError.textContent = errors.join(' ');
                imageError.classList.toggle('hidden', errors.length === 0);
                updateImageHint();
                renderImages(savedImages, activeDate);
            });

            imageInput.addEventListener('livewire-upload-start', () => {
                calendarNoteSaveButton.disabled = true;
            });
            ['livewire-upload-finish', 'livewire-upload-error', 'livewire-upload-cancel'].forEach(eventName => {
                imageInput.addEventListener(eventName, () => {
                    calendarNoteSaveButton.disabled = false;
                });
            });

            imagesBox.addEventListener('click', event => {
                const deleteSelected = event.target.closest('[data-delete-selected-images]');
                if (deleteSelected) {
                    const ids = Array.from(selectedSavedImageIds);
                    if (!ids.length) return;
                    openImageDeleteDialog('/student/calendar/daily-note-images', ids, deleteSelected);

                    return;
                }

                const deleteForm = event.target.closest('form[action*="/daily-note-images/"]');
                if (deleteForm && event.target.closest('[data-delete-saved-image]')) {
                    event.preventDefault();
                    const imageId = deleteForm.action.split('/').pop();
                    openImageDeleteDialog(
                        deleteForm.action,
                        [imageId],
                        event.target.closest('[data-delete-saved-image]')
                    );

                    return;
                }

                const button = event.target.closest('[data-remove-pending-image]');
                if (button) {
                    const index = Number(button.dataset.removePendingImage);
                    if (!Number.isInteger(index) || !pendingImages[index]) return;

                    URL.revokeObjectURL(pendingImages[index].previewUrl);
                    pendingImages.splice(index, 1);
                    syncPendingFiles();
                    updateImageHint();
                    renderImages(savedImages, activeDate);

                    return;
                }

                const preview = event.target.closest('[data-image-preview]');
                if (preview) {
                    openLightbox(preview.dataset.imagePreview, preview.dataset.imageName);
                }
            });

            imagesBox.addEventListener('change', event => {
                const checkbox = event.target;
                if (checkbox.matches('[data-select-saved-image]')) {
                    if (checkbox.checked) {
                        selectedSavedImageIds.add(checkbox.dataset.selectSavedImage);
                    } else {
                        selectedSavedImageIds.delete(checkbox.dataset.selectSavedImage);
                    }
                    renderImages(savedImages, activeDate);
                } else if (checkbox.matches('[data-select-all-saved-images]')) {
                    selectedSavedImageIds = checkbox.checked
                        ? new Set(savedImages.map(image => String(image.id)))
                        : new Set();
                    renderImages(savedImages, activeDate);
                }
            });

            lightbox.addEventListener('click', event => {
                if (event.target === lightbox || event.target.closest('[data-lightbox-close]')) {
                    closeLightbox();
                }
            });
            document.addEventListener('keydown', event => {
                if (event.key === 'Escape') {
                    if (!deleteDialog.classList.contains('hidden')) {
                        closeImageDeleteDialog();
                    } else if (!lightbox.classList.contains('hidden')) {
                        closeLightbox();
                    }
                }
            });

            deleteDialog.addEventListener('click', event => {
                if (event.target === deleteDialog) {
                    closeImageDeleteDialog();
                }
            });
            deleteDialogPreviewList.addEventListener('click', event => {
                const showMore = event.target.closest('[data-delete-preview-more]');
                if (!showMore || !pendingImageDeletion) return;

                const remainingImages = pendingImageDeletion.images.slice(4);
                deleteDialogPreviewList.insertAdjacentHTML('beforeend', remainingImages.map(image => `
                    <div class="min-w-0 overflow-hidden rounded-lg border border-slate-200 bg-slate-50">
                        <img src="${esc(image.url)}" alt="" class="aspect-square w-full object-cover">
                        <p class="truncate px-1.5 py-1 text-[9px] font-semibold text-slate-600">${esc(image.name)}</p>
                    </div>`).join(''));
                deleteDialogPreviewList.classList.add('max-h-60', 'overflow-y-auto', 'pr-1');
                showMore.remove();
            });
            deleteDialogCancelButtons.forEach(button => button.addEventListener('click', closeImageDeleteDialog));
            deleteDialogConfirm.addEventListener('click', confirmImageDeletion);

            noteForm.addEventListener('submit', event => {
                if (!syncPendingFiles()) {
                    event.preventDefault();
                    event.stopImmediatePropagation();
                }
            });

            const typeFilter = document.querySelector('[data-calendar-type]');
            const statusFilter = document.querySelector('[data-calendar-status]');
            const searchInput = document.querySelector('[data-calendar-search]');
            const typeShortcuts = document.querySelectorAll('[data-calendar-type-short]');
            function filterEvents() {
                const type = typeFilter.value;
                const status = statusFilter.value;
                const query = searchInput.value.trim().toLowerCase();
                document.querySelectorAll('[data-calendar-event]').forEach(event => {
                    const matchesType = type === 'all' || event.dataset.eventType === type;
                    const matchesStatus = status === 'all' || event.dataset.eventState === status;
                    const matchesSearch = !query || event.dataset.eventSearch.toLowerCase().includes(query);
                    event.classList.toggle('hidden', !(matchesType && matchesStatus && matchesSearch));
                });
                document.querySelectorAll('[data-calendar-day]').forEach(cell => {
                    const hasEvents = Array.from(cell.querySelectorAll('[data-calendar-event]'))
                        .some(event => !event.classList.contains('hidden'));
                    cell.classList.toggle('opacity-40', query.length > 0 && !hasEvents);
                });
                typeShortcuts.forEach(button => {
                    const active = button.dataset.calendarTypeShort === type;
                    button.classList.toggle('bg-[#3158D8]', active);
                    button.classList.toggle('text-white', active);
                    button.classList.toggle('bg-slate-100', !active);
                    button.classList.toggle('text-slate-600', !active);
                });
            }
            typeFilter.addEventListener('change', filterEvents);
            statusFilter.addEventListener('change', filterEvents);
            searchInput.addEventListener('input', filterEvents);
            typeShortcuts.forEach(button => button.addEventListener('click', () => {
                typeFilter.value = button.dataset.calendarTypeShort;
                filterEvents();
            }));
            document.querySelector('[data-calendar-clear]').addEventListener('click', () => {
                typeFilter.value = 'all';
                statusFilter.value = 'all';
                searchInput.value = '';
                filterEvents();
            });

            document.addEventListener('livewire:init', registerNoteSavedListener, { once: true });
            registerNoteSavedListener();

            const initialCell = Array.from(document.querySelectorAll('[data-calendar-day]'))
                .find(cell => cell.dataset.date === @json($selectedDate))
                || document.querySelector('[data-calendar-day]');
            if (initialCell) openDay(JSON.parse(initialCell.dataset.day));
        })();
    </script>
@endsection
