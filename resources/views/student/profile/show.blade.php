@extends('layouts.app')

@section('content')
@php
    $input = 'w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15';
    $groups = [
        'Personal details' => [
            ['name', 'Full name', 'text'],
            ['phone_no', 'Phone number', 'tel'],
            ['course', 'Course', 'text'],
            ['internship_role', 'Internship role', 'text'],
        ],
        'Company' => [
            ['company_name', 'Company name', 'text'],
            ['department', 'Department', 'text'],
            ['organization_address', 'Workplace address', 'text'],
            ['company_phone', 'Office phone', 'tel'],
            ['company_email', 'Workplace email', 'email'],
        ],
        'Industry supervisor (optional)' => [
            ['company_supervisor_name', 'Supervisor name', 'text'],
            ['company_supervisor_position', 'Position', 'text'],
            ['company_supervisor_phone', 'Phone', 'tel'],
            ['company_supervisor_email', 'Work email', 'email'],
        ],
    ];
@endphp
<div class="space-y-6">
    <div class="rounded-xl border border-slate-200 bg-white p-6 shadow-xs">
        <h2 class="text-2xl font-bold text-slate-800">My Profile</h2>
        <p class="mt-2 text-sm text-slate-500">You can edit your details. An administrator must confirm changes before they take effect.</p>
    </div>

    @include('components.feedback.flash')

    @if ($errors->any())
        <div class="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
            <ul class="list-disc pl-5">
                @foreach ($errors->all() as $error)
                    <li>{{ $error }}</li>
                @endforeach
            </ul>
        </div>
    @endif

    @if ($pending)
        <div id="profile-pending-banner" class="space-y-2 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900">
            <p class="font-bold"><i class="fa-solid fa-hourglass-half mr-1"></i> Pending admin approval</p>
            <p class="text-xs">Your current profile stays the same until an admin confirms these changes.</p>
            <ul class="space-y-1 text-xs">
                @foreach ($pending['formatted_changes'] as $change)
                    <li><span class="font-semibold">{{ $change['label'] }}:</span> {{ $change['from'] }} &rarr; <span class="font-semibold">{{ $change['to'] }}</span></li>
                @endforeach
            </ul>
        </div>
    @elseif ($latest && $latest['status'] === 'rejected')
        <div class="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
            Your last change request was declined.{{ $latest['admin_note'] ? ' Reason: '.$latest['admin_note'] : '' }}
        </div>
    @endif

    <form method="POST" action="/student/profile/request-change" class="space-y-5">
        @csrf

        @foreach ($groups as $title => $fields)
            <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
                <h3 class="text-sm font-bold text-slate-800">{{ $title }}</h3>
                <div class="grid gap-4 sm:grid-cols-2">
                    @foreach ($fields as [$name, $label, $type])
                        <div>
                            <label for="{{ $name }}" class="mb-1.5 block text-[13px] font-semibold text-slate-700">{{ $label }}</label>
                            <input id="{{ $name }}" type="{{ $type }}" name="{{ $name }}" value="{{ old($name, $student->{$name}) }}" class="{{ $input }}">
                        </div>
                    @endforeach
                </div>
            </div>
        @endforeach

        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <h3 class="text-sm font-bold text-slate-800">Internship dates</h3>
            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="internship_start" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Internship start date</label>
                    <input id="internship_start" type="date" name="internship_start" value="{{ old('internship_start', $student->internship_start?->toDateString()) }}" class="{{ $input }}">
                </div>
                <div>
                    <label for="internship_weeks" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Total weeks</label>
                    <input id="internship_weeks" type="number" name="internship_weeks" min="1" max="52" value="{{ old('internship_weeks', $student->internship_weeks ?: 14) }}" class="{{ $input }}">
                </div>
            </div>
            <div>
                <p class="mb-2 text-[13px] font-semibold text-slate-700">Working days</p>
                <div class="flex flex-wrap gap-2">
                    @foreach (\App\Services\WeekPlanner::DAY_NAMES as $number => $dayName)
                        <label class="relative inline-flex cursor-pointer">
                            <input type="checkbox" name="working_days[]" value="{{ $number }}" class="peer absolute inset-0 z-10 h-full w-full cursor-pointer opacity-0" @checked(in_array($number, old('working_days', $currentDays)))>
                            <span class="flex min-h-10 min-w-[52px] items-center justify-center rounded-lg border border-slate-200 bg-white px-3 text-sm font-semibold text-slate-600 transition peer-checked:border-blue-500 peer-checked:bg-blue-50 peer-checked:text-blue-700">{{ $dayName }}</span>
                        </label>
                    @endforeach
                </div>
            </div>
        </div>

        <button type="submit" class="inline-flex w-full justify-center rounded-lg bg-blue-600 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-blue-700">
            Submit changes for approval
        </button>
    </form>
</div>
@endsection
