@php
    $attendancePage = $attendancePage ?? false;
    $hasIn = $attendance && $attendance->check_in;
    $hasOut = $attendance && $attendance->check_out;
    $dayOff = $attendance && $attendance->isDayOff();
    $isHome = $attendance && $attendance->work_mode === 'Home';
    $hasActiveAttendance = $attendancePage && $hasIn && ! $dayOff;
    $cardSpacing = ! $attendancePage
        ? 'px-4 py-3'
        : ($hasActiveAttendance ? 'overflow-hidden p-0' : 'px-4 py-3 sm:px-5 sm:py-4');
    $cardClass = $attendancePage
        ? 'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]'
        : 'h-full bg-white';

    $dayType = $dayOff ? $attendance->dayOffLabel() : null;

    $dayChip = match ($dayType) {
        'MC' => 'bg-[#FFE4E6] text-[#9F1239]',
        'Public holiday' => 'bg-[#E0E7FF] text-[#3730A3]',
        default => 'bg-[#FEF3C7] text-[#7C2D12]',
    };

    $dayTone = match ($dayType) {
        'MC' => 'border border-[#FBCFCB] bg-[#FFF5F4]',
        'Public holiday' => 'border border-[#C7D2FE] bg-[#F5F7FF]',
        default => 'border border-[#FDE68A] bg-[#FFFBEB]',
    };

    $dayIcon = match ($dayType) {
        'MC' => 'fa-notes-medical text-[#BE123C]',
        'Public holiday' => 'fa-flag text-[#3730A3]',
        default => 'fa-suitcase-rolling text-[#B45309]',
    };

    $dayHeading = match ($dayType) {
        'MC' => 'You are on medical leave',
        'Public holiday' => 'Public holiday',
        default => 'You are on leave',
    };

    $dayHint = match ($dayType) {
        'MC' => 'Rest well. No need to clock in today.',
        'Public holiday' => 'Enjoy your day off. No need to clock in today.',
        default => 'No need to clock in today.',
    };

    $canChange = $dayOff && $attendance->attendance_date->toDateString() >= $today->toDateString();

    // Keep the popover open when the server sent validation errors back.
    $popOpen =
        $errors->has('day_off_type') ||
        $errors->has('leave_date') ||
        $errors->has('note') ||
        $errors->has('mc_file');
    $mcMaxKb = (int) config('attendance.mc_max_kb', 2048);
@endphp

@if (! $attendancePage)
    <style>
        #attendance-card[data-dashboard-attendance] {
            container-type: inline-size;
            container-name: dashboard-attendance;
        }

        @keyframes attPanelEnter {
            from { opacity: 0; transform: translateY(6px); }
            to { opacity: 1; transform: translateY(0); }
        }
        @keyframes attPillPop {
            0% { opacity: 0.6; transform: scale(0.92); }
            60% { transform: scale(1.04); }
            100% { opacity: 1; transform: scale(1); }
        }
        @keyframes mapRing {
            0% { transform: scale(0.9); opacity: 0.75; }
            70% { transform: scale(1.65); opacity: 0; }
            100% { transform: scale(1.65); opacity: 0; }
        }
        @keyframes modalPop {
            from { opacity: 0; transform: scale(0.96) translateY(8px); }
            to { opacity: 1; transform: scale(1) translateY(0); }
        }
        .att-panel-enter { animation: attPanelEnter 240ms cubic-bezier(0.2, 0, 0, 1) both; }
        .att-pill-pop { animation: attPillPop 220ms cubic-bezier(0.2, 0, 0, 1) both; }
        .modal-pop { animation: modalPop 220ms cubic-bezier(0.2, 0, 0, 1) both; }
        .map-ring-active { animation: mapRing 2.2s cubic-bezier(0.2, 0, 0, 1) infinite; }
        .mini-map-grid {
            background-color: #EFF4FF;
            background-image:
                linear-gradient(to right, rgba(0, 41, 185, 0.07) 1px, transparent 1px),
                linear-gradient(to bottom, rgba(0, 41, 185, 0.07) 1px, transparent 1px);
            background-size: 20px 20px;
        }
        @media (prefers-reduced-motion: reduce) {
            .att-panel-enter, .att-pill-pop, .modal-pop, .map-ring-active { animation: none; }
        }
    </style>
@endif

<div
    id="attendance-card"
    data-live
    @if (! $attendancePage) data-dashboard-attendance @endif
    class="{{ $cardClass }} relative flex flex-col {{ $cardSpacing }}"
    @if (! $attendancePage) style="font-family:'Plus Jakarta Sans',ui-sans-serif,system-ui,sans-serif" @endif
