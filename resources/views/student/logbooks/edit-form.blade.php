@if ($logbook->feedbacks->count())
    <div class="mb-4 rounded-xl border border-slate-200 bg-slate-50 p-4">
        <h3 class="text-sm font-bold text-slate-800">Reviewer feedback</h3>
        <div class="mt-2 space-y-2">
            @foreach ($logbook->feedbacks->sortByDesc('feedback_id') as $feedback)
                @php
                    $fromSupervisor = !empty($feedback->supervisor_id);
                    $who = $fromSupervisor
                        ? optional($feedback->supervisor)->name ?? 'Company Supervisor'
                        : optional($feedback->lecturer)->name ?? 'Lecturer';
                @endphp
                <div class="rounded-lg bg-white p-3 text-sm text-slate-600">
                    <p class="text-xs text-slate-400">
                        {{ $who }}
                        ({{ $fromSupervisor ? 'Company Supervisor' : 'Faculty Evaluator' }})
                        -
                        {{ $feedback->feedback_date ? \Carbon\Carbon::parse($feedback->feedback_date)->format('d M Y') : '' }}
                    </p>
                    <p class="mt-1 break-words">{{ $feedback->comment }}</p>
                </div>
            @endforeach
        </div>
    </div>
@endif

<p class="text-sm text-amber-700">Saving sends this entry back to your company supervisor for review.
</p>

<form
    action="/student/logbook/update/{{ $logbook->logbook_id }}"
    method="POST"
    enctype="multipart/form-data"
    novalidate
    data-async
    data-edit-logbook-form
    data-error-prefix="Edit failed: "
    class="mt-3 space-y-3"
