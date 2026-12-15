<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Carbon;

/**
 * @property int $calendar_day_pin_id
 * @property int $student_id
 * @property Carbon $pin_date
 * @property string $type
 * @property int|null $daily_note_image_id
 */
class CalendarDayPin extends Model
{
    protected $primaryKey = 'calendar_day_pin_id';

    protected $fillable = [
        'student_id',
        'pin_date',
        'type',
        'daily_note_image_id',
    ];

    protected $casts = [
        'pin_date' => 'date',
    ];

    /** @return BelongsTo<CalendarDailyNoteImage, $this> */
    public function image(): BelongsTo
    {
        return $this->belongsTo(
            CalendarDailyNoteImage::class,
            'daily_note_image_id',
            'daily_note_image_id'
        );
    }
}
