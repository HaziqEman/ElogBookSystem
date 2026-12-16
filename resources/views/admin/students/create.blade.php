@extends('layouts.app')

@section('content')
<div class="space-y-6">
    <div class="bg-white p-6 rounded-xl border border-slate-200 shadow-xs">
        <div class="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
            <div>
                <h2 class="text-2xl font-bold text-slate-800">Add Student</h2>
                <p class="mt-2 text-sm text-slate-500">Create a new student, assign their reviewers and set their internship dates.</p>
            </div>
        </div>
    </div>

    @if(session('error'))
        <div class="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">{{ session('error') }}</div>
    @endif

    @if($errors->any())
        <div class="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
            <ul class="list-disc pl-5">
                @foreach($errors->all() as $error)
                    <li>{{ $error }}</li>
                @endforeach
            </ul>
        </div>
    @endif

    <form method="POST" action="/admin/students" class="space-y-5">
        @csrf

        {{-- Student details --}}
        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <div class="flex items-center gap-2.5">
                <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-blue-50 text-xs text-blue-700 ring-1 ring-blue-100">
                    <i class="fa-solid fa-user-graduate" aria-hidden="true"></i>
                </span>
                <div>
                    <h3 class="text-sm font-bold text-slate-800">Student details</h3>
                    <p class="text-xs text-slate-500">Account credentials and faculty assignment.</p>
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="matric_no" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Matric Number</label>
                    <input id="matric_no" type="text" name="matric_no" value="{{ old('matric_no') }}" placeholder="2025110501" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
                <div>
                    <label for="name" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Full Name</label>
                    <input id="name" type="text" name="name" value="{{ old('name') }}" placeholder="Student Name" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="email" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Email Address</label>
                    <input id="email" type="email" name="email" value="{{ old('email') }}" placeholder="student@example.com" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
                <div>
                    <label for="password" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Password (min 6 characters)</label>
                    <input id="password" type="password" name="password" placeholder="Create a password" autocomplete="new-password" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="phone_no" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Phone Number</label>
                    <input id="phone_no" type="text" name="phone_no" value="{{ old('phone_no') }}" placeholder="0123456789" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
                <div>
                    <label for="course" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Course</label>
                    <input id="course" type="text" name="course" value="{{ old('course') }}" placeholder="Computer Science" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="lecturer_id" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Assign Lecturer (Faculty Evaluator)</label>
                    <select id="lecturer_id" name="lecturer_id" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        @forelse($lecturers as $lecturer)
                            <option value="{{ $lecturer->lecturer_id }}" {{ old('lecturer_id') == $lecturer->lecturer_id ? 'selected' : '' }}>{{ $lecturer->name }}</option>
                        @empty
                            <option value="">No lecturers available</option>
                        @endforelse
                    </select>
                </div>
                <div>
                    <label for="university_id" class="mb-1.5 block text-[13px] font-semibold text-slate-700">University</label>
                    <select id="university_id" name="university_id" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-700 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        <option value="">Not set</option>
                        @foreach($universities as $university)
                            <option value="{{ $university->university_id }}" {{ old('university_id', null) == $university->university_id ? 'selected' : '' }}>{{ $university->name }}{{ $university->is_verified ? '' : ' (pending)' }}</option>
                        @endforeach
                    </select>
                </div>
            </div>
        </div>

        {{-- Internship workplace --}}
        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <div class="flex items-center gap-2.5">
                <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-blue-50 text-xs text-blue-700 ring-1 ring-blue-100">
                    <i class="fa-solid fa-briefcase" aria-hidden="true"></i>
                </span>
                <div>
                    <h3 class="text-sm font-bold text-slate-800">Internship workplace</h3>
                    <p class="text-xs text-slate-500">Host organisation and office contact details.</p>
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="company_name" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Organisation Name</label>
                    <div class="relative">
                        <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                            <i class="fa-solid fa-city" aria-hidden="true"></i>
                        </span>
                        <input id="company_name" type="text" name="company_name" value="{{ old('company_name') }}" placeholder="e.g. Petronas Digital Sdn Bhd" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                    </div>
                </div>
                <div>
                    <label for="department" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Department</label>
                    <div class="relative">
                        <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                            <i class="fa-solid fa-building-user" aria-hidden="true"></i>
                        </span>
                        <input id="department" type="text" name="department" value="{{ old('department', '') }}" placeholder="e.g. IT Department" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                    </div>
                </div>
            </div>

            <div>
                <label for="organization_address" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Workplace address</label>
                <div class="relative">
                    <span class="pointer-events-none absolute left-0 top-3 flex items-center pl-3.5 text-sm text-slate-400">
                        <i class="fa-solid fa-location-dot" aria-hidden="true"></i>
                    </span>
                    <textarea id="organization_address" name="organization_address" rows="2" placeholder="Street, building, postcode and city" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">{{ old('organization_address', '') }}</textarea>
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="company_phone" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Office contact number</label>
                    <div class="relative">
                        <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                            <i class="fa-solid fa-phone-volume" aria-hidden="true"></i>
                        </span>
                        <input id="company_phone" type="tel" name="company_phone" value="{{ old('company_phone') }}" inputmode="tel" placeholder="e.g. 03-xxxx xxxx" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                    </div>
                </div>
                <div>
                    <label for="company_email" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Workplace email</label>
                    <div class="relative">
                        <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                            <i class="fa-solid fa-at" aria-hidden="true"></i>
                        </span>
                        <input id="company_email" type="email" name="company_email" value="{{ old('company_email') }}" placeholder="internship@company.my" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                    </div>
                </div>
            </div>
        </div>

        {{-- Industry supervisor (Optional) --}}
        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <div class="flex items-start justify-between gap-3">
                <div class="flex items-center gap-2.5">
                    <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-blue-50 text-xs text-blue-700 ring-1 ring-blue-100">
                        <i class="fa-solid fa-id-badge" aria-hidden="true"></i>
                    </span>
                    <div>
                        <div class="flex items-center gap-2">
                            <h3 class="text-sm font-bold text-slate-800">Industry supervisor</h3>
                            <span class="rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-blue-700 ring-1 ring-blue-200/70">Optional</span>
                        </div>
                        <p class="text-xs text-slate-500">Assign an existing company supervisor or enter their contact details.</p>
                    </div>
                </div>
                <button id="toggle-admin-supervisor-btn" type="button" aria-expanded="true" class="text-xs font-semibold text-slate-500 transition hover:text-blue-600">Hide</button>
            </div>

            <div id="admin-supervisor-fields" class="space-y-4">
                <div>
                    <label for="supervisor_id" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Assign Company Supervisor</label>
                    <select id="supervisor_id" name="supervisor_id" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        <option value="">Not assigned yet</option>
                        @foreach($supervisors as $supervisor)
                            <option value="{{ $supervisor->supervisor_id }}" {{ old('supervisor_id') == $supervisor->supervisor_id ? 'selected' : '' }}>{{ $supervisor->name }} - {{ $supervisor->company_name }}</option>
                        @endforeach
                    </select>
                </div>

                <div class="flex items-center gap-3 text-xs font-semibold text-slate-400" aria-hidden="true">
                    <span class="h-px flex-1 bg-slate-200"></span>Or enter supervisor details<span class="h-px flex-1 bg-slate-200"></span>
                </div>

                <div class="grid gap-4 sm:grid-cols-2">
                    <div>
                        <label for="svo_name" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Supervisor's full name</label>
                        <div class="relative">
                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                <i class="fa-regular fa-address-card" aria-hidden="true"></i>
                            </span>
                            <input id="svo_name" type="text" name="company_supervisor_name" value="{{ old('company_supervisor_name') }}" placeholder="e.g. Encik Farid Hakim" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        </div>
                    </div>
                    <div>
                        <label for="svo_position" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Position</label>
                        <div class="relative">
                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                <i class="fa-solid fa-sitemap" aria-hidden="true"></i>
                            </span>
                            <input id="svo_position" type="text" name="company_supervisor_position" value="{{ old('company_supervisor_position') }}" placeholder="e.g. Tech Lead, Product Lead" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        </div>
                    </div>
                </div>

                <div class="grid gap-4 sm:grid-cols-2">
                    <div>
                        <label for="svo_phone" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Direct mobile / ext.</label>
                        <div class="relative">
                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                <i class="fa-solid fa-mobile-screen" aria-hidden="true"></i>
                            </span>
                            <input id="svo_phone" type="tel" name="company_supervisor_phone" value="{{ old('company_supervisor_phone') }}" inputmode="tel" placeholder="e.g. 019-xxx xxxx" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        </div>
                    </div>
                    <div>
                        <label for="svo_email" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Work email</label>
                        <div class="relative">
                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                <i class="fa-regular fa-paper-plane" aria-hidden="true"></i>
                            </span>
                            <input id="svo_email" type="email" name="company_supervisor_email" value="{{ old('company_supervisor_email') }}" placeholder="work@company.my" class="w-full rounded-lg border border-slate-200 bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-xs transition placeholder:text-slate-400 focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                        </div>
                    </div>
                </div>
            </div>
        </div>

        {{-- Internship dates --}}
        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <div class="flex items-center gap-2.5">
                <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-blue-50 text-xs text-blue-700 ring-1 ring-blue-100">
                    <i class="fa-regular fa-calendar-days" aria-hidden="true"></i>
                </span>
                <div>
                    <h3 class="text-sm font-bold text-slate-800">Internship dates</h3>
                    <p class="text-xs text-slate-500">The student's weeks, reminders and weekly review notices are worked out from these. Only the administrator can change them.</p>
                </div>
            </div>
            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="internship_start" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Internship start date</label>
                    <input id="internship_start" type="date" name="internship_start" value="{{ old('internship_start') }}" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
                <div>
                    <label for="internship_weeks" class="mb-1.5 block text-[13px] font-semibold text-slate-700">Total weeks</label>
                    <input id="internship_weeks" type="number" name="internship_weeks" min="1" max="52" value="{{ old('internship_weeks', 14) }}" class="w-full rounded-lg border border-slate-200 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-xs transition focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15">
                </div>
            </div>
            <fieldset>
                <legend class="mb-2 text-[13px] font-semibold text-slate-700">Working days (none ticked means Mon to Fri)</legend>
                <div class="flex flex-wrap gap-2">
                    @foreach(\App\Services\WeekPlanner::DAY_NAMES as $number => $name)
                        <label class="relative inline-flex cursor-pointer">
                            <input type="checkbox" name="working_days[]" value="{{ $number }}" class="peer absolute inset-0 z-10 h-full w-full cursor-pointer opacity-0" {{ in_array($number, old('working_days', \App\Services\WeekPlanner::DEFAULT_DAYS)) ? 'checked' : '' }}>
                            <span class="flex min-h-10 min-w-[52px] items-center justify-center rounded-lg border border-slate-200 bg-white px-3 text-sm font-semibold text-slate-600 transition peer-checked:border-blue-500 peer-checked:bg-blue-50 peer-checked:text-blue-700 peer-focus-visible:ring-2 peer-focus-visible:ring-blue-500/40">{{ $name }}</span>
                        </label>
                    @endforeach
                </div>
            </fieldset>
        </div>

        <button type="submit" class="inline-flex w-full justify-center rounded-lg bg-blue-600 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-blue-700">
            Save Student
        </button>
    </form>
</div>

<script>
    (() => {
        const toggleBtn = document.getElementById('toggle-admin-supervisor-btn');
        const fields = document.getElementById('admin-supervisor-fields');
        if (!toggleBtn || !fields) return;

        toggleBtn.addEventListener('click', () => {
            const hidden = fields.classList.toggle('hidden');
            toggleBtn.setAttribute('aria-expanded', String(!hidden));
            toggleBtn.textContent = hidden ? 'Add details' : 'Hide';
        });
    })();
</script>
@endsection
