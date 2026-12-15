@persist('reminder-popup')
    <div
        id="reminder-popup"
        data-student="{{ $reminderStudentId ?? '' }}"
        data-identity="{{ $reminderIdentity ?? $reminderStudentId ?? '' }}"
        data-role="{{ $reminderRole ?? 'student' }}"
        data-endpoint="{{ $reminderEndpoint ?? '/student/dashboard/reminders' }}"
        data-eyebrow="{{ $reminderEyebrow ?? 'Your daily brief' }}"
        data-heading="{{ $reminderHeading ?? 'A few things need you' }}"
        data-count-label="{{ $reminderCountLabel ?? 'reminder' }}"
        data-count-label-plural="{{ $reminderCountLabelPlural ?? 'reminders' }}"
        class="hidden"
        role="region"
        aria-label="{{ ($reminderRole ?? 'student') === 'lecturer' ? 'Lecturer daily brief' : 'Student reminders' }}"
        aria-live="polite"
    ></div>
@endpersist

<style>
    #reminder-popup {
        --reminder-popup-max-height: calc(100vh - 7rem - env(safe-area-inset-top, 0px) - env(safe-area-inset-bottom, 0px));
        position: fixed;
        z-index: 70;
        top: calc(env(safe-area-inset-top, 0px) + 6rem);
        right: max(1rem, env(safe-area-inset-right, 0px));
        width: min(400px, calc(100vw - 2rem));
        max-height: var(--reminder-popup-max-height);
        pointer-events: none;
    }

    @supports (height: 100dvh) {
        #reminder-popup {
            --reminder-popup-max-height: calc(100dvh - 7rem - env(safe-area-inset-top, 0px) - env(safe-area-inset-bottom, 0px));
        }
    }

    #reminder-popup > * {
        max-height: 100%;
        pointer-events: auto;
    }

    #reminder-popup > [data-daily-brief] {
        display: flex;
        flex-direction: column;
        max-height: var(--reminder-popup-max-height);
        min-height: 0;
    }

    #reminder-popup > [data-reminder-panel] {
        display: flex;
        flex-direction: column;
        max-height: var(--reminder-popup-max-height);
        min-height: 0;
    }

    #reminder-popup > [data-reminder-panel] > #reminder-list {
        max-height: 100%;
        min-height: 0;
    }

    #reminder-popup [data-daily-brief-list] {
        flex: 1 1 auto;
        max-height: none;
        min-height: 0;
    }

    #reminder-popup [data-reminder-cards] {
        flex: 1 1 auto;
        max-height: none;
        min-height: 0;
    }

    #reminder-popup[data-role="lecturer"] {
        width: min(460px, calc(100vw - 2rem));
    }

    #reminder-popup.is-minimized {
        top: 50%;
        right: 0;
        width: auto;
        transform: translateY(-50%);
    }

    @media (max-height: 600px) {
        #reminder-popup:not(.is-minimized) {
            top: calc(env(safe-area-inset-top, 0px) + 1rem);
            --reminder-popup-max-height: calc(100vh - 2rem - env(safe-area-inset-top, 0px) - env(safe-area-inset-bottom, 0px));
        }
    }

    @supports (height: 100dvh) {
        @media (max-height: 600px) {
            #reminder-popup:not(.is-minimized) {
                --reminder-popup-max-height: calc(100dvh - 2rem - env(safe-area-inset-top, 0px) - env(safe-area-inset-bottom, 0px));
            }
        }
    }

    @media (max-height: 420px) {
        #reminder-popup > [data-daily-brief] > header,
        #reminder-popup > [data-reminder-panel] > header {
            padding-top: .5rem;
            padding-bottom: .5rem;
        }

        #reminder-popup > [data-daily-brief] > div:first-of-type {
            padding-top: .5rem;
            padding-bottom: .5rem;
        }

        #reminder-popup > [data-daily-brief] > footer {
            padding-top: .5rem;
            padding-bottom: .5rem;
        }
    }

    @keyframes reminderIn {
        from { opacity: 0; transform: translateY(-10px) scale(.98); }
        to { opacity: 1; transform: translateY(0) scale(1); }
    }

    @keyframes reminderPanelIn {
        from { opacity: 0; transform: translateY(-5px); }
        to { opacity: 1; transform: translateY(0); }
    }

    .reminder-in { animation: reminderIn .24s ease-out; }
    .reminder-panel-in { animation: reminderPanelIn .18s ease-out; }

    @media (prefers-reduced-motion: reduce) {
        .reminder-in,
        .reminder-panel-in { animation: none; }
    }
</style>

