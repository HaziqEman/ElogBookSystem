@php
    $todayKey = $today->toDateString();
    $firstName = \Illuminate\Support\Str::words((string) optional($student)->name, 2, '');
@endphp

<div
    id="student-dashboard-livewire"
>
    <style>
        [x-cloak] { display: none !important; }
        .cal-day.is-today { background: #eff6ff; }
        .cal-day.is-today .cal-date { color: #fff; background: #2F5BFF; }
        .cal-day.is-sel { background: #eff6ff; border-color: #2F5BFF; box-shadow: inset 0 0 0 1px #2F5BFF; }
        .cal-day.is-sel .cal-date { color: #fff; background: #2F5BFF; }
    </style>

    <div class="space-y-4 sm:space-y-6">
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

        @if ($errors->any() && ! old('day_off_type'))
            <div class="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700">
                <ul class="list-disc pl-5">
                    @foreach ($errors->all() as $error)
                        <li>{{ $error }}</li>
                    @endforeach
                </ul>
            </div>
        @endif

        @include('student.dashboard.overview')
    </div>

    @include('student.dashboard.modals')
</div>