>
    @csrf
    <div>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Date of Training</label>
        <input
            type="date"
            name="activity_date"
            required
            value="{{ old('activity_date', $logbook->activity_date ? \Carbon\Carbon::parse($logbook->activity_date)->format('Y-m-d') : '') }}"
            class="w-full rounded-lg border border-slate-200 p-2.5 text-sm focus:border-blue-500 focus:outline-none"
        >
    </div>
    <div>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Week Number</label>
        <input
            type="number"
            name="week_no"
            required
            value="{{ old('week_no', $logbook->week_no) }}"
            class="w-full rounded-lg border border-slate-200 p-2.5 text-sm focus:border-blue-500 focus:outline-none"
        >
    </div>
    <div>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Activity Description <span
                class="text-red-600"
            >*</span></label>
        <div class="mb-2 flex flex-wrap items-center justify-between gap-2">
            <span class="text-[11px] text-slate-500">Need help drafting a polished entry?</span>
            <div class="flex flex-wrap gap-2">
                <button
                    type="button"
                    data-ai-help-button
                    class="shrink-0 rounded-lg border border-blue-100 bg-blue-50 px-3 py-1.5 text-xs font-bold text-blue-700 transition hover:bg-blue-100 disabled:cursor-not-allowed disabled:opacity-60"
                >
                    <i class="fa-solid fa-wand-magic-sparkles"></i> <span data-ai-help-label>AI
                        Help</span>
                </button>
                <button
                    type="button"
                    data-guided-entry-open
                    aria-haspopup="dialog"
                    class="shrink-0 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 transition hover:bg-slate-50"
                >
                    <i class="fa-solid fa-list-check" aria-hidden="true"></i> Guided entry
                </button>
            </div>
        </div>
        <textarea
            name="description"
            rows="7"
            required
            minlength="10"
            data-ai-description
            data-edit-description
            data-task-attachment-description
            class="{{ $errors->has('description') ? 'border-red-400 focus:border-red-500' : 'border-slate-200 focus:border-blue-500' }} w-full rounded-lg border p-2.5 text-sm focus:outline-none"
        >{{ old('description', $logbook->description) }}</textarea>
        <fieldset
            data-ai-format-field
            class="mt-2 hidden rounded-lg border border-slate-200 bg-slate-50 p-3"
        >
            <legend class="px-1 text-xs font-bold text-slate-600">How should AI Help organize these tasks?</legend>
            <div class="mt-1 flex flex-wrap gap-x-5 gap-y-2 text-xs text-slate-600">
                <label class="inline-flex items-center gap-2">
                    <input
                        type="radio"
                        name="edit_ai_format"
                        value="numbered"
                        data-ai-format
                        checked
                        class="text-blue-600 focus:ring-blue-500"
                    >
                    Keep numbered tasks (recommended)
                </label>
                <label class="inline-flex items-center gap-2">
                    <input
                        type="radio"
                        name="edit_ai_format"
                        value="paragraph"
                        data-ai-format
                        class="text-blue-600 focus:ring-blue-500"
                    >
                    Combine into one paragraph
                </label>
            </div>
        </fieldset>
        <div
            data-task-attachment-list
            class="hidden rounded-lg border border-slate-200 bg-slate-50 p-3"
        >
            <p class="mb-2 text-xs text-slate-500">
                Add photos beside a numbered task to place them under that task in the exported PDF.
                Use the attachment picker below for files that should appear at the end.
            </p>
            <p data-task-attachment-warning class="hidden mb-2 text-xs font-semibold text-amber-700"></p>
            <div data-task-attachment-groups class="space-y-2"></div>
        </div>
        @error('description')
            <p class="mt-1 text-xs font-semibold text-red-600">{{ $message }}</p>
        @enderror
        <p
            data-ai-help-status
            class="mt-2 text-xs text-slate-500"
        ></p>
        <p
            data-edit-description-error
            class="mt-1 hidden text-xs font-semibold text-red-600"
        ></p>
    </div>
    @include('student.logbooks._guided-entry-dialog', ['guidedEntryPrefix' => 'edit-'.$logbook->logbook_id])
    <div data-ai-help-form>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Your role at the company
            <span class="font-normal text-slate-500">(AI Help uses it to choose the
                wording)</span></label>
        <input
            type="text"
            data-ai-role
            maxlength="150"
            value="{{ old('role', auth('student')->user()->internship_role ?? '') }}"
            placeholder="e.g. Junior web developer, Accounts assistant"
            class="w-full rounded-lg border border-slate-200 p-2.5 text-sm focus:border-blue-500 focus:outline-none"
        >
    </div>
    <div data-ai-help-form>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Other background
            <span class="font-normal text-slate-500">(optional team, programme, or project context)</span></label>
        <input
            type="text"
            data-ai-background
            maxlength="1000"
            placeholder="e.g. IT department, Software Engineering programme"
            class="w-full rounded-lg border border-slate-200 p-2.5 text-sm focus:border-blue-500 focus:outline-none"
        >
    </div>
    <div data-ai-help-form>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Optional file for AI Help
            (image or PDF)</label>
        <label
            data-ai-read-file-box
            class="mb-2 flex cursor-pointer items-start gap-2.5 rounded-lg border border-slate-200 bg-slate-50 p-3 text-xs text-slate-600"
        >
            <input
                type="checkbox"
                data-ai-read-file
                class="mt-0.5 h-4 w-4"
            >
            <span><strong>Let AI Help read my attached photos/files</strong> (up to 5 photos or PDFs).
                Every attachment is sent to Google's Gemini service. Do not select confidential company information.
                Review every generated sentence; Gemini is only a drafting aid.</span>
        </label>
    </div>
    <div>
        <label class="mb-1 block text-xs font-semibold text-slate-600">Bottom attachments (appear after all task text)</label>
        @if ($logbook->attachments->count())
            <ul
                class="mb-3 flex flex-wrap gap-2"
                data-attachment-list
            >
                @foreach ($logbook->attachments as $attachment)
                    @php
                        $attachmentThumbnail = $attachment->thumbnailUrl();
                    @endphp
                    <li
                        data-attachment-row
                        class="relative h-32 w-44 overflow-hidden rounded-lg border border-blue-200 bg-white ring-1 ring-blue-50 sm:h-36 sm:w-48"
                    >
                        @if ($attachment->kind() === 'image' && $attachmentThumbnail)
                            <button
                                type="button"
                                data-logbook-image-preview="{{ $attachment->url }}"
                                data-logbook-image-name="{{ $attachment->file_name }}"
                                aria-label="Preview {{ $attachment->file_name }}"
                                class="block h-full w-full cursor-zoom-in bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-500"
                            >
                                <img
                                    src="{{ $attachmentThumbnail }}"
                                    alt="Attached image: {{ $attachment->file_name }}"
                                    loading="lazy"
                                    class="h-full w-full object-contain p-1"
                                >
                            </button>
                        @else
                            <a
                                href="{{ $attachment->url }}"
                                target="_blank"
                                rel="noopener"
                                aria-label="Open attachment: {{ $attachment->file_name }}"
                                class="flex h-full w-full flex-col items-center justify-center gap-2 bg-slate-50 p-2 text-slate-500"
                            >
                                <i
                                    class="fa-solid {{ $attachment->kind() === 'pdf' ? 'fa-file-pdf text-rose-500' : 'fa-file-lines text-blue-600' }} text-2xl"
                                    aria-hidden="true"
                                ></i>
                            </a>
                        @endif
                        <span
                            class="pointer-events-none absolute inset-x-0 bottom-0 z-10 truncate bg-slate-900/65 px-1.5 py-1 text-[10px] text-white"
                        >{{ $attachment->file_name }}</span>
                        <span
                            class="pointer-events-none absolute left-1 top-1 z-10 rounded bg-blue-600 px-1.5 py-0.5 text-[9px] font-bold text-white"
                        >{{ $attachment->task_index ? 'Task '.$attachment->task_index : 'Bottom attachment' }}</span>
                        <button
                            type="button"
                            data-delete-attachment="/student/logbook/{{ $logbook->logbook_id }}/attachments/{{ $attachment->attachment_id }}/delete"
                            aria-label="Remove {{ $attachment->file_name }}"
                            title="Remove file"
                            class="absolute right-1 top-1 z-20 flex h-5 w-5 items-center justify-center rounded-full bg-white/90 text-[9px] text-slate-500 shadow-sm transition hover:bg-white hover:text-rose-500"
                        ><i class="fa-solid fa-xmark" aria-hidden="true"></i></button>
                    </li>
                @endforeach
            </ul>
        @endif
        <p
            data-no-attachments
            class="{{ $logbook->attachments->count() ? 'hidden ' : '' }}mb-2 text-xs text-slate-500"
        >No files attached yet.</p>
        <div data-logbook-attachment-group>
            <input
                type="file"
                name="attachments[]"
                data-ai-file
                data-logbook-attachment-input
                multiple
                accept="image/jpeg,image/png,image/webp,application/pdf"
                class="w-full rounded-lg border border-slate-200 p-2.5 text-sm file:mr-3 file:rounded file:border-0 file:bg-blue-50 file:px-3 file:py-2 file:text-sm file:font-semibold file:text-blue-700"
            >
            <div data-logbook-attachment-preview-section class="mt-2 hidden">
                <div data-logbook-attachment-previews class="flex flex-wrap gap-2"></div>
            </div>
            <p data-logbook-attachment-error class="mt-1 hidden text-xs font-semibold text-rose-600" role="alert"></p>
        </div>
        <p class="mt-1 text-xs text-slate-400">Select up to 5 files to add (10 MB maximum each).
            Existing files will be kept.</p>
    </div>
    <div class="flex flex-wrap gap-3 pt-2">
        <button
            type="submit"
            class="rounded-lg bg-blue-600 px-5 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-blue-700 disabled:opacity-60"
        >Save and resubmit</button>
        <a
            href="/student/dashboard"
            id="edit-cancel"
            class="rounded-lg border border-slate-200 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 transition hover:bg-slate-50"
        >Cancel</a>
    </div>
</form>