<script>
(function () {
    if (window.__reminderPopup) return;
    window.__reminderPopup = true;

    var box = document.getElementById('reminder-popup');
    if (!box) return;

    var role = box.getAttribute('data-role') || 'student';
    var identity = box.getAttribute('data-identity') || box.getAttribute('data-student');
    var storeKey = role === 'student'
        ? 'elogbook.dismissed.' + identity
        : 'elogbook.' + role + '.dismissed.' + identity;
    var minimizeKey = role === 'student'
        ? 'elogbook.reminders.minimized.' + identity
        : 'elogbook.' + role + '.reminders.minimized.' + identity;
    var completedKey = 'elogbook.' + role + '.dailybrief.completed.' + identity;
    var endpoint = box.getAttribute('data-endpoint') || '/student/dashboard/reminders';
    var pendingActionKey = 'elogbook.' + role + '.dailybrief.pending.' + identity;
    var items = [];
    var today = '';
    var open = false;
    var expanded = false;
    var lastSignature = '';
    var timer = null;
    var refreshTimer = null;
    var minimized = false;
    var activeFilter = 'all';
    var animateFilterResults = false;
    var feedbackMessage = '';
    var feedbackIsError = false;
    var loadError = '';
    var expandedTaskKinds = {};
    var taskUpdateBusy = false;

    try { minimized = localStorage.getItem(minimizeKey) === '1'; } catch (e) {}

    // Each kind of reminder uses one of these card styles.
    var STYLES = {
        attendance: { label: 'Attendance', icon: 'fa-clock', card: 'border-[#F3C4BF]', chip: 'bg-[#FFE4E6] text-[#BE123C]', button: 'bg-[#BE123C] hover:bg-[#9F1239]' },
        logbook: { label: 'Logbook', icon: 'fa-file-pen', card: 'border-[#FDE68A]', chip: 'bg-[#FEF3C7] text-[#B45309]', button: 'bg-[#B45309] hover:bg-[#92400E]' },
        revision: { label: 'Revision', icon: 'fa-rotate-left', card: 'border-[#FED7AA]', chip: 'bg-[#FFEDD5] text-[#9A3412]', button: 'bg-[#C2410C] hover:bg-[#9A3412]' },
        overdue: { label: 'Overdue task', icon: 'fa-triangle-exclamation', card: 'border-[#F3C4BF]', chip: 'bg-[#FFE4E6] text-[#BE123C]', button: 'bg-[#BE123C] hover:bg-[#9F1239]' },
        task: { label: 'Task', icon: 'fa-list-check', card: 'border-[#C7D2FE]', chip: 'bg-[#E0E7FF] text-[#3730A3]', button: 'bg-[#2F5BFF] hover:bg-[#1F45D6]' },
        assigned: { label: 'New task', icon: 'fa-building-user', card: 'border-[#C7D2FE]', chip: 'bg-[#E0E7FF] text-[#3730A3]', button: 'bg-[#2F5BFF] hover:bg-[#1F45D6]' },
        attention: { label: 'Student attention', icon: 'fa-triangle-exclamation', card: 'border-[#F3C4BF]', chip: 'bg-[#FFE4E6] text-[#BE123C]', button: 'bg-[#BE123C] hover:bg-[#9F1239]' },
        ai_summary: { label: 'AI weekly summary', icon: 'fa-wand-magic-sparkles', card: 'border-[#DDD0FB]', chip: 'bg-[#F0EAFF] text-[#6D28D9]', button: 'bg-[#6D28D9] hover:bg-[#5B21B6]' }
    };

    var KIND_STYLE = {
        attendance: 'attendance', clockout: 'attendance',
        logbook: 'logbook', missing: 'logbook',
        revision: 'revision',
        overdue: 'overdue', today: 'task', soon: 'task',
        assigned: 'assigned', attention: 'attention'
    };

    // Dismissed reminders: { key: 'forever' | 'YYYY-MM-DD' }. A changed situation has a new key, so it shows again.
    function loadDismissed() {
        try { return JSON.parse(localStorage.getItem(storeKey) || '{}') || {}; } catch (e) { return {}; }
    }

    function loadCompleted() {
        try {
            var stored = JSON.parse(localStorage.getItem(completedKey) || '{}');

            if (!Array.isArray(stored.items)) return [];

            return stored.items.filter(function (item) {
                return item && typeof item.key === 'string';
            }).map(function (item) {
                if (item.completedDate || !stored.date) return item;

                var migrated = {};
                Object.keys(item).forEach(function (key) { migrated[key] = item[key]; });
                migrated.completedDate = stored.date;

                return migrated;
            });
        } catch (e) {
            return [];
        }
    }

    function saveCompleted(completed) {
        try {
            localStorage.setItem(completedKey, JSON.stringify({ items: completed }));
        } catch (e) {}
    }

    function clearCompleted() {
        try { localStorage.removeItem(completedKey); } catch (e) {}
    }

    function rememberCompleted(item, source) {
        var completed = loadCompleted();

        if (!completed.some(function (saved) { return saved.key === item.key; })) {
            var snapshot = {};
            Object.keys(item).forEach(function (key) { snapshot[key] = item[key]; });
            snapshot.completionSource = source || 'task';
            snapshot.completedAt = new Date().toISOString();
            snapshot.completedDate = today;
            if (source !== 'action' && snapshot.checklist) {
                snapshot.checklist = snapshot.checklist.map(function (task) {
                    var completedTask = {};
                    Object.keys(task).forEach(function (key) { completedTask[key] = task[key]; });
                    completedTask.done = true;

                    return completedTask;
                });
            }
            completed.push(snapshot);
            saveCompleted(completed);
        }
    }

    function forgetCompleted(key) {
        saveCompleted(loadCompleted().filter(function (item) { return item.key !== key; }));
    }

    function updateTaskGroupTitle(item) {
        var remaining = (item.checklist || []).filter(function (task) { return !task.done; }).length;

        if (item.kind === 'overdue') {
            item.title = remaining === 0 ? 'Overdue tasks completed'
                : remaining === 1 ? '1 task is overdue' : remaining + ' tasks are overdue';
        } else if (item.kind === 'today') {
            item.title = remaining === 0 ? "Today's tasks completed"
                : remaining === 1 ? '1 task is due today' : remaining + ' tasks are due today';
        } else if (item.kind === 'soon') {
            item.title = remaining === 0 ? 'Upcoming tasks completed'
                : remaining === 1 ? '1 task is due in the next 2 days' : remaining + ' tasks are due in the next 2 days';
        }
    }

    function updateTaskGroups(taskId, done, fallbackGroup) {
        if (!done && fallbackGroup.done && !items.some(function (item) { return item.key === fallbackGroup.key; })) {
            fallbackGroup.done = false;
            items.push(fallbackGroup);
        }

        var changed = [];
        items.forEach(function (item) {
            var containsTask = false;
            (item.checklist || []).forEach(function (task) {
                if (String(task.id) !== String(taskId)) return;
                task.done = done;
                containsTask = true;
            });
            if (containsTask) {
                updateTaskGroupTitle(item);
                changed.push(item);
            }
        });

        changed.forEach(function (item) { forgetCompleted(item.key); });

        if (!done) return;

        var completed = changed.filter(function (item) {
            return item.checklist.length > 0 && item.checklist.every(function (task) { return task.done; });
        });
        completed.forEach(function (item) { rememberCompleted(item, 'task'); });
        var completedKeys = completed.map(function (item) { return item.key; });
        items = items.filter(function (item) { return completedKeys.indexOf(item.key) === -1; });
    }

    function rememberPendingAction(item) {
        try {
            localStorage.setItem(pendingActionKey, JSON.stringify({
                date: today,
                started: Date.now(),
                item: item
            }));
        } catch (e) {}
    }

    function actionWasCompleted(item, incoming) {
        if (incoming.some(function (current) { return current.key === item.key; })) return false;

        var sameKind = incoming.filter(function (current) { return current.kind === item.kind; });
        if (!sameKind.length) return true;

        if (item.kind === 'missing' || item.kind === 'revision') {
            var oldCountMatch = String(item.title || '').match(/\d+/);
            var oldCount = oldCountMatch ? Number(oldCountMatch[0]) : 0;
            var currentCounts = sameKind.map(function (current) {
                var match = String(current.title || '').match(/\d+/);

                return match ? Number(match[0]) : 0;
            }).filter(function (count) { return count > 0; });

            return oldCount > 0 && currentCounts.length > 0
                && Math.min.apply(Math, currentCounts) < oldCount;
        }

        return false;
    }

    function resolvePendingAction(incoming) {
        var pending;
        try { pending = JSON.parse(localStorage.getItem(pendingActionKey) || 'null'); } catch (e) { pending = null; }
        if (!pending) return;

        if (!pending.item || typeof pending.item.key !== 'string' || typeof pending.started !== 'number'
            || pending.date !== today || Date.now() - pending.started > 6 * 60 * 60 * 1000) {
            try { localStorage.removeItem(pendingActionKey); } catch (e) {}

            return;
        }

        if (actionWasCompleted(pending.item, incoming)) {
            rememberCompleted(pending.item, 'action');
            try { localStorage.removeItem(pendingActionKey); } catch (e) {}
        }
    }

    function studentBriefItems() {
        var current = items.filter(function (item) { return !isHidden(item); });
        var currentKeys = current.map(function (item) { return item.key; });
        var saved = loadCompleted();
        var completed = saved.filter(function (item) {
            return currentKeys.indexOf(item.key) === -1
                && (item.completionSource === 'action' || !current.some(function (active) {
                    return (active.checklist || []).some(function (activeTask) {
                        return (item.checklist || []).some(function (savedTask) {
                            return String(savedTask.id) === String(activeTask.id);
                        });
                    });
                }))
                && !isHidden(item);
        });

        if (completed.length !== saved.length) saveCompleted(completed);

        return completed.map(function (item) {
            var copy = {};
            Object.keys(item).forEach(function (key) { copy[key] = item[key]; });
            copy.done = true;

            return copy;
        }).concat(current.map(function (item) {
            var copy = {};
            Object.keys(item).forEach(function (key) { copy[key] = item[key]; });
            copy.done = false;

            return copy;
        }));
    }

    function saveDismissed(map) {
        try { localStorage.setItem(storeKey, JSON.stringify(map)); } catch (e) {}
    }

    function setMinimized(value) {
        minimized = value;

        try { localStorage.setItem(minimizeKey, minimized ? '1' : '0'); } catch (e) {}
    }

    function isHidden(item) {
        var value = loadDismissed()[item.key];

        return value === 'forever' || (!!today && value === today);
    }

    function matchesFilter(item, filter) {
        if (role === 'student') {
            if (filter === 'history') return !!item.done;
            if (item.done) return false;
        }

        if (filter === 'all') return true;

        if (role === 'lecturer') {
            return filter === 'attention'
                ? item.kind === 'attention'
                : item.kind === 'ai_summary';
        }

        if (filter === 'overdue') return item.kind === 'overdue';
        if (filter === 'logbook') return ['logbook', 'missing', 'revision'].indexOf(item.kind) !== -1;

        return true;
    }

    function filterOptions(visible) {
        var options = role === 'lecturer'
            ? [
                { id: 'all', label: 'All' },
                { id: 'attention', label: 'Students' },
                { id: 'ai_summary', label: 'AI summaries' }
            ]
            : [
                { id: 'all', label: 'All' },
                { id: 'overdue', label: 'Overdue' },
                { id: 'logbook', label: 'Logbook' },
                { id: 'history', label: 'History' }
            ];

        return options.map(function (option) {
            option.count = visible.filter(function (item) { return matchesFilter(item, option.id); }).length;

            return option;
        });
    }

    function toggleTodo(id) {
        var csrf = document.querySelector('meta[name="csrf-token"]');

        if (!csrf || !csrf.content) {
            return Promise.reject(new Error('Could not update the task because the security token is missing.'));
        }

        return fetch('/student/todos/' + encodeURIComponent(id) + '/toggle', {
            method: 'POST',
            headers: {
                'Accept': 'application/json',
                'X-Requested-With': 'XMLHttpRequest',
                'X-CSRF-TOKEN': csrf.content
            },
            credentials: 'same-origin'
        }).then(function (response) {
            return response.json().catch(function () { return {}; }).then(function (data) {
                if (!response.ok) throw new Error(data.message || 'The task could not be updated.');

                return data;
            });
        });
    }

    function dismiss(keys) {
        var map = loadDismissed();

        items.concat(loadCompleted()).forEach(function (item) {
            if (keys.indexOf(item.key) !== -1) map[item.key] = item.snooze === 'forever' ? 'forever' : today;
        });

        // Forget old daily dismissals.
        Object.keys(map).forEach(function (key) {
            if (map[key] !== 'forever' && map[key] !== today) delete map[key];
        });

        saveDismissed(map);
        render();
    }

    function el(tag, cls, text) {
        var node = document.createElement(tag);

        if (cls) node.className = cls;
        if (text !== undefined && text !== null) node.textContent = text;

        return node;
    }

    function dismissButton(item, wrap) {
        var close = el('button', 'absolute right-2 top-2 flex h-7 w-7 items-center justify-center rounded-lg text-[#94A3B8] transition hover:bg-slate-100 hover:text-[#334155] focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-400');
        close.type = 'button';
        close.setAttribute('aria-label', 'Hide this reminder');
        close.setAttribute('data-dismiss', item.key);
        close.appendChild(el('i', 'fa-solid fa-xmark text-[11px]'));
        wrap.appendChild(close);
    }

    function card(item) {
        var style = STYLES[KIND_STYLE[item.kind]] || STYLES.task;

        if (item.kind === 'ai_summary') {
            style = STYLES.ai_summary;
            var summary = el('article', 'relative rounded-xl border bg-white p-4 shadow-sm transition hover:shadow-md ' + style.card);
            var header = el('div', 'flex items-start gap-3 pr-7');
            var icon = el('span', 'flex h-12 w-12 flex-none items-center justify-center rounded-lg ' + style.chip);
            icon.appendChild(el('i', 'fa-solid text-sm ' + style.icon));
            header.appendChild(icon);

            var summaryText = el('div', 'min-w-0 flex-1');
            summaryText.appendChild(el('p', 'text-xs font-extrabold uppercase tracking-[.12em] text-[#64748B]', style.label));
            summaryText.appendChild(el('p', 'mt-1 break-words text-base font-bold leading-snug text-[#172554]', item.title));
            summaryText.appendChild(el('p', 'mt-1.5 break-words text-sm leading-relaxed text-[#64748B]', item.text));
            header.appendChild(summaryText);
            summary.appendChild(header);

            if (item.days && item.days.length) {
                var quality = el('div', 'mt-3 flex gap-1.5');
                item.days.forEach(function (day) {
                    var segment = el('span', 'h-2 flex-1 rounded-full ' + (day.flagged ? 'bg-[#B45309]' : 'bg-[#15803D]'));
                    segment.title = day.label + (day.flagged ? ' · needs more detail' : ' · no issue flagged');
                    quality.appendChild(segment);
                });
                summary.appendChild(quality);
            }

            if (item.fallback) {
                summary.appendChild(el('p', 'mt-3 rounded-xl bg-slate-50 px-3 py-2 text-xs text-[#64748B]', 'AI review is unavailable. Files are not read.'));
            } else if (item.flags && item.flags.length) {
                var quotes = el('div', 'mt-3 space-y-2');
                item.flags.forEach(function (flag) {
                    var quote = el('blockquote', 'rounded-xl bg-[#FFFBEB] px-3 py-2 text-xs text-[#1E293B]', '“' + flag.quote + '”');
                    if (flag.reason) quote.appendChild(el('p', 'mt-1 text-[11px] text-[#92400E]', flag.reason));
                    quotes.appendChild(quote);
                });
                if (item.total_flagged > item.flags.length) {
                    quotes.appendChild(el('p', 'text-[11px] font-semibold text-[#92400E]', '+' + (item.total_flagged - item.flags.length) + ' more flagged entries'));
                }
                summary.appendChild(quotes);
            } else if (item.title === 'AI summary ready to generate') {
                summary.appendChild(el('p', 'mt-3 text-xs text-[#475569]', 'This submitted week is ready for an AI review.'));
            } else {
                summary.appendChild(el('p', 'mt-3 text-xs text-[#475569]', 'No entries were flagged for more detail. Files are not read.'));
            }

            var actions = el('div', 'mt-3 flex flex-wrap gap-2');
            var reviewLink = el('a', 'inline-flex min-h-9 flex-1 items-center justify-between gap-2 rounded-xl px-3.5 text-xs font-extrabold text-white transition ' + style.button);
            reviewLink.href = item.url;
            reviewLink.appendChild(el('span', '', item.action || 'Review summary'));
            reviewLink.appendChild(el('i', 'fa-solid fa-arrow-right text-[11px]'));
            actions.appendChild(reviewLink);

            if (item.clarification_url) {
                var clarifyLink = el('a', 'inline-flex min-h-9 items-center justify-center gap-1.5 rounded-xl border border-[#CBD3E3] bg-white px-3 text-xs font-bold text-[#334155] transition hover:bg-[#F7F9FD]');
                clarifyLink.href = item.clarification_url;
                clarifyLink.appendChild(el('i', 'fa-regular fa-comment-dots'));
                clarifyLink.appendChild(el('span', '', item.clarification_action || 'Request clarification'));
                actions.appendChild(clarifyLink);
            }

            summary.appendChild(actions);
            dismissButton(item, summary);

            return summary;
        }

        var wrap = el('article', 'relative rounded-xl border bg-white p-4 shadow-sm transition hover:shadow-md ' + style.card);

        var head = el('div', 'flex items-start gap-3 pr-7');
        var chip = el('span', 'flex h-12 w-12 flex-none items-center justify-center rounded-lg ' + style.chip);
        chip.appendChild(el('i', 'fa-solid text-sm ' + style.icon));
        head.appendChild(chip);

        var text = el('div', 'min-w-0');
        text.appendChild(el('p', 'text-xs font-extrabold uppercase tracking-[.12em] text-[#64748B]', style.label));
        text.appendChild(el('p', 'mt-1 break-words text-base font-bold leading-snug text-[#172554]', item.title));
        if (item.text) text.appendChild(el('p', 'mt-1.5 line-clamp-2 break-words text-sm leading-relaxed text-[#64748B]', item.text));
        head.appendChild(text);
        wrap.appendChild(head);

        dismissButton(item, wrap);

        if (item.url && item.action) {
            var link = el('a', 'mt-4 flex min-h-12 items-center justify-between rounded-lg px-4 text-sm font-extrabold text-white transition ' + style.button);
            link.href = item.url;
            link.setAttribute('data-reminder-action', item.key);
            link.appendChild(el('span', '', item.action));
            link.appendChild(el('i', 'fa-solid fa-arrow-right text-[11px]'));
            wrap.appendChild(link);
        }

        return wrap;
    }

    function briefCategory(item) {
        if (['logbook', 'missing', 'revision'].indexOf(item.kind) !== -1) return 'Logbook';
        if (item.kind === 'attendance' || item.kind === 'clockout') return 'Attendance';

        return 'Tasks';
    }

    function briefBadge(item) {
        var badges = {
            missing: ['Missing', 'bg-[#FFE4C7] text-[#904D00]'],
            overdue: ['Overdue', 'bg-[#FFDAD6] text-[#93000B]'],
            logbook: ['Today', 'bg-[#E5EEFF] text-[#0029B9]'],
            revision: ['Revision', 'bg-[#FFEDD5] text-[#9A3412]'],
            attendance: ['Today', 'bg-[#E5EEFF] text-[#0029B9]'],
            clockout: ['Clock out', 'bg-[#E5EEFF] text-[#0029B9]'],
            today: ['Today', 'bg-[#E5EEFF] text-[#0029B9]'],
            soon: ['Upcoming', 'bg-[#E5EEFF] text-[#0029B9]'],
            assigned: ['New task', 'bg-[#E0E7FF] text-[#3730A3]']
        };
        var badge = badges[item.kind] || ['Task', 'bg-[#E5EEFF] text-[#0029B9]'];

        return { label: badge[0], classes: badge[1] };
    }

    function briefProgress(visible) {
        var tasks = {};
        var nonTaskDone = 0;
        var nonTaskTotal = 0;

        visible.forEach(function (item) {
            if (item.checklist && item.checklist.length) {
                item.checklist.forEach(function (task) {
                    var id = String(task.id);
                    if (!tasks[id]) tasks[id] = { done: !!task.done, overdue: false };
                    tasks[id].overdue = tasks[id].overdue || item.kind === 'overdue';
                });
            } else {
                nonTaskTotal++;
                if (item.done) nonTaskDone++;
            }
        });

        var taskStates = Object.keys(tasks).map(function (id) { return tasks[id]; });
        var doneCount = nonTaskDone + taskStates.filter(function (task) { return task.done; }).length;
        var remainingCount = nonTaskTotal - nonTaskDone + taskStates.filter(function (task) { return !task.done; }).length;

        return {
            done: doneCount,
            remaining: remainingCount,
            overdue: taskStates.filter(function (task) { return task.overdue && !task.done; }).length,
            total: nonTaskTotal + taskStates.length
        };
    }

    function taskDueLabel(value) {
        if (!value) return 'No deadline';

        var parts = value.split('-');
        if (parts.length !== 3) return value;
        var date = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));

        return isNaN(date.getTime()) ? value : date.toLocaleDateString(undefined, {
            weekday: 'short',
            day: 'numeric',
            month: 'short'
        });
    }

    function briefRow(item) {
        var done = !!item.done;
        var overdue = item.kind === 'overdue';
        var hasTasks = item.checklist && item.checklist.length > 0;
        var row = el('article', 'rounded-xl border p-3 transition-colors ' + (done
            ? 'border-[#82F5C1] bg-[#F0FDF4]'
            : overdue
                ? 'border-[#BF0715]/30 bg-white hover:border-[#BF0715]/55'
                : 'border-[#C5C5D7]/60 bg-white hover:border-[#0029B9]/35'));
        var content = el('div', 'flex items-start gap-3');

        if (hasTasks) {
            var expanded = !!expandedTaskKinds[item.kind];
            var expand = el('button', 'mt-0.5 flex h-6 w-6 flex-none items-center justify-center rounded-md text-[#5B6473] transition hover:bg-[#E5EEFF] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2845D6]');
            expand.type = 'button';
            expand.setAttribute('data-expand-task-kind', item.kind);
            expand.setAttribute('aria-expanded', expanded ? 'true' : 'false');
            expand.setAttribute('aria-label', (expanded ? 'Collapse ' : 'Expand ') + item.title);
            expand.appendChild(el('i', 'fa-solid ' + (expanded ? 'fa-chevron-up' : 'fa-chevron-down') + ' text-xs'));
            content.appendChild(expand);
        } else if (done) {
            var completedMark = el('span', 'mt-0.5 flex h-6 w-6 flex-none items-center justify-center rounded-full bg-[#006C4A] text-white');
            completedMark.appendChild(el('i', 'fa-solid fa-check text-xs'));
            content.appendChild(completedMark);
        }

        var body = el('div', 'min-w-0 flex-1');
        var headline = el('div', 'flex items-start justify-between gap-2');
        headline.appendChild(el('p', 'min-w-0 break-words text-sm font-bold leading-5 ' + (done
            ? 'text-[#444655] line-through'
            : 'text-[#0B1C30]'), item.title));
        var badge = briefBadge(item);
        headline.appendChild(el('span', 'flex-none rounded-full px-2 py-0.5 text-xs font-medium ' + badge.classes, badge.label));
        body.appendChild(headline);

        var details = el('div', 'mt-1 flex items-start justify-between gap-2');
        var completedDate = item.completedAt ? new Date(item.completedAt) : null;
        var completedLabel = completedDate && !isNaN(completedDate.getTime())
            ? ' · Completed ' + completedDate.toLocaleDateString()
            : '';
        var meta = briefCategory(item) + (item.text ? ' · ' + item.text : '') + (done ? completedLabel : '');
        details.appendChild(el('p', 'min-w-0 flex-1 break-words text-xs leading-4 text-[#444655]', meta));

        if (item.url && item.action) {
            var action = el('a', 'inline-flex flex-none items-center gap-1 text-sm font-medium text-[#0029B9] hover:underline');
            action.href = item.url;
            action.setAttribute('wire:navigate', '');
            action.setAttribute('data-reminder-action', item.key);
            if (!hasTasks && !done) action.setAttribute('data-completes-reminder', item.key);
            action.appendChild(el('span', '', item.action));
            action.appendChild(el('i', 'fa-solid fa-arrow-right text-[11px]'));
            details.appendChild(action);
        }

        body.appendChild(details);
        content.appendChild(body);
        row.appendChild(content);

        if (hasTasks && expandedTaskKinds[item.kind]) {
            var taskList = el('div', 'mt-3 space-y-1.5 border-t border-[#C5C5D7]/45 pt-2.5');
            item.checklist.forEach(function (task) {
                var taskRow = el('label', 'flex min-h-9 cursor-pointer items-start gap-2 rounded-lg px-1.5 py-1 text-xs transition hover:bg-[#F7F9FD]');
                var checkbox = el('input', 'mt-0.5 h-4 w-4 flex-none accent-[#006C4A]');
                checkbox.type = 'checkbox';
                checkbox.checked = !!task.done;
                checkbox.disabled = taskUpdateBusy;
                checkbox.setAttribute('data-toggle-task-id', String(task.id));
                checkbox.setAttribute('data-task-group-key', item.key);
                checkbox.setAttribute('aria-label', (task.done ? 'Uncheck ' : 'Complete ') + task.title);
                var taskDetails = el('span', 'flex min-w-0 flex-1 items-start justify-between gap-2');
                taskDetails.appendChild(el('span', 'min-w-0 break-words leading-4 ' + (task.done ? 'text-[#64748B] line-through' : 'text-[#0B1C30]'), task.title));
                taskDetails.appendChild(el('span', 'flex-none whitespace-nowrap text-[11px] text-[#64748B]', taskDueLabel(task.due_date)));
                taskRow.appendChild(checkbox);
                taskRow.appendChild(taskDetails);
                taskList.appendChild(taskRow);
            });
            row.appendChild(taskList);
        }

        return row;
    }

    function toggleBriefGroups(groups, completing, control) {
        if (taskUpdateBusy) return;

        var ids = [];

        groups.forEach(function (item) {
            (item.checklist || []).forEach(function (task) {
                if (completing ? task.done : !task.done) return;
                var id = String(task.id);
                if (ids.indexOf(id) === -1) ids.push(id);
            });
        });

        if (!ids.length) {
            if (control) control.disabled = false;

            return;
        }

        taskUpdateBusy = true;
        Promise.all(ids.map(function (id) {
            return toggleTodo(id).then(function () {
                return { id: id, ok: true };
            }).catch(function (error) {
                return { id: id, ok: false, error: error };
            });
        })).then(function (results) {
            var succeeded = results.filter(function (result) { return result.ok; }).map(function (result) { return result.id; });
            var failures = results.filter(function (result) { return !result.ok; });

            succeeded.forEach(function (id) {
                var group = groups.filter(function (item) {
                    return (item.checklist || []).some(function (task) { return String(task.id) === id; });
                })[0];
                if (group) updateTaskGroups(id, completing, group);
            });

            feedbackIsError = failures.length > 0;
            feedbackMessage = failures.length
                ? failures.length + ' task' + (failures.length === 1 ? '' : 's') + ' could not be updated. Please try again.'
                : '';
            if (!failures.length && completing && control && control.hasAttribute('data-toggle-all-brief-tasks')
                && items.some(function (item) { return !isHidden(item) && (!item.checklist || !item.checklist.length); })) {
                feedbackMessage = 'Tasks completed. Use the remaining item actions to finish logbook or attendance reminders.';
            }

            if (failures.length && window.console && window.console.error) {
                window.console.error('Some Daily Brief tasks could not be updated.', failures.map(function (result) { return result.error; }));
            }

            if (control) control.disabled = false;
            taskUpdateBusy = false;
            render();
            refreshSoon();
        });
    }

    function renderStudentBrief() {
        var animateFilteredList = animateFilterResults;
        animateFilterResults = false;
        var existingList = box.querySelector('[data-daily-brief-list]');
        var existingScrollTop = existingList ? existingList.scrollTop : 0;
        var animateBrief = box.classList.contains('hidden') || box.classList.contains('is-minimized');
        var visible = studentBriefItems();

        if (!visible.length) {
            if (loadError) {
                var errorSection = el('section', 'rounded-xl border border-rose-200 bg-white p-4 shadow-xl');
                errorSection.appendChild(el('p', 'text-sm font-bold text-rose-700', 'Daily Brief unavailable'));
                errorSection.appendChild(el('p', 'mt-1 text-xs text-[#444655]', loadError));
                var retry = el('button', 'mt-3 rounded-full bg-[#0029B9] px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#2845D6] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2845D6]', 'Try again');
                retry.type = 'button';
                retry.setAttribute('data-retry-reminders', '1');
                errorSection.appendChild(retry);
                box.textContent = '';
                box.appendChild(errorSection);
                box.classList.remove('hidden', 'is-minimized');

                return;
            }

            box.classList.add('hidden');
            box.textContent = '';
            return;
        }

        var progressItems = visible.filter(function (item) {
            return !item.done || item.completedDate === today;
        });
        var progressCounts = briefProgress(progressItems);
        var progress = progressCounts.total ? Math.round((progressCounts.done / progressCounts.total) * 100) : 0;
        var filtered = visible.filter(function (item) { return matchesFilter(item, activeFilter); });
        var activeTasks = filtered.filter(function (item) { return !item.done && item.checklist && item.checklist.length; });
        var completedTasks = filtered.filter(function (item) { return item.done && item.checklist && item.checklist.length; });
        var historyCount = visible.filter(function (item) { return item.done; }).length;

        if (minimized) {
            box.classList.add('is-minimized');
            var mini = el('section', 'rounded-l-2xl border border-r-0 border-white/90 bg-white/95 p-1.5 shadow-[0_16px_48px_rgba(15,27,77,0.24)] backdrop-blur-xl');
            var restore = el('button', 'relative flex h-14 w-14 items-center justify-center rounded-l-xl bg-gradient-to-br from-[#0029B9] to-[#2845D6] text-lg text-white shadow-lg transition hover:-translate-x-1 focus:outline-none focus-visible:ring-4 focus-visible:ring-indigo-200');
            restore.type = 'button';
            restore.setAttribute('data-restore-reminders', '1');
            restore.setAttribute('aria-label', 'Expand Daily Brief tasks');
            restore.title = 'Expand Daily Brief';
            restore.appendChild(el('i', 'fa-solid fa-list-check'));
            if (progressCounts.remaining) {
                restore.appendChild(el('span', 'absolute -left-2 -top-2 flex h-5 min-w-5 items-center justify-center rounded-full border-2 border-white bg-[#BF0715] px-1 text-[10px] font-extrabold text-white', String(progressCounts.remaining)));
            }
            mini.appendChild(restore);
            box.textContent = '';
            box.appendChild(mini);
            box.classList.remove('hidden');
            return;
        }

        box.classList.remove('is-minimized');
        var section = el('section', 'overflow-hidden rounded-xl border border-[#C5C5D7]/60 bg-white shadow-xl' + (animateBrief ? ' reminder-in' : ''));
        section.setAttribute('data-daily-brief', '1');
        var header = el('header', 'flex items-start justify-between gap-2 bg-gradient-to-r from-[#0029B9] to-[#2845D6] px-4 py-4 text-white');
        var identity = el('div', 'flex min-w-0 items-start gap-3');
        var icon = el('span', 'relative flex h-12 w-12 flex-none items-center justify-center rounded-xl bg-white/15 text-lg');
        icon.appendChild(el('i', 'fa-solid fa-list-check'));
        if (progressCounts.remaining) {
            icon.appendChild(el('span', 'absolute -right-1 -top-1 flex h-5 min-w-5 items-center justify-center rounded-full bg-[#BF0715] px-1 text-[10px] font-extrabold text-white', String(progressCounts.remaining)));
        }
        identity.appendChild(icon);
        var heading = el('div', 'min-w-0');
        heading.appendChild(el('p', 'text-[11px] font-semibold uppercase tracking-wider text-white/80', 'Your daily brief'));
        heading.appendChild(el('h2', 'mt-0.5 text-lg font-bold leading-6', activeFilter === 'history' ? 'Completed history' : 'Tasks to complete'));
        heading.appendChild(el('p', 'mt-0.5 text-xs text-white/90', activeFilter === 'history'
            ? historyCount + ' completed item' + (historyCount === 1 ? '' : 's')
            : progressCounts.remaining
                ? progressCounts.remaining + ' remaining · ' + progressCounts.overdue + ' overdue'
                : 'All caught up · 0 remaining'));
        identity.appendChild(heading);
        header.appendChild(identity);

        var headerActions = el('div', 'flex flex-none items-center gap-1.5');
        headerActions.appendChild(el('span', 'rounded-full bg-white/15 px-2.5 py-1 text-xs font-bold tabular-nums', activeFilter === 'history'
            ? historyCount + ' saved'
            : progressCounts.done + ' / ' + progressCounts.total + ' done'));
        var minimize = el('button', 'flex h-9 w-9 flex-none items-center justify-center rounded-full bg-white/15 text-white transition hover:bg-white/25 focus:outline-none focus-visible:ring-2 focus-visible:ring-white');
        minimize.type = 'button';
        minimize.setAttribute('data-minimize-reminders', '1');
        minimize.setAttribute('aria-label', 'Minimize Daily Brief');
        minimize.title = 'Minimize';
        minimize.appendChild(el('i', 'fa-solid fa-minus text-sm'));
        headerActions.appendChild(minimize);
        header.appendChild(headerActions);
        section.appendChild(header);

        var controls = el('div', 'flex flex-col gap-2 border-b border-[#C5C5D7]/50 bg-[#EFF4FF]/70 px-4 py-3');
        var progressTrack = el('div', 'h-1.5 w-full overflow-hidden rounded-full bg-[#D3E4FE]');
        var progressBar = el('div', 'h-full rounded-full bg-[#006C4A] transition-all duration-200');
        progressBar.style.width = progress + '%';
        progressTrack.appendChild(progressBar);
        controls.appendChild(progressTrack);

        var filters = el('div', 'flex flex-wrap items-center gap-1.5');
        filterOptions(visible).forEach(function (option) {
            var selected = activeFilter === option.id;
            var filter = el('button', 'flex-none rounded-full border px-3 py-1 text-xs font-semibold transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2845D6] ' + (selected
                ? 'border-[#0029B9] bg-[#0029B9] text-white shadow-sm'
                : 'border-[#C5C5D7]/70 bg-white text-[#444655] hover:bg-[#E5EEFF]'));
            filter.type = 'button';
            filter.setAttribute('data-reminder-filter', option.id);
            filter.setAttribute('aria-pressed', selected ? 'true' : 'false');
            filter.textContent = option.label + ' (' + option.count + ')';
            filters.appendChild(filter);
        });
        controls.appendChild(filters);
        section.appendChild(controls);

        if (activeFilter === 'history' && historyCount) {
            var historyActions = el('div', 'flex justify-end px-3 pt-3');
            var clearHistory = el('button', 'rounded-full border border-rose-200 bg-white px-3 py-1.5 text-xs font-semibold text-rose-700 transition-colors hover:bg-rose-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-400', 'Clear history');
            clearHistory.type = 'button';
            clearHistory.setAttribute('data-clear-history', '1');
            historyActions.appendChild(clearHistory);
            section.appendChild(historyActions);
        }

        var list = el('div', 'flex min-h-0 flex-1 flex-col gap-2 overflow-y-auto p-3' + (animateFilteredList ? ' reminder-panel-in' : ''));
        list.setAttribute('data-daily-brief-list', '1');
        if (filtered.length) {
            filtered.forEach(function (item) { list.appendChild(briefRow(item)); });
        } else {
            var emptyLabel = activeFilter === 'history'
                ? 'Completed items will appear here.'
                : 'No tasks in this filter right now.';
            list.appendChild(el('p', 'rounded-xl bg-[#EFF4FF]/70 px-3 py-5 text-center text-sm text-[#444655]', emptyLabel));
        }

        if (!progressCounts.remaining && activeFilter === 'all') {
            var empty = el('div', 'flex flex-col items-center gap-2 px-4 pb-4 text-center');
            empty.appendChild(el('span', 'flex h-10 w-10 items-center justify-center rounded-full bg-[#82F5C1]/50 text-[#00714E]', '✓'));
            empty.appendChild(el('p', 'text-sm font-bold text-[#0B1C30]', 'All daily tasks completed'));
            list.appendChild(empty);
        }

        section.appendChild(list);

        if (loadError) {
            var loadNotice = el('p', 'mx-3 mb-2 rounded-lg bg-rose-50 px-3 py-2 text-xs text-rose-700', 'Daily Brief could not refresh. Please check your connection and try again.');
            loadNotice.setAttribute('role', 'status');
            loadNotice.setAttribute('aria-live', 'polite');
            section.appendChild(loadNotice);
        }

        if (feedbackMessage) {
            var feedback = el('p', 'mx-3 mb-2 rounded-lg px-3 py-2 text-xs ' + (feedbackIsError ? 'bg-rose-50 text-rose-700' : 'bg-emerald-50 text-emerald-700'), feedbackMessage);
            feedback.setAttribute('role', 'status');
            feedback.setAttribute('aria-live', 'polite');
            section.appendChild(feedback);
        }

        var footer = el('footer', 'flex items-center justify-between gap-2 border-t border-[#C5C5D7]/50 bg-[#EFF4FF]/60 px-4 py-3');
        if (activeFilter !== 'history' && (activeTasks.length || completedTasks.length)) {
            var bulk = el('button', 'text-left text-xs font-medium text-[#444655] transition hover:text-[#0029B9] focus:outline-none focus-visible:underline');
            bulk.type = 'button';
            bulk.setAttribute('data-toggle-all-brief-tasks', '1');
            bulk.title = 'Completes actual task records. Use each reminder action for logbook or attendance items.';
            bulk.textContent = activeTasks.length ? 'Mark all complete' : 'Reset checklist';
            footer.appendChild(bulk);
        } else {
            footer.appendChild(el('span', 'text-xs text-[#444655]', ''));
        }

        var allTasksLink = el('a', 'inline-flex items-center gap-1 text-xs font-semibold text-[#0029B9] hover:underline');
        allTasksLink.href = '/student/calendar';
        allTasksLink.setAttribute('wire:navigate', '');
        allTasksLink.appendChild(el('span', '', 'Open Logbook & Tasks'));
        allTasksLink.appendChild(el('i', 'fa-solid fa-arrow-right text-[10px]'));
        footer.appendChild(allTasksLink);
        section.appendChild(footer);

        box.textContent = '';
        box.appendChild(section);
        var updatedList = box.querySelector('[data-daily-brief-list]');
        if (updatedList) updatedList.scrollTop = existingScrollTop;
        box.classList.remove('hidden');
    }

    function render() {
        if (role === 'student') {
            renderStudentBrief();
            return;
        }

        var visible = items.filter(function (item) { return !isHidden(item); });

        if (!visible.length) {
            box.classList.add('hidden');
            box.textContent = '';
            open = false;
            expanded = false;
            lastSignature = '';
            return;
        }

        var filtered = visible.filter(function (item) { return matchesFilter(item, activeFilter); });
        var signature = visible.map(function (item) { return item.key; }).join('|') + '|' + activeFilter;
        var shown = expanded ? filtered : filtered.slice(0, 3);
        var behind = filtered.some(function (item) { return item.kind === 'overdue' || item.kind === 'missing'; });

        if (minimized) {
            box.classList.add('is-minimized');

            var mini = el('section', 'reminder-in rounded-l-2xl border border-r-0 border-white/90 bg-white/90 p-1.5 shadow-[0_16px_48px_rgba(15,27,77,0.24)] backdrop-blur-xl');
            var restore = el('button', 'relative flex h-14 w-14 items-center justify-center rounded-l-xl bg-gradient-to-br from-[#4338CA] via-[#3B5BDB] to-[#0EA5E9] text-lg text-white shadow-lg transition hover:-translate-x-1 focus:outline-none focus-visible:ring-4 focus-visible:ring-indigo-200');
            restore.type = 'button';
            restore.setAttribute('data-restore-reminders', '1');
            restore.setAttribute('aria-label', 'Show ' + visible.length + (role === 'lecturer' ? (visible.length === 1 ? ' brief item' : ' brief items') : (visible.length === 1 ? ' reminder' : ' reminders')));
            restore.title = 'Show reminders';
            restore.appendChild(el('i', 'fa-solid fa-bell'));
            restore.appendChild(el('span', 'absolute -left-2 -top-2 flex h-5 min-w-5 items-center justify-center rounded-full border-2 border-white bg-rose-500 px-1 text-[10px] font-extrabold text-white', String(visible.length)));
            mini.appendChild(restore);

            box.textContent = '';
            box.appendChild(mini);
            box.classList.remove('hidden');
            return;
        }

        box.classList.remove('is-minimized');

        var section = el('section', 'rounded-2xl border border-[#C5C5D7]/70 bg-white/95 p-3 shadow-[0_24px_70px_rgba(15,27,77,0.2)] ring-1 ring-[#DDE6FF] backdrop-blur-xl');
        section.setAttribute('data-reminder-panel', '1');
        if (signature !== lastSignature) section.className += ' reminder-in';
        lastSignature = signature;

        var header = el('div', 'flex items-stretch gap-0.5 rounded-xl bg-gradient-to-br from-[#0029B9] via-[#2845D6] to-[#258EEA] p-2 shadow-lg shadow-blue-950/20');
        var toggle = el('button', 'group flex min-w-0 flex-1 items-center gap-3 rounded-lg p-2.5 text-left text-white transition hover:bg-white/10 focus:outline-none focus-visible:ring-2 focus-visible:ring-white/80');
        toggle.type = 'button';
        toggle.setAttribute('data-toggle-panel', '1');
        toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
        toggle.setAttribute('aria-controls', 'reminder-list');

        var bell = el('span', 'relative flex h-12 w-12 flex-none items-center justify-center rounded-lg border border-white/25 bg-white/15 text-lg shadow-inner backdrop-blur-sm');
        bell.appendChild(el('i', 'fa-solid fa-bell'));
        var count = el('span', 'absolute -right-1 -top-1 flex h-5 min-w-5 items-center justify-center rounded-full border-2 border-indigo-600 bg-rose-500 px-1 text-[10px] font-extrabold text-white', String(visible.length));
        bell.appendChild(count);
        toggle.appendChild(bell);

        var heading = el('span', 'min-w-0 flex-1');
        var countLabel = box.getAttribute('data-count-label') || 'reminder';
        var pluralCountLabel = box.getAttribute('data-count-label-plural') || countLabel + 's';
        heading.appendChild(el('span', 'block text-[10px] font-extrabold uppercase tracking-[.16em] text-blue-100', box.getAttribute('data-eyebrow') || 'Your daily brief'));
        heading.appendChild(el('span', 'mt-0.5 block text-base font-extrabold leading-tight', box.getAttribute('data-heading') || 'A few things need you'));
        heading.appendChild(el('span', 'mt-1 block text-xs font-medium text-blue-100', visible.length + ' ' + (visible.length === 1 ? countLabel : pluralCountLabel) + (behind ? ' · overdue included' : '')));
        toggle.appendChild(heading);

        var chevron = el('span', 'flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-white/10 text-xs transition group-hover:bg-white/20');
        chevron.appendChild(el('i', 'fa-solid ' + (open ? 'fa-chevron-up' : 'fa-chevron-down')));
        toggle.appendChild(chevron);
        header.appendChild(toggle);

        var minimizeButton = el('button', 'flex w-10 flex-none items-center justify-center rounded-xl text-white/85 transition hover:bg-white/15 hover:text-white focus:outline-none focus-visible:ring-2 focus-visible:ring-white/80');
        minimizeButton.type = 'button';
        minimizeButton.setAttribute('data-minimize-reminders', '1');
        minimizeButton.setAttribute('aria-label', 'Minimize reminders to the side');
        minimizeButton.title = 'Minimize to side';
        minimizeButton.appendChild(el('i', 'fa-solid fa-minus text-xs'));
        header.appendChild(minimizeButton);
        section.appendChild(header);

        var panel = el('div', open ? 'reminder-panel-in mt-3 flex min-h-0 flex-1 flex-col' : 'hidden');
        panel.id = 'reminder-list';

        var panelHeading = el('div', 'flex items-center justify-between gap-3 border-b border-[#C5C5D7]/40 bg-[#EFF4FF]/60 px-2 py-2');
        panelHeading.appendChild(el('p', 'text-[11px] font-extrabold uppercase tracking-[.14em] text-[#64748B]', 'Needs your attention'));
        var closeAll = el('button', 'inline-flex items-center gap-1.5 rounded-lg px-2 py-1.5 text-[11px] font-bold text-[#64748B] transition hover:bg-rose-50 hover:text-rose-600 focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-400', 'Dismiss all');
        closeAll.type = 'button';
        closeAll.setAttribute('aria-label', role === 'lecturer' ? 'Dismiss all brief items for today' : 'Dismiss all reminders for today');
        closeAll.setAttribute('data-dismiss-all', '1');
        closeAll.appendChild(el('i', 'fa-solid fa-xmark'));
        panelHeading.appendChild(closeAll);
        panel.appendChild(panelHeading);

        var filters = el('div', 'mt-2 flex flex-wrap gap-2 px-0.5 pb-1');
        filterOptions(visible).forEach(function (option) {
            var selected = activeFilter === option.id;
            var filter = el('button', 'inline-flex min-h-9 flex-none items-center gap-1.5 rounded-full border px-3 text-xs font-bold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-400 ' + (selected
                ? 'border-[#2F5BFF] bg-[#2F5BFF] text-white'
                : 'border-[#D8DEEA] bg-white text-[#475569] hover:border-[#9AADEB] hover:bg-[#F7F9FF]'));
            filter.type = 'button';
            filter.setAttribute('data-reminder-filter', option.id);
            filter.setAttribute('aria-pressed', selected ? 'true' : 'false');
            filter.appendChild(el('span', '', option.label));
            filter.appendChild(el('span', 'rounded-full px-1.5 py-0.5 text-[10px] ' + (selected ? 'bg-white/20 text-white' : 'bg-slate-100 text-[#64748B]'), String(option.count)));
            filters.appendChild(filter);
        });
        panel.appendChild(filters);

        if (feedbackMessage) {
            panel.appendChild(el('p', 'mt-2 rounded-lg px-3 py-2 text-xs ' + (feedbackIsError ? 'bg-rose-50 text-rose-700' : 'bg-emerald-50 text-emerald-700'), feedbackMessage));
            panel.lastChild.setAttribute('role', 'status');
            panel.lastChild.setAttribute('aria-live', 'polite');
        }

        var cards = el('div', 'mt-2.5 min-h-0 flex-1 space-y-3 overflow-y-auto px-0.5 pb-1');
        cards.setAttribute('data-reminder-cards', '1');
        if (filtered.length) {
            shown.forEach(function (item) { cards.appendChild(card(item)); });
        } else {
            var emptyLabel = activeFilter === 'overdue' ? 'No overdue reminders right now.'
                : activeFilter === 'logbook' ? 'No logbook reminders right now.'
                    : 'No items in this filter right now.';
            cards.appendChild(el('p', 'rounded-xl bg-slate-50 px-3 py-5 text-center text-sm text-[#64748B]', emptyLabel));
        }
        panel.appendChild(cards);

        if (filtered.length > 3) {
            var more = el('button', 'mt-2 w-full rounded-xl py-2 text-xs font-extrabold text-[#3B5BDB] transition hover:bg-indigo-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-indigo-400', expanded ? 'Show fewer reminders' : 'Show ' + (filtered.length - 3) + ' more');
            more.type = 'button';
            more.setAttribute('data-toggle-more', '1');
            panel.appendChild(more);
        }

        section.appendChild(panel);
        box.textContent = '';
        box.appendChild(section);
        box.classList.remove('hidden');
    }

    function load() {
        fetch(endpoint, {
            headers: { 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest' },
            credentials: 'same-origin',
            cache: 'no-store'
        })
            .then(function (response) {
                if (!response.ok) throw new Error('Brief request failed with status ' + response.status);

                return response.json();
            })
            .then(function (data) {
                today = data.today || '';
                var incoming = data.items || [];
                resolvePendingAction(incoming);
                items = incoming;
                loadError = '';
                render();
            })
            .catch(function (error) {
                loadError = 'Please check your connection and try again.';
                if (window.console && window.console.error) {
                    window.console.error('Unable to refresh the Daily Brief.', error);
                }
                render();
            });
    }

    function soon() {
        clearTimeout(timer);
        timer = setTimeout(load, 400);
    }

    function refreshSoon() {
        clearTimeout(refreshTimer);
        refreshTimer = setTimeout(load, 800);
    }

    window.refreshReminders = load;

    box.addEventListener('click', function (event) {
        var target = event.target;
        if (!target || !target.closest) return;

        var one = target.closest('[data-dismiss]');

        if (one) {
            dismiss([one.getAttribute('data-dismiss')]);
            return;
        }

        var taskToggle = target.closest('[data-toggle-task-id]');

        if (taskToggle) {
            if (taskUpdateBusy) return;

            var groupKey = taskToggle.getAttribute('data-task-group-key');
            var taskId = taskToggle.getAttribute('data-toggle-task-id');
            var taskGroup = studentBriefItems().filter(function (item) { return item.key === groupKey; })[0];
            var task = taskGroup && (taskGroup.checklist || []).filter(function (entry) {
                return String(entry.id) === String(taskId);
            })[0];

            if (taskGroup && task) {
                var completingTask = taskToggle.checked;
                var reopeningHistory = taskGroup.done && !completingTask;
                var previousFilter = activeFilter;
                var previousItems = JSON.parse(JSON.stringify(items));
                var previousCompleted = loadCompleted();
                taskUpdateBusy = true;
                feedbackMessage = '';
                updateTaskGroups(taskId, completingTask, taskGroup);
                if (reopeningHistory) activeFilter = 'all';
                render();

                toggleTodo(taskId)
                    .then(function () {
                        taskUpdateBusy = false;
                        render();
                        refreshSoon();
                    })
                    .catch(function (error) {
                        items = previousItems;
                        saveCompleted(previousCompleted);
                        activeFilter = previousFilter;
                        taskUpdateBusy = false;
                        feedbackMessage = error.message || 'The task could not be updated. Please try again.';
                        feedbackIsError = true;
                        if (window.console && window.console.error) window.console.error('Unable to update a Daily Brief task.', error);
                        render();
                    });
            }
            return;
        }

        var expander = target.closest('[data-expand-task-kind]');

        if (expander) {
            var taskKind = expander.getAttribute('data-expand-task-kind');
            expandedTaskKinds[taskKind] = !expandedTaskKinds[taskKind];
            render();
            return;
        }

        var selectedFilter = target.closest('[data-reminder-filter]');

        if (selectedFilter) {
            var nextFilter = selectedFilter.getAttribute('data-reminder-filter') || 'all';
            animateFilterResults = role === 'student' && nextFilter !== activeFilter;
            activeFilter = nextFilter;
            expanded = false;
            feedbackMessage = '';
            render();
            return;
        }

        if (target.closest('[data-clear-history]')) {
            if (window.confirm('Clear all completed items from your history?')) {
                clearCompleted();
                feedbackMessage = '';
                render();
            }
            return;
        }

        if (target.closest('[data-toggle-panel]')) {
            open = !open;
            if (!open) expanded = false;
            render();
            return;
        }

        if (target.closest('[data-minimize-reminders]')) {
            setMinimized(true);
            render();
            return;
        }

        if (target.closest('[data-restore-reminders]')) {
            setMinimized(false);
            render();
            return;
        }

        if (target.closest('[data-retry-reminders]')) {
            loadError = '';
            load();
            return;
        }

        if (target.closest('[data-dismiss-all]')) {
            dismiss(items.filter(function (item) { return !isHidden(item); }).map(function (item) { return item.key; }));
            return;
        }

        if (target.closest('[data-toggle-all-brief-tasks]')) {
            if (taskUpdateBusy) return;

            var bulk = target.closest('[data-toggle-all-brief-tasks]');
            var tasksInFilter = studentBriefItems().filter(function (item) {
                return matchesFilter(item, activeFilter) && item.checklist && item.checklist.length;
            });
            var activeTaskGroups = tasksInFilter.filter(function (item) { return !item.done; });
            var completing = activeTaskGroups.length > 0;
            var groups = completing
                ? activeTaskGroups
                : tasksInFilter.filter(function (item) { return item.done; });

            bulk.disabled = true;
            toggleBriefGroups(groups, completing, bulk);
            return;
        }

        if (target.closest('[data-toggle-more]')) {
            expanded = !expanded;
            render();
            return;
        }

        var link = target.closest('a[data-reminder-action]');

        if (link) {
            if (link.hasAttribute('data-completes-reminder')) {
                var pendingItem = studentBriefItems().filter(function (item) {
                    return item.key === link.getAttribute('data-completes-reminder');
                })[0];
                if (pendingItem) rememberPendingAction(pendingItem);
            }

            var url = new URL(link.href, window.location.href);

            // Already on that page: open the right part without reloading.
            if (url.pathname === window.location.pathname) {
                event.preventDefault();

                if (url.hash === '#new-entry' && typeof window.openNewEntry === 'function') {
                    window.openNewEntry(null, url.searchParams.get('write'));
                } else if (url.searchParams.get('week') && typeof window.refreshLive === 'function') {
                    window.refreshLive(url.href).then(function (ok) {
                        if (ok) window.history.pushState({ live: true }, '', url.href);

                        var section = document.getElementById('logbook-week');
                        if (section) section.scrollIntoView({ behavior: 'smooth', block: 'start' });
                    });
                } else if (url.hash) {
                    var node = document.getElementById(url.hash.slice(1));
                    if (node) node.scrollIntoView({ behavior: 'smooth', block: 'start' });
                }
            }
        }
    });

    document.addEventListener('click', function (event) {
        if (open && !box.contains(event.target)) {
            open = false;
            expanded = false;
            render();
        }
    }, true);

    document.addEventListener('keydown', function (event) {
        if (open && event.key === 'Escape') {
            open = false;
            expanded = false;
            render();
        }
    });

    // When reminders are checked: on load, on coming back to the tab, every 5 minutes, and after any action.
    document.addEventListener('visibilitychange', function () { if (!document.hidden) load(); });
    window.addEventListener('focus', soon);
    window.addEventListener('pageshow', soon);
    document.addEventListener('page:loaded', soon);
    document.addEventListener('async:success', soon);
    document.addEventListener('async:swapped', soon);
    setInterval(load, 300000);

    load();
})();
</script>