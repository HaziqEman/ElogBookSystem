<?php

namespace App\Http\Requests\Student;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

class AiHelpLogbookRequest extends FormRequest
{
    /**
     * Determine if the user is authorized to make this request.
     */
    public function authorize(): bool
    {
        return true;
    }

    /**
     * Get the validation rules that apply to the request.
     *
     * @return array<string, ValidationRule|array<mixed>|string>
     */
    public function rules(): array
    {
        return [
            'week_no' => 'nullable|integer|min:1|max:60',
            'activity_date' => 'nullable|date',
            'description' => 'nullable|string|max:5000',
            'role' => 'nullable|string|max:150',
            'background' => 'nullable|string|max:1000',
            'format' => 'nullable|in:numbered,free,paragraph,task',
            'style' => 'nullable|in:action-first,problem-first,result-first,learning-first,collaborative',
            'use_file' => 'nullable|boolean',
            'attachments' => ['nullable', 'array', 'max:5'],
            'attachments.*' => ['nullable', 'file', 'mimes:jpg,jpeg,png,webp,pdf', 'max:10240'],
            'attachment_tasks' => ['nullable', 'array'],
            'attachment_tasks.*' => ['nullable', 'integer', 'min:1', 'max:50'],
            'attachment' => 'nullable|file|max:10240|mimes:jpg,jpeg,png,webp,pdf',
        ];
    }

    public function messages(): array
    {
        return [
            'attachments.max' => 'AI Help can read up to 5 attached files in one request.',
            'attachments.*.uploaded' => 'An attached file could not be uploaded. Try a smaller photo or PDF.',
            'attachments.*.max' => 'Each AI Help file must be 10 MB or smaller.',
            'attachments.*.mimes' => 'AI Help can only read JPG, PNG, WEBP or PDF files.',
            'attachment.uploaded' => 'The file could not be uploaded. This server accepts files up to 10 MB, so try a smaller one.',
            'attachment.max' => 'The AI Help file must be 10 MB or smaller.',
            'attachment.mimes' => 'AI Help can only read JPG, PNG, WEBP or PDF files.',
        ];
    }
}
