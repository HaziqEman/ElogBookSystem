@props(['asyncDirectory' => false])

@if ($paginator->hasPages())
    <nav
        role="navigation"
        aria-label="{{ __('Pagination Navigation') }}"
        class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between"
    >
        <p class="text-sm text-slate-600">
            {!! __('Showing') !!}
            @if ($paginator->firstItem())
                <span class="font-medium">{{ $paginator->firstItem() }}</span>
                {!! __('to') !!}
                <span class="font-medium">{{ $paginator->lastItem() }}</span>
            @else
                {{ $paginator->count() }}
            @endif
            {!! __('of') !!}
            <span class="font-medium">{{ $paginator->total() }}</span>
            {!! __('results') !!}
        </p>

        <div class="flex flex-wrap items-center gap-1">
            @if ($paginator->onFirstPage())
                <span aria-disabled="true" class="rounded-md border border-slate-200 px-3 py-2 text-sm text-slate-400">
                    {!! __('pagination.previous') !!}
                </span>
            @else
                <a
                    wire:navigate.hover
                    href="{{ $paginator->previousPageUrl() }}"
                    @if($asyncDirectory) data-admin-directory-link @endif
                    rel="prev"
                    class="rounded-md border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 transition hover:bg-slate-50"
                >{!! __('pagination.previous') !!}</a>
            @endif

            @foreach ($elements as $element)
                @if (is_string($element))
                    <span aria-disabled="true" class="px-2 py-2 text-sm text-slate-500">{{ $element }}</span>
                @elseif (is_array($element))
                    @foreach ($element as $page => $url)
                        @if ($page == $paginator->currentPage())
                            <span aria-current="page" class="rounded-md bg-blue-100 px-3 py-2 text-sm font-semibold text-blue-700">{{ $page }}</span>
                        @else
                            <a
                                wire:navigate.hover
                                href="{{ $url }}"
                                aria-label="{{ __('Go to page :page', ['page' => $page]) }}"
                                @if($asyncDirectory) data-admin-directory-link @endif
                                class="rounded-md border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 transition hover:bg-slate-50"
                            >{{ $page }}</a>
                        @endif
                    @endforeach
                @endif
            @endforeach

            @if ($paginator->hasMorePages())
                <a
                    wire:navigate.hover
                    href="{{ $paginator->nextPageUrl() }}"
                    @if($asyncDirectory) data-admin-directory-link @endif
                    rel="next"
                    class="rounded-md border border-slate-200 bg-white px-3 py-2 text-sm text-slate-700 transition hover:bg-slate-50"
                >{!! __('pagination.next') !!}</a>
            @else
                <span aria-disabled="true" class="rounded-md border border-slate-200 px-3 py-2 text-sm text-slate-400">
                    {!! __('pagination.next') !!}
                </span>
            @endif
        </div>
    </nav>
@endif
