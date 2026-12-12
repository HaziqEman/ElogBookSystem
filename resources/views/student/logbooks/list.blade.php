<style>
    [data-attachment-carousel][data-carousel-stack] {
        overflow: visible;
        position: relative;
        z-index: 0;
    }

    [data-attachment-carousel][data-carousel-stack]:hover,
    [data-attachment-carousel][data-carousel-stack]:has(:focus-visible) {
        z-index: 30;
    }

    [data-attachment-carousel][data-carousel-stack]:is(:focus-visible, :has(:focus-visible)) {
        outline: 2px solid #2F5BFF;
        outline-offset: 3px;
    }

    [data-attachment-carousel][data-carousel-stack] [data-carousel-slide] {
        inset: 0;
        pointer-events: none;
        position: absolute;
        transform: translate(0, 0) rotate(0) scale(1);
        visibility: hidden;
    }

    [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-current="true"] {
        pointer-events: auto;
        visibility: visible;
        z-index: 3;
    }

    @media (hover: hover) and (pointer: fine) {
        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide] {
            transition:
                transform 450ms cubic-bezier(.34, 1.56, .64, 1),
                visibility 0s linear 450ms;
        }

        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-position="left"],
        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-position="right"] {
            visibility: visible;
            transition-delay: 0s, 0s;
        }

        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-position="left"] {
            transform: translate(3px, 4px) rotate(-4deg) scale(.96);
            z-index: 1;
        }

        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-position="right"] {
            transform: translate(-3px, 4px) rotate(4deg) scale(.96);
            z-index: 2;
        }

        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide][data-carousel-position="top"] {
            visibility: visible;
            transition-delay: 0s, 0s;
            z-index: 3;
        }

        [data-attachment-carousel][data-carousel-stack]:is(:hover, :has(:focus-visible)) [data-carousel-slide][data-carousel-position="left"] {
            cursor: pointer;
            pointer-events: auto;
            transform: translate(-28px, 3px) rotate(-9deg) scale(.94);
        }

        [data-attachment-carousel][data-carousel-stack]:is(:hover, :has(:focus-visible)) [data-carousel-slide][data-carousel-position="right"] {
            cursor: pointer;
            pointer-events: auto;
            transform: translate(28px, 3px) rotate(9deg) scale(.94);
        }

        [data-attachment-carousel][data-carousel-stack]:is(:hover, :has(:focus-visible)) [data-carousel-slide][data-carousel-position="top"] {
            transform: translateY(-8px) scale(1.02);
        }
    }

    @media (prefers-reduced-motion: reduce) {
        [data-attachment-carousel][data-carousel-stack] [data-carousel-slide],
        [data-logbook-image-dialog-image] {
            transition: none;
            animation: none;
        }
    }

    @keyframes logbook-image-enter-next {
        from {
            opacity: 0;
            transform: translateX(24px);
        }

        to {
            opacity: 1;
            transform: translateX(0);
        }
    }

    @keyframes logbook-image-enter-previous {
        from {
            opacity: 0;
            transform: translateX(-24px);
        }

        to {
            opacity: 1;
            transform: translateX(0);
        }
    }

    [data-logbook-image-dialog-image].logbook-image-enter-next {
        animation: logbook-image-enter-next 180ms ease-out;
    }

    [data-logbook-image-dialog-image].logbook-image-enter-previous {
        animation: logbook-image-enter-previous 180ms ease-out;
    }

    [data-logbook-image-dialog]::backdrop {
        background: rgb(71 85 105 / 0.62);
    }

    [data-logbook-image-dialog] [hidden] {
        display: none !important;
    }
</style>

{{-- NEW ENTRY (opens from "Write entry" and the quick actions) --}}
<details
    id="new-entry"
    x-data="{ isOpen: @js((bool) (($errors->any() && old('description') !== null) || old('description') || old('activity_date'))) }"
    x-bind:open="isOpen"
    x-on:toggle="isOpen = $el.open"
    x-on:logbook-open.window="isOpen = true"
    class="{{ $card }}"
    {{ ($errors->any() && old('description') !== null) || old('description') || old('activity_date') ? 'open' : '' }}
