@php
    $cardClass =
        'rounded-[22px] border border-[#E3E8F2] bg-white shadow-[0_6px_18px_rgba(15,27,77,0.05)]';
    $taskTotal = $taskCounts['overdue'] + $taskCounts['open'] + $taskCounts['done'];
    $taskSegments = [
        ['label' => 'Overdue', 'filter' => 'overdue', 'count' => $taskCounts['overdue'], 'color' => 'bg-rose-700', 'text' => 'text-rose-800'],
        ['label' => 'Open', 'filter' => 'open', 'count' => $taskCounts['open'], 'color' => 'bg-rose-400', 'text' => 'text-rose-700'],
        ['label' => 'Done', 'filter' => 'done', 'count' => $taskCounts['done'], 'color' => 'bg-rose-200', 'text' => 'text-rose-700'],
    ];
@endphp

<div
    id="assigned-tasks"
    data-task-card
    data-task-filter="{{ $taskFilter }}"
    class="{{ $cardClass }} flex h-full min-w-0 flex-col p-4 sm:p-5"
    aria-busy="false"
    x-data="{
        activeFilter: @js($taskFilter),
        defaultFilter: @js($defaultTaskFilter),
        taskCounts: @js($taskCounts),
        taskPreviews: @js($taskPreviews),
        refreshing: false,
        refreshError: false,
        filters: ['overdue', 'open', 'done'],
        init() {
            this.syncFilterFromUrl();
        },
        setFilter(filter) {
            if (!this.filters.includes(filter) || this.activeFilter === filter) return;
            this.activeFilter = filter;
            this.refreshError = false;
            const url = new URL(window.location.href);
            url.searchParams.set('task_filter', filter);
            url.hash = 'assigned-tasks';
            window.history.pushState(window.history.state, '', url);
        },
        syncFilterFromUrl() {
            const filter = new URLSearchParams(window.location.search).get('task_filter');
            this.activeFilter = this.filters.includes(filter) ? filter : this.defaultFilter;
        },
        async refreshTasks() {
            if (this.refreshing) return;
            this.refreshing = true;
            this.refreshError = false;
            try {
                await this.$wire.refreshTasks(this.activeFilter);
            } catch (error) {
                this.refreshError = true;
                console.error('Unable to refresh supervisor task card.', error);
            } finally {
                this.refreshing = false;
            }
        },
        totalTasks() {
            return this.taskCounts.overdue + this.taskCounts.open + this.taskCounts.done;
        },
        percentFor(filter) {
            const total = this.totalTasks();
            return total ? this.taskCounts[filter] / total * 100 : 0;
        }
    }"
    x-on:popstate.window="syncFilterFromUrl()"
    x-bind:data-task-filter="activeFilter"
    x-on:supervisor-task-card-refreshed.window="
        taskCounts = $event.detail.taskCounts;
        taskPreviews = $event.detail.taskPreviews;
        defaultFilter = $event.detail.defaultTaskFilter;
    "
    x-bind:aria-busy="refreshing.toString()"
