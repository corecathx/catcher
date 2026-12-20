package states;

import backend.Assets;
import backend.Conductor;
import backend.Constants;
import backend.Judgement;
import backend.Paths;
import backend.Preferences;
import backend.types.Chart;
import backend.utils.GameplayUtils;
import backend.utils.Utils;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.math.FlxMath;
import flixel.system.FlxAssets.FlxSoundAsset;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.ui.FlxBar;
import flixel.util.FlxColor;
import flixel.util.FlxSort;
import flixel.util.FlxTimer;
import objects.Video;
import objects.play.Note;
import objects.play.Strum;
import openfl.Lib;
import openfl.media.Sound;
import substates.PauseSubState;

class PlayState extends FlxState {
	var strum:Strum;
	var notes:NoteGroup;

	var noteQueue:Array<NoteData> = [];

	var chart:Chart;
	var songId:String;

	var combo:Int = 0;

	var score:Int = 0;
	var totalNotes:Int = 0;

	var health(default, set):Float = 0;

	function set_health(v:Float):Float {
		return health = FlxMath.bound(v, 0, maxHealth);
	}

	var maxHealth:Float = 1;

	var songText:FlxText;
	var comboText:FlxText;
	var ratingText:FlxText;
	var infoText:FlxText;

	var timeBar:FlxBar;
	var healthBar:FlxBar;

	var background:FlxSprite;
	var video:Video;

	var hitSound:Sound;
	var spawnWindow:Float = 0;

	var playing:Bool = false;
	var countdown:Bool = false;
	var paused:Bool = false;

	public function new(songId:String = "", ?chart:Chart) {
		super();
		if (songId == "" && chart != null) {
			this.chart = chart;
			this.songId = chart.name;
		} else if (songId != "" && chart == null) {
			this.songId = songId;
		} else {
			throw "PlayState must be initialized with atleast a song id or chart object.";
		}
	}

	override public function create() {
		super.create();

		Utils.mouseLock(true);

		if (chart == null && songId != '')
			chart = Chart.load(songId);

		noteQueue = chart.notes.copy();
		noteQueue.sort((a:NoteData, b:NoteData) -> FlxSort.byValues(FlxSort.ASCENDING, a.time, b.time));

		spawnWindow = GameplayUtils.getSpawnWindow(chart.scrollSpeed);
		hitSound = Assets.sound('play/hitsound');

		persistentUpdate = false;
		persistentDraw = true;

		FlxG.sound.playMusic(Assets.song(songId));
		FlxG.sound.music.stop();

		Main.conductor.time = -99999;
		Main.conductor.updateBPM(chart.bpm);

		background = new FlxSprite().makeGraphic(FlxG.width, FlxG.height);
		background.alpha = 0.4;
		add(background);

		var backgroundPath:String = Paths.song(songId) + "/background.png";
		if (Paths.isValidFile(backgroundPath)) {
			background.visible = true;
			background.loadGraphic(Assets.externalImage(backgroundPath));

			background.setGraphicSize(FlxG.width, FlxG.height);
			background.updateHitbox();
			background.screenCenter();
		}

		if (Preferences.data.videoBackgrounds ?? true) {
			video = new Video();
			video.onLoaded = () -> trace('video loaded');
			video.onComplete = () -> trace("done");
			video.load(Paths.video(songId), 8, 16, FlxG.width, FlxG.height, FIT);
			video.screenCenter();
			video.antialiasing = true;
			video.alpha = 0.4;
			add(video);
		}

		var strumline:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, 1);
		strumline.alpha = 0.5;

		strum = new Strum();
		strum.y = FlxG.height - Constants.STRUM_BOTTOM_MARGIN - strum.height;

		add(strumline);
		add(strum);

		strumline.y = strum.y + (strum.height / 2);

		notes = new NoteGroup();
		add(notes);

		timeBar = new FlxBar(0, 0, LEFT_TO_RIGHT, FlxG.width, 2, FlxG.sound.music, 'time', 0, FlxG.sound.music.length);
		timeBar.createFilledBar(FlxColor.TRANSPARENT, FlxColor.WHITE);
		timeBar.numDivisions = FlxG.width;
		add(timeBar);

		healthBar = new FlxBar(0, strumline.y + 24, LEFT_TO_RIGHT, Std.int(FlxG.width / 4), 4, this, 'health', 0, maxHealth);
		healthBar.createFilledBar(FlxColor.fromRGB(0, 0, 0, 100), FlxColor.WHITE);
		healthBar.numDivisions = Std.int(FlxG.width / 4);
		healthBar.screenCenter(X);
		add(healthBar);

