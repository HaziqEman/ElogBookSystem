<?php

namespace Tests\Feature;

use App\Livewire\Student\Dashboard;
use App\Models\Lecturer;
use App\Models\Student;
use App\Services\AttachmentStorage;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Livewire\Livewire;
use Mockery\MockInterface;
use Tests\TestCase;

class StudentBannerCustomizationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config(['cloudinary.url' => null]);
    }

    public function test_student_can_save_and_reset_only_their_own_banner_preferences(): void
    {
        Storage::fake('public');
        $student = $this->createStudent('banner-owner');
        $otherStudent = $this->createStudent('banner-other');
        $this->actingAs($student, 'student');

        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->image('first.png')->size(100))
            ->call('saveBanner', 'teal', '<script>alert(1)</script>', true)
            ->assertHasNoErrors()
            ->assertSee('&lt;script&gt;alert(1)&lt;/script&gt;', false)
            ->assertDontSee('<script>alert(1)</script>', false);

        $student->refresh();
        $otherStudent->refresh();

        $this->assertSame('teal', $student->banner_theme);
        $this->assertSame('<script>alert(1)</script>', $student->banner_motto);
        $this->assertTrue($student->banner_sticker_style);
        $this->assertFalse($student->banner_image_has_alpha);
        $this->assertStringStartsWith('student-banners/', $student->banner_image_path);
        $this->assertMatchesRegularExpression(
            '/^student-banners\/[0-9a-f-]{36}\.png$/',
            $student->banner_image_path
        );
        Storage::disk('public')->assertExists($student->banner_image_path);
        $this->assertSame('blue', $otherStudent->banner_theme);
        $this->assertNull($otherStudent->banner_motto);
        $this->assertNull($otherStudent->banner_image_path);

        $firstPath = $student->banner_image_path;
        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->image('replacement.webp')->size(120))
            ->call('saveBanner', 'violet', 'Keep going', false)
            ->assertHasNoErrors();

        $student->refresh();
        $this->assertNotSame($firstPath, $student->banner_image_path);
        Storage::disk('public')->assertMissing($firstPath);
        Storage::disk('public')->assertExists($student->banner_image_path);
        $replacementPath = $student->banner_image_path;

        Livewire::test(Dashboard::class)
            ->call('resetBanner')
            ->assertHasNoErrors();

        $student->refresh();
        $this->assertSame('blue', $student->banner_theme);
        $this->assertNull($student->banner_motto);
        $this->assertNull($student->banner_image_path);
        $this->assertFalse($student->banner_sticker_style);
        $this->assertFalse($student->banner_image_has_alpha);
        Storage::disk('public')->assertMissing($replacementPath);
    }

    public function test_banner_validation_rejects_unknown_themes_long_mottos_and_unsupported_images(): void
    {
        Storage::fake('public');
        $student = $this->createStudent('banner-validation');
        $this->actingAs($student, 'student');

        Livewire::test(Dashboard::class)
            ->call('saveBanner', 'not-a-theme', str_repeat('m', 61), false)
            ->assertHasErrors(['theme', 'motto']);

        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->create('banner.gif', 100, 'image/gif'))
            ->call('saveBanner', 'blue', 'A valid motto', false)
            ->assertHasErrors('bannerUpload');

        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->image('too-large.png')->size(2049))
            ->call('saveBanner', 'blue', 'A valid motto', false)
            ->assertHasErrors('bannerUpload');

        $student->refresh();
        $this->assertSame('blue', $student->banner_theme);
        $this->assertNull($student->banner_image_path);
        Storage::disk('public')->assertDirectoryEmpty('student-banners');
    }

    public function test_transparent_png_is_marked_for_the_sticker_outline(): void
    {
        if (! function_exists('imagecreatetruecolor')) {
            $this->markTestSkipped('GD is required to create a transparent test image.');
        }

        Storage::fake('public');
        $student = $this->createStudent('banner-alpha');
        $image = imagecreatetruecolor(8, 8);
        imagealphablending($image, false);
        imagesavealpha($image, true);
        $transparent = imagecolorallocatealpha($image, 0, 0, 0, 127);
        imagefilledrectangle($image, 0, 0, 7, 7, $transparent);
        ob_start();
        imagepng($image);
        $contents = ob_get_clean();
        imagedestroy($image);

        $this->assertIsString($contents);
        $this->actingAs($student, 'student');

        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->createWithContent('transparent.png', $contents))
            ->call('saveBanner', 'blue', 'Transparent image', true)
            ->assertHasNoErrors()
            ->assertSee('student-banner-photo--sticker-transparent', false);

        $this->assertTrue($student->fresh()->banner_image_has_alpha);
    }

    public function test_banner_uses_cloudinary_url_and_removes_replaced_cloudinary_image(): void
    {
        $student = $this->createStudent('banner-cloudinary');
        $oldUrl = 'https://res.cloudinary.com/demo/image/upload/v123/elogbook/old-banner.jpg';
        $newUrl = 'https://res.cloudinary.com/demo/image/upload/v124/elogbook/new-banner.jpg';
        $student->forceFill(['banner_image_path' => $oldUrl])->save();

        $this->mock(AttachmentStorage::class, function (MockInterface $mock) use ($oldUrl, $newUrl): void {
            $mock->shouldReceive('cloudinaryConfigured')
                ->once()
                ->andReturn(true);
            $mock->shouldReceive('store')
                ->once()
                ->withArgs(fn ($file, $randomName) => $file instanceof UploadedFile
                    && preg_match('/^[0-9a-f-]{36}$/', $randomName) === 1)
                ->andReturn([
                    'file_name' => 'banner.jpg',
                    'file_path' => $newUrl,
                ]);
            $mock->shouldReceive('deletePath')
                ->once()
                ->with($oldUrl);
        });

        $this->actingAs($student, 'student');

        Livewire::test(Dashboard::class)
            ->set('bannerUpload', UploadedFile::fake()->image('banner.jpg')->size(100))
            ->call('saveBanner', 'blue', 'Cloud-backed banner', false)
            ->assertHasNoErrors()
            ->assertSee($newUrl, false);

        $this->assertSame($newUrl, $student->fresh()->banner_image_path);
    }

    public function test_student_banner_customizer_renders_the_themes_picture_controls_and_preview(): void
    {
        $student = $this->createStudent('banner-editor');
        $this->actingAs($student, 'student');

        Livewire::test(Dashboard::class)
            ->call('openBannerCustomizer')
            ->assertSee('Customise your welcome banner')
            ->assertSee('Ocean blue')
            ->assertSee('Teal')
            ->assertSee('Violet')
            ->assertSee('Sunset')
            ->assertSee('Midnight')
            ->assertSee('Sticker style')
            ->assertSee('Preview')
            ->assertSee('accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp"', false)
            ->assertSee('maxlength="60"', false);
    }

    private function createStudent(string $suffix): Student
    {
        $lecturer = Lecturer::create([
            'name' => 'Banner Test Lecturer '.$suffix,
            'email' => $suffix.'-lecturer@example.com',
            'password' => Hash::make('password123'),
            'faculty' => 'Computer Science',
        ]);

        return Student::create([
            'lecturer_id' => $lecturer->lecturer_id,
            'matric_no' => 'BANNER'.strtoupper(substr(md5($suffix), 0, 8)),
            'name' => 'Banner Test Student '.$suffix,
            'email' => $suffix.'-student@example.com',
            'password' => Hash::make('password123'),
            'phone_no' => '0123456789',
            'course' => 'ITT626',
        ]);
    }
}
