@extends('layouts.app')

@section('content')
    @include('partials.google-fonts', ['includeCaveat' => false])
    <livewire:lecturer.dashboard />
@endsection
