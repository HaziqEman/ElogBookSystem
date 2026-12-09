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
        .paper-note {
            box-shadow:
                0 10px 16px -6px rgba(15, 23, 42, 0.24),
                0 4px 6px -2px rgba(15, 23, 42, 0.12),
                inset 0 1px 0 rgba(255, 255, 255, 0.28);
        }
        .paper-note-blue {
            background-image: linear-gradient(155deg, rgba(255, 255, 255, 0.14) 0%, rgba(255, 255, 255, 0) 48%, rgba(10, 25, 70, 0.14) 100%);
        }
        .paper-note-light {
            background-image:
                linear-gradient(155deg, rgba(255, 255, 255, 0.65) 0%, rgba(255, 255, 255, 0) 55%, rgba(22, 69, 203, 0.06) 100%),
                repeating-linear-gradient(to bottom, transparent 0px, transparent 15px, rgba(22, 69, 203, 0.06) 15px, rgba(22, 69, 203, 0.06) 16px);
        }
        .pushpin-3d {
            background: radial-gradient(circle at 32% 28%, #93b4ff 0%, #2b64e8 42%, #0f3296 100%);
            box-shadow:
                2px 4px 6px rgba(15, 23, 42, 0.42),
                inset -1px -2px 3px rgba(7, 19, 64, 0.55),
                inset 1px 1px 2px rgba(255, 255, 255, 0.65);
        }
        .pushpin-3d-dark {
            background: radial-gradient(circle at 32% 28%, #7fa7ff 0%, #1645cb 45%, #091d5c 100%);
            box-shadow:
                2px 4px 6px rgba(15, 23, 42, 0.45),
                inset -1px -2px 3px rgba(5, 12, 42, 0.65),
                inset 1px 1px 2px rgba(255, 255, 255, 0.55);
        }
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
