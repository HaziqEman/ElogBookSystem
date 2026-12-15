@extends('layouts.app')

@section('content')
    @php
        $pill = function (string $status) {
            if (in_array($status, [\App\Models\Logbook::STATUS_APPROVED, \App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED], true)) {
                return 'bg-[#D1FAE5] text-[#065F46]';
            }
            if (in_array($status, [\App\Models\Logbook::STATUS_REJECTED, \App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED, 'Revision needed'], true)) {
                return 'bg-[#FFEDD5] text-[#9A3412]';
            }
            if ($status === 'Waiting for review') {
                return 'bg-[#E0E7FF] text-[#3730A3]';
            }
            if (in_array($status, ['Not sent yet', 'Not assigned'], true)) {
                return 'bg-[#EEF1F7] text-[#5B6478]';
            }

            return 'bg-[#FEF3C7] text-[#7C2D12]';
        };

        $chipClass = [
            'validated' => 'bg-[#D1FAE5] text-[#065F46]',
            'waiting' => 'bg-[#E0E7FF] text-[#3730A3]',
            'revision' => 'bg-[#FFEDD5] text-[#9A3412]',
            'current' => 'bg-[#2F5BFF] text-white',
            'incomplete' => 'bg-[#FFE4E6] text-[#9F1239]',
            'locked' => 'bg-[#EEF1F7] text-[#94A3B8]',
        ];

        $statusText = [
            'validated' => 'Validated',
            'waiting' => 'Waiting for review',
            'revision' => 'Revision needed',
            'current' => 'Current week',
            'incomplete' => 'Entries missing',
            'locked' => 'Not open yet',
        ];

        // Shared card style (used by the included partial too)
        $card = 'rounded-3xl border border-[#E3E8F2] bg-white shadow-sm';
        $fullLogbookPage = true;

        $heroWeek = $planner->hasStart() ? max(1, min($planner->totalWeeks(), $currentWeek)) : null;
    @endphp

    {{-- The layout already gives the page its width and padding, so no extra wrapper padding here --}}
    <div class="space-y-5">

        {{-- Header banner --}}
        <section
            class="relative overflow-hidden rounded-3xl px-6 py-5 text-white shadow-[0_14px_34px_rgba(47,91,255,0.20)] md:px-9"
            style="background: linear-gradient(120deg, #3B5BFF 0%, #5C7CFF 40%, #A9BAFF 75%, #D6DEFF 100%);"
        >
            <div
                class="pointer-events-none absolute -right-16 -top-24 h-64 w-64 rounded-full bg-white/10"
                aria-hidden="true"
            ></div>

            <div class="relative flex flex-wrap items-center justify-between gap-5">
                <div class="min-w-0 flex-1 basis-72">
                    <div
                        class="inline-flex items-center gap-2 rounded-full bg-white/15 px-3 py-1 text-xs font-semibold text-[#E4EAFF]"
                    >
                        <i class="fa-regular fa-calendar"></i>
                        {{ \Carbon\Carbon::parse($todayKey)->format('l, d F Y') }}
                    </div>
                    <h1 class="mb-1.5 mt-2.5 text-3xl font-extrabold tracking-tight">Daily logbook</h1>
                    <p class="max-w-lg text-sm leading-relaxed text-[#E4EAFF]">
                        Record each working day here. Your supervisor reviews entries when the week ends.
                    </p>
                </div>

                <div class="flex flex-wrap gap-2.5">
                    @if ($heroWeek)
                        <div class="min-w-[132px] rounded-2xl border border-white/20 bg-white/15 px-4 py-3 backdrop-blur">
                            <p class="text-2xl font-extrabold leading-none">{{ $heroWeek }}<span class="text-sm font-bold text-blue-100"> / {{ $planner->totalWeeks() }}</span></p>
                            <p class="mt-1 text-[11px] font-medium text-blue-50/90">Current week</p>
                        </div>
                    @endif
                    @if (!$hasFilters)
                        <div class="min-w-[132px] rounded-2xl border border-white/20 bg-white/15 px-4 py-3 backdrop-blur">
                            <p class="text-2xl font-extrabold leading-none">{{ $counts['all'] }}</p>
                            <p class="mt-1 text-[11px] font-medium text-blue-50/90">
                                {{ \Illuminate\Support\Str::plural('Entry', $counts['all']) }} written
                            </p>
                        </div>
                    @endif
                </div>
            </div>
        </section>

        @if (session('success'))
            <div
                class="rounded-2xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm font-semibold text-emerald-800"
                role="status"
            >{{ session('success') }}</div>
        @endif
        @if ($errors->any())
            <div
                class="rounded-2xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800"
                role="alert"
            >
                <p class="font-bold">Please check the following:</p>
                <ul class="mt-1 list-inside list-disc">
                    @foreach ($errors->all() as $error)
                        <li>{{ $error }}</li>
                    @endforeach
                </ul>
            </div>
        @endif

        @include('student.logbooks.list')

    </div>
    @include('student.dashboard.modals')
@endsection
