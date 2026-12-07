<div
    data-admin-directory-shell
    x-data="{
        loading: false,
        error: '',
        requestId: 0,
        async applyFilters(url = null, updateHistory = true) {
            const root = this.$root;
            const form = root.querySelector('[data-admin-directory-filter]');
            let target;

            if (url) {
                target = new URL(url, window.location.href);
            } else {
                if (!form) return;
                target = new URL(form.action, window.location.href);
                new FormData(form).forEach((value, key) => {
                    if (typeof value === 'string' && value !== '') {
                        target.searchParams.append(key, value);
                    }
                });
            }

            const requestId = ++this.requestId;
            this.loading = true;
            this.error = '';

            try {
                const response = await fetch(target.href, {
                    credentials: 'same-origin',
                    headers: {
                        'X-Requested-With': 'XMLHttpRequest',
                        'Accept': 'text/html',
                    },
                });

                if (response.redirected) {
                    window.location.assign(response.url);
                    return;
                }
                if (!response.ok || !(response.headers.get('content-type') || '').includes('text/html')) {
                    throw new Error('Could not update results (HTTP ' + response.status + ').');
                }

                const document = new DOMParser().parseFromString(await response.text(), 'text/html');
                const nextMeta = document.querySelector('[data-admin-directory-meta]');
                const nextPage = document.querySelector('[data-admin-directory-page]');
                const currentMeta = root.querySelector('[data-admin-directory-meta]');
                const currentPage = root.querySelector('[data-admin-directory-page]');
                const nextForm = document.querySelector('[data-admin-directory-filter]');

                if (!nextMeta || !nextPage || !currentMeta || !currentPage) {
                    throw new Error('The filtered results could not be displayed.');
                }
                if (requestId !== this.requestId) return;

                currentMeta.innerHTML = nextMeta.innerHTML;
                currentPage.innerHTML = nextPage.innerHTML;

                if (form && nextForm) {
                    Array.from(form.elements).forEach((control) => {
                        if (!control.name) return;
                        const updated = Array.from(nextForm.elements).find((candidate) => candidate.name === control.name);
                        if (updated && control.type !== 'submit') {
                            control.value = updated.value;
                        }
                    });
                }

                if (updateHistory) {
                    window.history.pushState({}, '', target.href);
                }
            } catch (error) {
                if (requestId === this.requestId) {
                    this.error = error instanceof Error ? error.message : 'Could not update results. Try again.';
                }
            } finally {
                if (requestId === this.requestId) this.loading = false;
            }
        },
        handleFilterLink(event) {
            const link = event.target.closest('[data-admin-directory-link]');
            if (!link || !this.$root.contains(link)) return;

            event.preventDefault();
            event.stopPropagation();
            this.applyFilters(link.href);
        },
    }"
    x-on:click="handleFilterLink($event)"
    x-on:change="if ($event.target.closest('[data-admin-directory-filter] select')) applyFilters()"
    x-on:input.debounce.350ms="if ($event.target.matches('[data-admin-directory-filter] input[type=search]')) applyFilters()"
    x-on:popstate.window="applyFilters(window.location.href, false)"
    {{ $attributes }}
>
    <div
        hidden
        x-show="loading"
        x-bind:hidden="!loading"
        role="status"
        aria-live="polite"
        class="rounded-lg border border-blue-100 bg-blue-50 px-3 py-2 text-xs font-medium text-blue-700"
    >Updating results...</div>
    <p
        hidden
        x-show="error"
        x-bind:hidden="!error"
        x-text="error"
        role="alert"
        class="rounded-lg border border-rose-200 bg-rose-50 px-3 py-2 text-xs font-semibold text-rose-700"
    ></p>
    {{ $slot }}
</div>