		songText = new FlxText(0, 20, 0, chart.displayName, 12);
		songText.alpha = 0.5;
		songText.screenCenter(X);
		add(songText);

		ratingText = new FlxText(0, songText.y + songText.height + 6, 0, "", 20);
		add(ratingText);

		comboText = new FlxText(0, ratingText.y + ratingText.height + 4, 0, "0", 32);
		comboText.screenCenter(X);
		add(comboText);

		infoText = new FlxText(0, comboText.y + comboText.height + 4, 0, "0 - 100.0%", 12);
		infoText.screenCenter(X);
		add(infoText);

		FlxTimer.wait(1, () -> {
			startCountdown(true);
		});

		// Conductor.instance.onBeatTick.add((beats:Int) -> {
		// 	FlxTween.cancelTweensOf(FlxG.camera);
		// 	FlxG.camera.zoom += 0.04;
		// 	FlxTween.tween(FlxG.camera, {zoom: 1}, Conductor.instance.crochet / 1000, { ease: FlxEase.expoOut });
		// });

		health = maxHealth;
	}

	var countdownText:FlxText;

	function startCountdown(reset:Bool = false) {
		if (playing)
			return;

		countdown = true;
		if (reset)
			Conductor.instance.time = -(Conductor.instance.crochet * 5);

		countdownText = new FlxText(0, 0, 0, "", 92);
		countdownText.screenCenter();
		add(countdownText);

		function changeCountdown(text:String) {
			FlxTween.cancelTweensOf(countdownText);
			countdownText.text = text;
			countdownText.screenCenter();
			countdownText.alpha = 1;
			FlxTween.tween(countdownText, {alpha: 0}, Conductor.instance.crochet / 1000, {ease: FlxEase.circInOut});
		}

		FlxTimer.loop(Conductor.instance.crochet / 1000, (loop:Int) -> {
			trace(loop);
			switch (loop) {
				case 1:
					FlxG.sound.play(Assets.sound('metronome1'), 0.6);
					changeCountdown("3");
				case 2:
					FlxG.sound.play(Assets.sound('metronome2'), 0.6);
					changeCountdown("2");
				case 3:
					FlxG.sound.play(Assets.sound('metronome2'), 0.6);
					changeCountdown("1");
				case 4:
					FlxG.sound.play(Assets.sound('metronome2'), 0.6);
					changeCountdown("GO!");
				case 5:
					remove(countdownText);
					countdownText.destroy();
					countdownText = null;

					countdown = false;
					paused = false;
					playSong();
			}
		}, 5);
	}

	function playSong() {
		if (playing)
			return;

		playing = true;

		background.visible = video == null;
		video?.play();
		FlxG.sound.music.play();
	}

	function pauseGame() {
		if (!playing || paused)
			return;

		playing = false;
		paused = true;
		video?.pause();
		FlxG.sound.music.pause();

		resyncGame();

		openSubState(new PauseSubState());
	}

	function resyncGame() {
		trace('resyncing gameplay..');
		video?.seek(FlxG.sound.music.time);
		Conductor.instance.time = FlxG.sound.music.time;
	}

	override function closeSubState() {
		super.closeSubState();
		startCountdown();
	}

	var currentNoteQueueIndex:Int = 0;
	override public function update(elapsed:Float) {
		super.update(elapsed);

		if (FlxG.keys.justPressed.SEVEN) {
			playing = false;
			FlxG.sound.music.stop();
			FlxG.switchState(() -> new ChartingState(chart));
		}

		if (FlxG.keys.justPressed.ESCAPE) {
			pauseGame();
		}

		if ((playing || countdown) && !paused)
			Main.conductor.time += elapsed * 1000;

		if (!paused && playing && Math.abs(Conductor.instance.time - FlxG.sound.music.time) > Constants.CONDUCTOR_RESYNC_THRESHOLD) {
			Conductor.instance.time = FlxG.sound.music.time;
			trace("playback out of sync, syncing");
		}

		strum.x = FlxMath.lerp(strum.x, FlxG.mouse.x - (strum.width / 2), elapsed * 32);

		while (currentNoteQueueIndex < noteQueue.length) {
			var noteData:NoteData = noteQueue[currentNoteQueueIndex];

			if (noteData == null) {
				currentNoteQueueIndex++;
				trace("invalid note spawn data at index " + currentNoteQueueIndex + ", skipping");
				continue;
			}

			var timeDiff:Float = noteData.time - Conductor.instance.time;
			if (timeDiff > spawnWindow)
				break;

			var note:Note = new Note(noteData);
			note.x = Note.laneX(noteData.lane);
			note.y = -note.height;
			notes.add(note);

			currentNoteQueueIndex++;
		}

		var i:Int = 0;
		while (i < notes.members.length) {
			var note:Note = notes.members[i];

			if (note != null && !note.alive) {
				notes.remove(note, true);
				note.destroy();
				continue;
			}

			i++;
			if (note == null)
				continue;

			note.y = strum.y - ((note.data.time - Main.conductor.time) * Constants.PIXEL_PER_MS) * chart.scrollSpeed;

			if (!note.judged && Conductor.instance.time > note.data.time) {
				note.judged = true;

				var judgment:JudgementType = note.judge(strum);

				if (judgment != Miss)
					noteHit(note, judgment);
				else
					noteMiss(note);
			}

			if (note.hasHolds() && note.judged && !note.missed && !note.holdDone)
				updateHold(note);

			if (note.y - note.tailHeight > FlxG.height)
				note.kill();
		}
	}

	function updateHold(note:Note) {
		var time:Float = Conductor.instance.time;
		var holds:Array<HoldPoint> = note.data.holds;

		while (note.nextPoint < holds.length && time >= note.data.time + holds[note.nextPoint].time) {
			var left:Float = Note.laneX(holds[note.nextPoint].lane);
			var judgment:JudgementType = note.judgeRange(left, left + note.width, strum);

			if (judgment == Miss) {
				noteMiss(note);
				return;
			}

			note.nextPoint++;
			noteHit(note, judgment, left);
		}

		if (note.nextPoint >= holds.length) {
			note.holdDone = true;
			return;
		}

		var ribbon:Float = note.ribbonLeft(time);

		if (note.judgeRange(ribbon, ribbon + note.width, strum) == Miss)
			noteMiss(note);
	}

	function noteHit(note:Note, judgment:JudgementType, ?x:Float) {
		if (combo < 0)
			combo = 0;
		combo++;
		totalNotes++;
		score += Judgement.getScore(judgment);
		health += Judgement.getHealth(judgment);

		note.rating = judgment;

		comboText.text = '$combo';
		comboText.color = FlxColor.WHITE;
		comboText.screenCenter(X);

		ratingText.text = Judgement.toString(judgment);
		ratingText.color = Judgement.getColor(judgment);
		ratingText.screenCenter(X);

		var perfectScore:Int = Judgement.getScore(Perfect) * totalNotes;
		infoText.text = score + " - " + FlxMath.roundDecimal(FlxMath.bound((score / perfectScore) * 100, 0, 100), 1) + "%";
		infoText.screenCenter(X);

		if (note.hasHolds())
			note.clipY = strum.y + strum.height / 2;

		strum.noteHit(note, x);

		pulseText(comboText);
		pulseText(ratingText);
		pulseText(infoText);

		if (!note.hasHolds())
			note.kill();

		FlxG.sound.play(hitSound, 0.6);
	}

	function noteMiss(note:Note) {
		FlxTween.cancelTweensOf(comboText);
		FlxTween.cancelTweensOf(ratingText);
		if (combo > 0) {
			combo = 0;
		} else {
			combo--;
		}
		totalNotes++;

		health += Judgement.getHealth(Miss);

		comboText.text = '$combo';
		comboText.color = Judgement.getColor(Miss);
		comboText.screenCenter(X);
		FlxTween.shake(comboText, 0.12, 0.1, XY);

		ratingText.text = "MISS";
		ratingText.color = Judgement.getColor(Miss);
		ratingText.screenCenter(X);
		FlxTween.shake(ratingText, 0.12, 0.1, XY);

		var perfectScore:Int = Judgement.getScore(Perfect) * totalNotes;
		infoText.text = score + " - " + FlxMath.roundDecimal(FlxMath.bound((score / perfectScore) * 100, 0, 100), 1) + "%";
		infoText.screenCenter(X);

		note.miss();
	}

	function pulseText(text:FlxText) {
		FlxTween.cancelTweensOf(text.scale);
		text.scale.set(1.25, 1.25);

		FlxTween.tween(text.scale, {
			x: 1,
			y: 1
		}, 0.2, {
			ease: FlxEase.circOut
		});
	}
}
