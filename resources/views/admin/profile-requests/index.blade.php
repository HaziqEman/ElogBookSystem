@extends('layouts.app')

@section('content')
<div class="space-y-6">
    <div class="rounded-xl border border-slate-200 bg-white p-6 shadow-xs">
        <h2 class="text-2xl font-bold text-slate-800">Profile Requests</h2>
        <p class="mt-2 text-sm text-slate-500">Students edit their own profile. Nothing changes until you confirm it here.</p>
    </div>

    @include('components.feedback.flash')

    <div class="flex flex-wrap gap-2">
        @foreach (['pending' => 'Pending', 'approved' => 'Approved', 'rejected' => 'Rejected', 'all' => 'All'] as $key => $label)
            <a
                href="/admin/profile-requests?status={{ $key }}"
                class="{{ $status === $key ? 'border-blue-500 bg-blue-50 text-blue-700' : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50' }} inline-flex items-center gap-2 rounded-lg border px-3.5 py-2 text-sm font-semibold transition"
            >
                {{ $label }}
                <span class="rounded-full bg-slate-100 px-2 text-xs font-bold text-slate-600">{{ $counts[$key] }}</span>
            </a>
        @endforeach
    </div>

    @forelse ($requests as $row)
        @php($req = $row['model'])
        @php($payload = $row['payload'])
        <div class="space-y-4 rounded-xl border border-slate-200 bg-white p-5">
            <div class="flex flex-wrap items-start justify-between gap-3">
                <div>
                    <h3 class="text-base font-bold text-slate-800">{{ $req->student->name ?? 'Deleted student' }}</h3>
                    <p class="text-xs text-slate-500">
                        {{ $req->student->matric_no ?? '' }} &middot; requested {{ $req->created_at?->diffForHumans() }}
                    </p>
                </div>
                @php($badge = match ($req->status) {
                    'approved' => 'bg-emerald-100 text-emerald-700',
                    'rejected' => 'bg-rose-100 text-rose-700',
                    default => 'bg-amber-100 text-amber-800',
                })
                <span class="{{ $badge }} rounded-full px-3 py-1 text-xs font-bold capitalize">{{ $req->status }}</span>
            </div>

            <div class="overflow-x-auto rounded-lg border border-slate-200">
                <table class="min-w-full text-left text-sm">
                    <thead class="bg-slate-50 text-xs font-semibold uppercase tracking-wide text-slate-500">
                        <tr>
                            <th class="px-4 py-2.5">Field</th>
                            <th class="px-4 py-2.5">Current</th>
                            <th class="px-4 py-2.5">Requested change</th>
                        </tr>
                    </thead>
                    <tbody class="divide-y divide-slate-100">
                        @foreach ($payload['formatted_changes'] as $change)
                            <tr>
                                <td class="px-4 py-2.5 font-semibold text-slate-700">{{ $change['label'] }}</td>
                                <td class="px-4 py-2.5 text-slate-500">{{ $change['from'] }}</td>
                                <td class="px-4 py-2.5 font-semibold text-blue-700">{{ $change['to'] }}</td>
                            </tr>
                        @endforeach
                    </tbody>
                </table>
            </div>

            @if ($req->status === 'pending')
                <div class="flex flex-wrap items-end gap-3">
                    <form method="POST" action="/admin/profile-requests/{{ $req->id }}/approve">
                        @csrf
                        <button type="submit" class="rounded-lg bg-emerald-600 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-emerald-700">
                            <i class="fa-solid fa-check mr-1"></i> Accept &amp; confirm
                        </button>
                    </form>
                    <form method="POST" action="/admin/profile-requests/{{ $req->id }}/reject" class="flex flex-wrap items-end gap-2">
                        @csrf
                        <input
                            type="text"
                            name="admin_note"
                            maxlength="500"
                            placeholder="Reason (optional)"
                            class="w-56 rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm focus:border-blue-500 focus:outline-none focus:ring-4 focus:ring-blue-500/15"
                        >
                        <button type="submit" class="rounded-lg border border-rose-200 bg-rose-50 px-4 py-2.5 text-sm font-semibold text-rose-700 transition hover:bg-rose-100">
                            <i class="fa-solid fa-xmark mr-1"></i> Decline
                        </button>
                    </form>
                </div>
            @elseif ($req->admin_note)
                <p class="text-xs text-slate-500">Note: {{ $req->admin_note }}</p>
            @endif
        </div>
    @empty
        <div class="rounded-xl border border-dashed border-slate-300 bg-white p-10 text-center text-sm text-slate-500">
            No {{ $status === 'all' ? '' : $status }} profile requests.
        </div>
    @endforelse
</div>
@endsection
