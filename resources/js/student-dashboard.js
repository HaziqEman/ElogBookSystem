
window.studentBannerCustomizer = function (initial, wire) {
    let activeObjectUrl = null;

    return {
        themes: initial.themes,
        theme: initial.theme,
        motto: initial.motto,
        defaultMotto: initial.defaultMotto,
        stickerStyle: initial.stickerStyle,
        imageHasAlpha: initial.imageHasAlpha,
        previewImage: initial.imageUrl,
        uploadProgress: 0,
        uploading: false,
        uploadReady: true,
        uploadError: '',
        saveError: '',
        saving: false,

        async selectImage(event) {
            const input = event.target;
            const file = input.files && input.files[0];
            if (!file) return;

            const allowedTypes = ['image/jpeg', 'image/png', 'image/webp'];
            if (!allowedTypes.includes(file.type) || file.size > 2 * 1024 * 1024) {
                this.uploadError = file.size > 2 * 1024 * 1024
                    ? 'Choose an image up to 2 MB.'
                    : 'Choose a JPG, PNG or WebP image.';
                input.value = '';
                return;
            }

            const previousImage = this.previewImage;
            const previousAlpha = this.imageHasAlpha;
            const previousObjectUrl = activeObjectUrl;
            const objectUrl = URL.createObjectURL(file);

            activeObjectUrl = objectUrl;
            this.previewImage = objectUrl;
            this.uploading = true;
            this.uploadReady = false;
            this.uploadProgress = 0;
            this.uploadError = '';
            this.saveError = '';
            this.imageHasAlpha = await this.inspectTransparency(file);

            wire.upload(
                'bannerUpload',
                file,
                () => {
                    if (previousObjectUrl) URL.revokeObjectURL(previousObjectUrl);
                    this.uploading = false;
                    this.uploadReady = true;
                    this.uploadProgress = 100;
                },
                () => {
                    URL.revokeObjectURL(objectUrl);
                    activeObjectUrl = previousObjectUrl;
                    this.previewImage = previousImage;
                    this.imageHasAlpha = previousAlpha;
                    this.uploading = false;
                    this.uploadReady = true;
                    this.uploadError = 'The picture could not be uploaded. Please try again.';
                },
                (progressEvent) => {
                    this.uploadProgress = progressEvent.detail?.progress || 0;
                },
                () => {
                    URL.revokeObjectURL(objectUrl);
                    activeObjectUrl = previousObjectUrl;
                    this.previewImage = previousImage;
                    this.imageHasAlpha = previousAlpha;
                    this.uploading = false;
                    this.uploadReady = true;
                    this.uploadError = 'Picture upload cancelled.';
                }
            );
        },

        async inspectTransparency(file) {
            if (!['image/png', 'image/webp'].includes(file.type)) return false;
            if (typeof createImageBitmap !== 'function') return true;

            let bitmap = null;
            try {
                bitmap = await createImageBitmap(file);
                const canvas = document.createElement('canvas');
                canvas.width = 96;
                canvas.height = 96;
                const context = canvas.getContext('2d', { willReadFrequently: true });
                if (!context) return true;

                context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
                const pixels = context.getImageData(0, 0, canvas.width, canvas.height).data;
                for (let index = 3; index < pixels.length; index += 4) {
                    if (pixels[index] < 255) return true;
                }

                return false;
            } catch (error) {
                console.warn('Could not inspect image transparency; preserving alpha-capable format.', error);
                return true;
            } finally {
                if (bitmap) bitmap.close();
            }
        },

        async save() {
            if (this.uploading || !this.uploadReady) return;
            this.saving = true;
            this.saveError = '';

            try {
                await wire.saveBanner(this.theme, this.motto, this.stickerStyle);
            } catch (error) {
                console.error('Student banner could not be saved.', error);
                this.saveError = 'Your banner could not be saved. Please try again.';
            } finally {
                this.saving = false;
            }
        },

        async reset() {
            if (this.uploading || this.saving) return;
            this.saving = true;
            this.saveError = '';

            try {
                await wire.resetBanner();
            } catch (error) {
                console.error('Student banner could not be reset.', error);
                this.saveError = 'Your banner could not be reset. Please try again.';
            } finally {
                this.saving = false;
            }
        },

        close() {
            if (this.uploading) return;
            wire.closeBannerCustomizer();
        },

        destroy() {
            if (activeObjectUrl) URL.revokeObjectURL(activeObjectUrl);
        }
    };
};

function openUniversityModal() {
    const modal = document.getElementById('universityModal');
    if (!modal) return;
    modal.classList.remove('hidden');
    modal.classList.add('flex');
    document.body.classList.add('overflow-hidden');
}

function closeUniversityModal() {
    const modal = document.getElementById('universityModal');
    if (!modal) return;
    modal.classList.add('hidden');
    modal.classList.remove('flex');
    document.body.classList.remove('overflow-hidden');
}

window.openUniversityModal = openUniversityModal;
window.closeUniversityModal = closeUniversityModal;

document.addEventListener('keydown', function (event) {
    if (event.key === 'Escape') closeUniversityModal();
});

