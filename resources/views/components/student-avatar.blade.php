@props([
    'student' => null,
    'initials' => '?',
    'sizeClass' => 'h-10 w-10',
    'shapeClass' => 'rounded-full',
    'fallbackClass' => 'bg-[#2F5BFF] text-xs font-extrabold text-white',
    'fallbackStyle' => '',
])

@php
    $photoUrl = $student?->profilePhotoUrl();
@endphp

@if ($photoUrl)
    <img
        src="{{ $photoUrl }}"
        alt="{{ $student?->name ?? 'Student' }}"
        loading="lazy"
        class="{{ $sizeClass }} {{ $shapeClass }} flex-none object-cover ring-1 ring-slate-900/10"
    >
@else
    <span
        class="flex {{ $sizeClass }} {{ $shapeClass }} flex-none items-center justify-center {{ $fallbackClass }}"
        @if ($fallbackStyle) style="{{ $fallbackStyle }}" @endif
        aria-hidden="true"
    >{{ $initials }}</span>
@endif