>
    <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2.5">
            <span class="flex h-8 w-8 flex-none items-center justify-center rounded-xl bg-rose-50 text-rose-700">
                <i class="fa-solid fa-list-check text-sm" aria-hidden="true"></i>
            </span>
            <h2 class="text-base font-extrabold text-[#0F1B4D] sm:text-lg">Tasks</h2>
        </div>
        <button
            type="button"
            x-on:click="refreshTasks()"
            x-bind:disabled="refreshing"
            x-bind:aria-label="refreshing ? 'Refreshing tasks' : 'Refresh tasks'"
            title="Refresh tasks"
            class="inline-flex h-9 w-9 flex-none cursor-pointer items-center justify-center rounded-full border border-rose-200 bg-white text-rose-700 transition hover:bg-rose-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 disabled:cursor-wait disabled:opacity-60 motion-reduce:transition-none"
        >
            <i class="fa-solid fa-rotate motion-reduce:animate-none" x-bind:class="refreshing ? 'animate-spin' : ''" aria-hidden="true"></i>
        </button>
    </div>

    <p
        x-show="refreshing"
        x-cloak
        role="status"
        aria-live="polite"
        class="mt-3 rounded-lg bg-rose-50 px-3 py-2 text-xs font-semibold text-rose-800"
    >
        <i class="fa-solid fa-spinner mr-1 animate-spin motion-reduce:animate-none" aria-hidden="true"></i>
        Refreshing tasks...
    </p>
    <p x-show="refreshError" x-cloak role="alert" class="mt-2 text-xs font-semibold text-rose-700">Could not refresh tasks. Please try again.</p>

    <div x-show="!refreshing" x-cloak class="flex min-h-0 flex-1 flex-col">
        @if ($taskTotal > 0)
            <div class="mt-4 flex h-2.5 overflow-hidden rounded-full bg-rose-50" role="img" aria-label="Task status: {{ $taskCounts['overdue'] }} overdue, {{ $taskCounts['open'] }} open, {{ $taskCounts['done'] }} done">
                @foreach ($taskSegments as $segment)
                    <span
                        x-show="taskCounts.{{ $segment['filter'] }} > 0"
                        class="{{ $segment['color'] }} h-full"
                        style="width: {{ ($segment['count'] / max(1, $taskTotal)) * 100 }}%"
                        x-bind:style="'width: ' + percentFor('{{ $segment['filter'] }}') + '%'"
                    ></span>
                @endforeach
            </div>
            <div class="mt-2 grid grid-cols-3 gap-1">
                @foreach ($taskSegments as $segment)
                    <a
                        href="{{ route('supervisor.dashboard', array_merge($taskPageQuery, ['task_filter' => $segment['filter']])) }}#assigned-tasks"
                        x-on:click.prevent="setFilter('{{ $segment['filter'] }}')"
                        x-bind:aria-current="activeFilter === '{{ $segment['filter'] }}' ? 'page' : 'false'"
                        aria-current="{{ $taskFilter === $segment['filter'] ? 'page' : 'false' }}"
                        @class([
                            'rounded-lg px-1.5 py-1 text-center text-[10px] font-bold transition hover:bg-rose-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 sm:text-[11px] motion-reduce:transition-none',
                            $segment['text'] => true,
                            'bg-rose-50 ring-1 ring-rose-200' => $taskFilter === $segment['filter'],
                        ])
                        x-bind:class="activeFilter === '{{ $segment['filter'] }}' ? 'bg-rose-50 ring-1 ring-rose-200' : ''"
                    >
                        {{ $segment['label'] }} <span class="font-extrabold" x-text="taskCounts.{{ $segment['filter'] }}">{{ $segment['count'] }}</span>
                    </a>
                @endforeach
            </div>
        @else
            <p class="mt-4 rounded-lg bg-rose-50 px-3 py-2 text-xs text-rose-800">No tasks assigned yet.</p>
        @endif

        <ul
            x-show="(taskPreviews[activeFilter] || []).length > 0"
            class="mt-2 flex-1 divide-y divide-rose-50"
            aria-label="Task preview"
        >
            <template x-for="task in (taskPreviews[activeFilter] || [])" :key="task.id">
                <li class="py-2.5">
                    <div class="flex items-start gap-2.5">
                        <span
                            class="mt-0.5 flex h-7 w-7 flex-none items-center justify-center rounded-lg text-xs"
                            x-bind:class="task.isOverdue ? 'bg-rose-100 text-rose-700' : (task.isDone ? 'bg-slate-100 text-slate-500' : 'bg-rose-50 text-rose-500')"
                            aria-hidden="true"
                        >
                            <i class="fa-solid" x-bind:class="task.isDone ? 'fa-check' : (task.isOverdue ? 'fa-clock' : 'fa-list-check')"></i>
                        </span>
                        <div class="min-w-0 flex-1">
                            <div class="line-clamp-2 text-xs font-bold leading-snug text-[#0F1B4D]" x-text="task.title"></div>
                            <div class="mt-0.5 truncate text-[11px] text-[#64748B]" x-text="task.studentName"></div>
                            <div class="mt-1 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-[10px]">
                                <span class="text-[#64748B]" x-text="task.dueDate"></span>
                                <span
                                    x-show="task.isOverdue"
                                    class="font-bold text-rose-700"
                                    x-text="task.daysLate + ' ' + (task.daysLate === 1 ? 'day' : 'days') + ' late'"
                                ></span>
                                <span x-show="task.isDone" class="font-bold text-slate-500">Done</span>
                            </div>
                        </div>
                    </div>
                </li>
            </template>
        </ul>

        <p
            x-show="totalTasks() > 0 && (taskPreviews[activeFilter] || []).length === 0"
            class="flex flex-1 items-center justify-center px-2 py-4 text-center text-xs text-[#64748B]"
        >
            <span x-show="activeFilter === 'open'">No current open tasks. Assign a task to give your students a clear next step.</span>
            <span x-show="activeFilter === 'overdue'">No overdue tasks.</span>
            <span x-show="activeFilter === 'done'">No completed tasks yet.</span>
        </p>

        <div class="mt-3 grid grid-cols-2 gap-2 border-t border-rose-50 pt-3">
            <a
                href="{{ route('supervisor.tasks.index', ['filter' => 'all']) }}"
                class="inline-flex min-h-9 items-center justify-center rounded-lg border border-[#CBD3E3] px-2 text-[11px] font-bold text-[#334155] transition hover:bg-[#F3F5FC] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#2F5BFF] sm:text-xs motion-reduce:transition-none"
            >All tasks</a>
            <a
                href="{{ route('supervisor.tasks.index', ['filter' => 'all']) }}"
                class="inline-flex min-h-9 items-center justify-center gap-1.5 rounded-lg bg-rose-600 px-2 text-[11px] font-bold text-white transition hover:bg-rose-700 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 focus-visible:ring-offset-2 sm:text-xs motion-reduce:transition-none"
            >
                <i class="fa-solid fa-plus text-[9px]" aria-hidden="true"></i>
                Assign a task
            </a>
        </div>
    </div>
</div>
