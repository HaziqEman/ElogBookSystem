<?php

namespace App\Http\Requests\Student;

use App\Services\LogbookTaskParser;
use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Validator;

class StoreLogbookRequest extends FormRequest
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
            'description' => 'required|string|min:10',
            'activity_date' => 'required|date',
            'attachment' => 'nullable|file|max:10240|mimes:jpg,jpeg,png,gif,webp,heic,heif,pdf,doc,docx',
            'attachments' => 'nullable|array|max:5',
            'attachments.*' => 'file|max:10240|mimes:jpg,jpeg,png,gif,webp,heic,heif,pdf,doc,docx',
            'task_attachments' => 'nullable|array|max:50',
            'task_attachments.*' => 'nullable|array',
            'task_attachments.*.*' => 'file|max:10240|mimes:jpg,jpeg,png,gif,webp,heic,heif',
        ];
    }

    public function withValidator(Validator $validator): void
    {
        $validator->after(function (Validator $validator): void {
            $taskAttachments = $this->file('task_attachments', []);
            $tasks = app(LogbookTaskParser::class)->parse((string) $this->input('description', ''));

            foreach (is_array($taskAttachments) ? $taskAttachments : [] as $index => $files) {
                if ($this->uploadedFileCount($files) === 0) {
                    continue;
                }

                $taskIndex = filter_var($index, FILTER_VALIDATE_INT);
                if ($taskIndex === false || $taskIndex < 1 || $taskIndex > count($tasks)) {
                    $validator->errors()->add(
                        'task_attachments',
                        'Attach task images only to a numbered task in your description.'
                    );

                    break;
                }
            }

            $attachmentCount = $this->uploadedFileCount($this->file('attachments', []))
                + $this->uploadedFileCount($this->file('attachment'))
                + $this->uploadedFileCount($taskAttachments);

            if ($attachmentCount > 5) {
                $validator->errors()->add(
                    'attachments',
                    'You can upload up to 5 files total, including task images.'
                );
            }
        });
    }

    public function messages(): array
    {
        return [
            'description.required' => 'No description written. Please describe what you did before saving.',
            'description.min' => 'Your description is too short. Please write at least 10 characters.',
            'attachment.mimes' => 'The attachment must be a JPG, PNG, GIF, WEBP, HEIC, HEIF, PDF or Word file.',
            'attachment.max' => 'The attachment is too large. The limit is 10 MB.',
            'attachments.max' => 'You can upload up to 5 attachments.',
            'attachments.*.mimes' => 'Each attachment must be a JPG, PNG, GIF, WEBP, HEIC, HEIF, PDF or Word file.',
            'attachments.*.max' => 'Each attachment must be 10 MB or smaller.',
            'task_attachments.*.*.mimes' => 'Task attachments must be image files.',
            'task_attachments.*.*.max' => 'Each task image must be 10 MB or smaller.',
        ];
    }

    private function uploadedFileCount($files): int
    {
        if ($files instanceof \Illuminate\Http\UploadedFile) {
            return 1;
        }

        if (! is_array($files)) {
            return 0;
        }

        $count = 0;
        foreach ($files as $file) {
            $count += $this->uploadedFileCount($file);
        }

        return $count;
    }
}
