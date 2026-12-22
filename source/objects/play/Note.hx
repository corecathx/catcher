package objects.play;

import backend.Constants;
import backend.Judgement.JudgementType;
import backend.utils.Eases;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;

typedef NoteGroup = FlxTypedGroup<Note>;

typedef HoldPoint = {
    var time:Float;
    var lane:Int;
    @:optional var ease:String;
}

typedef NoteData = {
    var time:Float;
    var lane:Int;
    @:optional var holds:Array<HoldPoint>;
}

class Note extends FlxSprite {
    public var data:NoteData;
    public var judged:Bool = false;
    public var missed:Bool = false;
    public var rating:JudgementType = Miss;

    public var nextNote:Note;

    public var tailHeight:Float = 0;
    public var nextPoint:Int = 0;
    public var holdDone:Bool = false;
    public var clipY:Float = Math.POSITIVE_INFINITY;

	var scrollSpeed:Float;
    var points:Array<FlxSprite> = [];
    var curves:Array<Curve> = [];

    public static function laneX(lane:Int):Float {
        var laneWidth:Float = FlxG.width / Constants.PLAYFIELD_LANE_COUNT;
        return lane * laneWidth + (laneWidth - Constants.STRUM_WIDTH) / 2;
    }

	public function new(data:NoteData, scrollSpeed:Float = 1) {
        super();
        this.data = data;
		this.scrollSpeed = scrollSpeed;

        makeGraphic(Constants.STRUM_WIDTH, Constants.NOTE_HEIGHT);

        if (hasHolds())
            makeHolds();
    }

    public function hasHolds():Bool
        return data.holds != null && data.holds.length > 0;

	inline function timeToY(time:Float):Float
		return time * Constants.PIXEL_PER_MS * scrollSpeed;

    function makeHolds() {
        x = laneX(data.lane);
        y = 0;

        var last:FlxSprite = this;

        for (hold in data.holds) {
			var point:FlxSprite = new FlxSprite(laneX(hold.lane), -timeToY(hold.time));
            point.makeGraphic(Constants.STRUM_WIDTH, Constants.NOTE_HEIGHT);
            points.push(point);

            var curve:Curve = new Curve();
            curve.connect(last, point, Eases.get(hold.ease));
            curves.push(curve);

            last = point;
        }

		tailHeight = timeToY(data.holds[data.holds.length - 1].time);
    }

    override public function draw() {
        for (i in 0...points.length) {
            curves[i].y = y;
            curves[i].clip(clipY);
			points[i].y = y - timeToY(data.holds[i].time);
        }

        for (curve in curves) {
            if (curve.visible)
                curve.draw();
        }

        for (point in points) {
            if (point.y + point.height / 2 <= clipY)
                point.draw();
        }

        if (y + height / 2 <= clipY)
            super.draw();
    }

    override public function destroy() {
        for (point in points)
            point.destroy();

        for (curve in curves)
            curve.destroy();

        super.destroy();
    }

    public function miss() {
        judged = true;
        missed = true;

        var missColor:Int = 0xFF884444;
        color = missColor;

        for (point in points)
            point.color = missColor;

        for (curve in curves)
            curve.color = missColor;
    }

    public function judge(strum:FlxSprite):JudgementType
        return judgeRange(x, x + width, strum);

    public function judgeRange(rangeLeft:Float, rangeRight:Float, strum:FlxSprite):JudgementType {
        var rangeWidth:Float = rangeRight - rangeLeft;

        var left:Float = Math.max(0, strum.x - rangeLeft);
        var right:Float = Math.max(0, rangeRight - (strum.x + strum.width));
        var outside:Float = Math.min(rangeWidth, left + right) / rangeWidth;

        if (outside <= Constants.JUDGEMENT_PERFECT)
            return Perfect;
        if (outside <= Constants.JUDGEMENT_GOOD)
            return Good;
        if (outside <= Constants.JUDGEMENT_BAD)
            return Bad;
        if (outside <= Constants.JUDGEMENT_EW)
            return Ew;

        return Miss;
    }

    public function ribbonLeft(time:Float):Float {
        var prevTime:Float = data.time;
        var prevLane:Int = data.lane;

        for (hold in data.holds) {
            var pointTime:Float = data.time + hold.time;

            if (time <= pointTime) {
                var t:Float = pointTime > prevTime ? FlxMath.bound((time - prevTime) / (pointTime - prevTime), 0, 1) : 1;
                var ease:Float->Float = Eases.get(hold.ease);

                return FlxMath.lerp(laneX(prevLane), laneX(hold.lane), ease(t));
            }

            prevTime = pointTime;
            prevLane = hold.lane;
        }

        return laneX(prevLane);
    }
}