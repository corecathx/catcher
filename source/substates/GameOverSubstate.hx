package substates;

import backend.utils.Utils;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;

typedef GameOverOption = {
	label:String,
	callback:Void->Void
}

class GameOverSubstate extends FlxSubState {
	var score:Int;
	var accuracy:Float;
	var progress:Float;
	var failedAt:Float;

	var onRetry:Void->Void;
	var onExit:Void->Void;

	var overlayCam:FlxCamera;

	var overlay:FlxSprite;
	var title:FlxText;
	var stats:FlxText;
	var reached:FlxText;

	var options:Array<GameOverOption>;
	var texts:Array<FlxText> = [];

	var fade:Float = 0;
	var leaving:Bool = false;

	public function new(score:Int, accuracy:Float, progress:Float, failedAt:Float, onRetry:Void->Void, onExit:Void->Void) {
		super();
		this.score = score;
		this.accuracy = accuracy;
		this.progress = progress;
		this.failedAt = failedAt;
		this.onRetry = onRetry;
		this.onExit = onExit;
	}

	override function create():Void {
		super.create();

		Utils.mouseLock(false);

		overlayCam = new FlxCamera();
		overlayCam.bgColor = FlxColor.TRANSPARENT;
		FlxG.cameras.add(overlayCam, false);

		overlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK, true);
		overlay.alpha = 0;
		addUI(overlay);
		FlxTween.tween(overlay, {alpha: 0.7}, 0.6);

		title = new FlxText(0, 200, 0, 'failed', 48);
		title.color = FlxColor.RED;
		title.screenCenter(X);
		title.alpha = 0;
		addUI(title);

		stats = new FlxText(0, title.y + title.height + 8, 0, 'score $score  -  ${FlxMath.roundDecimal(accuracy, 1)}%', 16);
		stats.screenCenter(X);
		stats.alpha = 0;
		addUI(stats);

		reached = new FlxText(0, stats.y + stats.height + 4, 0, '${Utils.formatTime(failedAt)} (${Math.round(progress * 100)}%)', 10);
		reached.color = FlxColor.GRAY;
		reached.screenCenter(X);
		reached.alpha = 0;
		addUI(reached);

		options = [
			{label: 'retry', callback: retry},
			{label: 'exit', callback: exit}
		];

		for (i in 0...options.length) {
			var text:FlxText = new FlxText(0, 0, 0, options[i].label, 32);
			text.x = FlxG.width * (i + 1) / (options.length + 1) - text.width / 2;
			text.y = FlxG.height * 0.6 - text.height / 2;
			text.alpha = 0;
			addUI(text);
			texts.push(text);
		}

		FlxTween.tween(this, {fade: 1}, 0.5, {startDelay: 0.3, ease: FlxEase.quadOut});
	}

	override function update(elapsed:Float):Void {
		super.update(elapsed);

		title.alpha = fade;
		stats.alpha = fade;
		reached.alpha = fade * 0.6;

		if (leaving)
			return;

		if (FlxG.keys.justPressed.R) {
			retry();
			return;
		}

		if (FlxG.keys.justPressed.ESCAPE) {
			exit();
			return;
		}

		for (i in 0...options.length) {
			var hovered:Bool = fade >= 1 && FlxG.mouse.overlaps(texts[i], overlayCam);
			texts[i].alpha = fade * (hovered ? 1 : 0.7);

			if (hovered && FlxG.mouse.justPressed) {
				options[i].callback();
				return;
			}
		}
	}

	function addUI(object:FlxBasic):FlxBasic {
		object.cameras = [overlayCam];
		return add(object);
	}

	function retry():Void {
		if (leaving)
			return;
		leaving = true;
		onRetry();
	}

	function exit():Void {
		if (leaving)
			return;
		leaving = true;
		onExit();
	}
}