>
    <summary
        class="flex cursor-pointer list-none items-center justify-between gap-3 px-7 py-5 [&::-webkit-details-marker]:hidden"
    >
        <div class="flex items-center gap-3.5">
            <span class="flex h-11 w-11 flex-none items-center justify-center rounded-2xl bg-[#E8EFFF] text-[#1F45D6]"><i class="fa-solid fa-pen-to-square"></i></span>
            <div>
                <h2 class="text-xl font-extrabold">New logbook entry</h2>
                <p class="mt-0.5 text-[13px] text-[#5B6478]">One entry per working day. Pick the day you worked, write the work, and attach a file if you have one.</p>
            </div>
        </div>
        <span
            class="flex h-9 w-9 flex-none items-center justify-center rounded-xl bg-[#E8EFFF] text-[#1F45D6]"
        ><i class="fa-solid fa-chevron-down text-sm"></i></span>
    </summary>

    <form
        id="logbook-form"
        action="/student/logbook/store"
        method="POST"
        enctype="multipart/form-data"
        data-async
        data-first-monday="{{ $firstMondayKey }}"
        data-total-weeks="{{ $planner->totalWeeks() }}"
        data-working-days="{{ $workingDaysCsv }}"
        data-today="{{ $todayKey }}"
        class="space-y-3 border-t border-[#EDF0F7] px-7 pb-6 pt-5"
    >
        @csrf
        <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
                <label class="mb-1 block text-xs font-semibold text-[#334155]">Date of
                    Training</label>
                <input
                    type="date"
                    name="activity_date"
                    value="{{ old('activity_date', $todayKey) }}"
                    @if ($startKey) min="{{ $startKey }}" @endif
                    max="{{ $todayKey }}"
                    class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
                >
            </div>
            @if ($planner->hasStart())
                <div>
                    <label class="mb-1 block text-xs font-semibold text-[#334155]">Week</label>
                    <input
                        type="hidden"
                        name="week_no"
                        value="{{ old('week_no') }}"
                    >
                    <p
                        id="week-hint"
                        class="flex min-h-[42px] items-center rounded-xl bg-[#F7F9FD] px-3 text-sm text-[#5B6478]"
                    >Pick a date and the week is worked out for you.</p>
                </div>
            @else
                <div>
                    <label class="mb-1 block text-xs font-semibold text-[#334155]">Week
                        Number</label>
                    <input
                        type="number"
                        name="week_no"
                        value="{{ old('week_no') }}"
                        class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
                    >
                </div>
            @endif
        </div>
        <p
            id="date-hint"
            class="hidden rounded-xl bg-[#FFEDD5] px-3 py-2 text-xs font-semibold text-[#9A3412]"
        ></p>

        <div data-ai-help-form>
            <label
                for="ai-role"
                class="mb-1 block text-xs font-semibold text-[#334155]"
            >Your role at the company <span class="font-normal text-[#5B6478]">(AI Help uses it to
                    pick the right wording)</span></label>
            <input
                type="text"
                id="ai-role"
                data-ai-role
                maxlength="150"
                value="{{ old('role', $student->internship_role ?? '') }}"
                placeholder="e.g. Junior web developer, Accounts assistant"
                class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
            >
        </div>
        <div data-ai-help-form>
            <label
                for="ai-background"
                class="mb-1 block text-xs font-semibold text-[#334155]"
            >Other background <span class="font-normal text-[#5B6478]">(optional team, programme, or project context)</span></label>
            <input
                type="text"
                id="ai-background"
                data-ai-background
                maxlength="1000"
                placeholder="e.g. IT department, Software Engineering programme"
                class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm focus:border-[#2F5BFF] focus:outline-none"
            >
        </div>

        <div
            data-entry-checker
            x-data="{
                checking: false,
                errorMessage: '',
                results: null,
                draftText: @js(old('description', '')),
                draftFormat: 'numbered',
                splitEntries(text) {
                    const lines = text.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
                    const marker = /^((?:\d+[.)]|[-*•]))\s*(.*)$/;

                    if (lines.length < 2 || !marker.test(lines[0])) {
                        return [{ text: text.trim() }];
                    }

                    const entries = [];
                    for (const line of lines) {
                        const match = line.match(marker);
                        if (match) {
                            entries.push({ text: match[2].trim() });
                        } else if (entries.length) {
                            entries[entries.length - 1].text += ` ${line}`;
                        } else {
                            return [{ text: text.trim() }];
                        }
                    }

                    const parsed = entries.filter((entry) => entry.text);
                    return parsed.length > 1 ? parsed : [{ text: text.trim() }];
                },
                hasStatusConflict(text) {
                    const progressMatch = text.match(/\b(?:the\s+)?(core\s+system|system|project|task|proposal|result|work|it)\s+(?:(?:is|remains)\s+(?:currently\s+|still\s+)?|currently\s+)in\s+progress\b|\b(it|the result)\s+(?:is\s+)?still\s+in\s+progress\b|\bstill\s+in\s+progress\b|\bongoing\b/i);
                    const finishedMatch = text.match(/\b(?:i|we)\s+(?:have\s+)?(?:finish(?:ed)?|complete(?:d)?)\s+(?:(?:the|my|this)\s+)?(core\s+system|system|project|task|proposal|result|work|it)\b/i);
                    const finished = finishedMatch
                        || /\b(?:i|we)\s+(?:have\s+)?(?:finish(?:ed)?|complete(?:d)?)\b|\b(?:finish(?:ed)?|complete(?:d)?)\s+(?:the\s+|my\s+|this\s+)?(?:system|project|task)\b|\b(?:system|project|task)\s+(?:is|was)\s+(?:finished|complete|completed)\b/i.test(text);

                    if (!progressMatch || !finished) return false;

                    const progressScope = (progressMatch[1] || progressMatch[2] || '').toLowerCase();
                    const finishedScope = finishedMatch && finishedMatch[1].toLowerCase();
                    if (!progressScope || !finishedScope) return true;

                    const normalizeScope = (scope) => scope.replace(/^core\s+/, '');
                    const broadScopes = ['it', 'result', 'work'];

                    return normalizeScope(progressScope) === normalizeScope(finishedScope)
                        || broadScopes.includes(progressScope);
                },
                hasAnyStatusConflict() {
                    return this.splitEntries(this.draftText)
                        .some((entry) => this.hasStatusConflict(entry.text));
                },
                chooseTaskStatus(result, status) {
                    result.statusChoice = status;
                    result.statusFollowUp = status === 'in_progress'
                        ? 'What part are you working on now?'
                        : 'What happened after you presented or completed it?';
                    result.statusStarter = status === 'in_progress'
                        ? 'I presented [the proposal or system] to [person] using [tool, if any]. It is still in progress, and I am working on [unfinished part]. I learned [lesson, if applicable].'
                        : 'I completed [the system] and presented it to [person] using [tool, if any]. The result was [actual outcome or feedback]. I learned [lesson, if applicable].';
                },
                async requestCheck(text) {
                    const response = await fetch(@js(route('logbook.check')), {
                        method: 'POST',
                        credentials: 'same-origin',
                        headers: {
                            'Content-Type': 'application/json',
                            'Accept': 'application/json',
                            'X-CSRF-TOKEN': @js(csrf_token()),
                        },
                        body: JSON.stringify({ text }),
                    });

                    if (response.status === 401 || response.status === 419) {
                        const error = new Error('Your session expired. Reload the page and try again.');
                        error.status = response.status;
                        throw error;
                    }

                    let data;
                    try {
                        data = await response.json();
                    } catch {
                        throw new Error('The entry checker returned an invalid response.');
                    }

                    if (!response.ok) {
                        const validationMessage = data.errors && data.errors.text && data.errors.text[0];
                        throw new Error(validationMessage || data.message || 'Unable to check this entry.');
                    }

                    if (data.error) {
                        throw new Error('The entry checker is unavailable right now. Please try again later.');
                    }

                    if (!Array.isArray(data.suggestions) || data.suggestions.some((suggestion) => typeof suggestion !== 'string')) {
                        throw new Error('The entry checker returned an unexpected response.');
                    }

                    return data;
                },
                async checkEntry() {
                    const text = this.$refs.draft.value.trim();
                    this.results = null;
                    this.errorMessage = '';

                    if (!text) {
                        this.errorMessage = 'Write a short description before checking it.';
                        this.$refs.draft.focus();
                        return;
                    }

                    if (text.length > 5000) {
                        this.errorMessage = 'The checker supports entries up to 5,000 characters.';
                        this.$refs.draft.focus();
                        return;
                    }

                    const entries = this.splitEntries(text);
                    if (entries.length > 10) {
                        this.errorMessage = 'Check up to 10 numbered or bulleted tasks at a time.';
                        return;
                    }

                    this.checking = true;
                    try {
                        const results = [];
                        for (const entry of entries) {
                            try {
                                const data = await this.requestCheck(entry.text);
                                const statusConflict = this.hasStatusConflict(entry.text);
                                results.push({
                                    text: entry.text,
                                    acknowledged: typeof data.acknowledged === 'string' ? data.acknowledged : null,
                                    suggestions: statusConflict
                                        ? data.suggestions.filter((suggestion) => !/\bfinish(?:ed)?\b.*\bstill in progress\b/i.test(suggestion))
                                        : data.suggestions,
                                    errorMessage: '',
                                    statusConflict,
                                    statusChoice: '',
                                });
                            } catch (error) {
                                if (error && (error.status === 401 || error.status === 419)) {
                                    throw error;
                                }
                                results.push({
                                    text: entry.text,
                                    acknowledged: null,
                                    suggestions: [],
                                    errorMessage: error instanceof Error
                                        ? error.message
                                        : 'Unable to check this task. Please try again.',
                                    statusConflict: this.hasStatusConflict(entry.text),
                                    statusChoice: '',
                                });
                            }
                        }
                        this.results = results;
                    } catch (error) {
                        this.errorMessage = error instanceof Error
                            ? error.message
                            : 'Unable to check this entry. Please try again.';
                    } finally {
                        this.checking = false;
                    }
                },
            }"
        >
            <label
                for="description-field"
                class="mb-1 block text-xs font-semibold text-[#334155]"
            >Activity Description <span class="text-red-600">*</span></label>
            <div class="mb-2 flex flex-wrap items-center justify-between gap-2">
                <span class="text-[11px] text-[#5B6478]">Numbered or bulleted tasks are checked separately (up to 10).</span>
                <div class="flex flex-wrap gap-2">
                    <button
                        type="button"
                        id="ai-help-btn"
                        data-ai-help-button
                        x-bind:disabled="hasAnyStatusConflict()"
                        x-bind:title="hasAnyStatusConflict() ? 'Resolve the conflicting completion status before asking AI Help.' : ''"
                        class="shrink-0 rounded-lg border border-[#D3E0FF] bg-[#E8EFFF] px-3 py-1.5 text-xs font-bold text-[#1F45D6] transition hover:bg-[#D3E0FF] disabled:cursor-not-allowed disabled:opacity-60"
                    >
                        <i class="fa-solid fa-wand-magic-sparkles"></i> <span
                            id="ai-help-label"
                            data-ai-help-label
                        >AI Help</span>
                    </button>
                    <button
                        type="button"
                        data-guided-entry-open
                        aria-haspopup="dialog"
                        class="shrink-0 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 transition hover:bg-slate-50"
                    >
                        <i class="fa-solid fa-list-check" aria-hidden="true"></i> Guided entry
                    </button>
                    <button
                        type="button"
                        x-on:click="checkEntry()"
                        x-bind:disabled="checking"
                        x-bind:aria-busy="checking"
                        aria-controls="entry-check-result"
                        class="shrink-0 rounded-lg border border-[#DCDDFE] bg-[#E9E9FE] px-3 py-1.5 text-xs font-bold text-[#6366F1] transition hover:brightness-95 disabled:cursor-not-allowed disabled:opacity-60"
                    >
                        <i class="fa-solid fa-clipboard-check" aria-hidden="true"></i>
                        <span x-text="checking ? 'Checking...' : 'Check entry'">Check entry</span>
                    </button>
                </div>
            </div>
            <textarea
                id="description-field"
                data-ai-description
                data-task-attachment-description
                x-ref="draft"
                x-model="draftText"
                rows="5"
                name="description"
                placeholder="Detail tasks performed..."
                class="{{ $errors->has('description') ? 'border-red-400 focus:border-red-500' : 'border-[#CBD3E3] focus:border-[#2F5BFF]' }} w-full rounded-xl border p-2.5 text-sm focus:outline-none"
            >{{ old('description') }}</textarea>
            <fieldset
                x-show="splitEntries(draftText).length > 1"
                class="mt-2 rounded-xl border border-[#E3E8F2] bg-[#F8FAFC] p-3"
            >
                <legend class="px-1 text-xs font-bold text-[#334155]">How should AI Help organize these tasks?</legend>
                <div class="mt-1 flex flex-wrap gap-x-5 gap-y-2 text-xs text-[#475569]">
                    <label class="inline-flex items-center gap-2">
                        <input
                            type="radio"
                            value="numbered"
                            data-ai-format
                            x-model="draftFormat"
                            class="text-[#2F5BFF] focus:ring-[#2F5BFF]"
                        >
                        Keep numbered tasks (recommended)
                    </label>
                    <label class="inline-flex items-center gap-2">
                        <input
                            type="radio"
                            value="paragraph"
                            data-ai-format
                            x-model="draftFormat"
                            class="text-[#2F5BFF] focus:ring-[#2F5BFF]"
                        >
                        Combine into one paragraph
                    </label>
                </div>
            </fieldset>
            <p class="mt-1.5 text-xs text-[#5B6478]">
                Try one task per numbered or bulleted line. Optional format:
                “I [action] [task]. I used [tool, if any]. The result is [status].
                I learned [lesson, if applicable].” Only include details that are true.
            </p>
            <p
                id="description-error"
                class="{{ $errors->has('description') ? '' : 'hidden ' }}mt-1.5 text-xs font-semibold text-red-600"
            >{{ $errors->first('description') }}</p>
            <p
                id="ai-help-status"
                data-ai-help-status
                class="mt-2 text-xs text-[#5B6478]"
            ></p>
            <div
                data-ai-preview
                class="mt-2 hidden rounded-xl border border-[#C7D2FE] bg-[#F8FAFC] p-3"
                aria-live="polite"
            >
                <p class="mb-1 text-xs font-bold text-[#334155]">Review AI draft</p>
                <p data-ai-preview-text class="whitespace-pre-wrap text-sm text-[#475569]"></p>
                <div class="mt-3 flex flex-wrap gap-2">
                    <button
                        type="button"
                        data-ai-apply
                        class="rounded-lg bg-[#2F5BFF] px-3 py-1.5 text-xs font-bold text-white hover:bg-[#2448D8]"
                    >Use this draft</button>
                    <button
                        type="button"
                        data-ai-dismiss
                        class="rounded-lg border border-[#CBD3E3] bg-white px-3 py-1.5 text-xs font-bold text-[#334155] hover:bg-slate-50"
                    >Keep my original</button>
                </div>
            </div>
            @include('student.logbooks._guided-entry-dialog', ['guidedEntryPrefix' => 'new'])
            <div
                id="entry-check-result"
                x-show="errorMessage || results !== null"
                x-cloak
                aria-live="polite"
                class="mt-2 rounded-xl border border-[#E3E8F2] bg-[#F8FAFC] p-3"
            >
                <p
                    x-show="errorMessage"
                    x-text="errorMessage"
                    role="alert"
                    class="text-xs font-semibold text-rose-700"
                ></p>
                <template x-for="(result, index) in (results || [])" :key="index">
                    <section
                        data-entry-check-item
                        x-bind:data-entry-text="result.text"
                        class="border-t border-[#E3E8F2] py-2 first:border-t-0 first:pt-0 last:pb-0"
                    >
                        <h3
                            x-show="results.length > 1"
                            x-text="`Task ${index + 1}`"
                            class="mb-1 text-xs font-bold text-[#334155]"
                        ></h3>
                        <p
                            x-show="results.length > 1"
                            x-text="result.text"
                            class="mb-2 whitespace-pre-wrap text-xs text-[#475569]"
                        ></p>
                        <p
                            x-show="result.errorMessage"
                            x-text="result.errorMessage"
                            role="alert"
                            class="text-xs font-semibold text-rose-700"
                        ></p>
                        <div
                            x-show="result.statusConflict"
                            class="my-2 rounded-lg border border-amber-200 bg-amber-50 p-2"
                        >
                            <p class="text-xs font-semibold text-amber-900">
                                Your draft mentions both an in-progress and a finished status. Which is correct?
                            </p>
                            <div class="mt-2 flex flex-wrap gap-2">
                                <button
                                    type="button"
                                    x-on:click="chooseTaskStatus(result, 'in_progress')"
                                    class="rounded-lg border border-amber-300 bg-white px-2.5 py-1 text-[11px] font-semibold text-amber-900 hover:bg-amber-100"
                                >Still in progress</button>
                                <button
                                    type="button"
                                    x-on:click="chooseTaskStatus(result, 'finished')"
                                    class="rounded-lg border border-amber-300 bg-white px-2.5 py-1 text-[11px] font-semibold text-amber-900 hover:bg-amber-100"
                                >Finished</button>
                            </div>
                            <div x-show="result.statusChoice" class="mt-2 text-xs text-amber-950">
                                <p x-text="result.statusFollowUp" class="font-semibold"></p>
                                <p class="mt-1">Starter to edit:</p>
                                <p x-text="result.statusStarter" class="mt-1 rounded bg-white p-2"></p>
                                <p class="mt-1">Replace the brackets with true details, update your draft, then check it again. Your text has not been changed.</p>
                            </div>
                        </div>
                        <p
                            x-show="result.acknowledged"
                            x-text="result.acknowledged"
                            class="mb-1 text-xs font-semibold text-[#334155]"
                        ></p>
                        <div x-show="result.suggestions.length">
                            <p class="mb-1 text-xs font-bold text-[#334155]">Suggestions</p>
                            <ul class="list-inside list-disc space-y-1 text-xs text-[#475569]">
                                <template x-for="(suggestion, suggestionIndex) in result.suggestions" :key="suggestionIndex">
                                    <li x-text="suggestion"></li>
                                </template>
                            </ul>
                        </div>
                        <p
                            x-show="!result.errorMessage && !result.suggestions.length"
                            class="text-xs font-medium text-[#475569]"
                        >No suggestions needed for this task.</p>
                        <div x-show="results.length > 1" class="mt-2">
                            <button
                                type="button"
                                data-ai-help-button
                                x-bind:disabled="result.statusConflict"
                                x-bind:title="result.statusConflict ? 'Edit the draft to resolve the status conflict, then check again.' : ''"
                                class="rounded-lg border border-[#D3E0FF] bg-[#E8EFFF] px-2.5 py-1 text-[11px] font-bold text-[#1F45D6] transition hover:bg-[#D3E0FF] disabled:cursor-not-allowed disabled:opacity-60"
                            >
                                <i class="fa-solid fa-wand-magic-sparkles" aria-hidden="true"></i>
                                <span data-ai-help-label>Polish this task with AI</span>
                            </button>
                            <p data-ai-item-status class="mt-1 text-[11px] text-[#5B6478]"></p>
                            <div data-ai-polished-box class="mt-2 hidden rounded-lg border border-[#D3E0FF] bg-white p-2">
                                <p class="mb-1 text-[11px] font-bold text-[#334155]">Optional polished sentence</p>
                                <p data-ai-polished-text class="whitespace-pre-wrap text-xs text-[#475569]"></p>
                            </div>
                        </div>
                    </section>
                </template>
            </div>
        </div>
        <div
            data-task-attachment-list
            class="hidden rounded-xl border border-[#E3E8F2] bg-[#F8FAFC] p-3"
        >
            <p class="mb-2 text-xs text-[#5B6478]">
                Add photos beside a numbered task to place them under that task in the exported PDF.
                Use the attachment picker below for photos that should appear together at the end.
            </p>
            <p data-task-attachment-warning class="hidden mb-2 text-xs font-semibold text-amber-700"></p>
            <div data-task-attachment-groups class="space-y-2"></div>
        </div>
        <div>
            <label class="mb-1 block text-xs font-semibold text-[#334155]">Bottom attachments (appear after all task text; up to 5 files total including task photos, max 10 MB each)</label>
            <div data-logbook-attachment-group>
                <input
                    type="file"
                    name="attachments[]"
                    data-ai-file
                    data-logbook-attachment-input
                    multiple
                    accept="image/jpeg,image/png,image/webp,application/pdf"
                    class="w-full rounded-xl border border-[#CBD3E3] p-2.5 text-sm file:mr-3 file:rounded file:border-0 file:bg-[#E8EFFF] file:px-3 file:py-2 file:text-sm file:font-bold file:text-[#1F45D6]"
                >
                <div data-logbook-attachment-preview-section class="mt-2 hidden">
                    <div data-logbook-attachment-previews class="flex flex-wrap gap-2"></div>
                </div>
                <p data-logbook-attachment-error class="mt-1 hidden text-xs font-semibold text-rose-600" role="alert"></p>
            </div>
        </div>
        <div
            id="ai-read-file-box"
            data-ai-read-file-box
            class="hidden"
        >
            <label
                class="flex cursor-pointer items-start gap-2.5 rounded-xl border border-[#E3E8F2] bg-[#FCFDFF] p-3 text-xs text-[#334155]"
            >
                <input
                    type="checkbox"
                    id="ai-read-file"
                    data-ai-read-file
                    class="mt-0.5 h-4 w-4"
                >
                <span                ><strong>Let AI Help read my attached photos/files</strong> (up to 5 photos or PDFs) when it writes the
                    draft. Every attachment is sent to Google's Gemini service, so do not use documents with
                    confidential company information. Review every generated sentence; Gemini is only a drafting aid.</span>
            </label>
        </div>
        <button
            id="submit-entry-btn"
            type="submit"
            class="w-full rounded-xl bg-[#2F5BFF] p-3 text-sm font-bold text-white shadow-sm transition hover:bg-[#1F45D6] disabled:cursor-not-allowed disabled:opacity-60"
        >Submit Entry</button>
    </form>
