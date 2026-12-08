<section>
    <div class="mb-2 flex items-center justify-between gap-2">
        <h3 class="text-xs font-extrabold text-[#1E293B]">
            <i class="fa-regular fa-note-sticky mr-1.5 text-blue-600"></i>Your Notes
        </h3>
        <button
            type="submit"
            form="calendar-note-form"
            wire:loading.attr="disabled"
            wire:target="save, images"
            class="rounded-lg bg-[#3158D8] px-3 py-1.5 text-[10px] font-bold text-white hover:bg-blue-700 disabled:cursor-wait disabled:opacity-60"
        >
            <span wire:loading.remove wire:target="save">Save Note</span>
            <span wire:loading wire:target="save">Saving...</span>
        </button>
    </div>

    <form
        id="calendar-note-form"
        action="/student/calendar/daily-notes"
        method="POST"
        enctype="multipart/form-data"
        wire:submit="save($event.target.querySelector('[data-selected-date]').value, $event.target.querySelector('[data-daily-note]').value)"
    >
        @csrf
        <input type="hidden" name="note_date" data-selected-date value="{{ $noteDate }}" wire:ignore>
        <textarea
            name="body"
            data-daily-note
            maxlength="5000"
            rows="4"
            placeholder="Write your notes here..."
            class="w-full resize-y rounded-xl border border-[#DCE3F0] p-3 text-xs leading-5 text-[#334155] placeholder:text-slate-400 focus:border-blue-400 focus:outline-none focus:ring-2 focus:ring-blue-100"
            wire:ignore
        ></textarea>
        <label wire:ignore class="mt-2 flex min-h-14 cursor-pointer items-center justify-center gap-2 rounded-xl border border-dashed border-blue-200 bg-blue-50/60 px-3 text-center text-[10px] font-semibold text-blue-700 hover:bg-blue-50">
            <i class="fa-solid fa-cloud-arrow-up text-base"></i>
            <span>Upload images <span data-image-count class="block font-normal text-slate-500">Select up to 5 images, max 10 MB each</span></span>
            <input type="file" name="images[]" accept="image/*" multiple class="sr-only" wire:model="images">
        </label>
        <p data-image-selection-error class="mt-1 hidden text-[10px] font-semibold text-rose-600" role="alert"></p>
        <div class="mt-2 min-h-0" wire:loading wire:target="images">
            <span class="text-[10px] font-semibold text-blue-700" role="status">Uploading images...</span>
        </div>
        @error('noteDate')
            <p class="mt-2 text-[10px] font-semibold text-rose-600" role="alert">{{ $message }}</p>
        @enderror
        @error('body')
            <p class="mt-2 text-[10px] font-semibold text-rose-600" role="alert">{{ $message }}</p>
        @enderror
        @foreach ($errors->getMessages() as $field => $messages)
            @if ($field === 'images' || str_starts_with($field, 'images.'))
                @foreach ($messages as $message)
                    <p class="mt-2 text-[10px] font-semibold text-rose-600" role="alert">{{ $message }}</p>
                @endforeach
            @endif
        @endforeach
        @error('save')
            <p class="mt-2 text-[10px] font-semibold text-rose-600" role="alert">{{ $message }}</p>
        @enderror
        @if ($savedMessage !== '')
            <p class="mt-2 text-[10px] font-semibold text-emerald-700" role="status">{{ $savedMessage }}</p>
        @endif
    </form>

    <div data-daily-images class="mt-2 grid grid-cols-3 gap-2" wire:ignore></div>
</section>
