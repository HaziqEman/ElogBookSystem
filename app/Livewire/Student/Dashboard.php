<?php

namespace App\Livewire\Student;

use App\Http\Controllers\Student\StudentDashboardController;
use App\Models\Student as StudentModel;
use App\Services\AttachmentStorage;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\View\View;
use Livewire\Attributes\Validate;
use Livewire\Component;
use Livewire\Features\SupportFileUploads\TemporaryUploadedFile;
use Livewire\WithFileUploads;
use Throwable;

class Dashboard extends Component
{
    use WithFileUploads;

    private const DEFAULT_BANNER_THEME = 'blue';

    private const DEFAULT_BANNER_MOTTO = 'Better skills, brighter future';

    private const BANNER_THEMES = [
        'blue' => [
            'label' => 'Ocean blue',
            'background' => 'linear-gradient(120deg, #173B8A 0%, #2455B8 52%, #3157A4 100%)',
        ],
        'teal' => [
            'label' => 'Teal',
            'background' => 'linear-gradient(120deg, #064E3B 0%, #047857 52%, #0F766E 100%)',
        ],
        'violet' => [
            'label' => 'Violet',
            'background' => 'linear-gradient(120deg, #4C1D95 0%, #5B21B6 52%, #4338CA 100%)',
        ],
        'sunset' => [
            'label' => 'Sunset',
            'background' => 'linear-gradient(120deg, #7F1D1D 0%, #9A3412 52%, #9A3412 100%)',
        ],
        'midnight' => [
            'label' => 'Midnight',
            'background' => 'linear-gradient(120deg, #0F172A 0%, #1E293B 52%, #334155 100%)',
        ],
    ];

    public ?int $selectedWeek = null;

    public bool $bannerEditorOpen = false;

    #[Validate('nullable|image|mimes:jpg,jpeg,png,webp|max:2048')]
    public ?TemporaryUploadedFile $bannerUpload = null;

    public function mount(): void
    {
        $queryWeek = request()->query('week');
        $requestedWeek = filter_var($queryWeek, FILTER_VALIDATE_INT);
        $this->selectedWeek = $queryWeek === null
            ? null
            : ($requestedWeek === false ? 1 : $requestedWeek);
    }

    public function render(StudentDashboardController $dashboard): View
    {
        abort_unless(Auth::guard('student')->check(), 403);

        $data = $dashboard->dashboardData(request(), $this->selectedWeek);
        $student = $data['student'];
        $data['bannerThemes'] = self::BANNER_THEMES;
        $data['defaultBannerMotto'] = self::DEFAULT_BANNER_MOTTO;
        $data['bannerTheme'] = array_key_exists($student->banner_theme, self::BANNER_THEMES)
            ? $student->banner_theme
            : self::DEFAULT_BANNER_THEME;
        $data['bannerMotto'] = $student->banner_motto ?? '';
        $data['bannerImageUrl'] = $student->banner_image_path
            ? (Str::startsWith($student->banner_image_path, ['http://', 'https://'])
                ? $student->banner_image_path
                : Storage::disk('public')->url($student->banner_image_path))
            : null;
        $data['bannerStickerStyle'] = (bool) $student->banner_sticker_style;
        $data['bannerImageHasAlpha'] = (bool) $student->banner_image_has_alpha;
        $data['bannerEditorOpen'] = $this->bannerEditorOpen;

        return view('livewire.student.dashboard', $data);
    }

    public function openBannerCustomizer(): void
    {
        $this->currentStudent();
        $this->resetValidation();
        $this->bannerUpload = null;
        $this->bannerEditorOpen = true;
    }

    public function closeBannerCustomizer(): void
    {
        $this->bannerUpload = null;
        $this->resetValidation();
        $this->bannerEditorOpen = false;
    }

    public function saveBanner(string $theme, string $motto, bool $stickerStyle): void
    {
        $student = $this->currentStudent();
        $validated = Validator::make([
            'theme' => $theme,
            'motto' => $motto,
            'stickerStyle' => $stickerStyle,
            'bannerUpload' => $this->bannerUpload,
        ], [
            'theme' => ['required', 'string', Rule::in(array_keys(self::BANNER_THEMES))],
            'motto' => ['nullable', 'string', 'max:60'],
            'stickerStyle' => ['required', 'boolean'],
            'bannerUpload' => ['nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:2048'],
        ])->validate();

        $oldPath = $student->banner_image_path;
        $newPath = $oldPath;
        $hasAlpha = (bool) $student->banner_image_has_alpha;
        $upload = $validated['bannerUpload'];

        if ($upload instanceof TemporaryUploadedFile) {
            $extension = match ($upload->getMimeType()) {
                'image/jpeg' => 'jpg',
                'image/png' => 'png',
                'image/webp' => 'webp',
                default => null,
            };

            if ($extension === null) {
                $this->addError('bannerUpload', 'Choose a JPG, PNG or WebP image.');

                return;
            }

            $hasAlpha = $this->imageHasTransparency($upload);

            try {
                $storage = app(AttachmentStorage::class);

                if ($storage->cloudinaryConfigured()) {
                    $storedPath = $storage->store($upload, Str::uuid()->toString())['file_path'];
                } elseif (app()->environment('production')) {
                    $this->addError(
                        'bannerUpload',
                        'Persistent picture storage is not configured on this server.'
                    );

                    return;
                } else {
                    $storedPath = $upload->storeAs(
                        'student-banners',
                        Str::uuid().'.'.$extension,
                        'public'
                    );
                }
            } catch (Throwable $exception) {
                Log::error('Student banner upload failed.', [
                    'student_id' => $student->student_id,
                    'exception' => $exception,
                ]);
                $this->addError('bannerUpload', 'The picture could not be uploaded. Please try again.');

                return;
            }

            if (! is_string($storedPath)) {
                $this->addError('bannerUpload', 'The picture could not be saved. Please try again.');

                return;
            }

            $newPath = $storedPath;
        }

        try {
            $student->forceFill([
                'banner_theme' => $validated['theme'],
                'banner_motto' => trim($validated['motto']) !== '' ? trim($validated['motto']) : null,
                'banner_image_path' => $newPath,
                'banner_sticker_style' => $validated['stickerStyle'],
                'banner_image_has_alpha' => $hasAlpha,
            ])->save();
        } catch (Throwable $exception) {
            if ($newPath !== $oldPath) {
                $this->deleteBannerFile($newPath);
            }

            Log::error('Student banner preferences could not be saved.', [
                'student_id' => $student->student_id,
                'exception' => $exception,
            ]);
            $this->addError('bannerSave', 'Your banner could not be saved. Please try again.');

            return;
        }

        $this->bannerUpload = null;
        $this->bannerEditorOpen = false;
        $this->resetValidation();

        if ($oldPath && $oldPath !== $newPath && ! $this->deleteBannerFile($oldPath)) {
            session()->flash('error', 'Your banner was saved, but the previous picture could not be removed.');
        } else {
            session()->flash('success', 'Your banner was updated.');
        }
    }

