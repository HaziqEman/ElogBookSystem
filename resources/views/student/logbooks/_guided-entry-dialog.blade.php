<dialog
    data-guided-entry-dialog
    aria-label="Guided logbook entry"
    class="m-auto max-h-[90vh] w-[min(100%-2rem,60rem)] overflow-y-auto rounded-2xl border border-slate-200 bg-white p-0 text-slate-800 shadow-2xl backdrop:bg-slate-900/60"
>
    <div class="flex items-start justify-between gap-4 border-b border-slate-200 px-5 py-4 sm:px-6">
        <div>
            <h2 class="text-lg font-bold">Build your entry step by step</h2>
            <p class="mt-1 text-xs text-slate-500">Your choices make the draft. Nothing is guessed by a model.</p>
        </div>
        <button
            type="button"
            data-guided-entry-close
            aria-label="Close guided entry"
            class="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border border-slate-200 text-slate-500 hover:bg-slate-50"
        ><i class="fa-solid fa-xmark" aria-hidden="true"></i></button>
    </div>

    <div class="grid gap-4 p-5 sm:grid-cols-2 sm:p-6">
        <div class="space-y-5">
            <div>
                <label class="mb-1 block text-sm font-semibold" for="{{ $guidedEntryPrefix }}-guided-entry-task">1. What did you work on today?</label>
                <p class="mb-2 text-xs text-slate-500">Name the page, feature, or task.</p>
                <input
                    type="text"
                    id="{{ $guidedEntryPrefix }}-guided-entry-task"
                    data-guided-entry-task
                    maxlength="250"
                    autocomplete="off"
                    placeholder="Login page for the company website"
                    class="w-full rounded-lg border border-slate-300 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-100"
                >
            </div>

            <fieldset>
                <legend class="mb-2 text-sm font-semibold">2. Which tools did you use?</legend>
                <div class="flex flex-wrap gap-2">
                    @foreach (['Java', 'PHP', 'Laravel', 'MySQL', 'Figma', 'Canva', 'Excel'] as $tool)
                        <button
                            type="button"
                            data-guided-entry-tool="{{ $tool }}"
                            aria-pressed="false"
                            class="rounded-lg border border-slate-300 px-3 py-2 text-sm transition hover:bg-slate-50 aria-pressed:border-blue-500 aria-pressed:bg-blue-50 aria-pressed:text-blue-700"
                        >{{ $tool }}</button>
                    @endforeach
                </div>
                <label class="sr-only" for="{{ $guidedEntryPrefix }}-guided-entry-other-tool">Other tool (optional)</label>
                <input
                    type="text"
                    id="{{ $guidedEntryPrefix }}-guided-entry-other-tool"
                    data-guided-entry-other-tool
                    maxlength="100"
                    autocomplete="off"
                    placeholder="Other tool (optional)"
                    class="mt-2 w-full rounded-lg border border-slate-300 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-100"
                >
            </fieldset>

            <fieldset>
                <legend class="mb-2 text-sm font-semibold">3. How did it go?</legend>
                <div class="flex flex-wrap gap-2">
                    <button
                        type="button"
                        data-guided-entry-status="finished"
                        aria-pressed="false"
                        class="rounded-lg border border-slate-300 px-3 py-2 text-sm transition hover:bg-slate-50 aria-pressed:border-emerald-600 aria-pressed:bg-emerald-50 aria-pressed:text-emerald-800"
                    >Finished and works</button>
                    <button
                        type="button"
                        data-guided-entry-status="in_progress"
                        aria-pressed="false"
                        class="rounded-lg border border-slate-300 px-3 py-2 text-sm transition hover:bg-slate-50 aria-pressed:border-emerald-600 aria-pressed:bg-emerald-50 aria-pressed:text-emerald-800"
                    >Still in progress</button>
                    <button
                        type="button"
                        data-guided-entry-status="stuck"
                        aria-pressed="false"
                        class="rounded-lg border border-slate-300 px-3 py-2 text-sm transition hover:bg-slate-50 aria-pressed:border-emerald-600 aria-pressed:bg-emerald-50 aria-pressed:text-emerald-800"
                    >Stuck, need help</button>
                </div>
            </fieldset>

            <div>
                <label class="mb-1 block text-sm font-semibold" for="{{ $guidedEntryPrefix }}-guided-entry-learning">4. What did you learn? <span class="font-normal text-slate-500">Optional</span></label>
                <input
                    type="text"
                    id="{{ $guidedEntryPrefix }}-guided-entry-learning"
                    data-guided-entry-learning
                    maxlength="250"
                    autocomplete="off"
                    placeholder="I learned that validation also needs to happen on the server."
                    class="w-full rounded-lg border border-slate-300 px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-none focus:ring-2 focus:ring-blue-100"
                >
            </div>
        </div>

        <div class="space-y-4">
            <section class="flex min-h-56 flex-col rounded-2xl bg-slate-100 p-5" aria-labelledby="{{ $guidedEntryPrefix }}-guided-entry-preview-title">
                <h3 id="{{ $guidedEntryPrefix }}-guided-entry-preview-title" class="text-xs font-semibold text-slate-500">Your entry, written for you</h3>
                <p data-guided-entry-preview aria-live="polite" class="mt-3 flex-1 whitespace-pre-wrap text-base leading-relaxed text-slate-800">Fill in the questions to build your entry.</p>
                <div class="mt-5">
                    <button
                        type="button"
                        data-guided-entry-use
                        disabled
                        class="rounded-lg border border-slate-300 bg-white px-4 py-2.5 text-sm font-semibold text-slate-700 transition hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-50"
                    ><i class="fa-solid fa-check mr-1" aria-hidden="true"></i> Use this entry</button>
                </div>
            </section>

            <section class="rounded-2xl border border-slate-200 p-4" aria-labelledby="{{ $guidedEntryPrefix }}-guided-entry-checklist-title">
                <h3 id="{{ $guidedEntryPrefix }}-guided-entry-checklist-title" class="mb-2 text-sm font-semibold text-slate-600">What your supervisor will see</h3>
                <div class="flex flex-wrap gap-2 text-xs">
                    @foreach (['task' => 'Task', 'tools' => 'Tools', 'result' => 'Result', 'learning' => 'Learning'] as $key => $label)
                        <span
                            data-guided-entry-check="{{ $key }}"
                            data-complete="false"
                            class="inline-flex items-center gap-1 rounded-full bg-slate-100 px-2.5 py-1 text-slate-500"
                        ><span data-guided-entry-check-icon aria-hidden="true">○</span> {{ $label }}</span>
                    @endforeach
                </div>
            </section>
        </div>
    </div>

    <div class="flex justify-end border-t border-slate-200 px-5 py-3 sm:px-6">
        <button
            type="button"
            data-guided-entry-close
            class="rounded-lg px-4 py-2 text-sm font-semibold text-slate-600 hover:bg-slate-100"
        >Close</button>
    </div>
</dialog>
