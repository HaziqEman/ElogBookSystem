<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Carbon;

/**
 * @property int $calendar_schedule_item_id
 * @property int $student_id
 * @property Carbon $scheduled_date
 * @property string $kind
 * @property string $title
 * @property string|null $body
 * @property string $start_time
 * @property string $end_time
 * @property int|null $todo_id
 * @property int|null $daily_note_image_id
 */
class CalendarScheduleItem extends Model
{
    protected $primaryKey = 'calendar_schedule_item_id';

    protected $fillable = [
        'student_id',
        'scheduled_date',
        'kind',
        'title',
        'body',
        'start_time',
        'end_time',
        'todo_id',
        'daily_note_image_id',
    ];

    protected $casts = [
        'scheduled_date' => 'date',
    ];

    /** @return BelongsTo<Todo, $this> */
    public function todo(): BelongsTo
    {
        return $this->belongsTo(Todo::class, 'todo_id', 'todo_id');
    }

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