>
    @if (! $hasActiveAttendance)
        {{-- ===== Header ===== --}}
        <div class="flex flex-wrap items-start justify-between gap-3">
            <div class="flex items-center gap-2.5">
                <span
                    class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#E5EEFF] text-[#0029B9]"
                >
                    <svg
                        width="19"
                        height="19"
                        viewBox="0 0 24 24"
                        fill="none"
                        stroke="currentColor"
                        stroke-width="2"
                        stroke-linecap="round"
                        stroke-linejoin="round"
                        aria-hidden="true"
                    >
                        <circle
                            cx="12"
                            cy="12"
                            r="9"
                        />
                        <path d="M12 7v5l3 2" />
                    </svg>
                </span>
                <div>
                    <h2 class="text-sm font-extrabold">Today's attendance</h2>
                    <p class="text-[11px] text-[#5B6478]">{{ $today->format('l, d M Y') }} &middot; This
                        month: {{ $monthPresent }} present, {{ $monthLeave }} off</p>
                </div>
            </div>

            @if ($dayOff)
                <span
                    class="{{ $dayChip }} {{ ! $attendancePage ? 'att-pill-pop' : '' }} whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-bold"
                >{{ $attendance->dayOffTitle() }}</span>
            @elseif($hasOut)
                <span
                    class="{{ ! $attendancePage ? 'att-pill-pop' : '' }} whitespace-nowrap rounded-full bg-[#E0E7FF] px-2.5 py-1 text-xs font-bold text-[#3730A3]"
                >Day complete</span>
            @elseif($hasIn)
                <span
                    class="{{ ! $attendancePage ? 'att-pill-pop' : '' }} whitespace-nowrap rounded-full bg-[#D1FAE5] px-2.5 py-1 text-xs font-bold text-[#065F46]"
                >Present</span>
            @else
                <span
                    class="{{ ! $attendancePage ? 'att-pill-pop' : '' }} whitespace-nowrap rounded-full bg-[#FEF3C7] px-2.5 py-1 text-xs font-bold text-[#7C2D12]"
                >Not clocked in</span>
            @endif
        </div>
    @endif

    {{-- =====================================================================
         STATE: day off (MC / Leave / Public holiday)
         ===================================================================== --}}
    @if ($dayOff)
        <div
            class="{{ $dayTone }} mt-3 {{ $attendancePage ? 'flex flex-1 flex-col items-center justify-center gap-2.5 rounded-2xl px-4 py-5 text-center' : 'att-panel-enter flex min-h-[132px] flex-1 flex-wrap items-center justify-between gap-3 rounded-xl px-3 py-3 text-left' }}">
            <span
                class="{{ $attendancePage ? 'flex h-12 w-12 text-xl' : 'flex h-10 w-10 text-lg' }} items-center justify-center rounded-xl border border-[#BF0715]/20 bg-white text-[#BF0715] shadow-sm"
            >
                <i class="fa-solid {{ $dayIcon }}"></i>
            </span>

            <div class="min-w-0">
                <p class="{{ $attendancePage ? 'text-lg font-extrabold' : 'text-[15px] font-semibold' }} leading-tight text-[#0B1C30]">{{ $dayHeading }}</p>
                <p class="mt-0.5 text-[14px] text-[#444655]">{{ $dayHint }}</p>
            </div>

            <div
                class="{{ $attendancePage ? 'flex w-full max-w-sm justify-center' : 'flex w-full justify-start' }} flex-wrap items-center gap-x-2 gap-y-1.5 text-left">
                <p class="min-w-0 break-words text-[13px] text-[#1E293B]">
                    <span class="font-semibold text-[#5B6478]">Reason:</span>
                    <span class="font-bold">{{ $attendance->note ?: 'No reason given' }}</span>
                </p>
                @if ($attendance->hasMc())
                    <a
                        href="/attendance/{{ $attendance->attendance_id }}/mc"
                        target="_blank"
                        rel="noopener"
                        class="inline-flex min-h-7 max-w-full items-center gap-1.5 rounded-full border border-[#E3E8F2] bg-white px-2.5 text-xs font-semibold text-[#1E293B] transition hover:bg-[#F3F5FC]"
                    >
                        <i class="fa-solid fa-paperclip text-[#64748B]"></i>
                        <span class="max-w-[12rem] truncate">{{ $attendance->mc_file_name }}</span>
                    </a>
                @endif
            </div>

            @if ($canChange)
                <form
                    method="POST"
                    action="/student/attendance/day-off/{{ $attendance->attendance_id }}/cancel"
                    data-async
                    onsubmit="return confirm('Remove this day off so you can clock in?');"
                    class="{{ $attendancePage ? '' : 'col-span-2 justify-self-end' }}"
                >
                    @csrf
                    <button
                        type="submit"
                        class="min-h-9 rounded-xl border border-[#CBD3E3] bg-white px-5 text-[13px] font-bold text-[#1E293B] shadow-sm transition hover:-translate-y-0.5 hover:bg-[#F3F5FC] hover:shadow disabled:opacity-60"
                    >Change</button>
                </form>
            @endif
        </div>
    @elseif($hasIn && ! $attendancePage)
        <div
            data-dashboard-attendance-row
            class="att-panel-enter mt-2 grid flex-1 grid-cols-1 gap-3 md:grid-cols-12 md:items-stretch"
        >
            <div class="flex min-w-0 flex-col justify-between gap-2 {{ $isHome ? 'md:col-span-12' : 'md:col-span-7' }}">
                <div class="grid grid-cols-3 gap-2 rounded-xl border border-[#C5C5D7]/45 bg-[#EFF4FF]/70 p-3">
                    <div>
                        <p class="text-[12px] font-medium text-[#444655]">Clock in</p>
                        <p class="mt-1 font-mono text-[20px] font-semibold tabular-nums text-[#0B1C30]">{{ $attendance->checkInLocal() }}</p>
                    </div>
                    <div>
                        <p class="text-[12px] font-medium text-[#444655]">Clock out</p>
                        <p class="mt-1 font-mono text-[20px] font-semibold tabular-nums text-[#0B1C30]">{{ $hasOut ? $attendance->checkOutLocal() : '--:--' }}</p>
                    </div>
                    <div>
                        <p class="text-[12px] font-medium text-[#444655]">{{ $hasOut ? 'Worked' : 'Mode' }}</p>
                        @if ($hasOut)
                            <p class="mt-1 font-mono text-[20px] font-semibold tabular-nums text-[#006C4A]">{{ $attendance->workedLabel() }}</p>
                        @else
                            <p class="mt-1 inline-flex items-center gap-1 text-[14px] font-semibold text-[#0029B9]">
                                <i class="fa-solid {{ $isHome ? 'fa-house' : 'fa-building' }} text-[14px]"></i>
                                {{ $attendance->workModeLabel() ?: 'Workplace' }}
                            </p>
                        @endif
                    </div>
                </div>

                <div class="flex flex-wrap items-center justify-between gap-2">
                    <p class="flex min-w-0 flex-1 items-center gap-1.5 text-[12px] text-[#444655]">
                        <i class="fa-solid fa-location-dot shrink-0 text-[15px] text-[#006C4A]"></i>
                        <span class="truncate">{{ $isHome ? 'Work from home · location not collected' : ($attendance->location_name ?: ($attendance->hasLocation() ? 'Clock-in location saved' : 'Location unavailable')) }}</span>
                    </p>
                    @if ($hasOut)
                        <span class="att-pill-pop inline-flex shrink-0 items-center gap-1.5 rounded-full bg-[#82F5C1]/65 px-3.5 py-1.5 text-[12px] font-semibold text-[#00714E]">
                            <i class="fa-solid fa-circle-check text-[16px]"></i> Done for today
                        </span>
                    @else
                        <form method="POST" action="/student/attendance/clock-out" data-async>
                            @csrf
                            <button type="submit" class="inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-xl bg-[#213145] px-4 text-[14px] font-semibold text-[#EAF1FF] shadow-sm transition hover:-translate-y-0.5 hover:opacity-95 active:scale-[0.97]">
                                <i class="fa-solid fa-right-from-bracket text-[18px]"></i> Clock out
                            </button>
                        </form>
                    @endif
                </div>
                @if (! $attendancePage && app()->environment(['local', 'testing']))
                    <form method="POST" action="/student/attendance/reset-today" data-async onsubmit="return confirm('Reset today\'s attendance so you can test clock in and clock out again?');">
                        @csrf
                        <button type="submit" data-demo-attendance-reset class="min-h-7 rounded-md border border-amber-200 bg-amber-50 px-2.5 text-[11px] font-bold text-amber-800 transition hover:bg-amber-100">Reset today (demo)</button>
                    </form>
                @endif
            </div>
            @if (! $isHome && $attendance->location_status === 'shared' && $attendance->hasLocation())
                <div data-dashboard-map-preview class="mini-map-grid relative min-h-[132px] overflow-hidden rounded-xl border border-[#C5C5D7]/60 md:col-span-5">
                    <iframe
                        title="Clock-in map preview"
                        src="{{ $attendance->mapEmbedUrl() }}"
                        loading="lazy"
                        referrerpolicy="no-referrer"
                        class="pointer-events-none absolute inset-x-0 top-0 h-full w-full border-0 opacity-35"
                    ></iframe>
                    <div class="absolute inset-x-0 top-1/2 h-2 -rotate-6 bg-white/80"></div>
                    <div class="absolute inset-y-0 left-1/3 w-2 rotate-12 bg-white/80"></div>
                    @unless ($hasOut)
                        <span class="map-ring-active absolute left-1/2 top-1/2 h-10 w-10 -translate-x-1/2 -translate-y-1/2 rounded-full bg-[#006C4A]/35"></span>
                    @endunless
                    <span class="absolute left-1/2 top-1/2 flex h-8 w-8 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-full bg-[#006C4A] text-white shadow-md ring-4 ring-[#82F5C1]/60">
                        <i class="fa-solid fa-location-dot text-[18px]"></i>
                    </span>
                    <a
                        href="{{ $attendance->mapLink() }}"
                        target="_blank"
                        rel="noopener"
                        aria-label="Open clock-in location in OpenStreetMap"
                        class="absolute right-2 top-2 z-10 inline-flex items-center gap-1 rounded-full border border-[#C5C5D7]/60 bg-white/95 px-2.5 py-1 text-[12px] font-semibold text-[#0029B9] shadow-sm transition hover:-translate-y-0.5 hover:bg-[#E5EEFF]"
                    >
                        <i class="fa-solid fa-arrow-up-right-from-square text-[14px]"></i> View map
                    </a>
                    <a
                        href="https://www.openstreetmap.org/copyright"
                        target="_blank"
                        rel="noopener"
                        class="absolute bottom-1 right-1 z-20 rounded-md bg-white/95 px-1 py-0.5 text-[7px] font-semibold text-[#334155] shadow-sm hover:underline"
                    >© OpenStreetMap</a>
                </div>
            @endif
        </div>

        @if ($isHome && $attendancePage)
            <p class="mt-4 rounded-xl bg-[#F7F9FD] px-3 py-2 text-xs text-[#5B6478]">
                <i class="fa-solid fa-lock mr-1"></i>
                Location is not recorded when you work from home.
            </p>
        @elseif (! ($attendance->location_status === 'shared' && $attendance->hasLocation()))
            <p class="mt-4 rounded-xl bg-[#F7F9FD] px-3 py-2 text-xs text-[#5B6478]">
                <i class="fa-solid fa-location-crosshairs mr-1"></i>
                Location not
                shared{{ $attendance->location_status === 'denied' ? ' (permission was refused)' : '' }}.
                Your supervisor will see that no location was recorded.
            </p>
        @endif
    @elseif($hasIn)
        <div class="flex flex-col lg:flex-row">
            <div
                class="relative flex flex-col justify-center overflow-hidden px-5 py-4 text-white lg:w-[158px] lg:flex-none"
                style="background: linear-gradient(135deg, #3B5BFF 0%, #5C7CFF 100%);"
            >
                <span
                    aria-hidden="true"
                    class="pointer-events-none absolute -right-8 -top-10 h-28 w-28 rounded-full bg-white/10"
                ></span>
                <span
                    aria-hidden="true"
                    class="pointer-events-none absolute -bottom-9 right-8 h-20 w-20 rounded-full border border-white/15"
                ></span>
                <span
                    aria-hidden="true"
                    class="pointer-events-none absolute bottom-3 right-4 h-8 w-8 rounded-full bg-white/10"
                ></span>
                <div class="relative z-10 text-xs font-semibold text-white/80">{{ $today->format('l') }}</div>
                <div class="relative z-10 text-3xl font-extrabold leading-tight">{{ $today->format('d M') }}</div>
                <span
                    class="relative z-10 mt-1 inline-flex w-fit whitespace-nowrap rounded-full bg-white/20 px-2.5 py-1 text-xs font-bold text-white"
                >{{ $hasOut ? 'Day complete' : 'Present' }}</span>
            </div>

            <div class="flex min-w-0 flex-1 flex-col gap-4 px-4 py-4 sm:px-5 lg:flex-row lg:items-center">
                <div class="grid grid-cols-2 gap-x-5 gap-y-3 sm:flex sm:flex-1 sm:items-center sm:gap-x-6">
                    <div class="min-w-[72px]">
                        <div class="text-xs text-[#5B6478]">Clock in</div>
                        <div class="text-xl font-extrabold text-[#111827]">{{ $attendance->checkInLocal() }}</div>
                    </div>
                    <div class="min-w-[72px]">
                        <div class="text-xs text-[#5B6478]">Clock out</div>
                        <div class="text-xl font-extrabold text-[#111827]">
                        {{ $hasOut ? $attendance->checkOutLocal() : '--:--' }}</div>
                    </div>
                    @if ($hasOut)
                        <div class="min-w-[92px]">
                            <div class="text-xs text-[#5B6478]">Worked</div>
                            <div class="text-xl font-extrabold text-[#111827]">{{ $attendance->workedLabel() }}</div>
                        </div>
                    @else
                        <div class="min-w-[92px]">
                            <div class="text-xs text-[#5B6478]">Worked so far</div>
                            <div
                                data-worked-live
                                data-worked-since="{{ $attendance->check_in->timestamp }}"
                                class="text-xl font-extrabold text-[#111827]"
                            >{{ $attendance->workedLabel($today) }}</div>
                        </div>
                    @endif
                </div>

                @if ($isHome)
                    <div class="min-w-0 text-xs text-[#5B6478] sm:max-w-[190px]">
                        <i class="fa-solid fa-house mr-1"></i> Work from home · location not collected
                    </div>
                @elseif ($attendance->location_status === 'shared' && $attendance->hasLocation())
                    <div class="flex min-w-0 flex-nowrap items-center gap-3">
                        <div class="group relative h-28 w-56 flex-none overflow-hidden rounded-xl border border-[#E3E8F2] bg-[#F7F9FD]">
                            <iframe
                                title="Clock-in map preview"
                                src="{{ $attendance->mapEmbedUrl() }}"
                                loading="lazy"
                                referrerpolicy="no-referrer"
                                class="pointer-events-none absolute inset-x-0 top-0 h-48 w-full border-0"
                            ></iframe>
                            <a
                                href="{{ $attendance->mapLink() }}"
                                target="_blank"
                                rel="noopener"
                                aria-label="Open clock-in map in OpenStreetMap"
                                title="Open clock-in map in OpenStreetMap"
                                class="absolute inset-0 z-10 cursor-pointer rounded-xl focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#2F5BFF]"
                            ><span class="sr-only">Open clock-in map in OpenStreetMap</span></a>
                            <a
                                href="https://www.openstreetmap.org/copyright"
                                target="_blank"
                                rel="noopener"
                                class="absolute bottom-1 right-1 z-20 rounded-md bg-white/95 px-1.5 py-1 text-[9px] font-semibold text-[#334155] shadow-sm hover:underline"
                            >© OpenStreetMap contributors</a>
                        </div>
                        <div class="min-w-0 max-w-[240px]">
                            <p
                                class="break-words text-xs font-semibold leading-4 text-[#475569]"
                                title="{{ $attendance->location_name ?: '' }}"
                            >{{ $attendance->location_name ?: number_format((float) $attendance->latitude, 4).', '.number_format((float) $attendance->longitude, 4) }}</p>
                            <p class="text-[11px] text-[#64748B]">
                                @if ($attendance->location_accuracy)
                                    accurate to about {{ $attendance->location_accuracy }} m
                                @else
                                    Clock-in location
                                @endif
                            </p>
                            @if ($attendance->location_accuracy && $attendance->location_accuracy > 500)
                                <p class="text-[10px] font-semibold text-[#9A3412]">Low accuracy</p>
                            @endif
                        </div>
                    </div>
                @else
                    <div class="min-w-0 text-xs text-[#64748B] lg:max-w-[170px]">
                        <i class="fa-solid fa-location-crosshairs mr-1"></i>
                        Location {{ $attendance->location_status === 'denied' ? 'not shared' : 'unavailable' }}
                    </div>
                @endif

                <div class="w-full lg:ml-auto lg:w-auto lg:flex-none">
                    @if ($hasOut)
                        <button
                            type="button"
                            disabled
                            class="min-h-11 w-full cursor-not-allowed rounded-xl bg-[#64748B] px-5 text-sm font-bold text-white lg:w-auto"
                        >Done for today</button>
                    @else
                        <form
                            method="POST"
                            action="/student/attendance/clock-out"
                            data-async
                        >
                            @csrf
                            <button
                                type="submit"
                                class="min-h-11 w-full rounded-xl bg-[#111111] px-5 text-sm font-bold text-white transition hover:bg-[#273449] disabled:opacity-60 lg:w-auto"
                            >Clock out</button>
                        </form>
                    @endif
                </div>
            </div>
        </div>

        {{-- =====================================================================
         STATE: not clocked in yet (default)
         ===================================================================== --}}
    @else
        <div class="relative {{ $attendancePage ? 'flex flex-1 flex-col' : 'mt-2' }}">
        <form
            id="clock-in-form"
            method="POST"
            action="/student/attendance/clock-in"
            data-async
            class="{{ $attendancePage ? 'mt-4 flex flex-1 flex-col gap-3' : 'att-panel-enter flex flex-wrap items-center justify-between gap-2 rounded-xl border border-[#C5C5D7]/50 bg-[#EFF4FF]/70 p-2' }}"
        >
            @csrf
            <input
                type="hidden"
                name="location_status"
                value="unavailable"
            >
            <input
                type="hidden"
                name="latitude"
                value=""
            >
            <input
                type="hidden"
                name="longitude"
                value=""
            >
            <input
                type="hidden"
                name="accuracy"
                value=""
            >

            <div
                class="{{ $attendancePage ? 'order-1 grid grid-cols-2 gap-2.5' : 'order-1 inline-flex flex-wrap items-center gap-0.5 rounded-full border border-[#C5C5D7]/60 bg-white p-0.5' }}"
                role="radiogroup"
                aria-label="Where are you working today?"
            >
                <label class="cursor-pointer">
                    <input
                        type="radio"
                        name="work_mode"
                        value="Workplace"
                        class="peer sr-only"
                        checked
                    >
                    <span
                        class="flex {{ $attendancePage ? 'min-h-12 rounded-xl px-3 text-sm' : 'min-h-8 rounded-full px-3 text-[12px]' }} items-center justify-center gap-1.5 border-0 bg-white font-semibold text-[#444655] transition peer-checked:bg-[#E5EEFF] peer-checked:text-[#0029B9] peer-focus-visible:ring-2 peer-focus-visible:ring-[#0029B9]/40"
                    ><i class="fa-solid fa-building"></i> At workplace</span>
                </label>
                <label class="cursor-pointer">
                    <input
                        type="radio"
                        name="work_mode"
                        value="Home"
                        class="peer sr-only"
                    >
                    <span
                        class="flex {{ $attendancePage ? 'min-h-12 rounded-xl px-3 text-sm' : 'min-h-8 rounded-full px-3 text-[12px]' }} items-center justify-center gap-1.5 border-0 bg-white font-semibold text-[#444655] transition peer-checked:bg-[#E5EEFF] peer-checked:text-[#0029B9] peer-focus-visible:ring-2 peer-focus-visible:ring-[#0029B9]/40"
                    ><i class="fa-solid fa-house"></i> Work from home</span>
                </label>
            </div>

            <div class="{{ $attendancePage ? 'order-4 mt-auto pt-4' : 'order-2' }}">
                <button
                    type="button"
                    id="day-off-trigger"
                    data-pop-toggle
                    aria-haspopup="dialog"
                    aria-expanded="{{ $popOpen ? 'true' : 'false' }}"
                    aria-controls="day-off-pop"
                    class="flex {{ $attendancePage ? 'min-h-11 w-full rounded-xl px-4 text-sm' : 'min-h-8 rounded-full border border-[#C5C5D7]/60 bg-white px-3 text-[12px]' }} items-center justify-between gap-1.5 font-semibold text-[#0029B9] transition duration-120 hover:bg-[#E5EEFF] active:scale-[0.97]"
                >
                    <span><i class="fa-solid fa-calendar-day mr-1.5"></i> MC / Leave / Public holiday</span>
                    <i
                        id="day-off-caret"
                        class="fa-solid fa-chevron-down {{ $popOpen ? 'rotate-180' : '' }} text-xs transition-transform"
                    ></i>
                </button>
            </div>

            <button
                type="submit"
                id="clock-in-btn"
                class="{{ $attendancePage ? 'order-2 min-h-12 w-full rounded-xl px-4 text-[15px]' : 'order-3 min-h-10 shrink-0 rounded-xl px-4 text-[14px] shadow-sm hover:-translate-y-0.5 active:scale-[0.97]' }} inline-flex items-center justify-center gap-1.5 bg-[#006C4A] font-semibold text-white transition disabled:opacity-70"
            >
                @unless ($attendancePage)
                    <i class="fa-solid fa-right-to-bracket mr-1.5" aria-hidden="true"></i>
                @endunless
                Clock in
            </button>
        </form>
        @if ($attendancePage)
            <p class="order-3 mt-2 text-xs text-[#5B6478]" aria-live="polite">
                <span id="geo-status">Your browser will ask to share your location. It is saved with today's attendance so your supervisors can review it. You can still clock in if you say no.</span>
            </p>
        @else
            <p class="mt-2 flex min-h-9 items-center rounded-xl border-t border-[#EEF2F7] px-1 text-[11px] leading-5 text-[#5B6478]" aria-live="polite">
                <i class="fa-solid fa-location-dot mr-2 text-[#2F5BFF]" aria-hidden="true"></i>
                <span id="geo-status">Location is saved with your attendance for supervisor review.</span>
            </p>
        @endif

        {{-- ===== MC / Leave / Public holiday: modal on dashboard, popover on attendance page ===== --}}
        <div
            id="day-off-backdrop"
            data-pop-close
            class="{{ $popOpen ? '' : 'hidden' }} fixed inset-0 z-30 {{ $attendancePage ? 'bg-slate-900/30 sm:bg-transparent' : 'bg-slate-950/40 backdrop-blur-[2px]' }}"
        ></div>

            <div
                id="day-off-pop"
                role="dialog"
                aria-labelledby="day-off-title"
                aria-modal="true"
                tabindex="-1"
                data-pop-panel
                class="{{ $popOpen ? '' : 'hidden' }} {{ $attendancePage ? 'absolute left-0 right-0 top-full z-50 mt-2 rounded-2xl border border-[#E3E8F2] bg-white p-4 shadow-[0_18px_50px_rgba(15,27,77,0.22)] max-sm:fixed max-sm:inset-x-0 max-sm:bottom-0 max-sm:top-auto max-sm:mt-0 max-sm:max-h-[88vh] max-sm:overflow-y-auto max-sm:rounded-b-none' : 'modal-pop fixed left-1/2 top-1/2 z-50 w-[calc(100%-2rem)] max-w-[440px] -translate-x-1/2 -translate-y-1/2 rounded-[24px] border border-[#E3E8F2] bg-white p-5 shadow-[0_24px_70px_rgba(15,27,77,0.28)] max-sm:left-0 max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-none max-sm:translate-x-0 max-sm:translate-y-0 max-sm:max-h-[88vh] max-sm:overflow-y-auto max-sm:rounded-b-none' }}"
            >
                <div class="mb-3 flex items-center justify-between">
                    <h3
                        id="day-off-title"
                        class="flex items-center gap-2 text-base font-extrabold"
                    >
                        <span class="flex h-8 w-8 items-center justify-center rounded-xl bg-[#E8EFFF] text-[#1F45D6]">
                            <i class="fa-solid fa-calendar-day" aria-hidden="true"></i>
                        </span>
                        Mark a day off
                    </h3>
                    <button
                        type="button"
                        data-pop-close
                        aria-label="Close"
                        class="flex h-8 w-8 items-center justify-center rounded-lg text-[#64748B] transition hover:bg-[#F3F5FC]"
                    ><i class="fa-solid fa-xmark"></i></button>
                </div>

                <form
                    id="day-off-form"
                    method="POST"
                    action="/student/attendance/day-off"
                    enctype="multipart/form-data"
                    data-async
                    class="space-y-3"
                >
                    @csrf
                    @if ($errors->any())
                        <ul
                            class="list-disc rounded-xl bg-rose-50 py-2 pl-7 pr-3 text-xs text-rose-700">
                            @foreach ($errors->all() as $error)
                                <li>{{ $error }}</li>
                            @endforeach
                        </ul>
                    @endif

                    <div
                        class="flex flex-wrap gap-2"
                        role="radiogroup"
                        aria-label="Type"
                    >
                        @foreach (\App\Models\Attendance::DAY_OFF_TYPES as $type)
                            <label class="cursor-pointer">
                                <input
                                    type="radio"
                                    name="day_off_type"
                                    value="{{ $type }}"
                                    class="peer sr-only"
                                    {{ old('day_off_type', 'MC') === $type ? 'checked' : '' }}
                                >
                                <span
                                    class="block rounded-full border border-[#CBD3E3] bg-white px-4 py-2 text-sm font-bold text-[#334155] transition peer-checked:border-[#2F5BFF] peer-checked:bg-[#2F5BFF] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#2F5BFF]/40"
                                >{{ $type }}</span>
                            </label>
                        @endforeach
                    </div>

                    <label class="block">
                        <span class="mb-1 block text-xs font-semibold text-[#334155]">Date</span>
                        <input
                            type="date"
                            name="leave_date"
                            value="{{ old('leave_date', $today->toDateString()) }}"
                            required
                            class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
                        >
                    </label>

                    <label class="block">
                        <span
                            id="day-off-note-label"
                            class="mb-1 block text-xs font-semibold text-[#334155]"
                        >Reason</span>
                        <input
                            type="text"
                            name="note"
                            id="day-off-note"
                            maxlength="255"
                            value="{{ old('note') }}"
                            placeholder="e.g. fever, family matter, Hari Raya"
                            class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
                        >
                    </label>

                    <label
                        id="day-off-file-box"
                        class="block"
                    >
                        @if ($attendancePage)
                            <span class="mb-1 block text-xs font-semibold text-[#334155]">Upload your
                                MC
                                (photo or PDF, max {{ round($mcMaxKb / 1024, 1) }} MB)</span>
                            <input
                                type="file"
                                name="mc_file"
                                id="day-off-file"
                                data-max-kb="{{ $mcMaxKb }}"
                                accept="image/jpeg,image/png,image/webp,application/pdf"
                                class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm file:mr-3 file:rounded file:border-0 file:bg-[#E8EFFF] file:px-3 file:py-2 file:text-sm file:font-bold file:text-[#1F45D6]"
                            >
                        @else
                            <span class="mb-1 block text-xs font-semibold text-[#334155]">
                                Attach your MC certificate
                            </span>
                            <span class="relative flex min-h-[72px] items-center gap-3 overflow-hidden rounded-xl border border-dashed border-[#9AADEB] bg-[#F6F8FF] px-3 py-2 transition hover:border-[#2F5BFF] hover:bg-[#EEF2FF]">
                                <span class="flex h-10 w-10 flex-none items-center justify-center rounded-xl bg-white text-[#3158D8] shadow-sm">
                                    <i class="fa-solid fa-paperclip" aria-hidden="true"></i>
                                </span>
                                <span class="min-w-0 flex-1">
                                    <span class="block text-sm font-bold text-[#1E293B]">Choose a photo or PDF</span>
                                    <span id="day-off-file-name" aria-live="polite" class="block truncate text-[11px] text-[#64748B]">
                                        Up to {{ round($mcMaxKb / 1024, 1) }} MB
                                    </span>
                                </span>
                                <i class="fa-solid fa-arrow-up-from-bracket flex-none text-[#3158D8]" aria-hidden="true"></i>
                                <input
                                    type="file"
                                    name="mc_file"
                                    id="day-off-file"
                                    data-max-kb="{{ $mcMaxKb }}"
                                    accept="image/jpeg,image/png,image/webp,application/pdf"
                                    aria-label="Attach your MC certificate"
                                    class="absolute inset-0 z-10 h-full w-full cursor-pointer opacity-0"
                                >
                            </span>
                        @endif
                        <span
                            id="day-off-file-error"
                            class="mt-1 hidden text-xs font-semibold text-rose-600"
                        >That file is too large. Please choose a smaller photo or PDF.</span>
                        <span class="mt-1 block text-[11px] text-[#5B6478]">Only you, your
                            lecturer,
                            your company supervisor and the administrator can open it.</span>
                    </label>

                    <div class="flex gap-2 pt-1">
                        <button
                            type="button"
                            data-pop-close
                            class="min-h-11 rounded-xl border border-[#CBD3E3] bg-white px-4 text-sm font-bold text-[#334155] transition hover:bg-[#F3F5FC]"
                        >Close</button>
                        <button
                            type="submit"
                            class="min-h-11 flex-1 rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6] disabled:opacity-60"
                        >Save</button>
                    </div>
                </form>
            </div>
        </div>
    @endif
</div>

<script>
    (function() {
        if (window.__attendanceCardBound) return;
        window.__attendanceCardBound = true;

        // ---------- MC / Leave modal and popover ----------
        function setPopover(open) {
            var pop = document.getElementById('day-off-pop');
            if (!pop) return;

            var backdrop = document.getElementById('day-off-backdrop');
            var trigger = document.getElementById('day-off-trigger');
            var caret = document.getElementById('day-off-caret');

            pop.classList.toggle('hidden', !open);
            if (backdrop) backdrop.classList.toggle('hidden', !open);
            if (trigger) trigger.setAttribute('aria-expanded', open ? 'true' : 'false');
            if (caret) caret.classList.toggle('rotate-180', open);

            if (open) {
                var panel = pop.querySelector('[data-pop-panel]');
                if (!panel) panel = pop;
                if (panel) {
                    panel.classList.remove('modal-pop');
                    void panel.offsetWidth;
                    panel.classList.add('modal-pop');
                }

                var first = pop.querySelector('input[type="date"]');
                if (first) first.focus({
                    preventScroll: true
                });
            } else if (trigger) {
                trigger.focus({
                    preventScroll: true
                });
            }
        }

        document.addEventListener('click', function(event) {
            if (!event.target || !event.target.closest) return;

            if (event.target.closest('[data-pop-toggle]')) {
                var pop = document.getElementById('day-off-pop');
                setPopover(pop ? pop.classList.contains('hidden') : false);
                return;
            }

            if (event.target.closest('[data-pop-close]')) setPopover(false);
        });

        document.addEventListener('keydown', function(event) {
            var pop = document.getElementById('day-off-pop');
            if (event.key === 'Escape' && pop && !pop.classList.contains('hidden'))
                setPopover(false);
        });

        // ---------- Clock in: location is only requested at the workplace ----------
        function workMode(form) {
            var checked = form.querySelector('input[name="work_mode"]:checked');
            return checked ? checked.value : 'Workplace';
        }

        var HINT_WORKPLACE =
            "Your browser will ask to share your location. It is saved with today's attendance so your supervisors can review it. You can still clock in if you say no.";
        var HINT_HOME = 'Your location is not requested or saved when you work from home.';

        document.addEventListener('change', function(event) {
            var target = event.target;
            if (!target) return;

            if (target.name === 'work_mode') {
                var hint = document.getElementById('geo-status');
                if (hint) hint.textContent = target.value === 'Home' ? HINT_HOME :
                    HINT_WORKPLACE;
            }
        });

        // This listener runs in the capture phase, so it can pause the first submit.
        document.addEventListener('submit', function(event) {
            var form = event.target;

            if (!form || form.id !== 'clock-in-form' || form.dataset.located) return;

            event.preventDefault();

            var button = form.querySelector('#clock-in-btn');
            var statusText = document.getElementById('geo-status');

            function setField(name, value) {
                var field = form.querySelector('[name="' + name + '"]');
                if (field) field.value = value;
            }

            function send(state) {
                setField('location_status', state);
                form.dataset.located = '1';

                if (form.requestSubmit) {
                    form.requestSubmit();
                } else {
                    form.submit();
                }
            }

            // Work from home: never ask for the position, never send coordinates.
            if (workMode(form) === 'Home') {
                setField('latitude', '');
                setField('longitude', '');
                setField('accuracy', '');
                if (button) {
                    button.disabled = true;
                    button.innerHTML = '<i class="fa-solid fa-right-to-bracket mr-1.5" aria-hidden="true"></i> Clock in';
                }
                send('unavailable');
                return;
            }

            if (button) {
                button.disabled = true;
                button.textContent = 'Detecting your location...';
            }

            if (!navigator.geolocation) {
                if (statusText) statusText.textContent =
                    'This browser cannot share a location, so it will be recorded as not shared.';
                send('unavailable');
                return;
            }

            navigator.geolocation.getCurrentPosition(
                function(position) {
                    setField('latitude', position.coords.latitude);
                    setField('longitude', position.coords.longitude);
                    setField('accuracy', position.coords.accuracy);
                    send('shared');
                },
                function(error) {
                    send(error && error.code === 1 ? 'denied' : 'unavailable');
                }, {
                    enableHighAccuracy: true,
                    timeout: 12000,
                    maximumAge: 0
                }
            );
        }, true);

        // If the server refused the clock in, let the student try again.
        function resetClockIn(event) {
            var form = event.target;

            if (!form || form.id !== 'clock-in-form') return;

            delete form.dataset.located;

            var button = form.querySelector('#clock-in-btn');
            if (button) {
                button.disabled = false;
                button.textContent = 'Clock in';
            }
        }

        document.addEventListener('async:error', resetClockIn);
        document.addEventListener('async:invalid', resetClockIn);

        // ---------- Day-off form: MC needs a certificate, the other types need a reason ----------
        function dayOffType() {
            var checked = document.querySelector('input[name="day_off_type"]:checked');
            return checked ? checked.value : 'MC';
        }

        function syncDayOff() {
            if (!document.getElementById('day-off-form')) return;

            var isMc = dayOffType() === 'MC';
            var note = document.getElementById('day-off-note');
            var noteLabel = document.getElementById('day-off-note-label');
            var fileBox = document.getElementById('day-off-file-box');
            var fileInput = document.getElementById('day-off-file');

            if (fileBox) fileBox.classList.toggle('hidden', !isMc);
            if (fileInput) fileInput.required = isMc;
            if (note) note.required = !isMc;
            if (noteLabel) noteLabel.textContent = isMc ? 'Reason (optional)' : 'Reason';
        }

        // Reject files above the limit straight away instead of waiting for the server.
        function checkFileSize(input) {
            var file = input.files && input.files[0];
            var error = document.getElementById('day-off-file-error');
            var fileName = document.getElementById('day-off-file-name');
            var maxKb = parseInt(input.dataset.maxKb || '0', 10);
            var tooBig = !!(file && maxKb && file.size > maxKb * 1024);

            if (error) error.classList.toggle('hidden', !tooBig);
            if (fileName) fileName.textContent = file ? file.name : 'Choose a photo or PDF';
            if (tooBig) {
                input.value = '';
                if (fileName) fileName.textContent = 'Choose a smaller photo or PDF';
            }
        }

        // Phone photos are large, so shrink them in the browser before uploading.
        function shrinkPhoto(input) {
            var file = input.files && input.files[0];

            if (!file || !/^image\/(jpeg|png|webp)$/.test(file.type) || !window.DataTransfer) {
                checkFileSize(input);
                return;
            }

            var image = new Image();
            var url = URL.createObjectURL(file);

            image.onload = function() {
                URL.revokeObjectURL(url);

                var scale = Math.min(1, 1600 / Math.max(image.width, image.height));
                if (scale === 1 && file.size < 1500000) {
                    checkFileSize(input);
                    return;
                }

                var canvas = document.createElement('canvas');
                canvas.width = Math.round(image.width * scale);
                canvas.height = Math.round(image.height * scale);
                canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);

                canvas.toBlob(function(blob) {
                    if (!blob) {
                        checkFileSize(input);
                        return;
                    }

                    var transfer = new DataTransfer();
                    transfer.items.add(new File([blob], file.name.replace(
                        /\.[^.]+$/, '') + '.jpg', {
                        type: 'image/jpeg'
                    }));
                    input.files = transfer.files;
                    checkFileSize(input);
                }, 'image/jpeg', 0.82);
            };

            image.onerror = function() {
                URL.revokeObjectURL(url);
                checkFileSize(input);
            };
            image.src = url;
        }

        document.addEventListener('change', function(event) {
            if (!event.target) return;

            if (event.target.name === 'day_off_type') syncDayOff();
            if (event.target.id === 'day-off-file') shrinkPhoto(event.target);
        });

        document.addEventListener('async:swapped', syncDayOff);
        syncDayOff();
    })();
</script>
