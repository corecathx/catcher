package backend;

import flixel.input.keyboard.FlxKey;

@:publicFields
class Constants {
    public static final STRUM_WIDTH:Int = 100;
    public static final STRUM_HEIGHT:Int = 10;
    public static final STRUM_ADDITIONAL_WIDTH:Int = 60; // width addition so that it's easier to differentiate strum n note
    public static final STRUM_BOTTOM_MARGIN:Int = 40;

    public static final PLAYFIELD_LANE_COUNT:Int = 8;

    public static final NOTE_HEIGHT:Int = STRUM_HEIGHT;

    public static final JUDGEMENT_PERFECT:Float = 0.1;
    public static final JUDGEMENT_GOOD:Float = 0.3;
    public static final JUDGEMENT_BAD:Float = 0.55;
    public static final JUDGEMENT_EW:Float = 0.8;

	public static final PIXEL_PER_MS:Float = 0.2;
	public static final NOTE_SPAWN_WINDOW:Float = 5000;

    public static final CONDUCTOR_RESYNC_THRESHOLD:Float = 80;

    public static final CHARTING_GRID_WIDTH:Int = 40;
    public static final CHARTING_GRID_TOP:Int = 40;
    public static final CHARTING_MIN_STEPS:Int = 64;
    public static final CHARTING_STEP_HEIGHT:Int = 5;
    public static final CHARTING_NOTE_HEIGHT:Int = 6;
    public static final CHARTING_WAVE_WIDTH:Int = 80;
    public static final CHARTING_MAX_UNDO:Int = 200;
    public static final CHARTING_CURVE_SAMPLES:Int = 32;
    public static final CHARTING_SNAPS:Array<Int> = [1, 2, 4, 16];

    public static final CHARTING_MENU_X:Int = 20;
    public static final CHARTING_MENU_Y:Int = 20;
    public static final CHARTING_MENU_WIDTH:Int = 200;
	public static final CHARTING_MENU_HEIGHT:Int = 300;
    public static final CHARTING_PANEL_RIGHT:Int = 220;

    public static final CHARTING_LINE_COLORS:Array<Int> = [0xFF333333, 0xFF555555, 0xFF888888];
    public static final CHARTING_LINE_HEIGHTS:Array<Int> = [1, 1, 2];

    public static final CHARTING_LANE_KEYS:Array<Array<FlxKey>> = [
        [FlxKey.ONE, FlxKey.NUMPADONE],
        [FlxKey.TWO, FlxKey.NUMPADTWO],
        [FlxKey.THREE, FlxKey.NUMPADTHREE],
        [FlxKey.FOUR, FlxKey.NUMPADFOUR],
        [FlxKey.FIVE, FlxKey.NUMPADFIVE],
        [FlxKey.SIX, FlxKey.NUMPADSIX],
        [FlxKey.SEVEN, FlxKey.NUMPADSEVEN],
        [FlxKey.EIGHT, FlxKey.NUMPADEIGHT]
    ];
}
