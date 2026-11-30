{{-- Edit entry pop-up --}}
<div
    id="edit-modal"
    class="fixed inset-0 z-[90] hidden items-start justify-center overflow-y-auto bg-slate-900/50 p-4"
    role="dialog"
    aria-modal="true"
    aria-labelledby="edit-modal-title"
>
    <div class="my-8 w-full max-w-2xl rounded-[22px] bg-white p-5 shadow-xl md:p-6">
        <div class="mb-3 flex items-center justify-between gap-3">
            <h2
                id="edit-modal-title"
                class="text-lg font-extrabold"
            >Edit logbook entry</h2>
            <button
                type="button"
                id="edit-modal-close"
                aria-label="Close"
                class="flex h-9 w-9 items-center justify-center rounded-lg text-slate-500 transition hover:bg-slate-100"
            ><i class="fa-solid fa-xmark"></i></button>
        </div>
        <div id="edit-modal-body"></div>
    </div>
</div>

<div
    id="logbook-image-lightbox"
    role="dialog"
    aria-modal="true"
    aria-label="Logbook image preview"
    tabindex="-1"
    class="fixed inset-0 z-[100] hidden items-center justify-center bg-slate-950/80 p-4 backdrop-blur-sm"
>
    <div class="relative flex max-h-full max-w-full flex-col items-center">
        <button
            type="button"
            data-logbook-image-close
            aria-label="Close image preview"
            class="absolute -right-2 -top-2 z-10 flex h-8 w-8 items-center justify-center rounded-full bg-white/90 text-sm text-slate-600 shadow-md transition hover:bg-white hover:text-slate-900 sm:-right-3 sm:-top-3"
        ><i class="fa-solid fa-xmark"></i></button>
        <img data-logbook-lightbox-image src="" alt="" class="max-h-[82vh] max-w-[92vw] rounded-xl object-contain shadow-2xl">
        <p data-logbook-lightbox-caption class="mt-2 max-w-[92vw] truncate rounded-full bg-black/45 px-3 py-1 text-xs text-white"></p>
    </div>
</div>

<div
    id="entry-dates"
    data-live
    data-dates="{{ json_encode($entryDates->values()->all()) }}"
    class="hidden"
></div>

{{-- University modal. Kept OUTSIDE every data-live block: the live refresh replaces those blocks'
     HTML, which would wipe this form (and its tab buttons) while the student is using it. --}}
<div
    id="universityModal"
    wire:ignore
    onclick="if (event.target === this) closeUniversityModal()"
    class="fixed inset-0 z-50 hidden items-center justify-center bg-black/50 p-4"
    role="dialog"
    aria-modal="true"
    aria-labelledby="universityModalTitle"
>
    <div class="max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl bg-white p-6 shadow-2xl">
        <div class="mb-5 flex items-start justify-between gap-3">
            <div>
                <h2
                    id="universityModalTitle"
                    class="text-xl font-extrabold text-gray-900"
                >University Information</h2>
                <p class="mt-1 text-sm text-gray-500">Confirm your university before exporting. It
                    will appear on your logbook PDF.</p>
            </div>
            <button
                type="button"
                onclick="closeUniversityModal()"
                aria-label="Close"
                class="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg text-slate-500 transition hover:bg-slate-100"
            >
                <i class="fa-solid fa-xmark text-xl"></i>
            </button>
        </div>

        @include('student.dashboard.university-form', [
            'student' => $student,
            'universities' => $universities,
        ])
    </div>
</div>

<script>
    (function() {
        var modal = document.getElementById('universityModal');
        if (!modal) {
            return;
        }

        // Only define them if the dashboard's own script has not already done so.
        if (typeof window.openUniversityModal !== 'function') {
            window.openUniversityModal = function() {
                modal.classList.remove('hidden');
                modal.classList.add('flex');
                document.body.style.overflow = 'hidden';
            };
        }

        if (typeof window.closeUniversityModal !== 'function') {
            window.closeUniversityModal = function() {
                modal.classList.add('hidden');
                modal.classList.remove('flex');
                document.body.style.overflow = '';
            };
        }

        document.addEventListener('keydown', function(e) {
            if (e.key === 'Escape' && !modal.classList.contains('hidden')) {
                window.closeUniversityModal();
            }
        });
    })();
</script>
