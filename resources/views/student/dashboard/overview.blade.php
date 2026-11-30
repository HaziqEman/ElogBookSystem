    @php
        $bannerPhotoClass = $bannerStickerStyle
            ? ($bannerImageHasAlpha
                ? 'student-banner-photo--sticker-transparent'
                : 'student-banner-photo--sticker-framed')
            : '';
    @endphp

    {{-- HERO --}}
    <section
        class="relative overflow-hidden rounded-3xl px-4 py-4 text-white shadow-[0_14px_34px_rgba(47,91,255,0.20)] sm:px-6 sm:py-6 md:px-9 md:py-7"
        style="background: {{ $bannerThemes[$bannerTheme]['background'] }};"
    >
        <div
            class="pointer-events-none absolute -right-16 -top-24 h-64 w-64 rounded-full bg-white/10"
            aria-hidden="true"
        ></div>
        <div
            class="pointer-events-none absolute -bottom-24 left-1/3 h-56 w-56 rounded-full bg-white/5"
            aria-hidden="true"
        ></div>

        <div class="relative flex flex-wrap items-center justify-between gap-4">
            <div class="min-w-0 flex-1 basis-72">
                <div
                    class="inline-flex items-center gap-2 rounded-full bg-white/15 px-3 py-1 text-xs font-semibold text-[#E4EAFF]">
                    <i class="fa-regular fa-calendar"></i> {{ $today->format('l, d F Y') }}
                </div>
                <h1 class="mb-2 mt-3 break-words text-3xl font-extrabold tracking-tight">Welcome
                    back, {{ $firstName }}!</h1>
                <p class="max-w-md text-sm leading-relaxed text-[#E4EAFF]">Keep up the great work.
                    Stay consistent with your logbook, attend your sessions and make the most of
                    your internship journey.</p>

                <div class="mt-4 flex flex-wrap gap-2.5">
                    <a
                        href="#new-entry"
                        data-write-date="{{ $todayKey }}"
                        class="inline-flex min-h-10 items-center gap-2 rounded-xl bg-white px-4 text-sm font-bold text-[#1F45D6] shadow-sm transition hover:bg-[#F3F5FC]"
                    >
                        <i class="fa-solid fa-pen-to-square"></i> Write today's entry
                    </a>
                    <a
                        href="/student/calendar"
                        wire:navigate.hover
                        class="inline-flex min-h-10 items-center gap-2 rounded-xl border border-white/40 bg-white/10 px-4 text-sm font-bold text-white transition hover:bg-white/20"
                    >
                        <i class="fa-solid fa-calendar-days"></i> Open calendar
                    </a>
                    <button
                        type="button"
                        wire:click="openBannerCustomizer"
                        class="inline-flex min-h-10 items-center gap-2 rounded-xl border border-white/40 bg-white/10 px-4 text-sm font-bold text-white transition hover:bg-white/20"
                    >
                        <i class="fa-solid fa-sliders" aria-hidden="true"></i> Customise
                    </button>
                </div>
            </div>

            <div class="flex w-full shrink-0 items-center justify-center gap-2 sm:w-auto sm:justify-end">
                <div
                    class="max-w-[180px] break-words text-right text-lg leading-tight sm:max-w-[200px] sm:text-2xl md:text-[28px]"
                    style="font-family:'Caveat',cursive;transform:rotate(-6deg);color:#fff"
                >{{ $bannerMotto !== '' ? $bannerMotto : $defaultBannerMotto }}</div>
                @if ($bannerImageUrl)
                    <img
                        src="{{ $bannerImageUrl }}"
                        alt="Your banner picture"
                        class="h-[82px] w-[116px] shrink-0 rounded-xl object-cover sm:h-[108px] sm:w-[160px] md:h-[136px] md:w-[200px] {{ $bannerPhotoClass }}"
                    >
                @else
                    <svg
                        class="h-[82px] w-[122px] shrink-0 sm:h-[108px] sm:w-[160px] md:h-[136px] md:w-[200px]"
                        viewBox="0 0 190 130"
                        aria-hidden="true"
                    >
                    <ellipse
                        cx="95"
                        cy="118"
                        rx="80"
                        ry="8"
                        fill="#1B2A7A"
                        opacity=".35"
                    />
                    <rect
                        x="38"
                        y="30"
                        width="96"
                        height="62"
                        rx="7"
                        fill="#0F1B4D"
                    />
                    <rect
                        x="44"
                        y="36"
                        width="84"
                        height="50"
                        rx="4"
                        fill="#5B8CFF"
                    />
                    <circle
                        cx="86"
                        cy="61"
                        r="9"
                        fill="#fff"
                        opacity=".9"
                    />
                    <path
                        d="M24 94h124l-8 12H32z"
                        fill="#C7D4FF"
                    />
                    <rect
                        x="146"
                        y="88"
                        width="30"
                        height="28"
                        rx="6"
                        fill="#EEF2FF"
                    />
                    <path
                        d="M161 88c-10-8-12-20-6-30 6 10 14 12 8 30zM161 88c10-6 18-4 20-14-10 0-18 6-20 14z"
                        fill="#34D399"
                    />
                    <rect
                        x="12"
                        y="84"
                        width="22"
                        height="26"
                        rx="5"
                        fill="#0F1B4D"
                    />
                    <rect
                        x="16"
                        y="90"
                        width="14"
                        height="4"
                        rx="2"
                        fill="#7FA1FF"
                    />
                    </svg>
                @endif
            </div>
        </div>
    </section>

    @if ($bannerEditorOpen)
        <div
            class="fixed inset-0 z-[100] flex items-center justify-center bg-slate-950/60 p-3 sm:p-6"
            x-data="studentBannerCustomizer({
                themes: @js($bannerThemes),
                theme: @js($bannerTheme),
                motto: @js($bannerMotto),
                defaultMotto: @js($defaultBannerMotto),
                stickerStyle: @js($bannerStickerStyle),
                imageHasAlpha: @js($bannerImageHasAlpha),
                imageUrl: @js($bannerImageUrl)
            }, $wire)"
            x-on:click.self="close()"
            x-on:keydown.escape.window="close()"
            role="dialog"
            aria-modal="true"
            aria-labelledby="student-banner-customizer-title"
        >
            <div class="max-h-[92vh] w-full max-w-3xl overflow-y-auto rounded-3xl bg-white shadow-2xl">
                <div class="sticky top-0 z-10 flex items-center justify-between border-b border-slate-200 bg-white px-5 py-4 sm:px-7">
                    <div>
                        <h2 id="student-banner-customizer-title" class="text-lg font-extrabold text-slate-900">Customise your welcome banner</h2>
                        <p class="mt-1 text-sm text-slate-500">Preview your changes before saving.</p>
                    </div>
                    <button
                        type="button"
                        x-on:click="close()"
                        x-bind:disabled="uploading"
                        class="flex h-10 w-10 items-center justify-center rounded-full text-slate-500 transition hover:bg-slate-100 hover:text-slate-800 disabled:opacity-50"
                        aria-label="Close banner customizer"
                    >
                        <i class="fa-solid fa-xmark" aria-hidden="true"></i>
                    </button>
                </div>

                <div class="grid gap-6 p-5 sm:p-7 lg:grid-cols-[1fr_0.95fr]">
                    <div class="space-y-5">
                        <fieldset>
                            <legend class="mb-2 text-sm font-bold text-slate-800">Choose a colour theme</legend>
                            <div class="grid grid-cols-2 gap-2 sm:grid-cols-3">
                                @foreach ($bannerThemes as $themeKey => $themeOption)
                                    <label class="cursor-pointer">
                                        <input
                                            type="radio"
                                            name="student-banner-theme"
                                            value="{{ $themeKey }}"
                                            x-model="theme"
                                            class="peer sr-only"
                                        >
                                        <span class="flex min-h-16 items-center gap-2 rounded-xl border border-slate-200 p-2 text-sm font-semibold text-slate-700 transition peer-checked:border-blue-600 peer-checked:ring-2 peer-checked:ring-blue-100">
                                            <span class="h-9 w-9 shrink-0 rounded-lg" style="background: {{ $themeOption['background'] }};"></span>
                                            {{ $themeOption['label'] }}
                                        </span>
                                    </label>
                                @endforeach
                            </div>
                        </fieldset>

                        <div>
                            <label for="student-banner-motto" class="mb-2 block text-sm font-bold text-slate-800">Your motto</label>
                            <textarea
                                id="student-banner-motto"
                                x-model="motto"
                                maxlength="60"
                                rows="2"
                                class="w-full resize-none rounded-xl border border-slate-300 px-3 py-2 text-sm text-slate-800 outline-none transition focus:border-blue-500 focus:ring-2 focus:ring-blue-100"
                                placeholder="Better skills, brighter future"
                            ></textarea>
                            <div class="mt-1 flex justify-between text-xs text-slate-500">
                                <span>Up to 60 characters</span>
                                <span x-text="motto.length + '/60'"></span>
                            </div>
                        </div>

                        <div>
                            <label for="student-banner-upload" class="mb-2 block text-sm font-bold text-slate-800">Banner picture</label>
                            <input
                                id="student-banner-upload"
                                type="file"
                                accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"
                                x-on:change="selectImage($event)"
                                x-bind:disabled="uploading || saving"
                                class="block w-full rounded-xl border border-slate-300 bg-white text-sm text-slate-600 file:mr-3 file:rounded-l-xl file:border-0 file:bg-slate-100 file:px-3 file:py-2.5 file:font-semibold file:text-slate-700"
                            >
                            <p class="mt-1 text-xs text-slate-500">JPG, PNG or WebP, up to 2 MB.</p>
                            <p x-show="uploading" class="mt-2 text-sm font-medium text-blue-700" aria-live="polite">
                                Uploading picture: <span x-text="uploadProgress"></span>%
                            </p>
                            <div
                                x-show="uploading"
                                class="mt-1 h-2 overflow-hidden rounded-full bg-slate-100"
                                role="progressbar"
                                aria-label="Picture upload progress"
                                aria-valuemin="0"
                                aria-valuemax="100"
                                x-bind:aria-valuenow="uploadProgress"
                            >
                                <div class="h-full rounded-full bg-blue-600 transition-[width]" x-bind:style="'width: ' + uploadProgress + '%'"></div>
                            </div>
                            <p x-show="uploadError" x-text="uploadError" class="mt-2 text-sm font-medium text-rose-700" role="alert"></p>
                            @error('bannerUpload')
                                <p class="mt-2 text-sm font-medium text-rose-700" role="alert">{{ $message }}</p>
                            @enderror
                        </div>

                        <label class="flex cursor-pointer items-start gap-3 rounded-xl border border-slate-200 p-3">
                            <input
                                type="checkbox"
                                x-model="stickerStyle"
                                class="mt-0.5 h-4 w-4 rounded border-slate-300 text-blue-600 focus:ring-blue-500"
                            >
                            <span>
                                <span class="block text-sm font-bold text-slate-800">Sticker style</span>
                                <span class="mt-0.5 block text-xs leading-relaxed text-slate-500">Add a white outline and a slight tilt to your picture.</span>
                            </span>
                        </label>
                    </div>

                    <div>
                        <h3 class="mb-2 text-sm font-bold text-slate-800">Preview</h3>
                        <div
                            class="overflow-hidden rounded-2xl p-4 text-white shadow-inner sm:p-5"
                            x-bind:style="'background: ' + themes[theme].background"
                        >
                            <p class="text-xs font-semibold text-white/80">Welcome back, {{ $firstName }}!</p>
                            <div class="mt-3 flex min-h-28 items-center justify-between gap-2">
                                <p
                                    class="max-w-[55%] break-words text-right text-lg leading-tight sm:text-2xl"
                                    style="font-family:'Caveat',cursive;transform:rotate(-5deg)"
                                    x-text="motto.trim() || defaultMotto"
                                ></p>
                                <img
                                    x-show="previewImage"
                                    x-bind:src="previewImage || ''"
                                    x-bind:class="stickerStyle ? (imageHasAlpha ? 'student-banner-photo--sticker-transparent' : 'student-banner-photo--sticker-framed') : ''"
                                    class="h-20 w-28 shrink-0 rounded-lg object-cover sm:h-24 sm:w-36"
                                    alt="Banner picture preview"
                                >
                                <div
                                    x-show="!previewImage"
                                    class="flex h-20 w-28 shrink-0 items-center justify-center rounded-lg bg-white/15 text-3xl text-white/80 sm:h-24 sm:w-36"
                                    aria-hidden="true"
                                >
                                    <i class="fa-solid fa-laptop"></i>
                                </div>
                            </div>
                        </div>
                        <p class="mt-2 text-xs leading-relaxed text-slate-500">Your uploaded picture replaces the laptop illustration on your dashboard.</p>
                    </div>
                </div>

                @error('bannerSave')
                    <p class="px-5 text-sm font-medium text-rose-700 sm:px-7" role="alert">{{ $message }}</p>
                @enderror
                <p x-show="saveError" x-text="saveError" class="px-5 text-sm font-medium text-rose-700 sm:px-7" role="alert"></p>

                <div class="flex flex-col-reverse gap-2 border-t border-slate-200 px-5 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-7">
                    <button
                        type="button"
                        x-on:click="reset()"
                        x-bind:disabled="uploading || saving"
                        class="inline-flex min-h-10 items-center justify-center rounded-xl px-3 text-sm font-bold text-rose-700 transition hover:bg-rose-50 disabled:opacity-50"
                    >
                        Reset to default
                    </button>
                    <div class="flex flex-col-reverse gap-2 sm:flex-row">
                        <button
                            type="button"
                            x-on:click="close()"
                            x-bind:disabled="uploading || saving"
                            class="inline-flex min-h-10 items-center justify-center rounded-xl border border-slate-300 px-4 text-sm font-bold text-slate-700 transition hover:bg-slate-50 disabled:opacity-50"
                        >
                            Cancel
                        </button>
                        <button
                            type="button"
                            x-on:click="save()"
                            x-bind:disabled="uploading || !uploadReady || saving"
                            class="inline-flex min-h-10 items-center justify-center gap-2 rounded-xl bg-blue-700 px-4 text-sm font-bold text-white transition hover:bg-blue-800 disabled:cursor-not-allowed disabled:opacity-50"
                        >
                            <i class="fa-solid fa-check" aria-hidden="true"></i>
                            <span x-text="saving ? 'Saving…' : 'Save changes'"></span>
                        </button>
                    </div>
                </div>
            </div>
        </div>
    @endif

    {{-- Student stats --}}
    @php
        $statEntries = (int) ($totalLogs ?? 0);
        $statFeedback = (int) ($totalReviews ?? 0);
        $statPresent = (int) ($monthPresent ?? 0);
        $statOff = (int) ($monthLeave ?? 0);
        $statOpen = (int) ($openCount ?? 0);
        $statOverdue = (int) ($overdueCount ?? 0);
        $statUnread = (int) ($unreadMessages ?? 0);

        $statCard =
            'group flex min-w-0 items-center gap-2.5 rounded-[20px] border border-[#E3E8F2] bg-white px-3 py-2.5 text-left shadow-[0_6px_18px_rgba(15,27,77,0.05)] transition hover:shadow-md sm:gap-3 sm:px-4 sm:py-3';
    @endphp

    <div
        id="stats-grid"
        class="grid grid-cols-2 gap-3 xl:grid-cols-4"
    >
        <a
            href="/student/logbooks"
            wire:navigate.hover
            class="{{ $statCard }} hover:border-[#9DB4FF]"
        >
            <span class="flex h-9 w-9 flex-none items-center justify-center rounded-xl bg-[#E8EFFF] text-[#1F45D6] sm:h-10 sm:w-10">
                <i class="fa-solid fa-book" aria-hidden="true"></i>
            </span>
            <div class="min-w-0 flex-1">
                <div class="truncate text-[11px] font-semibold text-[#5B6478] sm:text-xs">Logbook entries</div>
                <div class="flex items-baseline gap-1.5">
                    <span class="text-2xl font-extrabold leading-tight text-[#0F1B4D]">{{ $statEntries }}</span>
                    <span class="text-xs font-semibold text-[#5B6478]">written</span>
                </div>
                <div class="mt-0.5 truncate text-[11px] font-medium text-[#5B6478]">
                    {{ $statFeedback }} feedback received
                </div>
            </div>
            <i class="fa-solid fa-chevron-right flex-none text-xs text-[#CBD3E3] transition group-hover:text-[#2F5BFF]" aria-hidden="true"></i>
        </a>

        <a
            href="/student/attendance"
            wire:navigate.hover
            class="{{ $statCard }} hover:border-[#8FD6B3]"
        >
            <span class="flex h-9 w-9 flex-none items-center justify-center rounded-xl bg-[#D1FAE5] text-[#047857] sm:h-10 sm:w-10">
                <i class="fa-solid fa-user-check" aria-hidden="true"></i>
            </span>
            <div class="min-w-0 flex-1">
                <div class="truncate text-[11px] font-semibold text-[#5B6478] sm:text-xs">Attendance this month</div>
                <div class="flex items-baseline gap-1.5">
                    <span class="text-2xl font-extrabold leading-tight text-[#0F1B4D]">{{ $statPresent }}</span>
                    <span class="text-xs font-semibold text-[#5B6478]">{{ $statPresent === 1 ? 'day' : 'days' }} present</span>
                </div>
                <div class="mt-0.5 truncate text-[11px] font-medium text-[#5B6478]">
                    {{ $statOff }} {{ $statOff === 1 ? 'day' : 'days' }} off (MC / leave)
                </div>
            </div>
            <i class="fa-solid fa-chevron-right flex-none text-xs text-[#CBD3E3] transition group-hover:text-[#047857]" aria-hidden="true"></i>
        </a>

        <a
            href="/student/calendar"
            wire:navigate.hover
            class="{{ $statCard }} {{ $statOverdue > 0 ? 'border-[#FBCFCB] hover:border-[#F3A5B5]' : 'hover:border-[#FDE68A]' }}"
        >
            <span class="{{ $statOverdue > 0 ? 'bg-[#FFE4E6] text-[#BE123C]' : 'bg-[#FEF3C7] text-[#B45309]' }} flex h-9 w-9 flex-none items-center justify-center rounded-xl sm:h-10 sm:w-10">
                <i class="fa-solid fa-list-check" aria-hidden="true"></i>
            </span>
            <div class="min-w-0 flex-1">
                <div class="truncate text-[11px] font-semibold text-[#5B6478] sm:text-xs">Open tasks</div>
                <div class="flex items-baseline gap-1.5">
                    <span class="text-2xl font-extrabold leading-tight text-[#0F1B4D]">{{ $statOpen }}</span>
                    <span class="text-xs font-semibold text-[#5B6478]">to do</span>
                </div>
                <div class="mt-0.5">
                    @if ($statOverdue > 0)
                        <span class="inline-block whitespace-nowrap rounded-full bg-[#FFE4E6] px-2 py-0.5 text-[11px] font-bold text-[#9F1239]">{{ $statOverdue }} overdue</span>
                    @else
                        <span class="inline-block whitespace-nowrap rounded-full bg-[#D1FAE5] px-2 py-0.5 text-[11px] font-bold text-[#065F46]">Nothing overdue</span>
                    @endif
                </div>
            </div>
            <i class="fa-solid fa-chevron-down flex-none text-xs text-[#CBD3E3] transition group-hover:text-[#B45309]" aria-hidden="true"></i>
        </a>

        <a
            href="/student/messages"
            wire:navigate.hover
            class="{{ $statCard }} {{ $statUnread > 0 ? 'border-[#FBCFCB] hover:border-[#F3A5B5]' : 'hover:border-[#B9A7F5]' }}"
        >
            <span class="{{ $statUnread > 0 ? 'bg-[#FFE4E6] text-[#BE123C]' : 'bg-[#F0EAFF] text-[#6D28D9]' }} flex h-9 w-9 flex-none items-center justify-center rounded-xl sm:h-10 sm:w-10">
                <i class="fa-solid fa-envelope" aria-hidden="true"></i>
            </span>
            <div class="min-w-0 flex-1">
                <div class="truncate text-[11px] font-semibold text-[#5B6478] sm:text-xs">Unread messages</div>
                <div class="flex items-baseline gap-1.5">
                    <span class="text-2xl font-extrabold leading-tight text-[#0F1B4D]">{{ $statUnread }}</span>
                    <span class="text-xs font-semibold text-[#5B6478]">new</span>
                </div>
                <div class="{{ $statUnread > 0 ? 'text-[#BE123C]' : 'text-[#5B6478]' }} mt-0.5 truncate text-[11px] font-medium">
                    {{ $statUnread > 0 ? 'Tap to read and reply' : 'You are all caught up' }}
                </div>
            </div>
            @if ($statUnread > 0)
                <span class="h-2.5 w-2.5 flex-none rounded-full bg-[#BE123C]" aria-label="Unread"></span>
            @else
                <i class="fa-solid fa-chevron-right flex-none text-xs text-[#CBD3E3] transition group-hover:text-[#6D28D9]" aria-hidden="true"></i>
            @endif
        </a>
    </div>

    {{-- Dashboard workspace --}}
    @include('student.dashboard.planner-card')