</details>

{{-- LOGBOOK BY WEEK --}}
<section
    id="logbook-week"
    data-live
    data-selected-week="{{ $selected['number'] ?? '' }}"
    class="{{ $card }} px-7 py-6"
>
    <div class="mb-3 flex flex-wrap items-start justify-between gap-3">
        <div>
            <h2 class="text-xl font-extrabold">Logbook by week</h2>
            <div class="mt-0.5 text-[13px] text-[#5B6478]">
                @if ($planner->hasStart())
                    Week {{ max(1, min($planner->totalWeeks(), $currentWeek)) }} of
                    {{ $planner->totalWeeks() }} &middot; one entry per working day &middot; each
                    week is sent to your supervisor when it ends
                @endif
            </div>
        </div>
        <button
            type="button"
            onclick="openUniversityModal()"
            class="inline-flex min-h-9 items-center gap-2 rounded-xl border border-[#CBD3E3] bg-white px-3 text-sm font-bold text-[#1F45D6] transition hover:bg-[#F3F5FC]"
        >
            <i class="fa-solid fa-file-pdf"></i> Export PDF
        </button>
    </div>

    @if (!$planner->hasStart())
        <div
            class="rounded-2xl border border-dashed border-[#C3CCEA] bg-[#F5F7FF] px-5 py-8 text-center text-sm text-[#5B6478]">
            <i class="fa-regular fa-calendar mb-2 block text-3xl text-[#94A3B8]"></i>
            Your internship dates have not been set yet. Please ask your administrator to set your
            start date and working days. Your weeks will appear here once they are set.
        </div>

        @if ($fullLogbookPage ?? false)
            <div class="mt-5">
                @include('student.logbooks.search')
            </div>
        @endif
    @else
        <div
            class="mb-4 flex flex-wrap items-center gap-x-5 gap-y-1 rounded-2xl border border-[#E3E8F2] bg-[#FCFDFF] px-4 py-3 text-sm text-[#334155]">
            <span><i class="fa-regular fa-calendar mr-1.5 text-[#1F45D6]"></i> Starts
                <strong>{{ $planner->start()->format('d M Y') }}</strong></span>
            <span><i class="fa-solid fa-calendar-week mr-1.5 text-[#1F45D6]"></i>
                <strong>{{ $planner->workingDaysLabel() }}</strong></span>
            <span>{{ $planner->totalWeeks() }} weeks</span>
        </div>
    @endif

    @if ($planner->hasStart() && $selected)
        <div class="flex flex-wrap gap-2">
            @foreach ($weeks as $week)
                <a
                    href="{{ $fullLogbookPage ?? false ? request()->fullUrlWithQuery(['week' => $week['number']]) . '#logbook-week' : '/student/dashboard?week=' . $week['number'] . '#logbook-week' }}"
                    @if ($fullLogbookPage ?? false) data-live-nav @endif
                    @unless ($fullLogbookPage ?? false) wire:navigate.hover @endunless
                    title="{{ $statusText[$week['status']] }}"
                    class="{{ $chipClass[$week['status']] }} {{ $week['number'] === $selected['number'] ? 'ring-2 ring-[#2F5BFF] ring-offset-2' : '' }} flex min-h-[42px] min-w-[52px] items-center justify-center rounded-full px-3 text-sm font-extrabold transition hover:-translate-y-0.5 hover:shadow-sm"
                >W{{ $week['number'] }}</a>
            @endforeach
        </div>

        {{-- My working days boxes are below. You can change them at any time, and the new schedule will apply to future weeks. --}}
        <form
            id="schedule-bar"
            method="POST"
            action="/student/dashboard/working-days"
            data-async
            data-saved="{{ implode(',', $planner->workingDays()) }}"
            class="mb-5 mt-4 rounded-2xl border border-[#E3E8F2] bg-[#F7F9FD] p-4"
        >
            @csrf
            <div class="mb-3 flex flex-wrap items-center justify-between gap-x-4 gap-y-1">
                <p class="text-xs font-extrabold uppercase tracking-wider text-[#5B6478]"><i
                        class="fa-regular fa-calendar mr-1 text-[#1F45D6]"
                    ></i> My working days</p>
                <span
                    id="schedule-count"
                    class="text-xs font-semibold text-[#334155]"
                >{{ count($planner->workingDays()) }}
                    {{ count($planner->workingDays()) === 1 ? 'day' : 'days' }} a week</span>
            </div>

            <div
                class="grid grid-cols-7 gap-2"
                role="group"
                aria-label="Working days"
            >
                @foreach (\App\Services\WeekPlanner::DAY_NAMES as $number => $name)
                    <button
                        type="button"
                        data-working-day="{{ $number }}"
                        aria-pressed="{{ in_array($number, $planner->workingDays(), true) ? 'true' : 'false' }}"
                        title="{{ $number >= 6 ? ($number === 6 ? 'Saturday' : 'Sunday') . ' counts as day ' . $number . ' of your week' : '' }}"
                        class="{{ in_array($number, $planner->workingDays(), true) ? 'border-[#2F5BFF] bg-[#E8EFFF] text-[#1F45D6]' : 'border-[#CBD3E3] bg-white text-[#334155] hover:border-[#9DB4FF]' }} min-h-[44px] w-full rounded-xl border-2 text-sm font-extrabold transition focus-visible:ring-2 focus-visible:ring-[#2F5BFF]/40 sm:min-h-[48px]"
                    >{{ $name }}</button>
                @endforeach
            </div>

            <div class="mt-3 flex flex-wrap items-center justify-between gap-x-4 gap-y-2">
                <p class="min-w-0 flex-[1_1_260px] text-[11px] leading-relaxed text-[#5B6478]">Tap
                    a day to switch it on or off. Saturday and Sunday count as day 6 and day 7, so
                    your list below can show up to 7 days. Changes start today; days that already
                    passed keep their old schedule.</p>
                <button
                    id="schedule-save"
                    type="button"
                    disabled
                    class="min-h-10 rounded-xl bg-[#2F5BFF] px-6 text-sm font-bold text-white transition hover:bg-[#1F45D6] disabled:cursor-not-allowed disabled:opacity-40"
                >Save</button>
            </div>
            <p
                id="schedule-message"
                class="mt-2 hidden text-xs font-semibold text-[#BE123C]"
                role="status"
                aria-live="polite"
            ></p>
        </form>

        {{-- Search, filters and matching entries (full logbook page only). The week view stays below. --}}
        @if ($fullLogbookPage ?? false)
            @include('student.logbooks.search')
        @endif

        @if ($selected['status'] === 'locked')
            <div
                class="flex flex-col items-center gap-3 rounded-[20px] border border-dashed border-[#C3CCEA] bg-[#F5F7FF] px-6 py-12 text-center">
                <span
                    class="flex h-16 w-16 items-center justify-center rounded-full bg-white text-2xl text-[#94A3B8]"
                ><i class="fa-solid fa-lock"></i></span>
                <p class="text-lg font-extrabold">Week {{ $selected['number'] }} opens on
                    {{ $selected['start']->format('l, d F Y') }}</p>
                <p class="text-sm text-[#5B6478]">You can write entries for it once the week
                    starts.</p>
            </div>
        @else
            <div class="mb-4 flex flex-wrap items-center justify-between gap-x-6 gap-y-3">
                <div class="min-w-0 flex-[1_1_320px]">
                    <div class="flex flex-wrap items-center gap-2.5">
                        <h3 class="text-2xl font-extrabold">Week {{ $selected['number'] }}</h3>
                        @if ($selected['is_current'])
                            <span
                                class="rounded-full bg-[#E8EFFF] px-2.5 py-1 text-xs font-bold text-[#1F45D6]"
                            >Current week</span>
                        @endif
                        @if (!in_array($selected['status'], ['current', 'locked'], true))
                            <span
                                class="{{ $chipClass[$selected['status']] }} rounded-full px-2.5 py-1 text-xs font-bold"
                            >{{ $statusText[$selected['status']] }}</span>
                        @endif
                    </div>
                    <p class="mt-1 text-[13px] text-[#5B6478]">
                        {{ $selected['start']->format('d M') }} to
                        {{ $selected['end']->format('d M Y') }}</p>
                </div>

                <div class="min-w-[220px] flex-[1_1_240px]">
                    <div class="flex items-center justify-between text-[13px] font-semibold">
                        <span>
                            @if ($selected['required'] > 0)
                                {{ $selected['done'] }} of {{ $selected['required'] }} days
                                complete
                            @else
                                No entry needed this week
                            @endif
                        </span>
                        <span class="text-[#5B6478]">{{ $selected['percent'] }}%</span>
                    </div>
                    <div class="mt-1.5 h-2 overflow-hidden rounded-[5px] bg-[#E3E8F2]">
                        <div
                            class="h-full rounded-[5px] bg-[#2F5BFF]"
                            style="width:{{ $selected['percent'] }}%"
                        ></div>
                    </div>
                </div>

                <div class="flex flex-wrap gap-2">
                    <span
                        class="{{ $pill($selected['supervisor']) }} rounded-full px-3 py-1 text-xs font-bold"
                    >Supervisor: {{ $selected['supervisor'] }}</span>
                </div>
            </div>

            @if ($selected['is_current'] && $selected['last_working'])
                <p class="mb-4 text-[13px] text-[#5B6478]">This week is sent to your supervisor
                    automatically after {{ $selected['last_working']->format('l, d M') }}. Days
                    with no entry are shown to them as missing.</p>
            @endif

            <div class="space-y-3.5">
                @foreach ($selected['days'] as $day)
                    @php
                        $date = $day['date'];
                        $dayEntries = $day['entries'];
                        $entry = $dayEntries->last();
                        $file = $entry ? $entry->attachments->first() : null;
                        $moreFiles = $entry ? max($entry->attachments->count() - 1, 0) : 0;
                        $attendanceRow = $day['attendance'];
                        $offType = $attendanceRow ? $attendanceRow->dayOffLabel() : '';
                        $offChip =
                            $offType === 'MC'
                                ? 'bg-[#FFE4E6] text-[#9F1239]'
                                : ($offType === 'Public holiday'
                                    ? 'bg-[#E0E7FF] text-[#3730A3]'
                                    : 'bg-[#FEF3C7] text-[#7C2D12]');
                        $isToday = $day['state'] === 'today';
                        $accent = match ($day['state']) {
                            'done' => 'border-l-[5px] border-l-[#34D399]',
                            'missing' => 'border-l-[5px] border-l-[#FB7185]',
                            'dayoff' => 'border-l-[5px] border-l-[#FBBF24]',
                            default => '',
                        };
                        $rowClass = ($isToday
                            ? 'border-2 border-[#2F5BFF] bg-blue-50/40'
                            : ($day['state'] === 'upcoming' ? 'border border-[#E7ECF6] bg-[#F7F9FD]' : 'border border-[#E7ECF6] bg-white')) . ' ' . $accent;
                    @endphp
                    <article
                        class="{{ $rowClass }} flex flex-wrap items-start gap-5 rounded-2xl p-4 transition hover:shadow-md sm:p-5"
                    >
                        <div class="w-16 flex-none rounded-2xl bg-slate-50 py-2 text-center ring-1 ring-slate-100">
                            <div class="text-xs font-extrabold tracking-wider text-[#5B6478]">
                                {{ strtoupper($date->format('D')) }}</div>
                            <div class="text-[28px] font-extrabold leading-none">
                                {{ $date->format('d') }}</div>
                            @if ($date->isoWeekday() >= 6)
                                <div
                                    class="mx-auto mt-1 w-fit rounded bg-[#FEF3C7] px-1.5 text-[10px] font-extrabold text-[#7C2D12]">
                                    Day {{ $date->isoWeekday() }}</div>
                            @endif
                        </div>

                        @if ($day['state'] === 'done')
                            @if ($entry->attachments->count() > 1)
                                <div
                                    data-attachment-carousel
                                    data-carousel-stack
                                    data-carousel-current-index="0"
                                    role="group"
                                    tabindex="0"
                                    class="relative h-[150px] w-full shrink-0 rounded-2xl sm:w-[210px]"
                                    aria-label="Logbook attachments"
                                >
                                    @foreach ($entry->attachments as $attachedFile)
                                        <div
                                            data-carousel-slide
                                            data-carousel-index="{{ $loop->index }}"
                                            data-carousel-current="{{ $loop->first ? 'true' : 'false' }}"
                                            data-carousel-position="{{ $loop->first ? 'top' : ($loop->iteration === 2 ? 'right' : ($loop->last ? 'left' : 'hidden')) }}"
                                            aria-hidden="{{ $loop->first ? 'false' : 'true' }}"
                                            class="absolute inset-0"
                                        >
                                            @include('student.logbooks.file-preview', [
                                                'file' => $attachedFile,
                                            ])
                                        </div>
                                    @endforeach
                                    <button
                                        type="button"
                                        data-carousel-step="-1"
                                        aria-label="Show previous attachment"
                                        class="absolute left-2 top-1/2 z-50 flex h-8 w-8 -translate-y-1/2 items-center justify-center rounded-full border border-slate-300/80 bg-slate-200/95 text-slate-600 shadow-md backdrop-blur-sm transition-[background-color,color,transform,box-shadow] duration-200 hover:scale-105 hover:bg-slate-100 hover:text-slate-800 active:scale-95 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-500"
                                    ><i
                                            class="fa-solid fa-chevron-left"
                                            aria-hidden="true"
                                        ></i></button>
                                    <span
                                        data-carousel-count
                                        class="absolute bottom-2 left-1/2 z-50 -translate-x-1/2 rounded-full border border-slate-300/80 bg-slate-200/95 px-2.5 py-1 text-[11px] font-bold text-slate-700 shadow-sm"
                                    >1 / {{ $entry->attachments->count() }}</span>
                                    <button
                                        type="button"
                                        data-carousel-step="1"
                                        aria-label="Show next attachment"
                                        class="absolute right-2 top-1/2 z-50 flex h-8 w-8 -translate-y-1/2 items-center justify-center rounded-full border border-slate-300/80 bg-slate-200/95 text-slate-600 shadow-md backdrop-blur-sm transition-[background-color,color,transform,box-shadow] duration-200 hover:scale-105 hover:bg-slate-100 hover:text-slate-800 active:scale-95 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-500"
                                    ><i
                                            class="fa-solid fa-chevron-right"
                                            aria-hidden="true"
                                        ></i></button>
                                </div>
                            @else
                                @include('student.logbooks.file-preview', [
                                    'file' => $file,
                                ])
                            @endif
                        @elseif($day['state'] === 'dayoff')
                            @if ($attendanceRow->hasMc())
                                @include('student.logbooks.file-preview', [
                                    'file' => $attendanceRow->mcAttachment(),
                                ])
                            @else
                                <div
                                    class="flex h-[150px] w-full shrink-0 items-center justify-center rounded-2xl bg-white/70 text-4xl text-[#94A3B8] sm:w-[210px]">
                                    <i
                                        class="fa-solid {{ $attendanceRow->dayOffLabel() === 'Public holiday' ? 'fa-flag' : 'fa-umbrella-beach' }}"></i>
                                </div>
                            @endif
                        @elseif($day['state'] === 'upcoming')
                            <div
                                class="flex h-[150px] w-full shrink-0 flex-col items-center justify-center gap-2 rounded-2xl border-2 border-dashed border-[#D5DBEA] bg-white/60 text-[#94A3B8] sm:w-[210px]">
                                <i class="fa-solid fa-lock text-3xl"></i>
                                <span class="text-xs font-bold">Not open yet</span>
                            </div>
                        @else
                            @include('student.logbooks.file-preview', ['file' => null])
                        @endif

                        <div class="flex min-w-0 flex-[1_1_300px] flex-col gap-2">
                            @if ($day['state'] === 'done')
                                <div class="flex flex-wrap items-center justify-between gap-2">
                                    <div class="flex flex-wrap items-center gap-2">
                                        <span
                                            class="rounded-full bg-[#D1FAE5] px-2.5 py-1 text-xs font-bold text-[#065F46]"
                                        >Done</span>
                                        @if ($day['wfh'])
                                            <span
                                                class="rounded-full bg-[#E8EFFF] px-2.5 py-1 text-xs font-bold text-[#1F45D6]"
                                            ><i class="fa-solid fa-house"></i> Work from
                                                home</span>
                                        @endif
                                        @if ($day['extra'])
                                            <span
                                                class="rounded-full bg-[#FEF3C7] px-2.5 py-1 text-xs font-bold text-[#7C2D12]"
                                            >Extra day</span>
                                        @endif
                                    </div>
                                    @if ($entry->isEditableByStudent())
                                        <div class="flex items-center gap-2">
                                            <a
                                                href="/student/logbook/edit/{{ $entry->logbook_id }}?week={{ $selected['number'] ?? request('week', 1) }}"
                                                data-edit-entry
                                                data-no-ajax
                                                aria-label="{{ $entry->needsRevision() ? 'Revise entry' : 'Edit entry' }}"
                                                title="{{ $entry->needsRevision() ? 'Revise entry' : 'Edit entry' }}"
                                                class="{{ $entry->needsRevision() ? 'border-[#BE123C] bg-[#BE123C] text-white hover:bg-[#9F1239]' : 'border-[#E3E8F2] bg-white text-[#334155] hover:bg-[#F3F5FC]' }} flex h-[38px] w-[38px] items-center justify-center rounded-[11px] border transition"
                                            ><i class="fa-solid fa-pen text-sm"></i></a>
                                            <form
                                                method="POST"
                                                action="{{ route('student.logbook.destroy', $entry->logbook_id) }}"
                                                data-async
                                                onsubmit="return confirm('Delete this logbook entry and its attachments? This cannot be undone.');"
                                            >
                                                @csrf
                                                @method('DELETE')
                                                <button
                                                    type="submit"
                                                    aria-label="Delete logbook entry"
                                                    title="Delete logbook entry"
                                                    class="flex h-[38px] w-[38px] items-center justify-center rounded-[11px] border border-[#FECACA] bg-white text-[#BE123C] transition hover:bg-[#FFF1F2]"
                                                ><i class="fa-solid fa-trash text-sm"></i></button>
                                            </form>
                                        </div>
                                    @else
                                        <span
                                            title="Validated by your supervisor, so it is locked"
                                            class="flex h-[38px] w-[38px] items-center justify-center rounded-[11px] border border-[#E3E8F2] bg-[#F7F9FD] text-[#94A3B8]"
                                        ><i class="fa-solid fa-lock text-sm"></i></span>
                                    @endif
                                </div>

                                <p
                                    class="line-clamp-3 break-words text-sm leading-relaxed text-[#334155]">
                                    {{ $entry->description }}</p>

                                <div class="mt-auto flex flex-wrap items-center gap-2">
                                    @if ($file)
                                        <a
                                            href="{{ $file->url }}"
                                            target="_blank"
                                            rel="noopener"
                                            title="{{ $file->file_name }}"
                                            class="flex min-h-8 max-w-[260px] items-center gap-1.5 rounded-[9px] bg-[#EEF2FB] px-2.5 text-xs font-medium text-[#1E293B] transition hover:bg-[#E1E8F8]"
                                        >
                                            <i class="fa-solid fa-paperclip text-[#94A3B8]"></i>
                                            <span class="truncate">{{ $file->file_name }}</span>
                                        </a>
                                        <a
                                            href="{{ $file->url }}"
                                            target="_blank"
                                            rel="noopener"
                                            class="flex min-h-8 items-center rounded-[9px] border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#1F45D6] transition hover:bg-[#F3F5FC]"
                                        >Open file</a>
                                        @if ($moreFiles > 0)
                                            <span
                                                class="text-xs text-[#5B6478]">+{{ $moreFiles }}
                                                more</span>
                                        @endif
                                    @elseif($entry->isEditableByStudent())
                                        <a
                                            href="/student/logbook/edit/{{ $entry->logbook_id }}?week={{ $selected['number'] ?? request('week', 1) }}"
                                            data-edit-entry
                                            data-no-ajax
                                            class="flex min-h-8 items-center gap-1.5 rounded-[9px] border border-dashed border-[#9DB4FF] bg-[#F5F7FF] px-3 text-xs font-bold text-[#1F45D6] transition hover:bg-[#E8EFFF]"
                                        ><i class="fa-solid fa-plus"></i> Add a file</a>
                                    @endif

                                    @if ($supervisorAssigned)
                                        <span
                                            class="{{ $pill($entry->supervisor_status ?? \App\Models\Logbook::SUPERVISOR_STATUS_PENDING) }} rounded-full px-2.5 py-1 text-xs font-bold"
                                        >Supervisor:
                                            {{ $entry->supervisor_status ?? \App\Models\Logbook::SUPERVISOR_STATUS_PENDING }}</span>
                                    @endif
                                </div>

                                @if ($dayEntries->count() > 1)
                                    <span
                                        class="text-xs font-bold text-[#1F45D6]">{{ $dayEntries->count() }}
                                        entries on this day</span>
                                @endif

                                @if (($fullLogbookPage ?? false) && $entry->feedbacks->isNotEmpty())
                                    <div class="mt-1 space-y-2 border-t border-[#EDF0F7] pt-2">
                                        @foreach ($entry->feedbacks->sortByDesc('feedback_id') as $feedback)
                                            @php
                                                $fromSupervisor = !empty($feedback->supervisor_id);
                                                $reviewer = $fromSupervisor
                                                    ? optional($feedback->supervisor)->name ??
                                                        'Company Supervisor'
                                                    : optional($feedback->lecturer)->name ??
                                                        'Lecturer';
                                                $feedbackStatus = $fromSupervisor
                                                    ? $entry->supervisor_status ?? \App\Models\Logbook::SUPERVISOR_STATUS_PENDING
                                                    : $entry->status ?? \App\Models\Logbook::STATUS_PENDING;
                                                $feedbackClass = in_array(
                                                    $feedbackStatus,
                                                    [\App\Models\Logbook::SUPERVISOR_STATUS_VALIDATED, \App\Models\Logbook::STATUS_APPROVED],
                                                    true,
                                                )
                                                    ? 'bg-[#D1FAE5] text-[#065F46]'
                                                    : (in_array(
                                                        $feedbackStatus,
                                                        [\App\Models\Logbook::SUPERVISOR_STATUS_REVISION_REQUESTED, \App\Models\Logbook::STATUS_REJECTED],
                                                        true,
                                                    )
                                                        ? 'bg-[#FFEDD5] text-[#9A3412]'
                                                        : 'bg-[#FEF3C7] text-[#7C2D12]');
                                            @endphp
                                            <div
                                                class="{{ $entry->needsRevision() ? 'bg-[#FFF7F5]' : 'bg-[#F7F9FD]' }} rounded-xl p-3">
                                                <div class="flex flex-wrap items-center gap-2">
                                                    <span
                                                        class="text-xs font-bold text-[#334155]">{{ $fromSupervisor ? 'Company supervisor' : 'Lecturer' }}:
                                                        {{ $reviewer }}</span>
                                                    <span
                                                        class="{{ $feedbackClass }} rounded-full px-2 py-0.5 text-[10px] font-bold"
                                                    >{{ $feedbackStatus }}</span>
                                                    <span
                                                        class="ml-auto text-[10px] text-[#94A3B8]"
                                                    >{{ $feedback->feedback_date ? \Carbon\Carbon::parse($feedback->feedback_date)->format('d M Y') : optional($feedback->created_at)->format('d M Y') }}</span>
                                                </div>
                                                <p
                                                    class="mt-1 break-words text-xs leading-relaxed text-[#475569]">
                                                    {{ $feedback->comment }}</p>
                                            </div>
                                        @endforeach
                                    </div>
                                @elseif($fullLogbookPage ?? false)
                                    <p
                                        class="mt-1 border-t border-[#EDF0F7] pt-2 text-[10px] text-[#94A3B8]">
                                        <i class="fa-regular fa-comment-dots mr-1"></i>No written
                                        feedback yet.
                                    </p>
                                @endif
                            @elseif($day['state'] === 'dayoff')
                                <div class="flex flex-wrap items-center gap-2">
                                    <span
                                        class="{{ $offChip }} rounded-full px-2.5 py-1 text-xs font-bold"
                                    >{{ $offType }}</span>
                                    <span class="text-xs font-semibold text-[#5B6478]">No entry
                                        needed</span>
                                </div>
                                @if ($attendanceRow->note)
                                    <p class="break-words text-sm leading-relaxed text-[#334155]">
                                        {{ $attendanceRow->note }}</p>
                                @endif
                                @if ($attendanceRow->hasMc())
                                    <div>
                                        <a
                                            href="/attendance/{{ $attendanceRow->attendance_id }}/mc"
                                            target="_blank"
                                            rel="noopener"
                                            class="inline-flex min-h-8 max-w-[260px] items-center gap-1.5 rounded-[9px] bg-[#EEF2FB] px-2.5 text-xs font-medium text-[#1E293B] transition hover:bg-[#E1E8F8]"
                                        >
                                            <i class="fa-solid fa-file-medical text-[#BE123C]"></i>
                                            <span
                                                class="truncate">{{ $attendanceRow->mc_file_name }}</span>
                                        </a>
                                    </div>
                                @endif
                            @elseif($day['state'] === 'today')
                                <div><span
                                        class="rounded-full bg-[#E8EFFF] px-2.5 py-1 text-xs font-bold text-[#1F45D6]"
                                    >Today</span></div>
                                <p class="text-sm leading-relaxed text-[#334155]">Today's entry is
                                    not written yet. Add what you worked on, then attach proof if
                                    you have it.</p>
                                <div class="mt-1 flex flex-wrap gap-2">
                                    <a
                                        href="#new-entry"
                                        data-write-date="{{ $day['key'] }}"
                                        class="flex min-h-10 items-center rounded-xl bg-[#2F5BFF] px-4 text-sm font-bold text-white transition hover:bg-[#1F45D6]"
                                    >Write today's entry</a>
                                    <a
                                        href="#new-entry"
                                        data-write-date="{{ $day['key'] }}"
                                        data-focus="description"
                                        class="flex min-h-10 items-center gap-1.5 rounded-xl bg-[#F0EAFF] px-4 text-sm font-bold text-[#6D28D9] transition hover:bg-[#E5DAFF]"
                                    ><i class="fa-solid fa-wand-magic-sparkles text-xs"></i> Draft
                                        with AI Help</a>
                                </div>
                            @elseif($day['state'] === 'missing')
                                <div><span
                                        class="rounded-full bg-[#FFE4E6] px-2.5 py-1 text-xs font-bold text-[#9F1239]"
                                    >Missing</span></div>
                                <p class="text-sm leading-relaxed text-[#334155]">There is no entry
                                    for {{ $date->format('l, d F') }}. Your supervisor will see it
                                    as missing.</p>
                                <div class="mt-1">
                                    <a
                                        href="#new-entry"
                                        data-write-date="{{ $day['key'] }}"
                                        class="inline-flex min-h-10 items-center rounded-xl bg-[#BE123C] px-4 text-sm font-bold text-white transition hover:bg-[#9F1239]"
                                    >Add late entry</a>
                                </div>
                            @else
                                <div><span
                                        class="rounded-full bg-[#EEF1F7] px-2.5 py-1 text-xs font-bold text-[#5B6478]"
                                    >Upcoming</span></div>
                                <p class="text-sm text-[#5B6478]">Opens on
                                    {{ $date->format('l, d F') }}.</p>
                            @endif
                        </div>
                    </article>
                @endforeach

                @if (empty($selected['days']))
                    <div
                        class="rounded-[20px] border border-dashed border-[#C3CCEA] bg-[#F5F7FF] p-8 text-center text-sm text-[#5B6478]">
                        None of your working days fall in this week.</div>
                @endif
            </div>
        @endif

        <div class="mt-5 flex justify-end">
            @if ($fullLogbookPage ?? false)
                <a
                    href="/student/dashboard#logbook-week"
                    class="flex min-h-9 items-center gap-1.5 text-sm font-bold text-[#1F45D6] hover:underline"
                >Back to dashboard <i class="fa-solid fa-arrow-right text-xs"></i></a>
            @else
                <a
                    href="/student/logbooks"
                    class="flex min-h-9 items-center gap-1.5 text-sm font-bold text-[#1F45D6] hover:underline"
                >Open full logbook <i class="fa-solid fa-arrow-right text-xs"></i></a>
            @endif
        </div>
    @endif
