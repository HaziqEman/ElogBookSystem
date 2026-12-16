@extends('layouts.guest')

@section('body_class', 'p-0')

@section('title', 'Create account')

{{-- Needs @stack('styles') inside <head> of layouts/guest.blade.php --}}
@push('styles')
    <link
        rel="preconnect"
        href="https://fonts.googleapis.com"
    >
    <link
        rel="preconnect"
        href="https://fonts.gstatic.com"
        crossorigin
    >
    <link
        href="https://fonts.googleapis.com/css2?family=Caveat:wght@600;700&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap"
        rel="stylesheet"
    >
    <style>
        .auth-root {
            font-family: 'Plus Jakarta Sans', ui-sans-serif, system-ui, sans-serif;
        }

        .font-hand {
            font-family: 'Caveat', 'Segoe Print', cursive;
        }

        @keyframes auth-rise {
            from {
                opacity: 0;
                transform: translateY(18px);
            }

            to {
                opacity: 1;
                transform: none;
            }
        }

        @keyframes auth-drift {

            0%,
            100% {
                transform: translate(0, 0);
            }

            50% {
                transform: translate(14px, -10px);
            }
        }

        .auth-rise {
            opacity: 0;
            animation: auth-rise .7s cubic-bezier(.2, .8, .2, 1) forwards;
        }

        .auth-drift {
            animation: auth-drift 14s ease-in-out infinite;
        }

        /* Role cards (radio-driven) */
        .role-check {
            opacity: 0;
            transform: scale(.5);
            transition: opacity .25s, transform .25s cubic-bezier(.2, .8, .2, 1);
        }

        .role-card input:checked~.role-box {
            border-color: #3b5bdb;
            background: #eef2ff;
            box-shadow: 0 12px 26px -14px rgba(43, 69, 201, .55);
        }

        .role-card input:checked~.role-box .role-icon {
            background: #2b45c9;
            color: #fff;
        }

        .role-card input:checked~.role-box .role-check {
            opacity: 1;
            transform: scale(1);
        }

        .role-card input:focus-visible~.role-box {
            outline: 3px solid rgba(59, 91, 219, .35);
            outline-offset: 2px;
        }

        /* Progress steps in the brand panel */
        .step-dot {
            display: flex;
            height: 2.25rem;
            width: 2.25rem;
            flex-shrink: 0;
            align-items: center;
            justify-content: center;
            border-radius: 9999px;
            border: 2px solid rgba(255, 255, 255, .4);
            font-size: .875rem;
            font-weight: 700;
            transition: all .4s cubic-bezier(.2, .8, .2, 1);
        }

        .step-check {
            display: none;
        }

        .step[data-done="true"] .step-dot {
            background: #34d399;
            border-color: #34d399;
            color: #fff;
            transform: scale(1.1);
        }

        .step[data-done="true"] .step-num {
            display: none;
        }

        .step[data-done="true"] .step-check {
            display: block;
        }

        .step .step-title {
            color: rgba(255, 255, 255, .8);
            transition: color .3s;
        }

        .step[data-done="true"] .step-title {
            color: #fff;
        }

        @media (prefers-reduced-motion: reduce) {
            .auth-rise {
                opacity: 1;
                animation: none;
            }

            .auth-drift {
                animation: none;
            }

            .step-dot,
            .role-check,
            .step-panel-enter {
                transition: none;
                animation: none;
            }
        }

        @keyframes step-panel-in {
            from {
                opacity: 0;
                transform: translateY(10px);
            }

            to {
                opacity: 1;
                transform: none;
            }
        }

        .step-panel-enter {
            animation: step-panel-in .28s cubic-bezier(.2, .8, .2, 1) forwards;
        }
    </style>
@endpush