    public function resetBanner(): void
    {
        $student = $this->currentStudent();
        $oldPath = $student->banner_image_path;

        try {
            $student->forceFill([
                'banner_theme' => self::DEFAULT_BANNER_THEME,
                'banner_motto' => null,
                'banner_image_path' => null,
                'banner_sticker_style' => false,
                'banner_image_has_alpha' => false,
            ])->save();
        } catch (Throwable $exception) {
            Log::error('Student banner preferences could not be reset.', [
                'student_id' => $student->student_id,
                'exception' => $exception,
            ]);
            $this->addError('bannerSave', 'Your banner could not be reset. Please try again.');

            return;
        }

        $this->bannerUpload = null;
        $this->bannerEditorOpen = false;
        $this->resetValidation();

        if ($oldPath && ! $this->deleteBannerFile($oldPath)) {
            session()->flash('error', 'Your banner was reset, but the previous picture could not be removed.');
        } else {
            session()->flash('success', 'Your banner was reset to default.');
        }
    }

    private function currentStudent(): StudentModel
    {
        $student = Auth::guard('student')->user();
        abort_unless($student instanceof StudentModel, 403);

        return $student;
    }

    private function imageHasTransparency(TemporaryUploadedFile $file): bool
    {
        if (! in_array($file->getMimeType(), ['image/png', 'image/webp'], true)) {
            return false;
        }

        if (! function_exists('imagecreatefromstring')) {
            return true;
        }

        $realPath = $file->getRealPath();
        $contents = $realPath === false ? false : file_get_contents($realPath);
        $image = $contents === false ? false : imagecreatefromstring($contents);

        if ($image === false) {
            Log::warning('Could not inspect transparency in uploaded student banner; preserving alpha-capable format.', [
                'student_id' => $this->currentStudent()->student_id,
            ]);

            return true;
        }

        $probe = imagecreatetruecolor(96, 96);
        if ($probe === false) {
            imagedestroy($image);
            Log::warning('Could not allocate image buffer to inspect student banner transparency.', [
                'student_id' => $this->currentStudent()->student_id,
            ]);

            return true;
        }

        imagealphablending($probe, false);
        imagesavealpha($probe, true);
        $copied = imagecopyresampled(
            $probe,
            $image,
            0,
            0,
            0,
            0,
            96,
            96,
            imagesx($image),
            imagesy($image)
        );

        if (! $copied) {
            imagedestroy($probe);
            imagedestroy($image);
            Log::warning('Could not resize the student banner to inspect transparency.', [
                'student_id' => $this->currentStudent()->student_id,
            ]);

            return true;
        }

        $hasTransparency = false;
        for ($y = 0; $y < 96 && ! $hasTransparency; $y++) {
            for ($x = 0; $x < 96; $x++) {
                if (((imagecolorat($probe, $x, $y) >> 24) & 0x7F) > 0) {
                    $hasTransparency = true;

                    break;
                }
            }
        }

        imagedestroy($probe);
        imagedestroy($image);

        return $hasTransparency;
    }

    private function deleteBannerFile(string $path): bool
    {
        if (Str::startsWith($path, ['http://', 'https://', 'uploads/'])) {
            try {
                app(AttachmentStorage::class)->deletePath($path);

                return true;
            } catch (Throwable $exception) {
                Log::error('Student banner file could not be deleted.', [
                    'path' => $path,
                    'exception' => $exception,
                ]);

                return false;
            }
        }

        if (! Str::startsWith($path, 'student-banners/')) {
            Log::warning('Refused to delete a student banner outside its storage directory.', [
                'path' => $path,
            ]);

            return false;
        }

        try {
            $deleted = Storage::disk('public')->delete($path);
        } catch (Throwable $exception) {
            Log::error('Student banner file could not be deleted.', [
                'path' => $path,
                'exception' => $exception,
            ]);

            return false;
        }

        if (! $deleted) {
            Log::warning('Student banner file could not be deleted.', ['path' => $path]);
        }

        return $deleted;
    }
}