(function () {
    if (window.__dashboardBound) return;
    window.__dashboardBound = true;

    var COOLDOWN_SECONDS = 10;

    function byId(id) { return document.getElementById(id); }

 
    // applyBannerDismiss();
  
   
    var form = null;
    var dateInput = null;
    var weekInput = null;
    var weekHint = null;
    var dateHint = null;
    var submitBtn = null;
    var firstMonday = '';
    var totalWeeks = 14;
    var todayKey = '';
    var workingDays = [];
    var descField = null;
    var descError = null;

    function entryDates() {
        var holder = byId('entry-dates');

        try { return JSON.parse((holder && holder.getAttribute('data-dates')) || '[]'); } catch (e) { return []; }
    }

    function utc(value) {
        var p = value.split('-');
        return Date.UTC(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10));
    }

    function problemFor(value) {
        if (!value) return '';

        if (todayKey && value > todayKey) {
            return 'You cannot write an entry for a day that has not started yet.';
        }

        if (firstMonday) {
            var week = Math.floor((utc(value) - utc(firstMonday)) / 86400000 / 7) + 1;
            if (week < 1 || week > totalWeeks) {
                return 'This date is outside your internship weeks.';
            }


        
        }

        if (entryDates().indexOf(value) !== -1) {
            return 'You already have an entry for this day. Edit it from the week list instead.';
        }

        return '';
    }

    function onDate() {
        if (!dateInput) return;
        var value = dateInput.value;

        if (firstMonday && weekInput && weekHint) {
            if (value) {
                var week = Math.floor((utc(value) - utc(firstMonday)) / 86400000 / 7) + 1;

                weekInput.value = week;

                var weekday = new Date(utc(value)).getUTCDay();
                var iso = weekday === 0 ? 7 : weekday;
                var extraDay = workingDays.indexOf(iso) === -1;

                weekHint.textContent = (week >= 1 && week <= totalWeeks)
                    ? 'This entry belongs to Week ' + week + (extraDay ? ' (an extra day outside your usual schedule)' : '') + '.'
                    : 'This date is outside your ' + totalWeeks + ' internship weeks.';
            } else {
                weekInput.value = '';
                weekHint.textContent = 'Pick a date and the week is worked out for you.';
            }
        }

        var problem = problemFor(value);

        if (dateHint) {
            dateHint.textContent = problem;
            dateHint.classList.toggle('hidden', !problem);
        }

        if (submitBtn) submitBtn.disabled = !!problem;
    }

    window.addEventListener('pageshow', onDate);

    // The description is the real entry, so it needs real content. Show a red note instead of failing silently.
    var DESC_MIN = 10; // keep the same as 'min:10' in LogbookController

    function descProblem() {
        var length = descField ? descField.value.trim().length : 0;

        if (length === 0) return 'No description written. Please describe what you did before saving.';
        if (length < DESC_MIN) return 'Your description is too short (' + length + '/' + DESC_MIN + ' characters). Please write at least ' + DESC_MIN + ' characters.';

        return '';
    }

    function showDescError(text) {
        if (!descError) return;
        descError.textContent = text || '';
        descError.classList.toggle('hidden', !text);
        if (descField) {
            descField.classList.toggle('border-red-400', !!text);
            descField.classList.toggle('border-[#CBD3E3]', !text);
        }
    }

    function refreshLogbookForm() {
        form = byId('logbook-form');
        dateInput = form ? form.querySelector('input[name="activity_date"]') : null;
        weekInput = form ? form.querySelector('[name="week_no"]') : null;
        weekHint = byId('week-hint');
        dateHint = byId('date-hint');
        submitBtn = byId('submit-entry-btn');
        firstMonday = form ? form.getAttribute('data-first-monday') : '';
        totalWeeks = form ? parseInt(form.getAttribute('data-total-weeks'), 10) || 14 : 14;
        todayKey = form ? form.getAttribute('data-today') : '';
        workingDays = form
            ? (form.getAttribute('data-working-days') || '1,2,3,4,5').split(',').map(function (day) { return parseInt(day, 10); })
            : [];
        descField = byId('description-field');
        descError = byId('description-error');

        if (dateInput && !dateInput.__studentDashboardDateBound) {
            dateInput.addEventListener('change', onDate);
            dateInput.__studentDashboardDateBound = true;
        }
        if (form && descField && !form.__studentDashboardValidationBound) {
            // Capture phase, so this runs before the shared async submit script and can stop it.
            form.addEventListener('submit', function (event) {
                var problem = descProblem();

                if (problem) {
                    event.preventDefault();
                    event.stopImmediatePropagation();
                    showDescError(problem);
                    descField.focus();
                }
            }, true);
            form.__studentDashboardValidationBound = true;
        }
        if (descField && !descField.__studentDashboardInputBound) {
            descField.addEventListener('input', function () {
                if (!descError || descError.classList.contains('hidden')) return;
                showDescError(descProblem());
            });
            descField.__studentDashboardInputBound = true;
        }
        onDate();
    }

    document.addEventListener('livewire:navigated', refreshLogbookForm);
    refreshLogbookForm();

    function registerDashboardMorphHook() {
        if (window.__studentDashboardMorphHook || !window.Livewire || typeof window.Livewire.hook !== 'function') return;

        window.__studentDashboardMorphHook = true;
        window.Livewire.hook('morphed', function ({ el }) {
            if (el.id !== 'student-dashboard-livewire') return;

            refreshLogbookForm();
            document.dispatchEvent(new Event('async:swapped'));
            syncDashboardFolds();
        });
    }

    registerDashboardMorphHook();
    document.addEventListener('livewire:init', registerDashboardMorphHook);

    function openEntry(focusName, date) {
        var panel = byId('new-entry');
        if (!panel) return;

        panel.open = true;

        if (date && dateInput) {
            dateInput.value = date;
            onDate();
        }

        panel.scrollIntoView({ behavior: 'smooth', block: 'start' });
        window.dispatchEvent(new CustomEvent('logbook-open'));

        if (focusName) {
            var target = panel.querySelector('[name="' + focusName + '"]') || byId(focusName + '-field');
            if (target) setTimeout(function () { target.focus(); }, 350);
        }
    }

    function openEntryFromLocation() {
        if (location.hash === '#new-entry') {
            openEntry(null, new URLSearchParams(location.search).get('write'));
        }
    }

    document.addEventListener('livewire:navigated', openEntryFromLocation);
    window.openNewEntry = openEntry;


    openEntryFromLocation();
    // Edit entry pop-up.
    var modal = byId('edit-modal');
    var modalBody = byId('edit-modal-body');

    function closeEditModal() {
        if (!modal) return;

        modal.classList.add('hidden');
        modal.classList.remove('flex');
        if (modalBody) modalBody.innerHTML = '';
    }

    var editBackdropPressed = false;

    if (modal) {
        modal.addEventListener('pointerdown', function (event) {
            editBackdropPressed = event.target === modal;
        });

        modal.addEventListener('pointerup', function (event) {
            if (editBackdropPressed && event.target === modal) {
                closeEditModal();
            }
            editBackdropPressed = false;
        });

        modal.addEventListener('pointerleave', function () {
            editBackdropPressed = false;
        });
    }

    async function openEditModal(href) {
        if (!modal || !modalBody) {
            if (window.asyncToast) window.asyncToast('The edit popup is unavailable. Reload the page and try again.', 'error');
            return;
        }

        var refreshUrl = new URL(window.location.href);
        var weekSection = byId('logbook-week');
        var selectedWeek = weekSection && weekSection.getAttribute('data-selected-week');

        if (selectedWeek) refreshUrl.searchParams.set('week', selectedWeek);
        refreshUrl.hash = 'logbook-week';

        modalBody.innerHTML = '<div role="status" aria-live="polite" class="flex items-center gap-3 py-8 text-sm font-semibold text-slate-500"><i class="fa-solid fa-spinner fa-spin" aria-hidden="true"></i> Loading edit form...</div>';
        modal.classList.remove('hidden');
        modal.classList.add('flex');

        try {
            var response = await fetch(href, {
                headers: { 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'text/html' },
                credentials: 'same-origin'
            });

            if (response.redirected) {
                window.location.assign(response.url);
                return;
            }

            if (!response.ok) {
                var message = 'This entry cannot be edited.';

                try { message = (await response.json()).message || message; } catch (e) {}
                closeEditModal();
                if (window.asyncToast) window.asyncToast(message, 'error');

                return;
            }

            modalBody.innerHTML = await response.text();
            var editForm = modalBody.querySelector('form[data-edit-logbook-form]');
            if (editForm) {
                editForm.dataset.refreshUrl = refreshUrl.toString();
                refreshTaskAttachmentForms(editForm);
            }

            var first = modalBody.querySelector('textarea, input:not([type="hidden"])');
            if (first) first.focus();
        } catch (error) {
            console.error('Could not load the logbook edit form.', error);
            closeEditModal();
            if (window.asyncToast) window.asyncToast('Could not load the edit form. Please try again.', 'error');
        }
    }

    document.addEventListener('click', function (event) {
        var target = event.target;
        if (!target || !target.closest) return;



        var write = target.closest('a[href="#new-entry"]');

        if (write) {
            event.preventDefault();
            openEntry(write.getAttribute('data-focus'), write.getAttribute('data-write-date'));
            return;
        }

        var edit = target.closest('a[data-edit-entry]');

        if (edit) {
            event.preventDefault();
            openEditModal(edit.href);
            return;
        }

        if (target.closest('#edit-modal-close') || target.closest('#edit-cancel')) {
            event.preventDefault();
            closeEditModal();
        }
    });

    document.addEventListener('keydown', function (event) {
        var imageLightbox = byId('logbook-image-lightbox');
        if (event.key === 'Escape' && (!imageLightbox || imageLightbox.classList.contains('hidden'))) {
            closeEditModal();
        }
    });

    // After the new entry is saved: clear the form and close the panel.
    document.addEventListener('async:success', function (event) {
        var source = event.target;

        if (form && source === form) {
            form.reset();

            var panel = byId('new-entry');
            if (panel) panel.open = false;

            var statusEl = byId('ai-help-status');
            if (statusEl) statusEl.textContent = '';

            var readBox = byId('ai-read-file-box');
            if (readBox) readBox.classList.add('hidden');

            setTimeout(onDate, 0);
        }

        if (source && source.closest && source.closest('#edit-modal')) {
            closeEditModal();
            setTimeout(function () {
                window.location.reload();
            }, 100);
        }
    });

    function recheck(event) {
        if (form && event.target === form) setTimeout(onDate, 0);
    }

    document.addEventListener('async:invalid', recheck);
    document.addEventListener('async:error', recheck);

    function guidedEntrySentence(value) {
        return value.replace(/[.!?]+$/, '').trim() + '.';
    }

    function updateGuidedEntry(dialog) {
        var taskInput = dialog.querySelector('[data-guided-entry-task]');
        var otherToolInput = dialog.querySelector('[data-guided-entry-other-tool]');
        var learningInput = dialog.querySelector('[data-guided-entry-learning]');
        var preview = dialog.querySelector('[data-guided-entry-preview]');
        var useButton = dialog.querySelector('[data-guided-entry-use]');
        var task = taskInput ? taskInput.value.trim() : '';
        var tools = Array.from(dialog.querySelectorAll('[data-guided-entry-tool][aria-pressed="true"]'))
            .map(function (button) { return button.dataset.guidedEntryTool; });
        var otherTool = otherToolInput ? otherToolInput.value.trim() : '';
        var statusButton = dialog.querySelector('[data-guided-entry-status][aria-pressed="true"]');
        var learning = learningInput ? learningInput.value.trim() : '';
        var lesson = learning.replace(/^(?:(?:I|we)\s+)?(?:have\s+)?learned(?:\s+|$)/i, '').trim();

        if (otherTool && !tools.some(function (tool) { return tool.toLowerCase() === otherTool.toLowerCase(); })) {
            tools.push(otherTool);
        }

        var lines = [];
        if (task) lines.push('Today I worked on ' + guidedEntrySentence(task));
        if (tools.length) lines.push('I used ' + tools.join(', ') + '.');
        if (statusButton) {
            var statusText = {
                finished: 'I finished it and it works.',
                in_progress: 'It is still in progress.',
                stuck: 'I got stuck and need help with it.'
            };
            lines.push(statusText[statusButton.dataset.guidedEntryStatus]);
        }
        if (lesson) lines.push('I learned ' + guidedEntrySentence(lesson));

        var text = lines.join(' ');
        var message = text || 'Fill in the questions to build your entry.';
        if (preview) preview.textContent = message;
        if (useButton) {
            useButton.disabled = !task || !statusButton;
            useButton.dataset.entryText = text;
        }

        var completed = {
            task: !!task,
            tools: tools.length > 0,
            result: !!statusButton,
            learning: !!lesson
        };
        Object.keys(completed).forEach(function (key) {
            var check = dialog.querySelector('[data-guided-entry-check="' + key + '"]');
            if (!check) return;

            var isComplete = completed[key];
            var icon = check.querySelector('[data-guided-entry-check-icon]');
            check.dataset.complete = isComplete ? 'true' : 'false';
            check.classList.toggle('bg-emerald-100', isComplete);
            check.classList.toggle('text-emerald-800', isComplete);
            check.classList.toggle('bg-slate-100', !isComplete);
            check.classList.toggle('text-slate-500', !isComplete);
            if (icon) icon.textContent = isComplete ? '✓' : '○';
        });
    }

    document.addEventListener('click', function (event) {
        var openButton = event.target.closest ? event.target.closest('[data-guided-entry-open]') : null;
        if (openButton) {
            var form = openButton.closest('form');
            var dialog = form && form.querySelector('[data-guided-entry-dialog]');
            if (dialog) {
                if (typeof dialog.showModal === 'function') dialog.showModal();
                else dialog.setAttribute('open', '');

                var taskInput = dialog.querySelector('[data-guided-entry-task]');
                if (taskInput) taskInput.focus();
            }
            return;
        }

        var closeButton = event.target.closest ? event.target.closest('[data-guided-entry-close]') : null;
        if (closeButton) {
            var closeDialog = closeButton.closest('[data-guided-entry-dialog]');
            if (closeDialog && typeof closeDialog.close === 'function') closeDialog.close();
            else if (closeDialog) closeDialog.removeAttribute('open');
            return;
        }

        var toolButton = event.target.closest ? event.target.closest('[data-guided-entry-tool]') : null;
        if (toolButton) {
            toolButton.setAttribute('aria-pressed', toolButton.getAttribute('aria-pressed') !== 'true' ? 'true' : 'false');
            updateGuidedEntry(toolButton.closest('[data-guided-entry-dialog]'));
            return;
        }

        var statusButton = event.target.closest ? event.target.closest('[data-guided-entry-status]') : null;
        if (statusButton) {
            var statusDialog = statusButton.closest('[data-guided-entry-dialog]');
            statusDialog.querySelectorAll('[data-guided-entry-status]').forEach(function (button) {
                button.setAttribute('aria-pressed', button === statusButton ? 'true' : 'false');
            });
            updateGuidedEntry(statusDialog);
            return;
        }

        var useButton = event.target.closest ? event.target.closest('[data-guided-entry-use]') : null;
        if (!useButton || useButton.disabled) return;

        var useDialog = useButton.closest('[data-guided-entry-dialog]');
        var useForm = useButton.closest('form');
        var description = useForm && useForm.querySelector('[data-ai-description]');
        if (!description) return;

        if (description.value.trim() && !window.confirm('Replace the current description with this guided entry?')) return;

        description.value = useButton.dataset.entryText || '';
        description.dispatchEvent(new Event('input', { bubbles: true }));
        description.focus();
        if (useDialog && typeof useDialog.close === 'function') useDialog.close();
        else if (useDialog) useDialog.removeAttribute('open');
    });

    document.addEventListener('input', function (event) {
        var input = event.target.closest
            ? event.target.closest('[data-guided-entry-task], [data-guided-entry-other-tool], [data-guided-entry-learning]')
            : null;
        if (!input) return;

        var dialog = input.closest('[data-guided-entry-dialog]');
        if (dialog) updateGuidedEntry(dialog);
    });

    document.addEventListener('click', function (event) {
        var dialog = event.target;
        if (dialog && dialog.matches && dialog.matches('[data-guided-entry-dialog]')) {
            if (typeof dialog.close === 'function') dialog.close();
            else dialog.removeAttribute('open');
        }
    });

    // AI Help
    function updateMeter(left) {
        var leftEl = byId('ai-left');
        var bar = byId('ai-bar');
        if (!leftEl || !bar || isNaN(left)) return;

        var limit = parseInt(leftEl.getAttribute('data-limit'), 10) || 10;
        left = Math.max(0, Math.min(limit, left));
        var color = left <= Math.ceil(limit * 0.2) ? '#C2410C' : '#6D28D9';

        leftEl.textContent = left;
        leftEl.style.color = color;
        bar.style.width = Math.round(left / limit * 100) + '%';
        bar.style.background = color;
    }

    var AI_TYPES = ['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];
    var AI_MAX_BYTES = 10 * 1024 * 1024;
    var AI_TOTAL_MAX_BYTES = 14 * 1024 * 1024;
    var AI_MAX_FILES = 5;

    // Photos are shrunk in the browser so they fit the server's upload limit.
    function shrinkForAi(file) {
        return new Promise(function (resolve) {
            if (file.type === 'application/pdf' || !window.URL) { resolve(file); return; }

            var image = new Image();
            var url = URL.createObjectURL(file);

            image.onload = function () {
                URL.revokeObjectURL(url);

                var scale = Math.min(1, 1280 / Math.max(image.width, image.height));
                var canvas = document.createElement('canvas');
                canvas.width = Math.round(image.width * scale);
                canvas.height = Math.round(image.height * scale);
                canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);

                canvas.toBlob(function (blob) {
                    resolve(blob ? new File([blob], 'photo.jpg', { type: 'image/jpeg' }) : file);
                }, 'image/jpeg', 0.8);
            };

            image.onerror = function () { URL.revokeObjectURL(url); resolve(file); };
            image.src = url;
        });
    }

    function parseNumberedLogbookTasks(text) {
        var lines = String(text || '').split(/\r?\n/);
        var marker = /^\s*(\d+[.)])\s*(.*)$/;
        var tasks = [];

        for (var i = 0; i < lines.length; i += 1) {
            var line = lines[i];
            var match = line.match(marker);

            if (match) {
                tasks.push({ marker: match[1], text: match[2].trim() });
            } else if (tasks.length && line.trim()) {
                tasks[tasks.length - 1].text += '\n' + line.trim();
            } else if (line.trim()) {
                return [];
            }
        }

        return tasks;
    }

    function createTaskAttachmentGroup(taskIndex) {
        var group = document.createElement('div');
        group.setAttribute('data-logbook-attachment-group', '');
        group.setAttribute('data-task-attachment-group', '');
        group.dataset.taskIndex = String(taskIndex);
        group.className = 'rounded-lg border border-slate-200 bg-white p-2';

        var row = document.createElement('div');
        row.className = 'flex flex-wrap items-center justify-between gap-2';

        var taskText = document.createElement('p');
        taskText.setAttribute('data-task-attachment-text', '');
        taskText.className = 'min-w-0 flex-1 truncate text-xs font-semibold text-slate-700';
        row.appendChild(taskText);

        var chooseLabel = document.createElement('label');
        chooseLabel.className = 'relative inline-flex cursor-pointer items-center rounded-md border border-blue-200 bg-blue-50 px-2.5 py-1.5 text-xs font-semibold text-blue-700 hover:bg-blue-100 focus-within:outline-none focus-within:ring-2 focus-within:ring-blue-500';
        chooseLabel.appendChild(document.createTextNode('Add files'));

        var input = document.createElement('input');
        input.type = 'file';
        input.name = 'task_attachments[' + taskIndex + '][]';
        input.multiple = true;
        input.accept = 'image/jpeg,image/png,image/webp,application/pdf';
        input.setAttribute('data-logbook-attachment-input', '');
        input.setAttribute('data-ai-file', '');
        input.setAttribute('aria-label', 'Add photos or PDF for task ' + taskIndex);
        input.className = 'absolute inset-0 h-full w-full cursor-pointer opacity-0';
        chooseLabel.appendChild(input);
        row.appendChild(chooseLabel);
        group.appendChild(row);

        var warning = document.createElement('p');
        warning.setAttribute('data-task-attachment-orphan-warning', '');
        warning.className = 'mt-1 hidden text-xs font-semibold text-amber-700';
        group.appendChild(warning);

        var previewSection = document.createElement('div');
        previewSection.setAttribute('data-logbook-attachment-preview-section', '');
        previewSection.className = 'mt-2 hidden';

        var previewList = document.createElement('div');
        previewList.setAttribute('data-logbook-attachment-previews', '');
        previewList.className = 'flex flex-wrap gap-2';
        previewSection.appendChild(previewList);
        group.appendChild(previewSection);

        var error = document.createElement('p');
        error.setAttribute('data-logbook-attachment-error', '');
        error.className = 'mt-1 hidden text-xs font-semibold text-rose-600';
        error.setAttribute('role', 'alert');
        group.appendChild(error);

        return group;
    }

    function updateTaskAttachmentGroups(form) {
        var description = form && form.querySelector('[data-task-attachment-description]');
        var panel = form && form.querySelector('[data-task-attachment-list]');
        var groups = panel && panel.querySelector('[data-task-attachment-groups]');
        var warning = panel && panel.querySelector('[data-task-attachment-warning]');
        if (!description || !panel || !groups) return;

        var formatField = form.querySelector('[data-ai-format-field]');
        var taskMarkers = (description.value.match(/^\s*(?:\d+[.)]|[-*•])\s*/gm) || []).length;
        if (formatField) formatField.classList.toggle('hidden', taskMarkers < 2);

        var tasks = parseNumberedLogbookTasks(description.value);
        var existing = {};

        groups.querySelectorAll('[data-task-attachment-group]').forEach(function (group) {
            existing[group.dataset.taskIndex] = group;
        });

        tasks.forEach(function (task, index) {
            var taskIndex = index + 1;
            var group = existing[String(taskIndex)] || createTaskAttachmentGroup(taskIndex);
            var text = task.marker + ' ' + task.text;
            group.dataset.taskIndex = String(taskIndex);
            group.querySelector('[data-task-attachment-text]').textContent =
                'Task ' + taskIndex + ': ' + text;
            group.querySelector('[data-logbook-attachment-input]').name =
                'task_attachments[' + taskIndex + '][]';

            var orphanWarning = group.querySelector('[data-task-attachment-orphan-warning]');
            orphanWarning.textContent = '';
            orphanWarning.classList.add('hidden');
            groups.appendChild(group);
            delete existing[String(taskIndex)];
        });

        var hasOrphanedFiles = false;
        Object.keys(existing).forEach(function (taskIndex) {
            var group = existing[taskIndex];
            var input = group.querySelector('[data-logbook-attachment-input]');
            var orphanWarning = group.querySelector('[data-task-attachment-orphan-warning]');

            if (input && input.files && input.files.length) {
                hasOrphanedFiles = true;
                orphanWarning.textContent = 'This task is no longer in the numbered list. Restore it or remove these images.';
                orphanWarning.classList.remove('hidden');
                groups.appendChild(group);
            } else {
                group.remove();
            }
        });

        var hasGroups = groups.querySelector('[data-task-attachment-group]') !== null;
        var hasTaskList = tasks.length > 0;
        panel.classList.toggle('hidden', !hasGroups);

        if (warning) {
            warning.textContent = hasOrphanedFiles
                ? 'Some selected task images no longer match a numbered task. Restore the task or remove those images before saving.'
                : '';
            warning.classList.toggle('hidden', !hasOrphanedFiles);
        }

        if (hasGroups && !hasTaskList) {
            panel.classList.remove('hidden');
        }
    }

    function logbookAttachmentCount(form) {
        return Array.prototype.reduce.call(
            form.querySelectorAll('[data-logbook-attachment-input]'),
            function (count, input) {
                return count + (input.files ? input.files.length : 0);
            },
            0
        );
    }

    var LOGBOOK_ATTACHMENT_MAX_BYTES = 10 * 1024 * 1024;

    function updateLogbookAttachmentLimit(form, preferredInput) {
        if (!form) return;

        var errors = form.querySelectorAll('[data-logbook-attachment-error]');
        errors.forEach(function (error) {
            if (error.dataset.uploadLimit === '1') {
                error.textContent = '';
                error.classList.add('hidden');
                delete error.dataset.uploadLimit;
            }
        });

        if (logbookAttachmentCount(form) <= 5) return;

        var group = preferredInput && preferredInput.closest('[data-logbook-attachment-group]');
        var error = group && group.querySelector('[data-logbook-attachment-error]');
        if (!error) error = errors[0];
        if (error) {
            error.textContent = 'You can select up to 5 files total, including task images.';
            error.classList.remove('hidden');
            error.dataset.uploadLimit = '1';
        }
    }

    function refreshTaskAttachmentForms(root) {
        var scope = root && root.querySelectorAll ? root : document;
        if (scope.matches && scope.matches('form')) {
            updateTaskAttachmentGroups(scope);
        }
        scope.querySelectorAll('form').forEach(function (form) {
            updateTaskAttachmentGroups(form);
        });
    }

    document.addEventListener('input', function (event) {
        var description = event.target.closest
            ? event.target.closest('[data-task-attachment-description]')
            : null;
        if (description) updateTaskAttachmentGroups(description.closest('form'));
    });

    document.addEventListener('submit', function (event) {
        var form = event.target;
        if (!form || !form.querySelector || !form.querySelector('[data-task-attachment-list]')) return;

        var tooMany = logbookAttachmentCount(form) > 5;
        var orphanWarning = form.querySelector('[data-task-attachment-warning]');
        var hasOrphanedImages = orphanWarning && !orphanWarning.classList.contains('hidden');
        var oversizedInputs = Array.prototype.filter.call(
            form.querySelectorAll('[data-logbook-attachment-input]'),
            function (input) {
                return Array.prototype.some.call(input.files || [], function (file) {
                    return file.size > LOGBOOK_ATTACHMENT_MAX_BYTES;
                });
            }
        );
        if (!tooMany && !hasOrphanedImages && !oversizedInputs.length) return;

        event.preventDefault();
        event.stopImmediatePropagation();

        if (tooMany) {
            updateLogbookAttachmentLimit(form, form.querySelector('[data-logbook-attachment-input]'));
        }

        oversizedInputs.forEach(updateLogbookAttachmentSizeError);

        var description = form.querySelector('[data-task-attachment-description]');
        if (oversizedInputs.length) {
            oversizedInputs[0].focus();
        } else if (description) {
            description.focus();
        }
    }, true);

    function updateLogbookAttachmentSizeError(input) {
        var group = input.closest('[data-logbook-attachment-group]');
        var error = group && group.querySelector('[data-logbook-attachment-error]');
        var oversized = Array.prototype.some.call(input.files || [], function (file) {
            return file.size > LOGBOOK_ATTACHMENT_MAX_BYTES;
        });

        if (!error) return;

        if (!oversized) {
            if (error.dataset.uploadSize === '1') {
                error.textContent = '';
                error.classList.add('hidden');
                delete error.dataset.uploadSize;
            }

            return;
        }

        var message = 'Each attachment must be 10 MB or smaller. Remove files over 10 MB before saving.';
        var form = input.closest('form');
        if (form && logbookAttachmentCount(form) > 5) {
            message += ' You can select up to 5 files total, including task images.';
        }

        error.textContent = message;
        error.classList.remove('hidden');
        error.dataset.uploadSize = '1';
    }

    function releaseLogbookAttachmentPreviews(input) {
        (input.__logbookPendingAttachments || []).forEach(function (item) {
            if (item.previewUrl) URL.revokeObjectURL(item.previewUrl);
        });
        input.__logbookPendingAttachments = [];
    }

    function renderLogbookAttachmentPreviews(input) {
        var group = input.closest('[data-logbook-attachment-group]');
        var section = group && group.querySelector('[data-logbook-attachment-preview-section]');
        var previewList = group && group.querySelector('[data-logbook-attachment-previews]');
        var error = group && group.querySelector('[data-logbook-attachment-error]');
        var pending = input.__logbookPendingAttachments || [];

        if (!section || !previewList) return;

        section.classList.toggle('hidden', pending.length === 0);
        if (error) {
            error.textContent = '';
            error.classList.add('hidden');
            delete error.dataset.uploadSize;
        }

        previewList.innerHTML = pending.map(function (item, index) {
            var fileName = popupEscape(item.file.name);
            var isTooLarge = item.file.size > LOGBOOK_ATTACHMENT_MAX_BYTES;
            var preview = item.previewUrl
                ? '<button type="button" data-logbook-image-preview="' + popupEscape(item.previewUrl) +
                    '" data-logbook-image-name="' + fileName + '" aria-label="Preview ' + fileName +
                    '" class="block h-full w-full cursor-zoom-in bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-blue-500"><img src="' +
                    popupEscape(item.previewUrl) + '" alt="Selected image: ' + fileName +
                    '" class="h-full w-full object-contain p-1"></button>'
                : '<div class="flex h-full flex-col items-center justify-center gap-2 bg-slate-50 p-2 text-slate-500"><i class="fa-solid ' +
                    (item.file.type === 'application/pdf' ? 'fa-file-pdf text-rose-500' : 'fa-file-lines text-blue-600') +
                    ' text-2xl"></i><span class="max-w-full truncate text-xs font-semibold">' + fileName + '</span></div>';

            return '<div class="relative h-32 w-44 overflow-hidden rounded-lg border border-blue-200 bg-white ring-1 ring-blue-50 sm:h-36 sm:w-48">' +
                preview +
                '<span class="absolute inset-x-0 bottom-0 truncate bg-slate-900/65 px-1.5 py-1 text-[10px] text-white">' + fileName + '</span>' +
                '<span class="absolute left-1 top-1 rounded ' + (isTooLarge ? 'bg-rose-600' : 'bg-blue-600') + ' px-1.5 py-0.5 text-[9px] font-bold text-white">' +
                (isTooLarge ? 'Over 10 MB' : 'Pending') + '</span>' +
                '<button type="button" data-remove-logbook-attachment="' + index + '" aria-label="Remove ' + fileName +
                ' from pending uploads" title="Remove file" class="absolute right-1 top-1 flex h-5 w-5 items-center justify-center rounded-full bg-white/80 text-[9px] text-slate-500 shadow-sm transition hover:bg-white hover:text-rose-500"><i class="fa-solid fa-xmark"></i></button>' +
                '</div>';
        }).join('');
    }

    var logbookImageReturnFocus = null;
    var logbookImageBodyWasLocked = false;

    function closeLogbookImagePreview() {
        var lightbox = byId('logbook-image-lightbox');
        if (!lightbox || lightbox.classList.contains('hidden')) return;

        lightbox.classList.add('hidden');
        lightbox.classList.remove('flex');
        lightbox.querySelector('[data-logbook-lightbox-image]').src = '';
        lightbox.querySelector('[data-logbook-lightbox-caption]').textContent = '';
        if (!logbookImageBodyWasLocked) document.body.classList.remove('overflow-hidden');
        if (logbookImageReturnFocus && document.body.contains(logbookImageReturnFocus)) logbookImageReturnFocus.focus();
        logbookImageReturnFocus = null;
    }

    function openLogbookImagePreview(button) {
        var lightbox = byId('logbook-image-lightbox');
        if (!lightbox) return;

        lightbox.querySelector('[data-logbook-lightbox-image]').src = button.getAttribute('data-logbook-image-preview');
        lightbox.querySelector('[data-logbook-lightbox-image]').alt = button.getAttribute('data-logbook-image-name');
        lightbox.querySelector('[data-logbook-lightbox-caption]').textContent = button.getAttribute('data-logbook-image-name');
        logbookImageReturnFocus = button;
        logbookImageBodyWasLocked = document.body.classList.contains('overflow-hidden');
        lightbox.classList.remove('hidden');
        lightbox.classList.add('flex');
        document.body.classList.add('overflow-hidden');
        lightbox.focus();
    }

    document.addEventListener('click', function (event) {
        var preview = event.target.closest ? event.target.closest('[data-logbook-image-preview]') : null;
        if (preview) {
            event.preventDefault();
            openLogbookImagePreview(preview);
            return;
        }

        var lightbox = byId('logbook-image-lightbox');
        if (lightbox && !lightbox.classList.contains('hidden') &&
            (event.target === lightbox || (event.target.closest && event.target.closest('[data-logbook-image-close]')))) {
            closeLogbookImagePreview();
        }
    });

    document.addEventListener('keydown', function (event) {
        var lightbox = byId('logbook-image-lightbox');
        if (event.key === 'Escape' && lightbox && !lightbox.classList.contains('hidden')) {
            closeLogbookImagePreview();
        }
    });

    document.addEventListener('change', function (event) {
        var input = event.target.closest ? event.target.closest('[data-logbook-attachment-input]') : null;
        if (!input) return;

        releaseLogbookAttachmentPreviews(input);
        input.__logbookPendingAttachments = Array.prototype.slice.call(input.files || []).map(function (file) {
            return {
                file: file,
                previewUrl: file.type.indexOf('image/') === 0 && window.URL && URL.createObjectURL
                    ? URL.createObjectURL(file)
                    : null
            };
        });
        renderLogbookAttachmentPreviews(input);
        updateLogbookAttachmentLimit(input.closest('form'), input);
        updateLogbookAttachmentSizeError(input);
    });

    document.addEventListener('async:success', function (event) {
        var source = event.target;
        if (!source || !source.querySelectorAll) return;

        source.querySelectorAll('[data-logbook-attachment-input]').forEach(function (input) {
            releaseLogbookAttachmentPreviews(input);
            renderLogbookAttachmentPreviews(input);
        });
        refreshTaskAttachmentForms(source);
    });

    document.addEventListener('click', function (event) {
        var button = event.target.closest ? event.target.closest('[data-remove-logbook-attachment]') : null;
        if (!button) return;

        event.preventDefault();
        var group = button.closest('[data-logbook-attachment-group]');
        var form = button.closest('form');
        var input = group && group.querySelector('[data-logbook-attachment-input]');
        if (!input) return;

        var pending = input.__logbookPendingAttachments || [];
        var index = parseInt(button.getAttribute('data-remove-logbook-attachment'), 10);
        if (!pending[index]) return;

        if (pending.length > 1) {
            if (typeof DataTransfer === 'undefined') {
                var error = form.querySelector('[data-logbook-attachment-error]');
                if (error) {
                    error.textContent = 'Your browser cannot remove one file from the selection. Please use a recent browser.';
                    error.classList.remove('hidden');
                }
                return;
            }

            var transfer = new DataTransfer();
            pending.forEach(function (item, itemIndex) {
                if (itemIndex !== index) transfer.items.add(item.file);
            });
            input.files = transfer.files;
        } else {
            input.value = '';
        }

        input.dispatchEvent(new Event('change', { bubbles: true }));
    });

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', function () {
            refreshTaskAttachmentForms(document);
        });
    } else {
        refreshTaskAttachmentForms(document);
    }

    function selectedAiAttachments(aiForm) {
        if (!aiForm) return [];

        var selected = [];
        aiForm.querySelectorAll('[data-task-attachment-group] [data-ai-file]').forEach(function (input) {
            var group = input.closest('[data-task-attachment-group]');
            var task = group && group.dataset.taskIndex ? parseInt(group.dataset.taskIndex, 10) : null;
            Array.prototype.forEach.call(input.files || [], function (file) {
                selected.push({ file: file, task: task });
            });
        });

        aiForm.querySelectorAll('[data-logbook-attachment-group]:not([data-task-attachment-group]) [data-ai-file]').forEach(function (input) {
            Array.prototype.forEach.call(input.files || [], function (file) {
                selected.push({ file: file, task: null });
            });
        });

        return selected;
    }

    document.addEventListener('change', function (event) {
        var fileInput = event.target.closest ? event.target.closest('[data-ai-file]') : null;
        if (!fileInput) return;

        var aiForm = fileInput.closest('form');
        var readBox = aiForm && aiForm.querySelector('[data-ai-read-file-box]');
        var readCheck = aiForm && aiForm.querySelector('[data-ai-read-file]');
        if (!readBox) return;

        var usable = selectedAiAttachments(aiForm).some(function (item) {
            return AI_TYPES.indexOf(item.file.type) !== -1;
        });
        readBox.classList.toggle('hidden', !usable);
        if (!usable && readCheck) readCheck.checked = false;
    });

    document.addEventListener('click', async function (event) {
        var btn = event.target.closest ? event.target.closest('[data-ai-help-button]') : null;
        if (!btn) return;

        event.preventDefault();
        if (btn.dataset.busy || btn.disabled) return;

        var aiForm = btn.closest('form');
        var field = aiForm && aiForm.querySelector('[data-ai-description]');
        var itemCard = btn.closest('[data-entry-check-item]');
        var status = itemCard
            ? itemCard.querySelector('[data-ai-item-status]')
            : (aiForm && aiForm.querySelector('[data-ai-help-status]'));
        var label = btn.querySelector('[data-ai-help-label]');
        var readCheck = aiForm && aiForm.querySelector('[data-ai-read-file]');
        var roleInput = aiForm && aiForm.querySelector('[data-ai-role]');
        var backgroundInput = aiForm && aiForm.querySelector('[data-ai-background]');
        var chosenAttachments = !itemCard && readCheck && readCheck.checked
            ? selectedAiAttachments(aiForm)
            : [];
        var chosen = chosenAttachments.filter(function (item) {
            return AI_TYPES.indexOf(item.file.type) !== -1;
        });
        var sourceText = itemCard ? itemCard.dataset.entryText : (field ? field.value : '');

        if (!field || !status || !label) return;

        var setStatus = function (text, color) {
            status.textContent = text;
            status.style.color = color;
        };

        if (!sourceText.trim() && !chosen.length) {
            setStatus('Type a few words about what you did, or select photos/PDF files and let AI Help read them.', '#C2410C');
            if (!itemCard) field.focus();
            return;
        }

        btn.dataset.busy = '1';
        btn.disabled = true;
        label.textContent = 'Working...';
        setStatus(chosen.length ? ('Reading '+chosen.length+' attached file(s) and writing a draft...') : 'Writing a draft...', '#5B6478');

        try {
            var weekInput = aiForm.querySelector('[name="week_no"]');
            var dateInput = aiForm.querySelector('[name="activity_date"]');
            var body = new FormData();
            body.append('week_no', weekInput ? weekInput.value : '');
            body.append('activity_date', dateInput ? dateInput.value : '');
            body.append('description', sourceText);
            body.append('role', roleInput ? roleInput.value : '');
            body.append('background', backgroundInput ? backgroundInput.value : '');
            var formatInput = aiForm.querySelector('[data-ai-format]:checked');
            var numberedTaskCount = (sourceText.match(/^\s*(?:\d+[.)]|[-*•])\s*/gm) || []).length;
            var outputFormat = itemCard
                ? 'task'
                : (numberedTaskCount > 1
                    ? (formatInput ? formatInput.value : 'numbered')
                    : 'paragraph');
            body.append('format', outputFormat);

            if (chosen.length) {
                var totalBytes = 0;
                var sentCount = 0;
                var skippedNames = [];

                for (var chosenIndex = 0; chosenIndex < chosen.length; chosenIndex += 1) {
                    var chosenItem = chosen[chosenIndex];
                    var original = chosenItem.file;

                    if (sentCount >= AI_MAX_FILES) {
                        skippedNames.push(original.name + ' (only 5 files can be analysed)');
                        continue;
                    }

                    if (original.size > AI_MAX_BYTES) {
                        skippedNames.push(original.name + ' (larger than 10 MB)');
                        continue;
                    }

                    var prepared = await shrinkForAi(original);
                    if (prepared.size > AI_MAX_BYTES) {
                        skippedNames.push(original.name + ' (larger than 10 MB after preparation)');
                        continue;
                    }

                    if (totalBytes + prepared.size > AI_TOTAL_MAX_BYTES) {
                        skippedNames.push(original.name + ' (exceeds the 14 MB combined attachment budget)');
                        continue;
                    }

                    body.append('attachments[]', prepared, original.name || prepared.name || 'attachment');
                    body.append('attachment_tasks[]', chosenItem.task ? String(chosenItem.task) : '');
                    totalBytes += prepared.size;
                    sentCount += 1;
                }

                if (sentCount) {
                    body.append('use_file', '1');
                }

                if (skippedNames.length) {
                    setStatus('Skipped: ' + skippedNames.join('; ') + '.', '#C2410C');
                }
            }

            var tokenInput = aiForm.querySelector('input[name="_token"]');
            var response = await fetch('/student/logbook/ai-help', {
                method: 'POST',
                headers: {
                    'X-CSRF-TOKEN': tokenInput ? tokenInput.value : '',
                    'Accept': 'application/json'
                },
                credentials: 'same-origin',
                body: body
            });

            var remaining = response.headers.get('X-AI-Remaining');
            if (remaining !== null) updateMeter(parseInt(remaining, 10));

            var data = null;
            try { data = await response.json(); } catch (parseError) { data = null; }

            if (response.status === 429) {
                throw new Error((data && data.message) || 'Too many requests. Please wait a moment and try again.');
            }
            if (!response.ok) {
                if (response.status === 503 && data && data.message) {
                    throw new Error(data.message);
                }
                if (response.status >= 500) {
                    throw new Error('We could not generate the suggestion right now. Check your internet connection and try again. If you are connected, please try again later.');
                }
                throw new Error((data && data.message) || ('HTTP ' + response.status));
            }
            if (!data || !data.text) {
                throw new Error('No text field in response');
            }
            var skippedSuffix = '';
            if (Array.isArray(data.skipped_files) && data.skipped_files.length) {
                skippedSuffix = ' Skipped: ' + data.skipped_files.map(function (item) {
                    return item.name + ' (' + item.reason + ')';
                }).join('; ') + '.';
            }

            if (itemCard) {
                var polishedText = itemCard.querySelector('[data-ai-polished-text]');
                var polishedBox = itemCard.querySelector('[data-ai-polished-box]');
                if (!polishedText || !polishedBox) {
                    throw new Error('The polished sentence could not be displayed.');
                }

                polishedText.textContent = data.text;
                polishedBox.classList.remove('hidden');
                setStatus('Optional rewrite ready. Review it before using.' + skippedSuffix, data.fallback ? '#C2410C' : '#10b981');
            } else {
                var preview = aiForm.querySelector('[data-ai-preview]');
                if (field.value !== sourceText) {
                    setStatus('Your notes changed while AI Help was working. Generate a new draft for the latest text.', '#C2410C');
                } else if (preview) {
                    var previewText = preview.querySelector('[data-ai-preview-text]');
                    if (!previewText) {
                        throw new Error('The AI draft preview could not be displayed.');
                    }

                    preview.dataset.sourceText = sourceText;
                    preview.dataset.draftText = data.text;
                    previewText.textContent = data.text;
                    preview.classList.remove('hidden');
                    setStatus('Draft ready. Review it and choose whether to use it.' + skippedSuffix, data.fallback ? '#C2410C' : '#10b981');
                } else {
                    field.value = data.text;
                    field.dispatchEvent(new Event('input', { bubbles: true }));
                    field.focus();
                    setStatus(data.message || 'Draft inserted. Please check it.', data.fallback ? '#C2410C' : '#10b981');
                }
            }
        } catch (error) {
            var connectionIssue = !navigator.onLine || error instanceof TypeError;
            var message = connectionIssue
                ? 'Could not connect to the app. Check your internet connection and try again. Your notes are still here.'
                : (error.message || 'Unable to generate text.');
            setStatus(message, connectionIssue ? '#C2410C' : '#ef4444');
        } finally {
            delete btn.dataset.busy;
            var left = COOLDOWN_SECONDS;
            label.textContent = 'Wait ' + left + 's';
            var timer = setInterval(function () {
                left -= 1;

                if (left <= 0) {
                    clearInterval(timer);
                    btn.disabled = false;
                    label.textContent = 'AI Help';
                } else {
                    label.textContent = 'Wait ' + left + 's';
                }
            }, 1000);
        }
    });

    document.addEventListener('input', function (event) {
        var field = event.target.closest ? event.target.closest('[data-ai-description]') : null;
        if (!field) return;

        var aiForm = field.closest('form');
        var preview = aiForm && aiForm.querySelector('[data-ai-preview]');
        if (!preview || preview.classList.contains('hidden')) return;

        preview.classList.add('hidden');
        delete preview.dataset.sourceText;
        delete preview.dataset.draftText;
        var status = aiForm.querySelector('[data-ai-help-status]');
        if (status) status.textContent = 'Your notes changed. Generate a new draft to preview the latest text.';
    });

    document.addEventListener('change', function (event) {
        var format = event.target.closest ? event.target.closest('[data-ai-format]') : null;
        if (!format) return;

        var aiForm = format.closest('form');
        var preview = aiForm && aiForm.querySelector('[data-ai-preview]');
        if (!preview || preview.classList.contains('hidden')) return;

        preview.classList.add('hidden');
        delete preview.dataset.sourceText;
        delete preview.dataset.draftText;
        var status = aiForm.querySelector('[data-ai-help-status]');
        if (status) status.textContent = 'The output format changed. Generate a new draft to preview it.';
    });

    document.addEventListener('click', function (event) {
        var applyButton = event.target.closest ? event.target.closest('[data-ai-apply]') : null;
        var dismissButton = event.target.closest ? event.target.closest('[data-ai-dismiss]') : null;
        var button = applyButton || dismissButton;
        if (!button) return;

        event.preventDefault();
        var aiForm = button.closest('form');
        var field = aiForm && aiForm.querySelector('[data-ai-description]');
        var preview = aiForm && aiForm.querySelector('[data-ai-preview]');
        var status = aiForm && aiForm.querySelector('[data-ai-help-status]');
        if (!field || !preview) return;

        if (applyButton) {
            if (field.value !== preview.dataset.sourceText) {
                if (status) status.textContent = 'Your notes changed. Generate a new draft before using this preview.';
                preview.classList.add('hidden');
                return;
            }

            field.value = preview.dataset.draftText || '';
            field.dispatchEvent(new Event('input', { bubbles: true }));
            field.focus();
            if (status) status.textContent = 'Draft applied. Review and edit anything that is not exactly what you did.';
        } else if (status) {
            status.textContent = 'Your original notes were kept.';
        }

        preview.classList.add('hidden');
        delete preview.dataset.sourceText;
        delete preview.dataset.draftText;
    });

    document.addEventListener('submit', function (event) {
        var editForm = event.target.closest ? event.target.closest('form[data-edit-logbook-form]') : null;
        if (!editForm) return;

        var field = editForm.querySelector('[data-edit-description]');
        var error = editForm.querySelector('[data-edit-description-error]');
        if (!field || !error) return;

        var length = field.value.trim().length;
        var message = length === 0
            ? 'No description written. Please describe what you did before saving.'
            : (length < 10
                ? 'Your description is too short (' + length + '/10 characters). Please write at least 10 characters.'
                : '');

        error.textContent = message;
        error.classList.toggle('hidden', !message);

        if (message) {
            event.preventDefault();
            event.stopImmediatePropagation();
            field.focus();
        }
    }, true);

    document.addEventListener('input', function (event) {
        var field = event.target.closest ? event.target.closest('[data-edit-description]') : null;
        if (!field) return;

        var error = field.closest('form').querySelector('[data-edit-description-error]');
        if (error && field.value.trim().length >= 10) {
            error.textContent = '';
            error.classList.add('hidden');
        }
    });

    document.addEventListener('click', async function (event) {
        var button = event.target.closest ? event.target.closest('[data-delete-attachment]') : null;
        if (!button || button.disabled) return;

        event.preventDefault();
        if (!window.confirm('Remove this attachment from the logbook entry?')) return;

        button.disabled = true;

        try {
            var form = button.closest('form');
            var token = form && form.querySelector('input[name="_token"]');
            var response = await fetch(button.dataset.deleteAttachment, {
                method: 'POST',
                headers: {
                    'X-CSRF-TOKEN': token ? token.value : '',
                    'X-Requested-With': 'XMLHttpRequest',
                    'Accept': 'application/json'
                },
                credentials: 'same-origin'
            });
            var data = {};
            try { data = await response.json(); } catch (error) {}

            if (!response.ok) {
                throw new Error(data.message || ('HTTP ' + response.status));
            }

            var row = button.closest('[data-attachment-row]');
            if (row) {
                var list = row.closest('[data-attachment-list]');
                row.remove();
                if (list && !list.querySelector('[data-attachment-row]')) {
                    list.classList.add('hidden');
                    var empty = list.parentElement.querySelector('[data-no-attachments]');
                    if (empty) empty.classList.remove('hidden');
                }
            }
            if (window.asyncToast) window.asyncToast(data.message || 'Attachment removed.', 'success');
        } catch (error) {
            if (window.asyncToast) window.asyncToast('Edit failed: ' + (error.message || 'The attachment could not be deleted.'), 'error');
        } finally {
            if (document.body.contains(button)) button.disabled = false;
        }
    });

    // Calendar and to-do card.
    // Click a day: the day tab (right side) shows that day. Other tabs filter the task list.
    var calSelected = null;
    var todoTab = 'all';          // 'day' | 'all' | 'overdue' | 'upcoming'
    var dashboardTasksOnly = false;
    var dashboardTaskFilterKey = '';
    var dashboardTaskListType = null;
    var dashboardCalendarView = 'month';
    var dashboardCalendarMonth = null;

    function parseCalendarDate(dateKey) {
        var parts = String(dateKey || '').split('-').map(Number);
        if (parts.length !== 3 || parts.some(function (part) { return !Number.isFinite(part); })) return null;

        return new Date(parts[0], parts[1] - 1, parts[2]);
    }

    function formatCalendarDate(date) {
        return date.getFullYear() + '-' +
            String(date.getMonth() + 1).padStart(2, '0') + '-' +
            String(date.getDate()).padStart(2, '0');
    }

    function addCalendarDays(dateKey, days) {
        var date = parseCalendarDate(dateKey);
        if (!date) return null;
        date.setDate(date.getDate() + days);

        return formatCalendarDate(date);
    }

    function getCalendarWeekDays(dateKey) {
        var date = parseCalendarDate(dateKey);
        if (!date) return [];

        date.setDate(date.getDate() - ((date.getDay() + 6) % 7));
        var days = [];
        for (var index = 0; index < 7; index++) {
            days.push(formatCalendarDate(date));
            date.setDate(date.getDate() + 1);
        }

        return days;
    }

    function addCalendarMonths(monthKey, amount) {
        var parts = String(monthKey || '').split('-').map(Number);
        if (parts.length !== 2 || parts.some(function (part) { return !Number.isFinite(part); })) return null;

        return formatCalendarDate(new Date(parts[0], parts[1] - 1 + amount, 1)).slice(0, 7);
    }

    function getCalendarMonthGrid(monthKey) {
        var firstDay = parseCalendarDate(monthKey + '-01');
        if (!firstDay) return [];

        var lastDay = new Date(firstDay.getFullYear(), firstDay.getMonth() + 1, 0);

        return [
            getCalendarWeekDays(formatCalendarDate(firstDay))[0],
            getCalendarWeekDays(formatCalendarDate(lastDay))[6]
        ];
    }

    function applyCalendar(key) {
        var card = byId('calendar-card');
        if (!card) return;

        // The day panels live in the to-do card, so search the whole page.
        var panels = document.querySelectorAll('[data-cal-panel]');
        var found = false;

        panels.forEach(function (panel) {
            if (panel.getAttribute('data-cal-panel') === key) found = true;
        });

        if (!found) key = card.getAttribute('data-today');
        calSelected = key;

        panels.forEach(function (panel) {
            panel.classList.toggle('hidden', panel.getAttribute('data-cal-panel') !== key);
        });

        card.querySelectorAll('[data-cal-day]').forEach(function (button) {
            var on = button.getAttribute('data-cal-day') === key;
            button.classList.toggle('is-sel', on);
            button.setAttribute('aria-pressed', on ? 'true' : 'false');
        });

        // Keep the day tab label and count in step with the selected day.
        var active = document.querySelector('[data-cal-panel="' + key + '"]');
        var label = document.querySelector('[data-day-label]');
        var count = document.querySelector('[data-day-count]');

        if (active && label) label.textContent = active.getAttribute('data-cal-short');
        if (active && count) count.textContent = active.getAttribute('data-cal-count');
    }

    function applyDashboardCalendarView() {
        var card = byId('calendar-card');
        if (!card) return;

        if (!dashboardCalendarMonth) {
            dashboardCalendarMonth = card.getAttribute('data-calendar-month') || (card.getAttribute('data-today') || '').slice(0, 7);
        }
        var firstMonth = card.getAttribute('data-first-month') || '';
        var lastMonth = card.getAttribute('data-last-month') || '';

        var isWeekView = dashboardCalendarView === 'week';
        var selectedDate = calSelected || card.getAttribute('data-today');
        var weekDays = isWeekView ? getCalendarWeekDays(selectedDate) : [];
        var weekDates = new Set(weekDays);
        var monthGrid = getCalendarMonthGrid(dashboardCalendarMonth);
        var firstWeekStart = card.getAttribute('data-week-one-start') || '';
        var lastWeekStart = card.getAttribute('data-last-week-start') || '';
        var availableDates = new Set(Array.from(card.querySelectorAll('[data-cal-day]')).map(function (button) {
            return button.getAttribute('data-cal-day');
        }));
        var isMobile = window.matchMedia('(max-width: 767px)').matches;
        card.classList.toggle('is-week-view', isWeekView);

        card.querySelectorAll('[data-cal-day]').forEach(function (button) {
            var dateKey = button.getAttribute('data-cal-day');
            var isCurrentDisplayedMonth = dateKey.slice(0, 7) === dashboardCalendarMonth;
            var isMonthGridDate = monthGrid.length === 2 && dateKey >= monthGrid[0] && dateKey <= monthGrid[1];
            var isVisible = isWeekView ? weekDates.has(dateKey) : isMonthGridDate;
            button.hidden = !isVisible;
            button.setAttribute('data-cal-in-month', isCurrentDisplayedMonth ? 'true' : 'false');

            var content = button.querySelector('[data-calendar-day-content]');
            if (content) {
                content.hidden = isWeekView
                    ? !weekDates.has(dateKey)
                    : !isCurrentDisplayedMonth;
            }

            var weekday = button.querySelector('[data-calendar-weekday]');
            if (weekday) weekday.hidden = !(isWeekView && isMobile);
        });

        card.querySelectorAll('[data-calendar-nav]').forEach(function (button) {
            var direction = button.getAttribute('data-calendar-nav') === 'prev' ? -7 : 7;
            var disabled;
            if (isWeekView) {
                var targetDate = addCalendarDays(selectedDate, direction);
                var targetWeekStart = targetDate ? getCalendarWeekDays(targetDate)[0] : null;
                var currentWeekStart = getCalendarWeekDays(selectedDate)[0];
                disabled = !targetDate || !availableDates.has(targetDate);
                if (firstWeekStart && currentWeekStart < firstWeekStart) {
                    disabled = disabled || direction < 0;
                } else if (lastWeekStart && currentWeekStart > lastWeekStart) {
                    disabled = disabled || direction > 0;
                } else {
                    disabled = disabled
                        || (!!firstWeekStart && targetWeekStart < firstWeekStart)
                        || (!!lastWeekStart && targetWeekStart > lastWeekStart);
                }
            } else {
                var monthDirection = button.getAttribute('data-calendar-nav') === 'prev' ? -1 : 1;
                var targetMonth = addCalendarMonths(dashboardCalendarMonth, monthDirection);
                disabled = !targetMonth;
                if (firstMonth && dashboardCalendarMonth < firstMonth) {
                    disabled = disabled || monthDirection < 0;
                } else if (lastMonth && dashboardCalendarMonth > lastMonth) {
                    disabled = disabled || monthDirection > 0;
                } else {
                    disabled = disabled
                        || (!!firstMonth && targetMonth < firstMonth)
                        || (!!lastMonth && targetMonth > lastMonth);
                }
            }
            button.disabled = disabled;
            button.setAttribute('aria-disabled', disabled ? 'true' : 'false');
            button.classList.toggle('cursor-not-allowed', disabled);
            button.classList.toggle('opacity-40', disabled);
        });

        var title = card.querySelector('[data-calendar-title]');
        if (title) {
            if (isWeekView && weekDays.length) {
                var start = parseCalendarDate(weekDays[0]);
                var end = parseCalendarDate(weekDays[6]);
                var options = { month: 'short', day: 'numeric' };
                var weekLabel = '';
                var firstWeekDate = parseCalendarDate(firstWeekStart);
                var totalWeeks = Number(card.getAttribute('data-total-weeks') || 0);
                if (firstWeekDate) {
                    var elapsedWeeks = Math.round((
                        Date.UTC(start.getFullYear(), start.getMonth(), start.getDate())
                        - Date.UTC(firstWeekDate.getFullYear(), firstWeekDate.getMonth(), firstWeekDate.getDate())
                    ) / 604800000);
                    var weekNumber = elapsedWeeks + 1;
                    if (weekNumber >= 1 && weekNumber <= totalWeeks) weekLabel = 'W' + weekNumber + ' · ';
                }
                title.textContent = weekLabel + start.toLocaleDateString(undefined, options) + ' – ' +
                    end.toLocaleDateString(undefined, options) + ', ' + end.getFullYear();
            } else {
                var monthDate = parseCalendarDate(dashboardCalendarMonth + '-01');
                title.textContent = monthDate
                    ? monthDate.toLocaleDateString(undefined, { month: 'long', year: 'numeric' })
                    : title.getAttribute('data-calendar-month-title') || '';
            }
        }

        card.querySelectorAll('[data-web-view]').forEach(function (button) {
            var active = button.getAttribute('data-web-view') === dashboardCalendarView;
            button.setAttribute('aria-pressed', active ? 'true' : 'false');
            button.classList.toggle('bg-white', active);
            button.classList.toggle('text-[#3158D8]', active);
            button.classList.toggle('shadow-sm', active);
            button.classList.toggle('text-[#64748B]', !active);
            button.classList.toggle('hover:text-[#1E293B]', !active);
        });

        positionDashboardDayPopup();
    }

    function applyDashboardTaskFilter(restore) {
        var card = byId('calendar-card');
        if (!card) return;

        var key = card.getAttribute('data-task-filter-key') || 'student-dashboard-calendar-tasks-only';
        if (restore || key !== dashboardTaskFilterKey) {
            dashboardTaskFilterKey = key;
            try {
                dashboardTasksOnly = window.localStorage.getItem(key) === 'true';
            } catch (error) {
                dashboardTasksOnly = false;
                console.error('Unable to restore the student calendar task filter.', error);
            }
        }

        card.querySelectorAll('[data-calendar-agenda-item]').forEach(function (item) {
            var isTask = item.getAttribute('data-agenda-type') === 'task';
            item.classList.toggle('hidden', dashboardTasksOnly && !isTask);
        });
        card.querySelectorAll('[data-calendar-agenda-list]').forEach(function (list) {
            var hasVisibleItems = Array.from(list.querySelectorAll('[data-calendar-agenda-item]'))
                .some(function (item) { return !item.classList.contains('hidden'); });
            list.classList.toggle('hidden', !hasVisibleItems);
        });
        card.querySelectorAll('[data-cal-more="other"]').forEach(function (item) {
            item.classList.toggle('hidden', dashboardTasksOnly);
        });
        card.querySelectorAll('[data-calendar-note-sticky]').forEach(function (item) {
            item.classList.toggle('hidden', dashboardTasksOnly);
        });
        card.querySelectorAll('[data-calendar-dot-type]').forEach(function (dot) {
            dot.classList.toggle('hidden', dashboardTasksOnly && dot.getAttribute('data-calendar-dot-type') !== 'task');
        });
        card.querySelectorAll('[data-calendar-mobile-dots]').forEach(function (wrapper) {
            var hasVisibleDots = Array.from(wrapper.querySelectorAll('[data-calendar-dot-type]'))
                .some(function (dot) { return !dot.classList.contains('hidden'); });
            wrapper.classList.toggle('hidden', !hasVisibleDots);
        });

        var toggle = card.querySelector('[data-calendar-tasks-toggle]');
        if (toggle) {
            toggle.setAttribute('aria-pressed', dashboardTasksOnly ? 'true' : 'false');
        }
        applyDashboardCalendarToolbar();
    }

    function applyDashboardCalendarToolbar() {
        var card = byId('calendar-card');
        if (!card) return;

        var allEvents = card.querySelector('[data-calendar-all-events]');
        var isAllEvents = !dashboardTaskListType && !dashboardTasksOnly;
        if (allEvents) {
            allEvents.setAttribute('aria-pressed', isAllEvents ? 'true' : 'false');
            allEvents.classList.toggle('bg-[#0029B9]', isAllEvents);
            allEvents.classList.toggle('text-white', isAllEvents);
            allEvents.classList.toggle('shadow-sm', isAllEvents);
            allEvents.classList.toggle('bg-white', !isAllEvents);
            allEvents.classList.toggle('text-[#444655]', !isAllEvents);
            allEvents.classList.toggle('border', !isAllEvents);
            allEvents.classList.toggle('border-[#C5C5D7]/60', !isAllEvents);
        }

        card.querySelectorAll('[data-task-list-toggle]').forEach(function (button) {
            var type = button.getAttribute('data-task-list-toggle');
            var active = type === dashboardTaskListType;
            var inactive = !active;
            button.setAttribute('aria-pressed', active ? 'true' : 'false');
            button.classList.toggle('bg-[#BF0715]', active && type === 'overdue');
            button.classList.toggle('bg-[#FFDAD6]/60', inactive && type === 'overdue');
            button.classList.toggle('text-[#93000B]', inactive && type === 'overdue');
            button.classList.toggle('border-[#BF0715]/20', inactive && type === 'overdue');
            button.classList.toggle('hover:bg-[#FFDAD6]', inactive && type === 'overdue');
            button.classList.toggle('bg-[#0029B9]', active && type === 'open');
            button.classList.toggle('bg-[#EFF4FF]', inactive && type === 'open');
            button.classList.toggle('text-[#0029B9]', inactive && type === 'open');
            button.classList.toggle('border-[#C5C5D7]/60', inactive && type === 'open');
            button.classList.toggle('hover:bg-[#E5EEFF]', inactive && type === 'open');
            button.classList.toggle('text-white', active);
            button.classList.toggle('border-transparent', active);
        });

        var tasksOnly = card.querySelector('[data-calendar-tasks-toggle]');
        if (tasksOnly) {
            tasksOnly.classList.toggle('bg-[#0029B9]', dashboardTasksOnly);
            tasksOnly.classList.toggle('text-white', dashboardTasksOnly);
            tasksOnly.classList.toggle('border-[#0029B9]', dashboardTasksOnly);
            tasksOnly.classList.toggle('bg-white', !dashboardTasksOnly);
            tasksOnly.classList.toggle('text-[#444655]', !dashboardTasksOnly);
            tasksOnly.classList.toggle('border-[#C5C5D7]/60', !dashboardTasksOnly);
        }
    }

    function setDashboardTasksOnly(enabled) {
        dashboardTasksOnly = enabled;
        applyDashboardTaskFilter(false);

        if (!dashboardTaskFilterKey) return;
        try {
            window.localStorage.setItem(dashboardTaskFilterKey, dashboardTasksOnly ? 'true' : 'false');
        } catch (error) {
            console.error('Unable to save the student calendar task filter.', error);
        }
    }

    function applyDashboardTaskList(type) {
        var card = byId('calendar-card');
        if (!card) return;

        var panel = card.querySelector('[data-dashboard-task-panel]');
        if (!panel) return;

        dashboardTaskListType = dashboardTaskListType === type ? null : type;
        panel.classList.toggle('hidden', !dashboardTaskListType);
        panel.querySelector('[data-dashboard-task-heading]').textContent =
            dashboardTaskListType === 'overdue' ? 'Overdue tasks' : 'Open tasks';

        var shown = 0;
        panel.querySelectorAll('[data-dashboard-task-row]').forEach(function (row) {
            var visible = dashboardTaskListType === 'open' ||
                (dashboardTaskListType === 'overdue' && row.getAttribute('data-overdue') === 'true');
            row.classList.toggle('hidden', !visible);
            if (visible) shown++;
        });

        var empty = panel.querySelector('[data-dashboard-task-empty]');
        if (empty) {
            empty.textContent = dashboardTaskListType === 'overdue'
                ? 'No overdue tasks. You’re all caught up.'
                : 'No open tasks.';
            empty.classList.toggle('hidden', !dashboardTaskListType || shown > 0);
        }

        card.querySelectorAll('[data-task-list-toggle]').forEach(function (button) {
            var expanded = button.getAttribute('data-task-list-toggle') === dashboardTaskListType;
            button.setAttribute('aria-expanded', expanded ? 'true' : 'false');
        });
        applyDashboardCalendarToolbar();
    }

    function clearDashboardTaskList() {
        var card = byId('calendar-card');
        if (!card) return;

        dashboardTaskListType = null;
        var panel = card.querySelector('[data-dashboard-task-panel]');
        if (panel) panel.classList.add('hidden');
        card.querySelectorAll('[data-task-list-toggle]').forEach(function (button) {
            button.setAttribute('aria-expanded', 'false');
        });
        applyDashboardCalendarToolbar();
    }

    function applyTodoTab(tab) {
        var card = byId('todo-list');
        if (!card) return;

        if (tab) todoTab = tab;

        var isDay = todoTab === 'day';
        var filter = isDay ? 'all' : todoTab;
        var shown = 0;

        // Day tab shows the day panels, every other tab shows the task list.
        card.querySelectorAll('[data-todo-view]').forEach(function (view) {
            var isDayView = view.getAttribute('data-todo-view') === 'day';
            view.classList.toggle('hidden', isDayView !== isDay);
        });

        card.querySelectorAll('[data-todo-row]').forEach(function (row) {
            var show = filter === 'all' || row.getAttribute('data-state') === filter;
            row.classList.toggle('hidden', !show);
            if (show) shown++;
        });

        var empty = card.querySelector('[data-todo-empty]');
        if (empty) empty.classList.toggle('hidden', shown > 0);

        card.querySelectorAll('[data-todo-tab]').forEach(function (button) {
            var on = button.getAttribute('data-todo-tab') === todoTab;
            button.classList.toggle('bg-white', on);
            button.classList.toggle('text-[#1E293B]', on);
            button.classList.toggle('shadow-sm', on);
            button.classList.toggle('text-[#5B6478]', !on);
            button.setAttribute('aria-pressed', on ? 'true' : 'false');
        });
    }

    var dashboardDayPopup = null;
    var popupReturnFocus = null;
    var dashboardDayTrigger = null;
    var popupOwnsBodyLock = false;

    function popupEscape(value) {
        return String(value == null ? '' : value).replace(/[&<>"']/g, function (character) {
            return {
                '&': '&amp;',
                '<': '&lt;',
                '>': '&gt;',
                '"': '&quot;',
                "'": '&#39;'
            }[character];
        });
    }

    function closeDashboardDay() {
        dashboardDayPopup = byId('dashboard-calendar-popup');
        if (!dashboardDayPopup || dashboardDayPopup.classList.contains('hidden')) return;

        dashboardDayPopup.classList.add('hidden');
        dashboardDayPopup.classList.remove('flex');
        dashboardDayPopup.removeAttribute('data-side');
        dashboardDayTrigger = null;
        if (popupOwnsBodyLock) document.body.classList.remove('overflow-hidden');
        popupOwnsBodyLock = false;
        if (popupReturnFocus && document.body.contains(popupReturnFocus)) popupReturnFocus.focus();
        popupReturnFocus = null;
    }

    function syncDashboardDayPopupModalState() {
        dashboardDayPopup = byId('dashboard-calendar-popup');
        if (!dashboardDayPopup) return;

        var isMobile = !window.matchMedia('(min-width: 1024px)').matches;
        dashboardDayPopup.setAttribute('aria-modal', isMobile ? 'true' : 'false');
        if (isMobile && !dashboardDayPopup.classList.contains('hidden')) {
            if (!document.body.classList.contains('overflow-hidden')) {
                document.body.classList.add('overflow-hidden');
                popupOwnsBodyLock = true;
            }
        } else if (popupOwnsBodyLock) {
            document.body.classList.remove('overflow-hidden');
            popupOwnsBodyLock = false;
        }
    }

    function positionDashboardDayPopup() {
        dashboardDayPopup = byId('dashboard-calendar-popup');
        if (!dashboardDayPopup || dashboardDayPopup.classList.contains('hidden') || !dashboardDayTrigger) return;

        syncDashboardDayPopupModalState();
        if (!window.matchMedia('(min-width: 1024px)').matches) {
            dashboardDayPopup.style.left = '';
            dashboardDayPopup.style.top = '';
            return;
        }

        var calendarColumn = byId('calendar-card');
        var container = dashboardDayPopup.offsetParent;
        if (!calendarColumn || !container) return;

        var containerRect = container.getBoundingClientRect();
        var columnRect = calendarColumn.getBoundingClientRect();
        var triggerRect = dashboardDayTrigger.getBoundingClientRect();
        var popupRect = dashboardDayPopup.getBoundingClientRect();
        var cellLeft = triggerRect.left - columnRect.left;
        var cellTop = triggerRect.top - columnRect.top;
        var cardWidth = popupRect.width || 320;
        var cardHeight = popupRect.height || 520;
        var gap = 12;
        var rightSpace = columnRect.width - (cellLeft + triggerRect.width);
        var placeRight = rightSpace >= cardWidth + 20;
        var left = placeRight
            ? cellLeft + triggerRect.width + gap
            : cellLeft - cardWidth - gap;
        left = Math.max(12, Math.min(left, columnRect.width - cardWidth - 12));

        var top = Math.max(16, cellTop - 16);
        var maxTop = Math.max(16, calendarColumn.offsetHeight - cardHeight + 16);
        top = Math.min(top, maxTop);

        dashboardDayPopup.style.left = Math.round(columnRect.left - containerRect.left + left) + 'px';
        dashboardDayPopup.style.top = Math.round(columnRect.top - containerRect.top + top) + 'px';
        dashboardDayPopup.setAttribute('data-side', placeRight ? 'right' : 'left');

        var tail = dashboardDayPopup.querySelector('[data-popup-tail]');
        var tailTop = Math.max(24, Math.min(
            cellTop + triggerRect.height / 2 - top - 8,
            cardHeight - 36
        ));
        tail.style.top = Math.round(tailTop) + 'px';
        tail.style.left = placeRight ? '-8px' : 'auto';
        tail.style.right = placeRight ? 'auto' : '-8px';
        tail.className = placeRight
            ? 'pointer-events-none absolute hidden h-4 w-4 rotate-45 border-b border-l border-[#E0E7F2] bg-white lg:block'
            : 'pointer-events-none absolute hidden h-4 w-4 rotate-45 border-r border-t border-[#E0E7F2] bg-white lg:block';
    }

    function openDashboardDay(details, trigger) {
        dashboardDayPopup = byId('dashboard-calendar-popup');
        if (!dashboardDayPopup || !details) return;

        var title = dashboardDayPopup.querySelector('[data-popup-title]');
        var subtitle = dashboardDayPopup.querySelector('[data-popup-subtitle]');
        var summary = details.summary || {};
        var attendance = details.attendance;
        var note = details.note;
        var tasks = details.tasks || [];
        var logs = details.logs || [];

        title.textContent = details.label || 'Day details';
        subtitle.textContent = (details.weekday || '') + (details.week ? ' · Week ' + details.week : '');
        dashboardDayPopup.querySelector('[data-popup-logs]').textContent = summary.logs || 0;
        dashboardDayPopup.querySelector('[data-popup-attendance-count]').textContent = summary.attendance || 0;
        dashboardDayPopup.querySelector('[data-popup-leave]').textContent = summary.leave || 0;
        dashboardDayPopup.querySelector('[data-popup-tasks-count]').textContent = summary.tasks || 0;
        var weeklyDeadlines = details.weekly_deadlines || [];
        var weeklyDeadlineSection = dashboardDayPopup.querySelector('[data-popup-week-deadlines]');
        var weeklyDeadlineItems = dashboardDayPopup.querySelector('[data-popup-week-deadline-items]');
        weeklyDeadlineSection.classList.toggle('hidden', weeklyDeadlines.length === 0);
        weeklyDeadlineItems.innerHTML = weeklyDeadlines.map(function (deadline) {
            return '<div class="rounded-xl bg-white px-3 py-2">' +
                '<p class="text-xs font-extrabold text-indigo-900">' + popupEscape(deadline.title) + '</p>' +
                '<p class="mt-0.5 text-[10px] text-indigo-700">' + popupEscape(deadline.meta) + '</p>' +
                '</div>';
        }).join('');

        var map = dashboardDayPopup.querySelector('[data-popup-map]');
        var mapLink = dashboardDayPopup.querySelector('[data-popup-map-link]');
        var attendanceStatus = dashboardDayPopup.querySelector('[data-popup-attendance-status]');
        var checkIn = dashboardDayPopup.querySelector('[data-popup-check-in]');
        var checkOut = dashboardDayPopup.querySelector('[data-popup-check-out]');
        var workMode = dashboardDayPopup.querySelector('[data-popup-work-mode]');
        var locationName = dashboardDayPopup.querySelector('[data-popup-location-name]');
        attendanceStatus.classList.remove('bg-emerald-100', 'text-emerald-700', 'bg-amber-100', 'text-amber-700', 'bg-slate-100', 'text-slate-700');
        if (attendance) {
            attendanceStatus.textContent = attendance.status || 'Attendance recorded';
            if (attendance.status === 'Present') {
                attendanceStatus.classList.add('bg-emerald-100', 'text-emerald-700');
            } else {
                attendanceStatus.classList.add('bg-amber-100', 'text-amber-700');
            }
            checkIn.textContent = attendance.check_in || '--:--';
            checkOut.textContent = attendance.check_out || '--:--';
            workMode.innerHTML = attendance.work_mode
                ? '<i class="fa-solid ' + (attendance.work_mode.toLowerCase().indexOf('home') !== -1 ? 'fa-house' : 'fa-building') +
                    ' mr-1"></i>' + popupEscape(attendance.work_mode)
                : '';
            workMode.classList.toggle('hidden', !attendance.work_mode);
            locationName.textContent = attendance.location_name
                || (attendance.location_status === 'shared' ? 'Location name unavailable' : 'Location was not shared');
            if (attendance.map_embed) {
                map.src = attendance.map_embed;
                map.classList.remove('hidden');
            } else {
                map.removeAttribute('src');
                map.classList.add('hidden');
            }
            if (attendance.map_link) {
                mapLink.href = attendance.map_link;
                mapLink.classList.remove('hidden');
            } else {
                mapLink.removeAttribute('href');
                mapLink.classList.add('hidden');
            }
        } else {
            attendanceStatus.textContent = 'No attendance';
            attendanceStatus.classList.add('bg-slate-100', 'text-slate-700');
            checkIn.textContent = '--:--';
            checkOut.textContent = '--:--';
            workMode.innerHTML = '';
            workMode.classList.add('hidden');
            locationName.textContent = 'No location recorded for this day.';
            map.removeAttribute('src');
            map.classList.add('hidden');
            mapLink.removeAttribute('href');
            mapLink.classList.add('hidden');
        }

        var noteText = dashboardDayPopup.querySelector('[data-popup-note]');
        var noteImages = dashboardDayPopup.querySelector('[data-popup-note-images]');
        var noteNumber = dashboardDayPopup.querySelector('[data-popup-note-num]');
        noteText.textContent = note && note.body ? note.body : 'No daily note saved for this day.';
        noteNumber.textContent = details.date ? details.date.slice(-2) : '';
        noteImages.innerHTML = note && note.images && note.images.length
            ? note.images.map(function (image) {
                return '<img src="' + popupEscape(image.url) + '" alt="' + popupEscape(image.name) + '" title="' + popupEscape(image.name) + '" loading="lazy" class="h-11 w-full rounded-sm border border-blue-200/70 object-cover">';
            }).join('')
            : '';

        var completedTasks = tasks.filter(function (task) { return task.done; }).length;
        dashboardDayPopup.querySelector('[data-popup-task-progress]').textContent = completedTasks + ' / ' + tasks.length + ' done';
        dashboardDayPopup.querySelector('[data-popup-tasks]').innerHTML = tasks.length
            ? tasks.map(function (task) {
                return '<div class="flex items-center gap-2 rounded-lg bg-white px-2 py-1.5 text-xs ' +
                    (task.done ? 'text-slate-400 line-through' : 'text-[#334155]') +
                    '"><i class="fa-solid ' + (task.done ? 'fa-square-check text-blue-600' : 'fa-square text-slate-300') +
                    '"></i><span class="min-w-0 flex-1 truncate">' + popupEscape(task.title) + '</span>' +
                    (task.done ? '<span class="rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-bold text-emerald-700 no-underline">Completed</span>' : '') +
                    '</div>';
            }).join('')
            : '<p class="text-xs text-[#64748B]">No tasks scheduled for this day.</p>';

        var logbookList = dashboardDayPopup.querySelector('[data-popup-logbook]');
        var logbookLink = dashboardDayPopup.querySelector('[data-popup-logbook-link]');
        if (logs.length) {
            logbookLink.href = logs[0].url || '/student/logbooks';
            logbookLink.classList.remove('hidden');
            logbookList.innerHTML = logs.slice(0, 2).map(function (log) {
                var preview = log.thumbnail
                    ? '<img src="' + popupEscape(log.thumbnail) + '" alt="" loading="lazy" class="h-16 w-20 flex-none rounded-xl object-cover">'
                    : '<span class="flex h-16 w-20 flex-none items-center justify-center rounded-xl bg-blue-100 text-blue-600"><i class="fa-solid fa-book-open text-xl"></i></span>';
                return '<a href="' + popupEscape(log.url || '/student/logbooks') + '" class="flex min-w-0 items-center gap-3 rounded-xl border border-[#E8EDF6] bg-white p-2">' +
                    preview + '<span class="min-w-0 flex-1"><span class="block truncate text-xs font-extrabold text-[#1E293B]">' +
                    popupEscape(log.title) + '</span><span class="mt-1 block line-clamp-2 text-[11px] leading-4 text-[#64748B]">' +
                    popupEscape(log.description || 'Logbook entry submitted.') + '</span><span class="mt-1 inline-block rounded-full bg-blue-50 px-2 py-0.5 text-[10px] font-bold text-blue-700">' +
                    popupEscape(log.status || 'Submitted') + '</span></span></a>';
            }).join('');
        } else {
            logbookLink.classList.add('hidden');
            logbookLink.removeAttribute('href');
            logbookList.innerHTML = '<p class="rounded-xl bg-white px-3 py-2 text-xs text-[#64748B]">No logbook entry recorded for this day.</p>';
        }

        dashboardDayPopup.querySelector('[data-popup-full-calendar]').href =
            '/student/calendar?month=' + encodeURIComponent((details.date || '').slice(0, 7)) +
            '&selected=' + encodeURIComponent(details.date || '');

        popupReturnFocus = trigger;
        dashboardDayTrigger = trigger;
        dashboardDayPopup.classList.remove('hidden');
        dashboardDayPopup.classList.add('flex');
        syncDashboardDayPopupModalState();
        positionDashboardDayPopup();
        dashboardDayPopup.querySelector('[data-popup-close]').focus();
    }

    window.addEventListener('resize', applyDashboardCalendarView);

    function openDashboardCalendarDate(dateKey, trigger) {
        applyCalendar(dateKey);
        applyDashboardCalendarView();
        applyTodoTab('day');

        var dayPanel = document.querySelector('[data-cal-panel="' + dateKey + '"]');
        if (dayPanel) {
            openDashboardDay(JSON.parse(dayPanel.getAttribute('data-day-details') || '{}'), trigger);
        }
    }

    document.addEventListener('click', function (event) {
        var target = event.target;
        if (!target || !target.closest) return;

        var allEventsToggle = target.closest('[data-calendar-all-events]');
        if (allEventsToggle) {
            clearDashboardTaskList();
            setDashboardTasksOnly(false);
            allEventsToggle.focus();
            return;
        }

        var taskListToggle = target.closest('[data-task-list-toggle]');
        if (taskListToggle) {
            if (dashboardTasksOnly) setDashboardTasksOnly(false);
            applyDashboardTaskList(taskListToggle.getAttribute('data-task-list-toggle'));
            return;
        }

        var taskFilterToggle = target.closest('[data-calendar-tasks-toggle]');
        if (taskFilterToggle) {
            clearDashboardTaskList();
            setDashboardTasksOnly(!dashboardTasksOnly);
            return;
        }

        var viewToggle = target.closest('[data-web-view]');
        if (viewToggle) {
            closeDashboardDay();
            dashboardCalendarView = viewToggle.getAttribute('data-web-view') === 'week' ? 'week' : 'month';
            applyDashboardCalendarView();
            viewToggle.focus();
            return;
        }

        var todayToggle = target.closest('[data-calendar-today]');
        if (todayToggle) {
            event.preventDefault();
            var calendarCard = byId('calendar-card');
            if (calendarCard) {
                var todayKey = calendarCard.getAttribute('data-today');
                dashboardCalendarMonth = todayKey.slice(0, 7);
                var todayButton = Array.from(calendarCard.querySelectorAll('[data-cal-day]'))
                    .find(function (button) { return button.getAttribute('data-cal-day') === todayKey; });
                if (todayButton) openDashboardCalendarDate(todayKey, todayButton);
            }
            return;
        }

        var calendarNav = target.closest('[data-calendar-nav]');
        if (calendarNav) {
            if (dashboardCalendarView !== 'week') {
                var monthDirection = calendarNav.getAttribute('data-calendar-nav') === 'prev' ? -1 : 1;
                var targetMonth = addCalendarMonths(dashboardCalendarMonth, monthDirection);
                var calendarCard = byId('calendar-card');
                if (!targetMonth || !calendarCard) return;

                var firstMonth = calendarCard.getAttribute('data-first-month') || '';
                var lastMonth = calendarCard.getAttribute('data-last-month') || '';
                if (!firstMonth || !lastMonth) {
                    window.location.assign('/student/calendar?month=' + encodeURIComponent(targetMonth));
                    return;
                }

                if (dashboardCalendarMonth < firstMonth && monthDirection > 0) targetMonth = firstMonth;
                if (dashboardCalendarMonth > lastMonth && monthDirection < 0) targetMonth = lastMonth;
                if (targetMonth < firstMonth || targetMonth > lastMonth) return;

                closeDashboardDay();
                dashboardCalendarMonth = targetMonth;
                applyCalendar(targetMonth + '-01');
                applyDashboardCalendarView();
                calendarNav.focus();
                return;
            }

            var direction = calendarNav.getAttribute('data-calendar-nav') === 'prev' ? -7 : 7;
            var currentDate = calSelected || (byId('calendar-card') && byId('calendar-card').getAttribute('data-today'));
            var targetDate = addCalendarDays(currentDate, direction);
            var calendarCard = byId('calendar-card');
            var firstWeekStart = calendarCard && calendarCard.getAttribute('data-week-one-start');
            var lastWeekStart = calendarCard && calendarCard.getAttribute('data-last-week-start');
            if (targetDate && firstWeekStart && getCalendarWeekDays(currentDate)[0] < firstWeekStart && direction > 0) {
                targetDate = firstWeekStart;
            } else if (targetDate && lastWeekStart && getCalendarWeekDays(currentDate)[0] > lastWeekStart && direction < 0) {
                targetDate = lastWeekStart;
            }
            var targetDay = calendarCard && targetDate
                ? Array.from(calendarCard.querySelectorAll('[data-cal-day]'))
                    .find(function (button) { return button.getAttribute('data-cal-day') === targetDate; })
                : null;

            if (targetDay) {
                closeDashboardDay();
                applyCalendar(targetDate);
                applyDashboardCalendarView();
                applyTodoTab('day');
                calendarNav.focus();
            }
            return;
        }

        var day = target.closest('[data-cal-day]');
        if (day) {
            var selectedDate = day.getAttribute('data-cal-day');
            openDashboardCalendarDate(selectedDate, day);
            return;
        }

        var activeDayPopup = byId('dashboard-calendar-popup');
        if (activeDayPopup && !activeDayPopup.classList.contains('hidden')) {
            if (target.closest('[data-popup-close]') || !activeDayPopup.contains(target)) {
                closeDashboardDay();
                return;
            }
        }

        var tab = target.closest('[data-todo-tab]');
        if (tab) applyTodoTab(tab.getAttribute('data-todo-tab'));
    });

    document.addEventListener('keydown', function (event) {
        if (event.key === 'Escape') closeDashboardDay();
    });

    document.addEventListener('async:swapped', function () {
        applyCalendar(calSelected);
        applyTodoTab();
        dashboardTaskListType = null;
        applyDashboardTaskFilter(true);
        applyDashboardCalendarView();
    });

    document.addEventListener('livewire:navigated', function () {
        if (!byId('calendar-card')) return;
        dashboardTaskListType = null;
        applyDashboardTaskFilter(true);
        applyCalendar(null);
        applyDashboardCalendarView();
    });

    function initDashboardDeadlineToggle() {
        var toggle = byId('web-deadlines-toggle');
        var list = byId('web-deadlines-list');
        var text = byId('web-deadlines-toggle-text');
        var icon = byId('web-deadlines-toggle-icon');
        if (!toggle || !list || !text || !icon) return;

        toggle.onclick = function () {
            var isHidden = list.classList.contains('hidden');
            list.classList.toggle('hidden', !isHidden);
            list.classList.toggle('grid', isHidden);
            toggle.setAttribute('aria-expanded', String(isHidden));
            text.textContent = isHidden ? 'Hide' : 'Show';
            icon.classList.toggle('fa-chevron-down', !isHidden);
            icon.classList.toggle('fa-chevron-up', isHidden);
        };
    }

    initDashboardDeadlineToggle();
    document.addEventListener('livewire:navigated', initDashboardDeadlineToggle);

    var dashboardFoldMedia = window.matchMedia('(max-width: 767px)');

    function syncDashboardFolds() {
        var mobile = dashboardFoldMedia.matches;
        document.querySelectorAll('details[data-mobile-fold]').forEach(function (section) {
            section.open = !mobile;
        });
    }

    syncDashboardFolds();
    if (dashboardFoldMedia.addEventListener) {
        dashboardFoldMedia.addEventListener('change', syncDashboardFolds);
    } else {
        dashboardFoldMedia.addListener(syncDashboardFolds);
    }
    document.addEventListener('page:loaded', syncDashboardFolds);

    document.addEventListener('click', function (event) {
        var target = event.target;
        var taskLink = target && target.closest ? target.closest('a[href="#todo-list"]') : null;
        if (!taskLink) return;

        var planner = document.querySelector('details[data-mobile-fold="planner"]');
        if (planner) planner.open = true;
    }, true);

    applyCalendar(null);
    applyDashboardCalendarView();
    applyDashboardTaskFilter(true);
    applyTodoTab();

    // Working days: submit asynchronously, then refresh only the current week section.
    var scheduleTimer = null;
    var scheduleBusy = false;

    function scheduleDays(form) {
        return Array.prototype.slice.call(form.querySelectorAll('[data-working-day][aria-pressed="true"]'))
            .map(function (button) { return button.getAttribute('data-working-day'); })
            .sort(function (a, b) { return Number(a) - Number(b); });
    }

    function syncSchedule(form) {
        form = form || byId('schedule-bar');
        if (!form) return;

        var saved = (form.getAttribute('data-saved') || '').split(',').filter(Boolean).sort().join(',');
        var picked = scheduleDays(form);
        var current = picked.join(',');
        var save = form.querySelector('#schedule-save');
        var count = form.querySelector('#schedule-count');

        if (save) save.disabled = scheduleBusy || picked.length === 0 || current === saved;
        if (count) {
            count.textContent = picked.length === 0
                ? 'Pick at least one day'
                : picked.length + (picked.length === 1 ? ' day a week' : ' days a week') + (current === saved ? '' : ' (saving...)');
            count.classList.toggle('text-[#BE123C]', picked.length === 0);
        }
    }

    function scheduleMessage(form, text) {
        var message = form.querySelector('#schedule-message');
        if (!message) return;
        message.textContent = text;
        message.classList.toggle('hidden', !text);
    }

    function restoreSavedDays(form) {
        var saved = (form.getAttribute('data-saved') || '').split(',').filter(Boolean);
        form.querySelectorAll('[data-working-day]').forEach(function (button) {
            var selected = saved.indexOf(button.getAttribute('data-working-day')) !== -1;
            button.setAttribute('aria-pressed', selected ? 'true' : 'false');
            button.classList.toggle('border-[#2F5BFF]', selected);
            button.classList.toggle('bg-[#E8EFFF]', selected);
            button.classList.toggle('text-[#1F45D6]', selected);
            button.classList.toggle('border-[#CBD3E3]', !selected);
            button.classList.toggle('bg-white', !selected);
            button.classList.toggle('text-[#334155]', !selected);
        });
    }

    function setScheduleDisabled(form, disabled) {
        form.querySelectorAll('[data-working-day], #schedule-save').forEach(function (control) {
            control.disabled = disabled;
        });
    }

    async function saveSchedule(form) {
        if (scheduleBusy || !form) return;
        clearTimeout(scheduleTimer);

        var picked = scheduleDays(form);
        if (!picked.length) {
            syncSchedule(form);
            scheduleMessage(form, 'Choose at least one working day.');
            return;
        }

        scheduleBusy = true;
        scheduleMessage(form, '');
        setScheduleDisabled(form, true);

        try {
            var tokenInput = form.querySelector('input[name="_token"]');
            var body = new FormData(form);
            picked.forEach(function (day) { body.append('working_days[]', day); });
            var response = await fetch(form.action, {
                method: 'POST',
                body: body,
                credentials: 'same-origin',
                headers: {
                    'Accept': 'application/json',
                    'X-Requested-With': 'XMLHttpRequest',
                    'X-CSRF-TOKEN': tokenInput ? tokenInput.value : ''
                }
            });
            var data = {};
            try { data = await response.json(); } catch (e) {}

            if (!response.ok) throw new Error((data && data.message) || ('Could not save (error ' + response.status + ')'));

            form.setAttribute('data-saved', picked.join(','));

            try {
                var page = await fetch(window.location.href, {
                    credentials: 'same-origin',
                    headers: { 'Accept': 'text/html', 'X-Requested-With': 'XMLHttpRequest' }
                });
                if (!page.ok) throw new Error('Week refresh failed.');

                var doc = new DOMParser().parseFromString(await page.text(), 'text/html');
                var freshSection = doc.getElementById('logbook-week');
                var currentSection = byId('logbook-week');
                if (!freshSection || !currentSection) throw new Error('Week section was not found.');

                currentSection.innerHTML = freshSection.innerHTML;
                document.dispatchEvent(new Event('async:swapped'));
            } catch (refreshError) {
                window.location.reload();
            }
        } catch (error) {
            var currentForm = byId('schedule-bar');
            if (currentForm) {
                restoreSavedDays(currentForm);
                scheduleMessage(currentForm, error.message || 'Could not save your working days.');
            }
        } finally {
            scheduleBusy = false;
            var currentForm = byId('schedule-bar');
            if (currentForm) {
                setScheduleDisabled(currentForm, false);
                syncSchedule(currentForm);
            }
        }
    }

    document.addEventListener('click', function (event) {
        var dayButton = event.target && event.target.closest ? event.target.closest('#schedule-bar [data-working-day]') : null;
        if (dayButton) {
            event.preventDefault();
            if (scheduleBusy || dayButton.disabled) return;

            var selected = dayButton.getAttribute('aria-pressed') !== 'true';
            dayButton.setAttribute('aria-pressed', selected ? 'true' : 'false');
            dayButton.classList.toggle('border-[#2F5BFF]', selected);
            dayButton.classList.toggle('bg-[#E8EFFF]', selected);
            dayButton.classList.toggle('text-[#1F45D6]', selected);
            dayButton.classList.toggle('border-[#CBD3E3]', !selected);
            dayButton.classList.toggle('bg-white', !selected);
            dayButton.classList.toggle('text-[#334155]', !selected);

            var dayForm = byId('schedule-bar');
            syncSchedule(dayForm);
            scheduleMessage(dayForm, '');
            clearTimeout(scheduleTimer);
            scheduleTimer = setTimeout(function () { saveSchedule(byId('schedule-bar')); }, 250);
            return;
        }

        var saveButton = event.target && event.target.closest ? event.target.closest('#schedule-save') : null;
        if (saveButton) {
            event.preventDefault();
            saveSchedule(byId('schedule-bar'));
        }
    });

    document.addEventListener('submit', function (event) {
        var form = event.target;
        if (!form || form.id !== 'schedule-bar') return;

        event.preventDefault();
        event.stopImmediatePropagation();
        saveSchedule(form);
    }, true);

    document.addEventListener('async:swapped', function () { syncSchedule(); });
    syncSchedule();
})();