@section('content')
    @php
        $role = in_array(old('role'), ['student', 'lecturer'], true) ? old('role') : 'student';
        $step2Fields = [
            'company_name',
            'organization_address',
            'company_phone',
            'company_email',
            'company_supervisor_name',
            'company_supervisor_position',
            'company_supervisor_phone',
            'company_supervisor_email',
            'internship_start',
            'internship_weeks',
            'working_days',
        ];
        $step1Fields = ['name', 'email', 'password', 'matric_no', 'phone_no', 'course', 'lecturer_id', 'role'];
        $startOnStep2 = $role === 'student'
            && $errors->hasAny($step2Fields)
            && ! $errors->hasAny($step1Fields);
    @endphp

    <div
        class="auth-root grid min-h-screen w-full bg-white lg:h-dvh lg:grid-cols-[1fr_1.1fr] lg:grid-rows-[minmax(0,1fr)] lg:overflow-hidden">

        {{-- ============ Brand panel (desktop) ============ --}}
        <aside
            class="relative hidden min-h-0 overflow-hidden bg-gradient-to-br from-[#1e3a8a] via-[#3151d6] to-[#5b7cff] p-8 text-white lg:flex lg:flex-col lg:justify-between xl:p-10"
            aria-hidden="true"
        >
            <div
                class="auth-drift absolute -right-24 top-20 h-72 w-72 rounded-full bg-white/10 xl:h-80 xl:w-80">
            </div>
            <div
                class="auth-drift absolute -bottom-32 -left-20 h-80 w-80 rounded-full bg-indigo-300/15"
                style="animation-delay: -6s"
            ></div>

            <div class="relative">
                <img
                    src="{{ asset('images/logo/logo-horizontal-white-animated.svg') }}"
                    alt="Smart eLogBook"
                    class="h-10 w-auto xl:h-12"
                >
            </div>

            <div class="relative">
                <p class="font-hand text-5xl font-bold leading-[1.05] xl:text-6xl">
                    Your internship<br>story starts here
                </p>

                {{-- Live progress: updates as the form is filled in --}}
                <div
                    class="auth-rise mt-6 max-w-xs rounded-2xl bg-white/10 p-5 ring-1 ring-white/20 backdrop-blur xl:mt-8 [@media(max-height:640px)]:hidden"
                    style="animation-delay: .25s"
                >
                    <ol class="space-y-4">
                        <li
                            class="step flex items-center gap-3"
                            data-step="role"
                            data-done="false"
                        >
                            <span class="step-dot"><span class="step-num">1</span><i
                                    class="fa-solid fa-check step-check"
                                ></i></span>
                            <div>
                                <p class="step-title text-sm font-bold">Choose your role</p>
                                <p class="text-xs text-blue-100/80">Student or lecturer</p>
                            </div>
                        </li>
                        <li
                            class="step flex items-center gap-3"
                            data-step="account"
                            data-done="false"
                        >
                            <span class="step-dot"><span class="step-num">2</span><i
                                    class="fa-solid fa-check step-check"
                                ></i></span>
                            <div>
                                <p class="step-title text-sm font-bold">Create your login</p>
                                <p class="text-xs text-blue-100/80">Name, email and a strong password
                                </p>
                            </div>
                        </li>
                        <li
                            class="step flex items-center gap-3"
                            data-step="details"
                            data-done="false"
                        >
                            <span class="step-dot"><span class="step-num">3</span><i
                                    class="fa-solid fa-check step-check"
                                ></i></span>
                            <div>
                                <p class="step-title text-sm font-bold">Add your details</p>
                                <p class="text-xs text-blue-100/80">So your logbook reaches the right
                                    people</p>
                            </div>
                        </li>
                        <li
                            id="brand-step-placement"
                            class="step flex items-center gap-3"
                            data-step="placement"
                            data-done="false"
                        >
                            <span class="step-dot"><span class="step-num">4</span><i
                                    class="fa-solid fa-check step-check"
                                ></i></span>
                            <div>
                                <p class="step-title text-sm font-bold">Internship workplace</p>
                                <p class="text-xs text-blue-100/80">Host contact &amp; optional mentor
                                </p>
                            </div>
                        </li>
                    </ol>

                    <div class="mt-5">
                        <div class="h-1.5 overflow-hidden rounded-full bg-white/15">
                            <div
                                id="progress-bar"
                                class="h-1.5 w-0 rounded-full bg-white transition-all duration-500"
                            ></div>
                        </div>
                        <p
                            id="progress-text"
                            class="mt-2 text-xs font-medium text-blue-100/90"
                        >0 of 4 steps done</p>
                    </div>
                </div>
            </div>

            <p class="relative text-xs text-blue-100/70">Universiti Teknologi MARA</p>
        </aside>

        {{-- ============ Form panel ============ --}}
        <main
            class="flex min-h-0 justify-center overflow-y-auto bg-slate-50 px-5 py-6 sm:px-10 lg:bg-white"
        >
            {{-- m-auto centers the form when it fits and lets it scroll from the top when it doesn't --}}
            <div
                class="auth-rise m-auto w-full max-w-lg"
                style="animation-delay: .1s"
            >

                {{-- Compact brand header (mobile / tablet) --}}
                <div
                    class="mb-6 overflow-hidden rounded-2xl bg-gradient-to-br from-[#1e3a8a] via-[#3151d6] to-[#5b7cff] p-4 text-white shadow-lg shadow-blue-900/20 lg:hidden">
                    <img
                        src="{{ asset('images/logo/logo-horizontal-white-animated.svg') }}"
                        alt="Smart eLogBook"
                        class="h-10 w-auto"
                    >
                    <p class="font-hand mt-2 text-2xl font-bold leading-none">Your internship story
                        starts here</p>
                </div>

                <header>
                    <h1 class="text-2xl font-extrabold tracking-tight text-slate-900">Create your
                        account</h1>
                    <p class="mt-1 text-sm text-slate-500">Set up your UiTM E-Logbook access. It only
                        takes a minute.</p>
                </header>

                @if ($errors->any())
                    <div
                        role="alert"
                        class="mt-4 flex items-start gap-2 rounded-lg border border-rose-200 bg-rose-50 px-3.5 py-2.5 text-sm text-rose-700"
                    >
                        <i
                            class="fa-solid fa-circle-exclamation mt-0.5"
                            aria-hidden="true"
                        ></i>
                        <span>Please fix the
                            {{ $errors->count() === 1 ? 'highlighted field' : $errors->count() . ' highlighted fields' }}
                            below.</span>
                    </div>
                @endif

                @if (session('error'))
                    <div
                        role="alert"
                        class="mt-4 flex items-start gap-2 rounded-lg border border-rose-200 bg-rose-50 px-3.5 py-2.5 text-sm text-rose-700"
                    >
                        <i
                            class="fa-solid fa-circle-exclamation mt-0.5"
                            aria-hidden="true"
                        ></i>
                        <span>{{ session('error') }}</span>
                    </div>
                @endif

                {{-- The [&_...] classes slim down every <x-forms.text-input> field without editing the component --}}
                <form
                    id="register-form"
                    action="{{ route('register.store') }}"
                    method="POST"
                    data-initial-step="{{ $startOnStep2 ? '2' : '1' }}"
                    class="mt-5 space-y-4 [&_input]:py-2.5 [&_input]:text-sm [&_label]:mb-1 [&_label]:text-[13px]"
                >
                    @csrf

                    {{-- Step 1 Panel --}}
                    <div
                        id="register-step-1"
                        class="space-y-4"
                    >
                        {{-- Role --}}
                        <fieldset>
                            <legend class="mb-1.5 text-[13px] font-semibold text-slate-700">I'm registering as</legend>
                            <div class="grid grid-cols-2 gap-3">
                                <label class="role-card block cursor-pointer">
                                    <input
                                        type="radio"
                                        name="role"
                                        value="student"
                                        class="sr-only"
                                        @checked($role === 'student')
                                    >
                                    <span
                                        class="role-box relative flex h-full items-center gap-3 rounded-xl border-2 border-slate-200 bg-white p-3 transition hover:border-blue-300"
                                    >
                                        <span
                                            class="role-icon flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-slate-100 text-sm text-slate-500 transition"
                                        >
                                            <i
                                                class="fa-solid fa-user-graduate"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                        <span class="min-w-0">
                                            <span
                                                class="block text-sm font-bold leading-tight text-slate-900"
                                            >Student</span>
                                            <span
                                                class="block text-[11px] leading-tight text-slate-500"
                                            >Write entries and clock in</span>
                                        </span>
                                        <span
                                            class="role-check {{ $role === 'student' ? '' : 'hidden' }} absolute right-2 top-2 flex h-5 w-5 items-center justify-center rounded-full bg-blue-600 text-[9px] text-white"
                                        >
                                            <i
                                                class="fa-solid fa-check"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                    </span>
                                </label>

                                <label class="role-card block cursor-pointer">
                                    <input
                                        type="radio"
                                        name="role"
                                        value="lecturer"
                                        class="sr-only"
                                        @checked($role === 'lecturer')
                                    >
                                    <span
                                        class="role-box relative flex h-full items-center gap-3 rounded-xl border-2 border-slate-200 bg-white p-3 transition hover:border-blue-300"
                                    >
                                        <span
                                            class="role-icon flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-slate-100 text-sm text-slate-500 transition"
                                        >
                                            <i
                                                class="fa-solid fa-chalkboard-user"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                        <span class="min-w-0">
                                            <span
                                                class="block text-sm font-bold leading-tight text-slate-900"
                                            >Lecturer</span>
                                            <span
                                                class="block text-[11px] leading-tight text-slate-500"
                                            >Evaluate student logbooks</span>
                                        </span>
                                        <span
                                            class="role-check {{ $role === 'lecturer' ? '' : 'hidden' }} absolute right-2 top-2 flex h-5 w-5 items-center justify-center rounded-full bg-blue-600 text-[9px] text-white"
                                        >
                                            <i
                                                class="fa-solid fa-check"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                    </span>
                                </label>
                            </div>
                            @error('role')
                                <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}
                                </p>
                            @enderror
                        </fieldset>

                        {{-- Account --}}
                        <div class="grid gap-3 sm:grid-cols-2">
                            <x-forms.text-input
                                name="name"
                                label="Full name"
                                icon="fa-regular fa-user"
                                placeholder="e.g. Nurul Izzah Azman"
                                autocomplete="name"
                            />
                            <x-forms.text-input
                                name="email"
                                type="email"
                                label="Email address"
                                icon="fa-regular fa-envelope"
                                placeholder="you@example.com"
                                autocomplete="email"
                            />
                        </div>

                        <div>
                            <div class="grid gap-3 sm:grid-cols-2">
                                <x-forms.text-input
                                    name="password"
                                    type="password"
                                    label="Password"
                                    icon="fa-solid fa-lock"
                                    placeholder="At least 8 characters"
                                    autocomplete="new-password"
                                    minlength="8"
                                />
                                <x-forms.text-input
                                    name="password_confirmation"
                                    type="password"
                                    label="Confirm password"
                                    icon="fa-solid fa-lock"
                                    placeholder="Repeat your password"
                                    autocomplete="new-password"
                                />
                            </div>

                            {{-- Strength meter --}}
                            <div
                                class="mt-2.5"
                                id="strength"
                                aria-live="polite"
                            >
                                <div class="flex gap-1.5">
                                    <span
                                        data-seg
                                        class="h-1 flex-1 rounded-full bg-slate-200 transition-colors"
                                    ></span>
                                    <span
                                        data-seg
                                        class="h-1 flex-1 rounded-full bg-slate-200 transition-colors"
                                    ></span>
                                    <span
                                        data-seg
                                        class="h-1 flex-1 rounded-full bg-slate-200 transition-colors"
                                    ></span>
                                    <span
                                        data-seg
                                        class="h-1 flex-1 rounded-full bg-slate-200 transition-colors"
                                    ></span>
                                </div>
                                <div class="mt-1 flex justify-between text-xs">
                                    <span
                                        id="strength-label"
                                        class="font-medium text-slate-500"
                                    >Use 8+ characters with a mix of letters and numbers</span>
                                    <span
                                        id="match-hint"
                                        class="hidden font-medium"
                                    ></span>
                                </div>
                            </div>
                        </div>

                        {{-- Student details (disabled fieldsets are not submitted) --}}
                        <fieldset
                            id="student-fields"
                            class="{{ $role === 'student' ? '' : 'hidden' }} min-w-0 space-y-3"
                            @disabled($role !== 'student')
                        >
                            <legend class="sr-only">Student details</legend>

                            <div
                                class="flex items-center gap-3 text-xs font-semibold text-slate-400"
                                aria-hidden="true"
                            >
                                <span class="h-px flex-1 bg-slate-200"></span>Student details<span
                                    class="h-px flex-1 bg-slate-200"
                                ></span>
                            </div>

                            <div class="grid gap-3 sm:grid-cols-2">
                                <x-forms.text-input
                                    name="matric_no"
                                    label="Matric number"
                                    icon="fa-regular fa-id-card"
                                    placeholder="e.g. 2025110501"
                                    inputmode="numeric"
                                    autocomplete="off"
                                />
                                <x-forms.text-input
                                    name="phone_no"
                                    type="tel"
                                    label="Phone number"
                                    icon="fa-solid fa-phone"
                                    placeholder="e.g. 0123456789"
                                    inputmode="tel"
                                    autocomplete="tel"
                                />
                            </div>

                            <div class="grid gap-3 sm:grid-cols-2">
                                <x-forms.text-input
                                    name="course"
                                    label="Course"
                                    icon="fa-solid fa-graduation-cap"
                                    placeholder="e.g. Computer Science"
                                    autocomplete="off"
                                />

                                <div>
                                    <label
                                        for="lecturer_id"
                                        class="mb-1 block text-[13px] font-semibold text-slate-700"
                                    >Assign lecturer</label>
                                    <div class="relative">
                                        <span
                                            class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400"
                                        >
                                            <i
                                                class="fa-solid fa-user-tie"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                        <select
                                            id="lecturer_id"
                                            name="lecturer_id"
                                            required
                                            @error('lecturer_id') aria-invalid="true" aria-describedby="lecturer_id-error" @enderror
                                            class="{{ $errors->has('lecturer_id') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full appearance-none rounded-lg border bg-white py-2.5 pl-10 pr-9 text-sm text-slate-900 shadow-sm transition focus:outline-none focus:ring-4"
                                        >
                                            <option value="">Select a lecturer</option>
                                            @foreach ($lecturers as $lecturer)
                                                <option
                                                    value="{{ $lecturer->lecturer_id }}"
                                                    @selected((string) old('lecturer_id') === (string) $lecturer->lecturer_id)
                                                >
                                                    {{ $lecturer->name }}
                                                </option>
                                            @endforeach
                                        </select>
                                        <span
                                            class="pointer-events-none absolute inset-y-0 right-0 flex items-center pr-3.5 text-xs text-slate-400"
                                        >
                                            <i
                                                class="fa-solid fa-chevron-down"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                    </div>
                                    @error('lecturer_id')
                                        <p
                                            id="lecturer_id-error"
                                            class="mt-1 text-xs font-medium text-rose-600"
                                        >{{ $message }}</p>
                                    @enderror
                                </div>
                            </div>
                        </fieldset>

                        {{-- Lecturer details --}}
                        <fieldset
                            id="lecturer-fields"
                            class="{{ $role === 'lecturer' ? '' : 'hidden' }} min-w-0 space-y-3"
                            @disabled($role !== 'lecturer')
                        >
                            <legend class="sr-only">Lecturer details</legend>

                            <div
                                class="flex items-center gap-3 text-xs font-semibold text-slate-400"
                                aria-hidden="true"
                            >
                                <span class="h-px flex-1 bg-slate-200"></span>Lecturer details<span
                                    class="h-px flex-1 bg-slate-200"
                                ></span>
                            </div>

                            <x-forms.text-input
                                name="faculty"
                                label="Faculty"
                                icon="fa-solid fa-building-columns"
                                placeholder="e.g. Faculty of Computer Science"
                                autocomplete="organization"
                            />
                        </fieldset>

                        {{-- Step 1 CTA: "Next" for Student, direct "Create account" for Lecturer --}}
                        <button
                            id="register-next-btn"
                            type="button"
                            class="{{ $role === 'student' ? 'flex' : 'hidden' }} w-full items-center justify-center gap-2 rounded-lg bg-blue-600 px-4 py-3 text-sm font-bold text-white shadow-md shadow-blue-600/25 transition hover:bg-blue-700 hover:shadow-blue-600/40 focus:outline-none focus-visible:ring-4 focus-visible:ring-blue-500/30"
                        >
                            <span>Next</span>
                            <i
                                class="fa-solid fa-arrow-right text-xs"
                                aria-hidden="true"
                            ></i>
                        </button>

                        <button
                            id="register-submit-lecturer"
                            type="submit"
                            class="{{ $role === 'lecturer' ? 'flex' : 'hidden' }} w-full items-center justify-center gap-2 rounded-lg bg-blue-600 px-4 py-3 text-sm font-bold text-white shadow-md shadow-blue-600/25 transition hover:bg-blue-700 hover:shadow-blue-600/40 focus:outline-none focus-visible:ring-4 focus-visible:ring-blue-500/30 disabled:cursor-not-allowed disabled:opacity-70"
                        >
                            <span
                                class="register-spinner hidden"
                                aria-hidden="true"
                            >
                                <i class="fa-solid fa-circle-notch fa-spin"></i>
                            </span>
                            <span class="register-label">Create account</span>
                        </button>
                    </div>

                    {{-- Step 2 Panel (Student placement & company — UI preview) --}}
                    <div
                        id="register-step-2"
                        class="hidden space-y-4"
                    >
                        <div class="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-blue-100 bg-blue-50/70 px-3.5 py-2.5">
                            <span class="inline-flex items-center gap-1.5 text-xs font-bold text-blue-700">
                                <i
                                    class="fa-solid fa-briefcase text-[11px]"
                                    aria-hidden="true"
                                ></i>
                                Step 2 of 2 · Internship workplace
                            </span>
                        </div>

                        <fieldset
                            id="placement-required-fields"
                            class="min-w-0 space-y-3"
                            disabled
                        >
                            <legend class="sr-only">Internship workplace details</legend>

                            <div>
                                <label
                                    for="company_name"
                                    class="mb-1 block text-[13px] font-semibold text-slate-700"
                                >Organisation Name</label>
                                <div class="relative">
                                    <span
                                        class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400"
                                    >
                                        <i
                                            class="fa-solid fa-city"
                                            aria-hidden="true"
                                        ></i>
                                    </span>
                                    <input
                                        id="company_name"
                                        type="text"
                                        name="company_name"
                                        value="{{ old('company_name') }}"
                                        required
                                        placeholder="e.g. Petronas Digital Sdn Bhd"
                                        class="{{ $errors->has('company_name') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                    >
                                </div>
                                @error('company_name')
                                    <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                @enderror
                            </div>

                            <div>
                                <label
                                    for="company_address"
                                    class="mb-1 block text-[13px] font-semibold text-slate-700"
                                >Workplace address</label>
                                <div class="relative">
                                    <span
                                        class="pointer-events-none absolute left-0 top-3 flex items-center pl-3.5 text-sm text-slate-400"
                                    >
                                        <i
                                            class="fa-solid fa-location-dot"
                                            aria-hidden="true"
                                        ></i>
                                    </span>
                                    <textarea
                                        id="company_address"
                                        name="organization_address"
                                        rows="2"
                                        required
                                        placeholder="Street, building, postcode and city"
                                        class="{{ $errors->has('organization_address') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                    >{{ old('organization_address') }}</textarea>
                                </div>
                                @error('organization_address')
                                    <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                @enderror
                            </div>

                            <div class="grid gap-3 sm:grid-cols-2">
                                <div>
                                    <label
                                        for="company_phone"
                                        class="mb-1 block text-[13px] font-semibold text-slate-700"
                                    >Office contact number</label>
                                    <div class="relative">
                                        <span
                                            class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400"
                                        >
                                            <i
                                                class="fa-solid fa-phone-volume"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                        <input
                                            id="company_phone"
                                            type="tel"
                                            name="company_phone"
                                            value="{{ old('company_phone') }}"
                                            inputmode="tel"
                                            required
                                            placeholder="e.g. 03-xxxx xxxx"
                                            class="{{ $errors->has('company_phone') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                        >
                                    </div>
                                    @error('company_phone')
                                        <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                    @enderror
                                </div>

                                <div>
                                    <label
                                        for="company_email"
                                        class="mb-1 block text-[13px] font-semibold text-slate-700"
                                    >Workplace email</label>
                                    <div class="relative">
                                        <span
                                            class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400"
                                        >
                                            <i
                                                class="fa-solid fa-at"
                                                aria-hidden="true"
                                            ></i>
                                        </span>
                                        <input
                                            id="company_email"
                                            type="email"
                                            name="company_email"
                                            value="{{ old('company_email') }}"
                                            required
                                            placeholder="internship@company.my"
                                            class="{{ $errors->has('company_email') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                        >
                                    </div>
                                    @error('company_email')
                                        <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                    @enderror
                                </div>
                            </div>
                        </fieldset>

                        {{-- Internship dates --}}
                        <fieldset
                            id="placement-dates-fields"
                            class="min-w-0 space-y-3 rounded-xl border border-slate-200 bg-white p-4"
                            @disabled($role !== 'student')
                        >
                            <legend class="sr-only">Internship dates</legend>
                            <div class="flex items-start gap-2.5">
                                <span class="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-blue-50 text-xs text-blue-700 ring-1 ring-blue-100">
                                    <i
                                        class="fa-regular fa-calendar-days"
                                        aria-hidden="true"
                                    ></i>
                                </span>
                                <div>
                                    <h3 class="text-sm font-bold text-slate-900">Internship dates</h3>
                                    <p class="text-xs text-slate-500">Your weeks, reminders and weekly review notices are worked out from these.</p>
                                </div>
                            </div>

                            <div class="grid gap-3 sm:grid-cols-2">
                                <div>
                                    <label
                                        for="internship_start"
                                        class="mb-1 block text-[13px] font-semibold text-slate-700"
                                    >Internship start date</label>
                                    <input
                                        id="internship_start"
                                        type="date"
                                        name="internship_start"
                                        required
                                        value="{{ old('internship_start', now()->timezone(\App\Models\Attendance::TIMEZONE)->toDateString()) }}"
                                        class="{{ $errors->has('internship_start') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-sm transition focus:outline-none focus:ring-4"
                                    >
                                    @error('internship_start')
                                        <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                    @enderror
                                </div>
                                <div>
                                    <label
                                        for="internship_weeks"
                                        class="mb-1 block text-[13px] font-semibold text-slate-700"
                                    >Total weeks</label>
                                    <input
                                        id="internship_weeks"
                                        type="number"
                                        name="internship_weeks"
                                        min="1"
                                        max="52"
                                        value="{{ old('internship_weeks', 14) }}"
                                        class="{{ $errors->has('internship_weeks') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-sm transition focus:outline-none focus:ring-4"
                                    >
                                    @error('internship_weeks')
                                        <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                    @enderror
                                </div>
                            </div>

                            <div>
                                <p class="mb-2 text-[13px] font-semibold text-slate-700">Working days (none ticked means Mon to Fri)</p>
                                <div class="flex flex-wrap gap-2">
                                    @foreach (\App\Services\WeekPlanner::DAY_NAMES as $number => $dayName)
                                        <label class="relative inline-flex cursor-pointer">
                                            <input
                                                type="checkbox"
                                                name="working_days[]"
                                                value="{{ $number }}"
                                                class="peer absolute inset-0 z-10 h-full w-full cursor-pointer opacity-0"
                                                @checked(in_array($number, old('working_days', \App\Services\WeekPlanner::DEFAULT_DAYS)))
                                            >
                                            <span class="flex min-h-10 min-w-[48px] items-center justify-center rounded-lg border border-slate-200 bg-white px-3 text-sm font-semibold text-slate-600 transition peer-checked:border-blue-500 peer-checked:bg-blue-50 peer-checked:text-blue-700 peer-focus-visible:ring-2 peer-focus-visible:ring-blue-500/40">{{ $dayName }}</span>
                                        </label>
                                    @endforeach
                                </div>
                                @error('working_days')
                                    <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                @enderror
                            </div>
                        </fieldset>

                        {{-- Industry supervisor (Optional) --}}
                        <div class="space-y-3 rounded-xl border border-slate-200 bg-slate-50/80 p-3.5">
                            <div class="flex items-center justify-between gap-2">
                                <div class="flex items-center gap-2">
                                    <span class="flex h-7 w-7 items-center justify-center rounded-lg bg-blue-100 text-xs text-blue-700">
                                        <i
                                            class="fa-solid fa-id-badge"
                                            aria-hidden="true"
                                        ></i>
                                    </span>
                                    <span class="text-[13px] font-bold text-slate-900">Industry supervisor</span>
                                    <span class="rounded-full bg-blue-50 px-2 py-0.5 text-[11px] font-semibold text-blue-700 ring-1 ring-blue-200/70">Optional</span>
                                </div>
                                <button
                                    id="toggle-supervisor-btn"
                                    type="button"
                                    aria-expanded="true"
                                    class="text-xs font-semibold text-slate-500 transition hover:text-blue-600"
                                >Hide</button>
                            </div>

                            <div
                                id="company-supervisor-fields"
                                class="space-y-3"
                            >
                                <div class="grid gap-3 sm:grid-cols-2">
                                    <div>
                                        <label
                                            for="svo_name"
                                            class="mb-1 block text-[13px] font-semibold text-slate-700"
                                        >Supervisor's full name</label>
                                        <div class="relative">
                                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                                <i
                                                    class="fa-regular fa-address-card"
                                                    aria-hidden="true"
                                                ></i>
                                            </span>
                                            <input
                                                id="svo_name"
                                                type="text"
                                                name="company_supervisor_name"
                                                value="{{ old('company_supervisor_name') }}"
                                                placeholder="e.g. Encik Farid Hakim"
                                                class="{{ $errors->has('company_supervisor_name') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                            >
                                        </div>
                                        @error('company_supervisor_name')
                                            <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                        @enderror
                                    </div>
                                    <div>
                                        <label
                                            for="svo_position"
                                            class="mb-1 block text-[13px] font-semibold text-slate-700"
                                        >Position</label>
                                        <div class="relative">
                                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                                <i
                                                    class="fa-solid fa-sitemap"
                                                    aria-hidden="true"
                                                ></i>
                                            </span>
                                            <input
                                                id="svo_position"
                                                type="text"
                                                name="company_supervisor_position"
                                                value="{{ old('company_supervisor_position') }}"
                                                placeholder="e.g. Tech Lead, Product Lead"
                                                class="{{ $errors->has('company_supervisor_position') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                            >
                                        </div>
                                        @error('company_supervisor_position')
                                            <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                        @enderror
                                    </div>
                                </div>

                                <div class="grid gap-3 sm:grid-cols-2">
                                    <div>
                                        <label
                                            for="svo_phone"
                                            class="mb-1 block text-[13px] font-semibold text-slate-700"
                                        >Direct mobile / ext.</label>
                                        <div class="relative">
                                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                                <i
                                                    class="fa-solid fa-mobile-screen"
                                                    aria-hidden="true"
                                                ></i>
                                            </span>
                                            <input
                                                id="svo_phone"
                                                type="tel"
                                                name="company_supervisor_phone"
                                                value="{{ old('company_supervisor_phone') }}"
                                                inputmode="tel"
                                                placeholder="e.g. 019-xxx xxxx"
                                                class="{{ $errors->has('company_supervisor_phone') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                            >
                                        </div>
                                        @error('company_supervisor_phone')
                                            <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                        @enderror
                                    </div>
                                    <div>
                                        <label
                                            for="svo_email"
                                            class="mb-1 block text-[13px] font-semibold text-slate-700"
                                        >Work email</label>
                                        <div class="relative">
                                            <span class="pointer-events-none absolute inset-y-0 left-0 flex items-center pl-3.5 text-sm text-slate-400">
                                                <i
                                                    class="fa-regular fa-paper-plane"
                                                    aria-hidden="true"
                                                ></i>
                                            </span>
                                            <input
                                                id="svo_email"
                                                type="email"
                                                name="company_supervisor_email"
                                                value="{{ old('company_supervisor_email') }}"
                                                placeholder="work@company.my"
                                                class="{{ $errors->has('company_supervisor_email') ? 'border-rose-300 focus:border-rose-400 focus:ring-rose-500/15' : 'border-slate-200 focus:border-blue-500 focus:ring-blue-500/15' }} w-full rounded-lg border bg-white py-2.5 pl-10 pr-3.5 text-sm text-slate-900 shadow-sm transition placeholder:text-slate-400 focus:outline-none focus:ring-4"
                                            >
                                        </div>
                                        @error('company_supervisor_email')
                                            <p class="mt-1 text-xs font-medium text-rose-600">{{ $message }}</p>
                                        @enderror
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div class="flex items-center gap-3">
                            <button
                                id="register-back-btn"
                                type="button"
                                class="flex items-center justify-center gap-2 rounded-lg border border-slate-300 bg-white px-4 py-3 text-sm font-semibold text-slate-700 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-4 focus-visible:ring-slate-300/40"
                            >
                                <i
                                    class="fa-solid fa-arrow-left text-xs"
                                    aria-hidden="true"
                                ></i>
                                <span>Back</span>
                            </button>
                            <button
                                id="register-submit"
                                type="submit"
                                class="flex flex-1 items-center justify-center gap-2 rounded-lg bg-blue-600 px-4 py-3 text-sm font-bold text-white shadow-md shadow-blue-600/25 transition hover:bg-blue-700 hover:shadow-blue-600/40 focus:outline-none focus-visible:ring-4 focus-visible:ring-blue-500/30 disabled:cursor-not-allowed disabled:opacity-70"
                            >
                                {{-- Wrapped in a span so Font Awesome's display rule can't override "hidden" --}}
                                <span
                                    id="register-spinner"
                                    class="register-spinner hidden"
                                    aria-hidden="true"
                                >
                                    <i class="fa-solid fa-circle-notch fa-spin"></i>
                                </span>
                                <span
                                    id="register-label"
                                    class="register-label"
                                >Create account</span>
                            </button>
                        </div>
                    </div>
                </form>

                <p class="mt-5 text-center text-[13px] text-slate-500">
                    Already registered?
                    <a
                        href="{{ route('login.home') }}"
                        class="font-semibold text-blue-600 hover:underline"
                    >Sign in</a>
                </p>
            </div>
        </main>
    </div>

    <script>
        (() => {
            const form = document.getElementById('register-form');
            if (!form) return;

            const field = (name) => form.elements.namedItem(name);
            const filled = (el) => el && el.value.trim() !== '';
            const roleInputs = form.querySelectorAll('input[name="role"]');
            const panels = {
                student: document.getElementById('student-fields'),
                lecturer: document.getElementById('lecturer-fields'),
            };
            const step1El = document.getElementById('register-step-1');
            const step2El = document.getElementById('register-step-2');
            const nextBtn = document.getElementById('register-next-btn');
            const backBtn = document.getElementById('register-back-btn');
            const lecturerSubmitBtn = document.getElementById('register-submit-lecturer');
            const brandPlacementStep = document.getElementById('brand-step-placement');
            const toggleSupervisorBtn = document.getElementById('toggle-supervisor-btn');
            const supervisorFields = document.getElementById('company-supervisor-fields');
            const placementRequiredFieldset = document.getElementById('placement-required-fields');
            const placementDatesFieldset = document.getElementById('placement-dates-fields');
            const requiredPlacementInputs = placementRequiredFieldset ?
                [...placementRequiredFieldset.querySelectorAll('[required]')] :
                [];
            const mainPanel = form.closest('main');
            let currentWizardStep = 1;
            const steps = document.querySelectorAll('[data-step]');
            const bar = document.getElementById('progress-bar');
            const barText = document.getElementById('progress-text');
            const password = field('password');
            const confirmation = field('password_confirmation');

            const currentRole = () => form.querySelector('input[name="role"]:checked')?.value ??
                null;

            const syncPlacementFields = () => {
                if (placementRequiredFieldset) {
                    placementRequiredFieldset.disabled = !(currentRole() === 'student' &&
                        currentWizardStep === 2);
                }
                if (placementDatesFieldset) {
                    placementDatesFieldset.disabled = currentRole() !== 'student';
                }
            };

            const showWizardStep = (stepNumber) => {
                currentWizardStep = stepNumber === 2 && currentRole() === 'student' ? 2 : 1;
                const isStep1 = currentWizardStep === 1;
                step1El.classList.toggle('hidden', !isStep1);
                step2El.classList.toggle('hidden', isStep1);
                syncPlacementFields();
                const target = isStep1 ? step1El : step2El;
                target.classList.remove('step-panel-enter');
                void target.offsetWidth;
                target.classList.add('step-panel-enter');
                if (mainPanel) mainPanel.scrollTo({
                    top: 0,
                    behavior: 'smooth'
                });
            };

            // Show only the active role's fields; disabled fieldsets are not submitted
            const syncRole = () => {
                const role = currentRole();
                const isStudent = role === 'student';
                roleInputs.forEach((input) => {
                    const selected = input.value === role;
                    input.checked = selected;
                    input.closest('.role-card').querySelector('.role-check').classList
                        .toggle('hidden', !selected);
                });
                Object.entries(panels).forEach(([key, panel]) => {
                    const active = key === role;
                    panel.disabled = !active;
                    panel.classList.toggle('hidden', !active);
                });
                if (nextBtn) {
                    nextBtn.classList.toggle('hidden', !isStudent);
                    nextBtn.classList.toggle('flex', isStudent);
                }
                if (lecturerSubmitBtn) {
                    lecturerSubmitBtn.classList.toggle('hidden', isStudent);
                    lecturerSubmitBtn.classList.toggle('flex', !isStudent);
                }
                if (brandPlacementStep) {
                    brandPlacementStep.classList.toggle('hidden', !isStudent);
                    brandPlacementStep.classList.toggle('flex', isStudent);
                }
                if (!isStudent && currentWizardStep === 2) {
                    showWizardStep(1);
                } else {
                    syncPlacementFields();
                }
            };

            // Password strength + match hint
            const segs = document.querySelectorAll('#strength [data-seg]');
            const strengthLabel = document.getElementById('strength-label');
            const matchHint = document.getElementById('match-hint');
            const levels = [{
                    text: 'Use 8+ characters with a mix of letters and numbers',
                    color: ''
                },
                {
                    text: 'Weak',
                    color: 'bg-rose-400'
                },
                {
                    text: 'Fair',
                    color: 'bg-amber-400'
                },
                {
                    text: 'Good',
                    color: 'bg-sky-400'
                },
                {
                    text: 'Strong',
                    color: 'bg-emerald-500'
                },
            ];
            const palette = levels.map((l) => l.color).filter(Boolean);

            const score = (v) => {
                if (!v) return 0;
                let s = 0;
                if (v.length >= 8) s++;
                if (v.length >= 12) s++;
                if (/[a-z]/.test(v) && /[A-Z]/.test(v)) s++;
                if (/\d/.test(v) && /[^A-Za-z0-9]/.test(v)) s++;
                return Math.max(1, s);
            };

            const syncStrength = () => {
                const level = score(password.value);
                segs.forEach((seg, i) => {
                    seg.classList.remove('bg-slate-200', ...palette);
                    seg.classList.add(i < level ? levels[level].color : 'bg-slate-200');
                });
                strengthLabel.textContent = levels[level].text;

                if (!confirmation.value) {
                    matchHint.classList.add('hidden');
                    return;
                }
                const ok = password.value === confirmation.value;
                matchHint.textContent = ok ? 'Passwords match' : 'Passwords do not match yet';
                matchHint.classList.remove('hidden');
                matchHint.classList.toggle('text-emerald-600', ok);
                matchHint.classList.toggle('text-rose-600', !ok);
            };

            // Live step tracker
            const rules = {
                role: () => currentRole() !== null,
                account: () => filled(field('name')) && filled(field('email')) &&
                    password.value.length >= 8 && password.value === confirmation.value,
                details: () => {
                    const panel = panels[currentRole()];
                    return !!panel && [...panel.querySelectorAll('[required]')].every(
                        filled);
                },
                placement: () => requiredPlacementInputs.length > 0 && requiredPlacementInputs
                    .every(filled),
            };

            const syncSteps = () => {
                const isStudent = currentRole() === 'student';
                const activeSteps = [...steps].filter(
                    (step) => isStudent || step.dataset.step !== 'placement'
                );
                let done = 0;
                activeSteps.forEach((step) => {
                    const ok = rules[step.dataset.step]();
                    step.dataset.done = String(ok);
                    if (ok) done++;
                });
                const total = activeSteps.length;
                const all = done === total;
                bar.style.width = `${(done / total) * 100}%`;
                bar.classList.toggle('bg-emerald-400', all);
                bar.classList.toggle('bg-white', !all);
                barText.textContent = all ?
                    "All set. You're ready to create your account." :
                    `${done} of ${total} steps done`;
            };

            const refresh = () => {
                syncStrength();
                syncSteps();
            };

            const validateStep1 = () => {
                const inputs = step1El.querySelectorAll(
                    'input:not([disabled]), select:not([disabled])');
                for (const el of inputs) {
                    if (!el.checkValidity()) {
                        el.reportValidity();
                        return false;
                    }
                }
                if (password.value !== confirmation.value) {
                    confirmation.setCustomValidity('Passwords do not match.');
                    confirmation.reportValidity();
                    confirmation.setCustomValidity('');
                    return false;
                }
                return true;
            };

            if (nextBtn) {
                nextBtn.addEventListener('click', () => {
                    if (!validateStep1()) return;
                    showWizardStep(2);
                    refresh();
                });
            }

            if (backBtn) {
                backBtn.addEventListener('click', () => {
                    showWizardStep(1);
                    refresh();
                });
            }

            if (toggleSupervisorBtn && supervisorFields) {
                toggleSupervisorBtn.addEventListener('click', () => {
                    const hidden = supervisorFields.classList.toggle('hidden');
                    toggleSupervisorBtn.setAttribute('aria-expanded', String(!hidden));
                    toggleSupervisorBtn.textContent = hidden ? 'Add details' : 'Hide';
                });
            }

            form.addEventListener('input', refresh);
            form.addEventListener('change', (e) => {
                if (e.target.name === 'role') syncRole();
                refresh();
            });

            // Show / hide password (works for every password field)
            form.addEventListener('click', (e) => {
                const btn = e.target.closest('[data-toggle-password]');
                if (!btn) return;
                const input = document.getElementById(btn.dataset.togglePassword);
                const show = input.type === 'password';
                input.type = show ? 'text' : 'password';
                btn.setAttribute('aria-pressed', String(show));
                btn.setAttribute('aria-label', show ? 'Hide password' : 'Show password');
                const icon = btn.querySelector('i');
                icon.classList.toggle('fa-eye', !show);
                icon.classList.toggle('fa-eye-slash', show);
            });

            // Advance student Step 1 on Enter or prevent double submits on final step
            form.addEventListener('submit', (e) => {
                if (currentRole() === 'student' && currentWizardStep === 1) {
                    e.preventDefault();
                    if (validateStep1()) {
                        showWizardStep(2);
                        refresh();
                    }
                    return;
                }
                document.querySelectorAll('#register-submit, #register-submit-lecturer')
                    .forEach((btn) => {
                        btn.disabled = true;
                    });
                document.querySelectorAll('.register-spinner').forEach((el) => el.classList
                    .remove('hidden'));
                document.querySelectorAll('.register-label').forEach((el) => {
                    el.textContent = 'Creating account…';
                });
            });

            syncRole();
            if (form.dataset.initialStep === '2' && currentRole() === 'student') {
                showWizardStep(2);
            }
            refresh();
        })();
    </script>
@endsection
