    @php
        $card =
            'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]';

        $priorityClass = [
            'High' => 'bg-[#FFE4E6] text-[#9F1239]',
            'Medium' => 'bg-[#FEF3C7] text-[#92400E]',
            'Low' => 'bg-[#EEF1F7] text-[#5B6478]',
        ];

        $reviewClass = [
            'Up to date' => 'bg-[#D1FAE5] text-[#065F46]',
            'Pending review' => 'bg-[#FEF3C7] text-[#92400E]',
            'Revision requested' => 'bg-[#FFEDD5] text-[#9A3412]',
            'No entries' => 'bg-[#EEF1F7] text-[#5B6478]',
            'No supervisor' => 'bg-[#EEF1F7] text-[#5B6478]',
        ];

        $palette = [
            'bg-[#2F5BFF]',
            'bg-[#F97316]',
            'bg-[#DC2626]',
            'bg-[#8B5CF6]',
            'bg-[#0D9488]',
            'bg-[#64748B]',
        ];

        $initials = function (string $name) {
            return \Illuminate\Support\Str::of($name)
                ->explode(' ')
                ->filter()
                ->take(2)
                ->map(fn($word) => mb_strtoupper(mb_substr($word, 0, 1)))
                ->implode('');
        };

    @endphp

    <style>
        [x-cloak] {
            display: none !important;
        }

        #lecturer-student-table-wrap {
            container-name: lecturer-students;
            container-type: inline-size;
        }

        @container lecturer-students (max-width: 999px) {
            #lecturer-student-table {
                display: block;
            }

            #lecturer-student-table colgroup {
                display: none;
            }

            #lecturer-student-table thead {
                position: absolute;
                width: 1px;
                height: 1px;
                padding: 0;
                margin: -1px;
                overflow: hidden;
                clip: rect(0, 0, 0, 0);
                white-space: nowrap;
                border: 0;
            }

            #lecturer-student-table tbody {
                display: grid;
                gap: 12px;
            }

            #lecturer-student-table tbody tr[data-student-row] {
                display: grid;
                grid-template-columns: repeat(2, minmax(0, 1fr));
                gap: 10px 12px;
                padding: 12px;
                border: 1px solid #E7ECF6;
                border-bottom: 0;
                border-radius: 16px;
                background: #fff;
            }

            #lecturer-student-table tbody tr:not([data-student-row]) {
                display: block;
            }

            #lecturer-student-table tbody td {
                display: block;
                width: auto;
                min-width: 0;
                padding: 0 !important;
                white-space: normal !important;
            }

            #lecturer-student-table tbody td[data-col="student"],
            #lecturer-student-table tbody td[data-col="progress"],
            #lecturer-student-table tbody td[data-col="supervisor"],
            #lecturer-student-table tbody td[data-col="action"] {
                grid-column: 1 / -1;
            }

            #lecturer-student-table tbody td[data-col="action"] {
                display: flex;
                justify-content: flex-end;
                padding-top: 2px !important;
            }

            #lecturer-student-table tbody td[data-label]::before {
                display: block;
                margin-bottom: 2px;
                color: #64748B;
                font-size: 11px;
                font-weight: 700;
            }

            #lecturer-student-table tbody td[data-label]::before {
                content: attr(data-label);
            }

            #lecturer-student-table tbody td[data-col="student"]::before {
                content: none;
            }

            #lecturer-student-table tbody td[data-col="student"] [data-student-id] {
                white-space: nowrap;
            }
        }
    </style>

    <div
        class="space-y-6"
        style="font-family:'Plus Jakarta Sans',ui-sans-serif,system-ui,sans-serif"
        data-initial-filter="{{ $filter }}"
        x-data="{
            filter: @js($filter),
            search: @js($q),
            page: @js($page),
            perPage: @js($perPage),
            matchingIds: [],
            totalMatches: @js($totalMatches),
            pageCount: @js($pageCount),
            refreshing: false,
            refreshError: false,
            requestPending: false,
            queuedRequest: false,
            clientUpdatePending: false,
            requestError: false,
            loadingVisible: false,
            searchTimer: null,
            loadingTimer: null,
            lastUpdated: '',
            contactOpen: false,
            contact: null,
            contactPosition: { top: 16, left: 16, width: 340, arrowTop: 32 },
            contactPlacement: 'left',
            contactBottomSheet: false,
            contactTopBoundary: 16,
            contactMaxHeight: 'calc(100vh - 32px)',
            contactMode: 'issue',
            contactSelected: [],
            contactMessage: '',
            contactMessageEdited: false,
            contactReplyBy: @js($today->copy()->addDays(5)->toDateString()),
            contactSending: false,
            contactError: '',
            messageSent: false,
            init() {
                this.readUrl();
                this.syncServerState();
            },
            readUrl(syncServer = false) {
                const params = new URLSearchParams(window.location.search);
                const filters = ['all', 'attention', 'attendance', 'logbook', 'risk', 'review', 'revision', 'tasks', 'nodates'];
                const requestedFilter = params.get('filter');
                this.filter = filters.includes(requestedFilter) ? requestedFilter : 'all';
                this.search = params.get('q') || '';
                this.page = Math.max(1, Number.parseInt(params.get('page') || '1', 10) || 1);
                this.updateQueue();
                if (syncServer) {
                    this.clientUpdatePending = true;
                    this.requestResults();
                }
            },
            syncUrl() {
                const url = new URL(window.location.href);
                this.filter === 'all' ? url.searchParams.delete('filter') : url.searchParams.set('filter', this.filter);
                this.search.trim() ? url.searchParams.set('q', this.search.trim()) : url.searchParams.delete('q');
                this.page > 1 ? url.searchParams.set('page', this.page) : url.searchParams.delete('page');
                window.history.replaceState(window.history.state, '', url);
            },
            matchesRow(row) {
                const needle = this.search.trim().toLowerCase();
                if (needle && !row.dataset.searchText.includes(needle)) return false;
                const priority = row.dataset.priority;
                const missingEntries = Number(row.dataset.missingEntries);
                const attendanceAlerts = Number(row.dataset.attendanceAlerts);
                const overdueTasks = Number(row.dataset.overdueTasks);
                const reviewLabel = row.dataset.reviewLabel;
                const hasDates = row.dataset.hasDates === 'true';
                return this.filter === 'all' ||
                    (this.filter === 'attention' && ['High', 'Medium'].includes(priority)) ||
                    (this.filter === 'attendance' && attendanceAlerts > 0) ||
                    (this.filter === 'logbook' && missingEntries > 0) ||
                    (this.filter === 'risk' && priority === 'High') ||
                    (this.filter === 'review' && reviewLabel === 'Pending review') ||
                    (this.filter === 'revision' && reviewLabel === 'Revision requested') ||
                    (this.filter === 'tasks' && overdueTasks > 0) ||
                    (this.filter === 'nodates' && !hasDates);
            },
            updateQueue() {
                const rows = Array.from(this.$refs.studentRows.querySelectorAll('[data-student-row]'));
                this.matchingIds = rows.filter((row) => this.matchesRow(row)).map((row) => Number(row.dataset.studentId));
                this.totalMatches = this.matchingIds.length;
                this.pageCount = Math.max(1, Math.ceil(this.totalMatches / this.perPage));
            },
            isVisible(studentId) {
                return this.matchingIds.includes(studentId);
            },
            syncServerState() {
                const body = this.$refs.studentRows;
                const rows = Array.from(body.querySelectorAll('[data-student-row]'));
                this.matchingIds = rows
                    .filter((row) => this.matchesRow(row))
                    .map((row) => Number(row.dataset.studentId));
                if (!this.queuedRequest && !this.clientUpdatePending) {
                    this.page = Number(body.dataset.serverPage);
                    this.totalMatches = Number(body.dataset.serverTotalMatches);
                    this.pageCount = Number(body.dataset.serverPageCount);
                }
            },
            scheduleResults() {
                this.clientUpdatePending = true;
                window.clearTimeout(this.searchTimer);
                this.searchTimer = window.setTimeout(() => {
                    this.searchTimer = null;
                    this.requestResults();
                }, 300);
            },
            async requestResults() {
                if (this.requestPending) {
                    this.queuedRequest = true;
                    return;
                }

                this.clientUpdatePending = false;
                this.requestPending = true;
                this.requestError = false;
                this.loadingVisible = false;
                this.loadingTimer = window.setTimeout(() => {
                    if (this.requestPending) this.loadingVisible = true;
                }, 150);

                try {
                    await this.$wire.setResults(this.search, this.filter, this.page);
                    this.syncServerState();
                } catch (error) {
                    this.requestError = true;
                    console.error('Unable to update lecturer student results.', error);
                } finally {
                    window.clearTimeout(this.loadingTimer);
                    this.requestPending = false;
                    this.loadingVisible = false;
                    if (this.queuedRequest) {
                        this.queuedRequest = false;
                        this.requestResults();
                    }
                }
            },
            issueOptions() {
                if (!this.contact) return [];
                return [
                    {
                        key: 'tasks',
                        label: 'Overdue tasks',
                        detail: this.contact.tasksTotal
                            ? `${this.contact.tasksDone} / ${this.contact.tasksTotal} tasks done · ${this.contact.tasksOverdue} overdue`
                            : 'No assigned tasks',
                        prompt: this.contact.tasksOverdue
                            ? `You have ${this.contact.tasksOverdue} overdue ${this.contact.tasksOverdue === 1 ? 'task' : 'tasks'} (${this.contact.tasksDone} / ${this.contact.tasksTotal} tasks done). What is holding them up?`
                            : 'Your tasks appear up to date. Let me know if you need help.',
                        available: this.contact.tasksOverdue > 0
                    },
                    {
                        key: 'attendance',
                        label: 'Attendance',
                        detail: this.contact.attendanceAlerts
                            ? `${this.contact.attendanceAlerts} missed in the last 5 working days`
                            : 'On track in the last 5 working days',
                        prompt: this.contact.attendanceAlerts
                            ? `You missed attendance on ${this.contact.attendanceAlerts} of the last 5 working days. Is there a reason?`
                            : 'Your attendance appears up to date. Let me know if anything needs correcting.',
                        available: this.contact.attendanceAlerts > 0
                    },
                    {
                        key: 'logbook',
                        label: 'Logbook activity',
                        detail: this.contact.lastActivity
                            ? `Last entry/activity: ${this.contact.lastActivity}`
                            : 'No recent entry or attendance activity',
                        prompt: this.contact.missingEntries > 0
                            ? `You have ${this.contact.missingEntries} overdue logbook ${this.contact.missingEntries === 1 ? 'entry' : 'entries'}. Your last activity was ${this.contact.lastActivity || 'not recorded'}. Could you update your logbook?`
                            : `Your last activity was ${this.contact.lastActivity || 'not recorded'}. Could you let me know how your logbook is going?`,
                        available: this.contact.missingEntries > 0 || !this.contact.lastActivity
                    },
                    {
                        key: 'review',
                        label: 'Pending review',
                        detail: this.contact.supervisorName
                            ? `Supervisor: ${this.contact.supervisorName} · ${this.contact.reviewLabel}`
                            : this.contact.reviewLabel,
                        prompt: ['Pending review', 'Revision requested'].includes(this.contact.reviewLabel)
                            ? `Your logbook is marked “${this.contact.reviewLabel}”${this.contact.supervisorName ? ` with ${this.contact.supervisorName}` : ''}. Could you check in with your supervisor?`
                            : `Your logbook status is “${this.contact.reviewLabel}”. Let me know if you need any help.`,
                        available: ['Pending review', 'Revision requested'].includes(this.contact.reviewLabel)
                    }
                ];
            },
            openContact(data, trigger) {
                this.contact = data;
                this.contactOpen = true;
                this.contactMode = 'issue';
                this.contactError = '';
                this.messageSent = false;
                const rect = trigger.getBoundingClientRect();
                const margin = 16;
                const gap = 12;
                const topBar = trigger.closest('.fixed.inset-0.flex.flex-col')?.firstElementChild;
                this.contactTopBoundary = Math.max(margin, (topBar?.getBoundingClientRect().bottom || 0) + margin);
                this.contactMaxHeight = `${Math.max(
                    1,
                    Math.min(
                        window.innerHeight - margin * 2,
                        window.innerHeight - this.contactTopBoundary - margin
                    )
                )}px`;
                this.contactBottomSheet = window.innerWidth < 640;
                const width = Math.min(340, window.innerWidth - margin * 2);
                if (this.contactBottomSheet) {
                    this.contactPosition = {
                        top: this.contactTopBoundary,
                        left: (window.innerWidth - width) / 2,
                        width,
                        arrowTop: 0
                    };
                    this.contactPlacement = 'left';
                    this.contactSelected = this.defaultContactIssues();
                    this.contactMessageEdited = false;
                    this.updateContactMessage();
                    this.$nextTick(() => document.getElementById('lecturer-contact-message')?.focus());
                    return;
                }
                const actionCell = trigger.closest('td');
                const left = Math.max(margin, (actionCell?.getBoundingClientRect().left ?? rect.left) - width - gap);
                const estimatedHeight = 460;
                const top = Math.max(margin, Math.min(
                    rect.top + rect.height / 2 - estimatedHeight / 2,
                    window.innerHeight - estimatedHeight - margin
                ));
                this.contactPosition = {
                    top,
                    left,
                    width,
                    arrowTop: Math.max(28, Math.min(rect.top + rect.height / 2 - top - 9, estimatedHeight - 28))
                };
                this.contactSelected = this.defaultContactIssues();
                this.contactMessageEdited = false;
                this.updateContactMessage();
                this.$nextTick(() => {
                    const popover = this.$refs.contactPopover;
                    const bounds = popover.getBoundingClientRect();
                    const adjustedTop = Math.max(this.contactTopBoundary, Math.min(
                        this.contactPosition.top,
                        window.innerHeight - bounds.height - margin
                    ));
                    this.contactPosition.top = adjustedTop;
                    this.contactPosition.arrowTop = Math.max(28, Math.min(
                        rect.top + rect.height / 2 - adjustedTop - 9,
                        bounds.height - 28
                    ));
                    document.getElementById('lecturer-contact-message')?.focus();
                });
            },
            defaultContactIssues() {
                const options = this.issueOptions();
                const defaultIssue = options.find((issue) => issue.key === 'tasks' && issue.available)
                    || options.find((issue) => issue.key === 'attendance' && issue.available)
                    || options.find((issue) => issue.key === 'logbook' && issue.available)
                    || options.find((issue) => issue.key === 'review' && issue.available);
                return defaultIssue ? [defaultIssue.key] : [];
            },
            updateContactMessage() {
                if (this.contactMode !== 'issue' || this.contactMessageEdited) return;
                const selected = this.issueOptions().filter((issue) => this.contactSelected.includes(issue.key));
                const concerns = selected.map((issue) => `- ${issue.prompt}`);
                this.contactMessage = concerns.length
                    ? `Hi, I would like to check on the following:\n${concerns.join('\n')}`
                    : '';
            },
            setContactMode(mode) {
                this.contactMode = mode;
                this.contactMessageEdited = false;
                this.contactError = '';
                this.updateContactMessage();
                if (mode === 'direct') this.contactMessage = '';
            },
            async sendContactMessage() {
                let message = this.contactMessage.trim();
                if (!message) {
                    this.contactError = 'Write a message before sending.';
                    return;
                }
                if (this.contactMode === 'issue' && this.contactSelected.length === 0) {
                    this.contactError = 'Select at least one issue to ask about.';
                    return;
                }
                if (this.contactMode === 'issue' && this.contactReplyBy) {
                    const replyDate = new Date(`${this.contactReplyBy}T00:00:00`).toLocaleDateString('en-GB');
                    message += `\nPlease reply by ${replyDate}.`;
                }
                this.contactSending = true;
                this.contactError = '';
                try {
                    const response = await fetch(`/lecturer/students/${this.contact.id}/message`, {
                        method: 'POST',
                        credentials: 'same-origin',
                        headers: {
                            'Accept': 'application/json',
                            'Content-Type': 'application/json',
                            'X-CSRF-TOKEN': document.querySelector('meta[name=csrf-token]').content,
                            'X-Requested-With': 'XMLHttpRequest'
                        },
                        body: JSON.stringify({ message })
                    });
                    const result = await response.json();
                    if (!response.ok) {
                        throw new Error(result.message || Object.values(result.errors || {}).flat()[0] || 'Unable to send the message.');
                    }
                    this.contactOpen = false;
                    this.messageSent = true;
                    window.setTimeout(() => this.messageSent = false, 3500);
                } catch (error) {
                    this.contactError = error.message || 'Unable to send the message. Please try again.';
                    console.error('Unable to send lecturer dashboard message.', error);
                } finally {
                    this.contactSending = false;
                }
            },
            async refreshLatest() {
                if (this.refreshing || this.requestPending) return;
                window.clearTimeout(this.searchTimer);
                this.searchTimer = null;
                this.clientUpdatePending = false;
                this.refreshing = true;
                this.refreshError = false;
                try {
                    await this.$wire.setResults(this.search, this.filter, this.page);
                    this.syncServerState();
                    this.syncUrl();
                    this.$dispatch('dashboard-data-refreshed');
                    this.lastUpdated = new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' }).format(new Date());
                } catch (error) {
                    this.refreshError = true;
                    console.error('Unable to refresh lecturer dashboard data.', error);
                } finally {
                    this.refreshing = false;
                }
            },
            destroy() {
                window.clearTimeout(this.searchTimer);
                window.clearTimeout(this.loadingTimer);
            }
        }"
        x-on:popstate.window="readUrl(true)"
    >

        {{-- Hero (compact version of the supervisor hero) --}}
        <section
            class="relative overflow-hidden rounded-[24px] bg-gradient-to-br from-[#4F6BFF] via-[#5E7CFF] to-[#B7C4FF] px-6 py-5 text-white shadow-[0_10px_24px_rgba(79,107,255,0.22)]"
        >
            <div
                class="pointer-events-none absolute -right-12 -top-16 h-52 w-52 rounded-full bg-white/10"
                aria-hidden="true"
            ></div>
            <div
                class="pointer-events-none absolute -bottom-20 right-32 h-44 w-44 rounded-full bg-white/10"
                aria-hidden="true"
            ></div>

            <div class="relative">
                <h1 class="text-2xl font-extrabold leading-tight tracking-tight">
                    {{ $greeting }}, {{ $lecturer->name }}
                </h1>
                <p class="mt-1 text-sm text-white/90">Here is how your assigned students are doing.</p>
            </div>
        </section>

        {{-- KPI cards --}}
        <section
            id="lecturer-kpis"
            aria-label="Key figures"
            class="grid grid-cols-2 gap-3 xl:grid-cols-5"
        >
            @foreach ($kpiCards as $kpi)
                <button
                    type="button"
                    data-kpi-filter="{{ $kpi['filter'] }}"
                    data-kpi-value="{{ $kpi['value'] }}"
                    data-kpi-bar="{{ (int) $kpi['bar'] }}"
                    aria-label="Filter student progress: {{ $kpi['label'] }}"
                    x-bind:aria-pressed="filter === @js($kpi['filter'])"
                    x-on:click="filter = @js($kpi['filter']); page = 1; clientUpdatePending = true; updateQueue(); syncUrl(); requestResults(); $dispatch('queue-filter-changed')"
                    x-on:queue-filter-changed.window="animate()"
                    x-on:dashboard-data-refreshed.window="target = $el.dataset.kpiValue === '' ? null : Number($el.dataset.kpiValue); barTarget = Number($el.dataset.kpiBar); animate()"
                    x-bind:class="filter === @js($kpi['filter']) ? 'ring-2 ring-[#2F5BFF] ring-offset-2' : ''"
                    title="{{ $kpi['title'] ?? '' }}"
                    class="{{ $kpi['surface'] }} {{ $loop->last ? 'col-span-2 xl:col-span-1' : '' }} group rounded-[20px] border px-3 py-2.5 text-left shadow-[0_6px_18px_rgba(15,27,77,0.05)] transition hover:-translate-y-0.5 hover:shadow-[0_10px_24px_rgba(15,27,77,0.10)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] focus-visible:ring-offset-2 motion-reduce:transform-none sm:px-4 sm:py-3"
                    x-data="{
                        displayed: @js($kpi['value'] === null ? '-' : 0),
                        target: @js($kpi['value']),
                        progress: 0,
                        barTarget: {{ (int) $kpi['bar'] }},
                        frame: null,
                        animate() {
                            if (this.frame) cancelAnimationFrame(this.frame);
                            if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
                                this.displayed = this.target === null ? '-' : this.target;
                                this.progress = this.barTarget;
                                return;
                            }
                            this.displayed = this.target === null ? '-' : 0;
                            this.progress = 0;
                            const start = performance.now();
                            const tick = (now) => {
                                const amount = Math.min(1, (now - start) / 650);
                                const eased = 1 - Math.pow(1 - amount, 3);
                                this.displayed = this.target === null ? '-' : Math.round(this.target * eased);
                                this.progress = this.barTarget * eased;
                                if (amount < 1) {
                                    this.frame = requestAnimationFrame(tick);
                                } else {
                                    this.frame = null;
                                }
                            };
                            this.frame = requestAnimationFrame(tick);
                        }
                    }"
                    x-init="animate()"
                >
                    <div class="flex items-center gap-3">
                        <span class="{{ $kpi['tile'] }} flex h-9 w-9 flex-none items-center justify-center rounded-xl bg-white sm:h-10 sm:w-10">
                            <i class="fa-solid {{ $kpi['icon'] }}" aria-hidden="true"></i>
                        </span>
                        <div class="min-w-0">
                            <div class="line-clamp-2 text-[11px] font-semibold leading-tight text-[#334155] sm:text-xs">
                                {{ $kpi['label'] }}
                            </div>
                            <div class="text-2xl font-extrabold leading-tight text-[#0F1B4D]">
                                <span x-text="displayed === '-' ? '-' : displayed + @js($kpi['suffix'] ?? '')">{{ $kpi['value'] === null ? '-' : $kpi['value'].($kpi['suffix'] ?? '') }}</span>
                            </div>
                        </div>
                    </div>
                    <p
                        class="mt-1 truncate text-[11px] leading-tight text-[#5B6478]"
                        title="{{ $kpi['note'] }}"
                    >{{ $kpi['note'] }}</p>
                    <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-white/90">
                        <div
                            class="{{ $kpi['barColor'] }} h-full rounded-full transition-[width] duration-700 ease-out motion-reduce:transition-none"
                            role="progressbar"
                            aria-valuemin="0"
                            aria-valuemax="100"
                            aria-valuenow="{{ (int) $kpi['bar'] }}"
                            aria-label="{{ $kpi['label'] }} proportion"
                            x-bind:aria-valuenow="Math.round(progress)"
                            x-bind:style="'width: ' + progress + '%'"
                        ></div>
                    </div>
                </button>
            @endforeach
        </section>

        {{-- Students table --}}
        <section
            id="students"
            aria-labelledby="student-progress-heading"
            class="{{ $card }} relative p-5 md:p-6"
        >
            <div class="mb-4 flex flex-wrap items-center justify-between gap-3">
                <div>
                    <h2 id="student-progress-heading" class="text-xl font-extrabold">Student progress</h2>
                    <p class="text-[13px] text-[#5B6478]">
                        Showing <span x-text="Math.min(perPage, Math.max(0, totalMatches - ((page - 1) * perPage)))">{{ min($perPage, $totalMatches) }}</span>
                        of <span x-text="totalMatches">{{ $totalMatches }}</span> {{ \Illuminate\Support\Str::plural('student', $totalMatches) }}
                    </p>
                    <span
                        x-show="refreshing"
                        x-cloak
                        role="status"
                        aria-live="polite"
                        class="mt-1 inline-flex items-center gap-1.5 text-xs font-semibold text-[#1F45D6]"
                    >
                        <i class="fa-solid fa-spinner animate-spin" aria-hidden="true"></i>
                        Refreshing student data...
                    </span>
                    <span
                        x-show="lastUpdated && !refreshing"
                        x-cloak
                        x-text="'Updated ' + lastUpdated"
                        class="mt-1 block text-xs text-[#5B6478]"
                    ></span>
                    <p
                        x-show="refreshError"
                        x-cloak
                        role="alert"
                        class="mt-1 text-xs font-semibold text-[#BE123C]"
                    >Could not refresh student data. Please try again.</p>
                    <span
                        x-show="loadingVisible"
                        x-cloak
                        role="status"
                        aria-live="polite"
                        class="mt-1 inline-flex items-center gap-1.5 text-xs font-semibold text-[#1F45D6]"
                    >
                        <i class="fa-solid fa-spinner animate-spin" aria-hidden="true"></i>
                        Updating student results...
                    </span>
                    <p
                        x-show="requestError"
                        x-cloak
                        role="alert"
                        class="mt-1 text-xs font-semibold text-[#BE123C]"
                    >
                        Could not update student results.
                        <button type="button" x-on:click="requestResults()" class="underline">Retry</button>
                    </p>
                </div>
                <div
                    role="search"
                    wire:ignore
                    class="flex flex-wrap items-center gap-2"
                >
                    <input
                        type="search"
                        x-model="search"
                        x-on:input="page = 1; updateQueue(); syncUrl(); scheduleResults()"
                        placeholder="Search name or matric"
                        aria-label="Search students"
                        class="min-h-10 w-52 rounded-xl border border-[#CBD3E3] px-3 text-sm focus:border-[#2F5BFF] focus:outline-none"
                    >
                    <select
                        x-model="filter"
                        x-on:change="page = 1; clientUpdatePending = true; updateQueue(); syncUrl(); requestResults()"
                        aria-label="Filter students"
                        class="min-h-10 rounded-xl border border-[#CBD3E3] bg-white px-3 text-sm focus:border-[#2F5BFF] focus:outline-none"
                    >
                        <option value="all">All students</option>
                        <option value="attention">High or medium priority</option>
                        <option value="attendance">Attendance alerts</option>
                        <option value="logbook">Overdue logbooks</option>
                        <option value="risk">At-risk students</option>
                        <option value="review">Pending supervisor review</option>
                        <option value="revision">Revision requested</option>
                        <option value="tasks">Overdue tasks</option>
                        <option value="nodates">Dates not set</option>
                    </select>
                    <button
                        type="button"
                        x-show="filter !== 'all' || search !== ''"
                        x-cloak
                        x-on:click="filter = 'all'; search = ''; page = 1; clientUpdatePending = true; updateQueue(); syncUrl(); requestResults()"
                        class="text-sm font-semibold text-[#5B6478] hover:underline"
                    >Clear</button>
                    <button
                        type="button"
                        x-on:click="refreshLatest()"
                        x-bind:disabled="refreshing || requestPending"
                        x-bind:aria-label="refreshing ? 'Refreshing student data' : 'Refresh student data'"
                        title="Refresh student data"
                        class="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-[#CBD3E3] bg-white text-[#1F45D6] transition hover:bg-[#F3F5FC] disabled:cursor-wait disabled:opacity-60"
                    >
                        <i class="fa-solid fa-rotate" x-bind:class="refreshing ? 'animate-spin' : ''" aria-hidden="true"></i>
                    </button>
                </div>
            </div>

            <div id="lecturer-student-table-wrap" class="w-full rounded-2xl border border-[#E7ECF6]">
                <table id="lecturer-student-table" class="w-full table-fixed border-collapse text-left text-sm">
                    <colgroup>
                        <col style="width: calc(22% - 26.4px)">
                        <col style="width: calc(15% - 18px)">
                        <col style="width: calc(15% - 18px)">
                        <col style="width: calc(24% - 28.8px)">
                        <col style="width: calc(24% - 28.8px)">
                        <col style="width: 120px">
                    </colgroup>
                    <thead
                        class="bg-[#F7F9FD] text-xs font-semibold uppercase tracking-wider text-[#5B6478]"
                    >
                        <tr>
                            <th class="px-3 py-3">Student</th>
                            <th class="px-3 py-3">Internship</th>
                            <th class="px-3 py-3">Attendance</th>
                            <th class="px-3 py-3">Progress</th>
                            <th class="px-3 py-3">Supervisor</th>
                            <th class="px-3 py-3">Action</th>
                        </tr>
                    </thead>
                    <tbody
                        x-ref="studentRows"
                        data-server-page="{{ $page }}"
                        data-server-page-count="{{ $pageCount }}"
                        data-server-total-matches="{{ $totalMatches }}"
                        class="divide-y divide-[#EDF0F7] [&_td]:px-3 [&_td]:py-3 [&_td]:align-middle [&_td]:text-[13px]"
                    >
                        @forelse($students as $row)
                            @php $student = $row['student']; @endphp
                            <tr
                                wire:key="student-{{ $student->student_id }}"
                                data-student-row
                                data-student-id="{{ $student->student_id }}"
                                data-search-text="{{ mb_strtolower($student->name.' '.$student->matric_no) }}"
                                data-priority="{{ $row['priority'] }}"
                                data-attendance-alerts="{{ (int) $row['recent_missing_attendance'] }}"
                                data-missing-entries="{{ (int) $row['missing_entries'] }}"
                                data-review-label="{{ $row['review_label'] }}"
                                data-overdue-tasks="{{ (int) $row['tasks_overdue'] }}"
                                data-has-dates="{{ $row['has_dates'] ? 'true' : 'false' }}"
                                x-cloak
                                x-show="isVisible({{ $student->student_id }})"
                            >
                                {{-- Student --}}
                                <td data-col="student" data-label="Student" class="min-w-0">
                                    <div class="flex items-center gap-3">
                                        <x-student-avatar
                                            :student="$student"
                                            :initials="$initials($student->name)"
                                            size-class="h-9 w-9"
                                            shape-class="rounded-full"
                                            :fallback-class="$palette[$student->student_id % count($palette)] . ' text-xs font-extrabold text-white'"
                                        />
                                        <div class="min-w-0">
                                            <p class="break-words text-sm font-bold leading-tight">
                                                {{ $student->name }}</p>
                                            <p data-student-id class="mt-0.5 whitespace-nowrap text-xs text-[#5B6478]">
                                                {{ $student->matric_no }}</p>
                                            @if ($row['priority'])
                                                <span
                                                    class="{{ $priorityClass[$row['priority']] }} mt-1 inline-block whitespace-nowrap rounded-full px-2 py-0.5 text-[10px] font-bold"
                                                >{{ $row['priority'] }} priority</span>
                                            @endif
                                        </div>
                                    </div>
                                </td>

                                {{-- Internship --}}
                                <td data-col="internship" data-label="Internship" class="min-w-0">
                                    @if ($row['has_dates'])
                                        <p class="font-semibold">
                                            @if (!$row['started'])
                                                Not started
                                            @elseif($row['finished'])
                                                Finished
                                            @else
                                                Week {{ $row['current_week'] }} of
                                                {{ $row['total_weeks'] }}
                                            @endif
                                        </p>
                                        <p class="mt-0.5 text-xs text-[#5B6478]">
                                            {{ $row['start']->format('d M') }} –
                                            {{ $row['end']->format('d M Y') }}
                                        </p>
                                    @else
                                        <span
                                            class="rounded-full bg-[#FEF3C7] px-2.5 py-1 text-xs font-bold text-[#92400E]"
                                        >Dates not set</span>
                                    @endif
                                </td>

                                {{-- Attendance --}}
                                <td data-col="attendance" data-label="Attendance" class="min-w-0">
                                    @if ($row['has_dates'] && $row['started'])
                                        <p class="font-semibold tabular-nums">
                                            {{ $row['attendance_done'] }} / {{ $row['expected'] }}
                                            <span
                                                class="text-xs font-normal text-[#5B6478]">days</span>
                                        </p>
                                        <p class="mt-0.5 text-xs">
                                            @if ($row['recent_missing_attendance'] > 0)
                                                <span class="text-[#BE123C]">{{ $row['recent_missing_attendance'] }} missed</span>
                                            @else
                                                <span class="text-[#5B6478]">On track</span>
                                            @endif
                                            @if ($row['today_pending'])
                                                <span class="text-[#5B6478]"> · today pending</span>
                                            @endif
                                        </p>
                                    @else
                                        <span class="text-[#94A3B8]">-</span>
                                    @endif
                                </td>

                                {{-- Progress --}}
                                <td data-col="progress" data-label="Progress" class="min-w-0">
                                    <div class="space-y-1">
                                        <p class="flex flex-wrap items-center gap-x-1.5 gap-y-1 tabular-nums">
                                            <span class="font-semibold">Logbook</span>
                                            <span>{{ $row['has_dates'] && $row['started'] ? $row['entries_done'].'/'.$row['expected'] : '—' }}</span>
                                            @if ($row['missing_entries'] > 0)
                                                <span class="rounded-full bg-[#FFE4E6] px-2 py-0.5 text-[11px] font-bold text-[#9F1239]">{{ $row['missing_entries'] }} overdue</span>
                                            @endif
                                        </p>
                                        @if ($row['tasks_total'] > 0)
                                            <p class="flex flex-wrap items-center gap-x-1.5 gap-y-1 tabular-nums">
                                                <span class="font-semibold">Tasks</span>
                                                <span>{{ $row['tasks_done'] }}/{{ $row['tasks_total'] }}</span>
                                                @if ($row['tasks_overdue'] > 0)
                                                    <span class="rounded-full bg-[#FFE4E6] px-2 py-0.5 text-[11px] font-bold text-[#9F1239]">{{ $row['tasks_overdue'] }} overdue</span>
                                                @endif
                                            </p>
                                        @else
                                            <p class="text-xs text-[#94A3B8]">No tasks</p>
                                        @endif
                                    </div>
                                </td>

                                {{-- Supervisor --}}
                                <td data-col="supervisor" data-label="Supervisor" class="min-w-0">
                                    <span
                                        class="{{ $reviewClass[$row['review_label']] ?? 'bg-[#EEF1F7] text-[#5B6478]' }} inline-block max-w-full break-words rounded-full px-2.5 py-1 text-xs font-bold"
                                    >{{ $row['review_label'] }}</span>
                                    @if ($row['supervisor_name'])
                                        <p class="mt-1 break-words text-xs text-[#5B6478]">
                                            {{ $row['supervisor_name'] }}</p>
                                    @endif
                                    @if ($row['last_at'])
                                        <p class="mt-1 break-words text-xs text-[#5B6478]">
                                            Last activity: {{ $row['last_at']->format('d M Y') }}</p>
                                    @else
                                        <p class="mt-1 text-xs text-[#94A3B8]">No activity yet</p>
                                    @endif
                                </td>

                                {{-- Action --}}
                                <td data-col="action" data-label="Action" class="w-[120px]">
                                    <div class="flex items-center gap-1.5">
                                        <a
                                            href="/lecturer/students/{{ $student->student_id }}"
                                            data-no-ajax
                                            class="inline-flex h-9 items-center rounded-xl bg-[#1F45D6] px-2.5 text-xs font-bold text-white transition hover:bg-[#1A3BB8]"
                                        >View</a>
                                        <button
                                            type="button"
                                            data-contact-data="{{ json_encode([
                                                'id' => $student->student_id,
                                                'name' => $student->name,
                                                'attendanceAlerts' => (int) $row['recent_missing_attendance'],
                                                'tasksTotal' => (int) $row['tasks_total'],
                                                'tasksDone' => (int) $row['tasks_done'],
                                                'tasksOverdue' => (int) $row['tasks_overdue'],
                                                'missingEntries' => (int) $row['missing_entries'],
                                                'lastActivity' => $row['last_at']?->format('d M Y'),
                                                'reviewLabel' => $row['review_label'],
                                                'supervisorName' => $row['supervisor_name'],
                                            ], JSON_HEX_TAG | JSON_HEX_APOS | JSON_HEX_QUOT | JSON_HEX_AMP) }}"
                                            data-contact-trigger
                                            x-on:click="openContact(JSON.parse($event.currentTarget.dataset.contactData), $event.currentTarget)"
                                            aria-label="Message {{ $student->name }}"
                                            class="inline-flex h-9 w-9 flex-none items-center justify-center rounded-xl border border-[#CBD3E3] bg-white text-[#1F45D6] transition hover:bg-[#F3F5FC]"
                                        >
                                            <svg
                                                xmlns="http://www.w3.org/2000/svg"
                                                class="h-4 w-4"
                                                viewBox="0 0 24 24"
                                                fill="none"
                                                stroke="currentColor"
                                                stroke-width="2"
                                                stroke-linecap="round"
                                                stroke-linejoin="round"
                                            >
                                                <path d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z" />
                                            </svg>
                                        </button>
                                    </div>
                                </td>
                            </tr>
                        @empty
                            @if ($totalStudents === 0)
                                <tr>
                                    <td
                                        colspan="6"
                                        class="!py-10 text-center text-sm text-[#5B6478]"
                                    >
                                        No students are assigned to you yet. Please ask the administrator.
                                    </td>
                                </tr>
                            @endif
                        @endforelse
                        @if ($totalStudents > 0)
                            <tr x-cloak x-show="totalMatches === 0">
                                <td colspan="6" class="!py-10 text-center text-sm text-[#5B6478]">
                                    No students match this search or filter.
                                </td>
                            </tr>
                        @endif
                    </tbody>
                </table>
            </div>

            <nav
                x-show="pageCount > 1"
                x-cloak
                aria-label="Student progress pagination"
                class="mt-4 flex items-center justify-end gap-3 text-sm"
            >
                <button
                    type="button"
                    x-on:click="page = Math.max(1, page - 1); clientUpdatePending = true; syncUrl(); requestResults()"
                    x-bind:disabled="page <= 1 || requestPending"
                    class="rounded-lg border border-[#CBD3E3] px-3 py-1.5 font-semibold text-[#334155] disabled:opacity-40"
                >Previous</button>
                <span class="text-[#5B6478]" x-text="'Page ' + page + ' of ' + pageCount"></span>
                <button
                    type="button"
                    x-on:click="page = Math.min(pageCount, page + 1); clientUpdatePending = true; syncUrl(); requestResults()"
                    x-bind:disabled="page >= pageCount || requestPending"
                    class="rounded-lg border border-[#CBD3E3] px-3 py-1.5 font-semibold text-[#334155] disabled:opacity-40"
                >Next</button>
            </nav>
        </section>

        {{-- Dashboard charts --}}
        <section class="grid gap-5 xl:grid-cols-2">
            <div class="{{ $card }} p-5">
                <div class="mb-1 flex items-center justify-between gap-2">
                    <h2 class="text-base font-extrabold">Logbook entries this week</h2>
                    <div class="flex gap-3 text-[11px] text-[#5B6478]">
                        <span class="flex items-center gap-1"><span
                                class="h-2 w-2 rounded-full bg-[#2F5BFF]"
                            ></span>Submitted</span>
                        <span class="flex items-center gap-1"><span
                                class="h-2 w-2 rounded-full bg-[#C4B5FD]"
                            ></span>Expected</span>
                    </div>
                </div>
                <div class="mt-3 flex items-end gap-2">
                    @foreach ($weekChart as $day)
                        <div
                            class="flex flex-1 flex-col items-center gap-1"
                            title="{{ $day['date'] }}: {{ $day['submitted'] }} of {{ $day['expected'] }} submitted"
                        >
                            <div class="flex h-32 w-full items-end justify-center gap-1">
                                <div
                                    class="w-3 rounded-t bg-[#2F5BFF]"
                                    style="height:{{ round(($day['submitted'] / $barMax) * 100) }}%;min-height:{{ $day['submitted'] > 0 ? 4 : 0 }}px"
                                ></div>
                                <div
                                    class="w-3 rounded-t bg-[#C4B5FD]"
                                    style="height:{{ round(($day['expected'] / $barMax) * 100) }}%;min-height:{{ $day['expected'] > 0 ? 4 : 0 }}px"
                                ></div>
                            </div>
                            <div class="{{ $day['is_today'] ? 'text-[#2F5BFF]' : 'text-[#5B6478]' }} text-[11px] font-bold">
                                {{ $day['label'] }}
                            </div>
                            <div class="text-[10px] text-[#94A3B8]">{{ $day['date'] }}</div>
                        </div>
                    @endforeach
                </div>
            </div>

            <div class="{{ $card }} p-5">
                <h2 class="mb-3 text-base font-extrabold">Attendance, last 4 weeks</h2>
                <div class="space-y-3">
                    @foreach ($trend as $week)
                        <div>
                            <div class="mb-1 flex items-center justify-between text-xs">
                                <span class="font-semibold text-[#334155]">{{ $week['label'] }}</span>
                                <span class="text-[#5B6478]">
                                    @if ($week['rate'] === null)
                                        No data
                                    @else
                                        <strong class="text-[#0F1B4D]">{{ $week['rate'] }}%</strong>
                                        present
                                        @if ($week['leave'] > 0)
                                            &middot; {{ $week['leave'] }} leave
                                            {{ \Illuminate\Support\Str::plural('day', $week['leave']) }}
                                        @endif
                                    @endif
                                </span>
                            </div>
                            <div class="h-2.5 overflow-hidden rounded-full bg-[#FFE4E6]">
                                <div
                                    class="h-full rounded-full bg-[#10B981]"
                                    style="width:{{ $week['rate'] ?? 0 }}%"
                                ></div>
                            </div>
                        </div>
                    @endforeach
                </div>
                <p class="mt-3 text-[11px] text-[#5B6478]">
                    Counts working days that are over. Leave, MC and holidays are not counted against students.
                </p>
            </div>
        </section>

        <div
            x-show="contactOpen"
            x-cloak
            x-transition.opacity
            x-on:click.window="if (contactOpen && !$event.target.closest('[data-contact-popover], [data-contact-trigger]') && !contactSending) contactOpen = false"
            x-on:keydown.escape.window="if (contactOpen && !contactSending) contactOpen = false"
            x-bind:style="{
                top: contactBottomSheet ? 'auto' : contactPosition.top + 'px',
                bottom: contactBottomSheet ? '16px' : 'auto',
                left: contactPosition.left + 'px',
                width: contactPosition.width + 'px'
            }"
            class="pointer-events-none fixed z-[100]"
        >
            <section
                data-contact-popover
                x-ref="contactPopover"
                x-on:click.stop
                role="dialog"
                aria-modal="false"
                aria-labelledby="lecturer-contact-title"
                x-bind:class="contactBottomSheet ? 'rounded-b-none' : ''"
                x-bind:style="{
                    maxHeight: contactMaxHeight,
                    borderRadius: contactBottomSheet ? '20px 20px 0 0' : '20px',
                    boxSizing: 'border-box'
                }"
                class="pointer-events-auto relative box-border flex w-full min-w-0 flex-col overflow-hidden rounded-[20px] border border-[#D9E2F8] bg-white p-4 shadow-[0_20px_50px_rgba(15,27,77,0.22)]"
            >
                <span
                    aria-hidden="true"
                    x-show="!contactBottomSheet"
                    x-bind:style="'top: ' + contactPosition.arrowTop + 'px'"
                    x-bind:class="contactPlacement === 'left' ? 'right-[-9px] border-l-[9px] border-l-white' : 'left-[-9px] border-r-[9px] border-r-white'"
                    class="absolute h-0 w-0 border-y-[9px] border-y-transparent"
                ></span>
                <header class="mb-[10px] flex shrink-0 items-start justify-between gap-3">
                    <div class="min-w-0">
                        <h2 id="lecturer-contact-title" class="text-[15px] font-extrabold text-[#0F1B4D]">Contact student</h2>
                        <p class="truncate text-xs text-[#5B6478]" x-text="contact ? 'To ' + contact.name : ''"></p>
                    </div>
                    <button
                        type="button"
                        x-on:click="contactOpen = false"
                        x-bind:disabled="contactSending"
                        aria-label="Close contact dialog"
                        class="flex h-9 w-9 flex-none items-center justify-center rounded-lg text-[#64748B] hover:bg-[#F1F5F9]"
                    ><i class="fa-solid fa-xmark" aria-hidden="true"></i></button>
                </header>

                <div class="min-h-0 min-w-0 flex-1 space-y-[10px] overflow-y-auto">
                <div class="grid h-8 min-w-0 grid-cols-2 rounded-xl bg-[#EEF2FA] p-1 text-[13px] font-bold">
                    <button
                        type="button"
                        x-on:click="setContactMode('issue')"
                        x-bind:class="contactMode === 'issue' ? 'bg-white text-[#1F45D6] shadow-sm' : 'text-[#5B6478]'"
                        class="h-6 min-w-0 rounded-lg px-2 transition"
                    >Ask about issue</button>
                    <button
                        type="button"
                        x-on:click="setContactMode('direct')"
                        x-bind:class="contactMode === 'direct' ? 'bg-white text-[#1F45D6] shadow-sm' : 'text-[#5B6478]'"
                        class="h-6 min-w-0 rounded-lg px-2 transition"
                    >Direct message</button>
                </div>

                <div x-show="contactMode === 'issue'" class="min-w-0 divide-y divide-[#EDF0F7]">
                    <template x-for="issue in issueOptions()" x-bind:key="issue.key">
                        <label class="box-border flex min-h-11 w-full min-w-0 cursor-pointer items-start gap-2.5 py-1.5">
                            <input
                                type="checkbox"
                                x-model="contactSelected"
                                x-bind:value="issue.key"
                                x-on:change="contactMessageEdited = false; updateContactMessage()"
                                class="mt-0.5 h-4 w-4 flex-none rounded border-[#94A3B8] text-[#2F5BFF] focus:ring-[#2F5BFF]"
                            >
                            <span class="min-w-0 break-words text-[13px] leading-4">
                                <span class="block font-semibold text-[#1E293B]" x-text="issue.label"></span>
                                <span class="mt-0.5 block break-words text-xs text-[#64748B]" x-text="issue.detail"></span>
                            </span>
                        </label>
                    </template>
                </div>

                <div class="min-w-0">
                    <label for="lecturer-contact-message" class="mb-1 block text-[13px] font-bold text-[#334155]">Message</label>
                    <textarea
                        id="lecturer-contact-message"
                        x-model="contactMessage"
                        x-on:input="contactMessageEdited = true; contactError = ''"
                        x-bind:placeholder="contactMode === 'direct' ? 'Write a message to the student' : 'Select an issue to draft a message'"
                        maxlength="1000"
                        rows="3"
                        class="box-border block h-auto min-h-[72px] w-full min-w-0 max-w-full resize-y rounded-xl border border-[#CBD3E3] px-3 py-2.5 text-[13px] leading-relaxed text-[#1E293B] focus:border-[#2F5BFF] focus:outline-none focus:ring-2 focus:ring-[#2F5BFF]/15"
                    ></textarea>
                </div>

                <label x-show="contactMode === 'issue'" class="flex min-w-0 flex-wrap items-center gap-2 text-[13px] text-[#334155]">
                    <span class="font-semibold">Reply by</span>
                    <input
                        type="date"
                        x-model="contactReplyBy"
                        min="{{ $today->toDateString() }}"
                        class="box-border h-9 max-w-full rounded-lg border border-[#CBD3E3] bg-white px-2.5 text-[13px]"
                    >
                </label>

                <p x-show="contactError" x-cloak role="alert" class="min-w-0 break-words text-[13px] font-semibold text-[#BE123C]" x-text="contactError"></p>
                </div>
                <footer class="mt-[10px] flex shrink-0 justify-end gap-2">
                    <button
                        type="button"
                        x-on:click="contactOpen = false"
                        x-bind:disabled="contactSending"
                        class="h-9 rounded-xl border border-[#CBD3E3] bg-white px-4 text-[13px] font-bold text-[#334155] disabled:opacity-50"
                    >Cancel</button>
                    <button
                        type="button"
                        x-on:click="sendContactMessage()"
                        x-bind:disabled="contactSending"
                        class="inline-flex h-9 items-center gap-1.5 rounded-xl bg-[#1F45D6] px-4 text-[13px] font-bold text-white transition hover:bg-[#1A3BB8] disabled:cursor-wait disabled:opacity-60"
                    >
                        <i x-show="contactSending" class="fa-solid fa-spinner animate-spin" aria-hidden="true"></i>
                        <span x-text="contactSending ? 'Sending...' : 'Send'"></span>
                    </button>
                </footer>
            </section>
        </div>

        <div
            x-show="messageSent"
            x-cloak
            x-transition
            role="status"
            aria-live="polite"
            class="fixed bottom-5 right-5 z-[110] rounded-xl bg-[#065F46] px-4 py-3 text-sm font-bold text-white shadow-lg"
        >Message sent.</div>

    </div>
