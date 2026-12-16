@props(['items'])

<nav
    id="sidebar-nav"
    class="space-y-1 messages-navigation"
    aria-label="Main menu"
>
    @foreach ($items as $item)
        @php $isActive = request()->is(...\Illuminate\Support\Arr::flatten($item['match'])); @endphp
        <a
            href="{{ $item['href'] }}"
            wire:navigate.hover
            data-route-matches="{{ implode('|', \Illuminate\Support\Arr::flatten($item['match'])) }}"
            data-current="{{ $isActive ? 'true' : 'false' }}"
            aria-label="{{ $item['label'] }}"
            title="{{ $item['label'] }}"
            class="group relative flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold text-indigo-50/85 transition hover:bg-white/10 hover:text-white"
            @if ($isActive) aria-current="page" @endif
        >
            <span
                data-nav-icon
                class="flex h-8 w-8 flex-none items-center justify-center rounded-lg bg-white/10 text-[13px] text-indigo-100 transition group-hover:bg-white/15 group-hover:text-white"
            >
                <i class="fa-solid {{ $item['icon'] }}"></i>
            </span>
            <span class="messages-nav-label truncate">{{ $item['label'] }}</span>
            @if (! empty($item['badge']))
                <span class="ml-auto inline-flex min-w-[1.25rem] items-center justify-center rounded-full bg-amber-400 px-1.5 text-[10px] font-bold leading-5 text-slate-900">{{ $item['badge'] }}</span>
            @endif
            <i
                data-nav-indicator
                class="fa-solid fa-chevron-right {{ empty($item['badge']) ? 'ml-auto' : 'ml-1' }} text-[10px] text-indigo-100/75"></i>
        </a>
    @endforeach
</nav>
