package objects.play;

import flixel.FlxSprite;
import flixel.FlxStrip;
import flixel.tweens.FlxEase;
import flixel.util.FlxColor;

class Curve extends FlxStrip {
	public var samples:Int = 16;
	public var ease:Float->Float = FlxEase.linear;

	var fullVertices:Array<Float> = [];
	var goingUp:Bool = true;
	var clipped:Bool = false;

	public function new() {
		super(0, 0);
		makeGraphic(1, 1, FlxColor.fromRGB(255, 255, 255, 100));
	}

	public function connect(start:FlxSprite, end:FlxSprite, ?newEase:Float->Float):Curve {
		if (newEase != null)
			ease = newEase;

		fullVertices = [];
		clipped = false;

		var up:Bool = end.y + end.height / 2 < start.y + start.height / 2;
		var y1:Float = up ? start.y : start.y + start.height;
		var y2:Float = up ? end.y + end.height : end.y;

		if (up ? y2 >= y1 : y2 <= y1) {
			fill(fullVertices);
			visible = false;
			return this;
		}

		visible = true;
		goingUp = up;

		var left1:Float = start.x;
		var right1:Float = start.x + start.width;
		var left2:Float = end.x;
		var right2:Float = end.x + end.width;

		for (i in 0...samples + 1) {
			var t:Float = i / samples;
			var e:Float = ease(t);

			var y:Float = y1 + (y2 - y1) * t;
			var left:Float = left1 + (left2 - left1) * e;
			var right:Float = right1 + (right2 - right1) * e;

			fullVertices.push(up ? right : left);
			fullVertices.push(y);
			fullVertices.push(up ? left : right);
			fullVertices.push(y);
		}

		fill(fullVertices);
		return this;
	}

	public function clip(lineY:Float) {
		if (!goingUp || fullVertices.length == 0)
			return;

		var localY:Float = lineY - y;
		var rows:Int = Std.int(fullVertices.length / 4);

		if (fullVertices[1] <= localY) {
			if (!clipped)
				return;

			fill(fullVertices);
			clipped = false;
			visible = true;
			return;
		}

		clipped = true;

		if (fullVertices[(rows - 1) * 4 + 1] > localY) {
			visible = false;
			return;
		}

		visible = true;

		var f:Int = 1;
		while (fullVertices[f * 4 + 1] > localY)
			f++;

		var a:Int = (f - 1) * 4;
		var b:Int = f * 4;
		var t:Float = (localY - fullVertices[a + 1]) / (fullVertices[b + 1] - fullVertices[a + 1]);

		var cut:Array<Float> = [
			fullVertices[a] + (fullVertices[b] - fullVertices[a]) * t,
			localY,
			fullVertices[a + 2] + (fullVertices[b + 2] - fullVertices[a + 2]) * t,
			localY
		];

		for (i in b...fullVertices.length)
			cut.push(fullVertices[i]);

		fill(cut);
	}

	function fill(data:Array<Float>) {
		vertices.splice(0, vertices.length);
		indices.splice(0, indices.length);
		uvtData.splice(0, uvtData.length);

		for (v in data) {
			vertices.push(v);
			uvtData.push(0.5);
		}

		for (i in 0...Std.int(data.length / 4) - 1) {
			var a:Int = i * 2;

			indices.push(a);
			indices.push(a + 1);
			indices.push(a + 2);

			indices.push(a + 1);
			indices.push(a + 3);
			indices.push(a + 2);
		}
	}
}