</section>

<dialog
    data-logbook-image-dialog
    aria-label="Full-size image preview"
    class="fixed inset-0 m-auto h-fit max-h-[92vh] w-[min(96vw,1100px)] max-w-[96vw] overflow-visible border-0 bg-transparent p-0 text-white shadow-none"
>
    <div class="flex min-h-8 items-center justify-between gap-3 px-3 py-0">
        <p data-logbook-image-dialog-caption class="truncate text-xs font-medium text-white drop-shadow">Image preview</p>
        <button
            type="button"
            data-logbook-image-dialog-close
            aria-label="Close image preview"
            class="flex h-8 w-8 shrink-0 items-center justify-center rounded-full text-white drop-shadow transition-colors hover:bg-slate-500/40 hover:text-white focus-visible:outline focus-visible:outline-2 focus-visible:outline-white"
        ><i class="fa-solid fa-xmark" aria-hidden="true"></i></button>
    </div>
    <div class="relative grid max-h-[80vh] grid-cols-[2.5rem_minmax(0,1fr)_2.5rem] items-center gap-2 overflow-hidden bg-transparent p-0 sm:gap-4">
        <button
            type="button"
            data-logbook-image-step="-1"
            aria-label="Show previous image"
            hidden
            class="relative z-10 flex h-10 w-10 items-center justify-center rounded-full border border-slate-300/80 bg-slate-200/95 text-slate-600 shadow-lg backdrop-blur-sm transition-[background-color,color,transform] duration-200 hover:scale-105 hover:bg-slate-100 hover:text-slate-800 active:scale-95 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-500"
        ><i class="fa-solid fa-chevron-left" aria-hidden="true"></i></button>
        <img
            data-logbook-image-dialog-image
            alt=""
            class="max-h-[76vh] max-w-full justify-self-center object-contain"
        >
        <button
            type="button"
            data-logbook-image-step="1"
            aria-label="Show next image"
            hidden
            class="relative z-10 flex h-10 w-10 items-center justify-center rounded-full border border-slate-300/80 bg-slate-200/95 text-slate-600 shadow-lg backdrop-blur-sm transition-[background-color,color,transform] duration-200 hover:scale-105 hover:bg-slate-100 hover:text-slate-800 active:scale-95 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-500"
        ><i class="fa-solid fa-chevron-right" aria-hidden="true"></i></button>
        <span
            data-logbook-image-dialog-count
            hidden
            class="absolute bottom-4 left-1/2 z-10 -translate-x-1/2 rounded-full border border-slate-300/80 bg-slate-200/95 px-2.5 py-1 text-xs font-semibold text-slate-700 shadow-sm"
        ></span>
    </div>
</dialog>
