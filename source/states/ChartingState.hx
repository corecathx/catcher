package states;

import backend.Conductor;
import backend.Constants;
import backend.types.Chart;
import backend.utils.Eases;
import backend.utils.Utils;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.addons.display.waveform.FlxWaveform;
import flixel.addons.ui.FlxUI;
import flixel.addons.ui.FlxUIButton;
import flixel.addons.ui.FlxUIDropDownMenu;
import flixel.addons.ui.FlxUITabMenu;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.text.FlxInputText;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxSpriteUtil;
import objects.play.Curve;
import objects.play.Note.HoldPoint;
import objects.play.Note.NoteData;
import objects.ui.UIColumn;
import objects.ui.UIRow;
import openfl.events.Event;
import openfl.media.Sound;
import openfl.net.FileFilter;
import openfl.net.FileReference;

typedef FoundHold = {
	head:NoteData,
	hold:HoldPoint
}

class ChartingState extends FlxState {
	var bg:FlxSprite;
	var waveform:FlxWaveform;
	var strum:FlxSprite;
	var dummy:FlxSprite;

	var lines:FlxTypedGroup<FlxSprite>;
	var curves:FlxTypedGroup<Curve>;
	var holdNotes:FlxTypedGroup<FlxSprite>;
	var notes:FlxTypedGroup<FlxSprite>;

	var linePools:Array<Array<FlxSprite>> = [[], [], []];
	var noteSprites:Array<FlxSprite> = [];
	var holdSprites:Array<FlxSprite> = [];
	var curvePool:Array<Curve> = [];

	var tabMenu:FlxUITabMenu;
	var nameInput:FlxInputText;
	var titleInput:FlxInputText;
	var bpmInput:FlxInputText;
	var scrollInput:FlxInputText;
	var offsetInput:FlxInputText;
	var playButton:FlxUIButton;
	var snapButton:FlxUIButton;
	var metronomeButton:FlxUIButton;
	var hitsoundButton:FlxUIButton;
	var easeDropDown:FlxUIDropDownMenu;
	var status:FlxText;

	var chart:Chart;
	var fileReference:FileReference;

	var laneCount:Int = Constants.PLAYFIELD_LANE_COUNT;
	var gridX:Float = 0;
	var gridSteps:Int = Constants.CHARTING_MIN_STEPS;
	var waveBottom:Int = -1;
	var lastBpm:Float = 0;
	var lastOffset:Float = 0;

	var zoom:Float = 4;
	var snapIndex:Int = 0;
	var playing:Bool = false;
	var metronome:Bool = true;
	var hitsounds:Bool = true;
	var nextHit:Int = 0;

	var hoverLane:Int = -1;
	var hoverStep:Int = -1;

	var scrubbing:Bool = false;
	var scrubWasPlaying:Bool = false;
	var scrubStartY:Float = 0;
	var scrubStartTime:Float = 0;

	var selected:Array<NoteData> = [];
	var selectedHold:HoldPoint;

	var dragHead:NoteData;
	var dragHold:HoldPoint;
	var dragChanged:Bool = false;

	var undoStack:Array<Array<Dynamic>> = [];
	var redoStack:Array<Array<Dynamic>> = [];

	inline function spacing():Float
		return Constants.CHARTING_STEP_HEIGHT * zoom;

	inline function gridBottom():Float
		return Constants.CHARTING_GRID_TOP + gridSteps * spacing();

	inline function stepToY(step:Float):Float
		return gridBottom() - step * spacing();

	inline function timeToStep(time:Float):Float
		return time / Conductor.instance.stepCrochet;

	inline function curStep():Int
		return Math.round(timeToStep(Conductor.instance.time));

	inline function snap():Int
		return Constants.CHARTING_SNAPS[snapIndex];

	inline function typing():Bool
		return FlxInputText.globalManager.isTyping;

	function noteY(time:Float):Float
		return Math.round(stepToY(timeToStep(time)) - Constants.CHARTING_NOTE_HEIGHT / 2);

	static function byTime(a:{time:Float}, b:{time:Float}):Int {
		if (a.time < b.time)
			return -1;
		if (a.time > b.time)
			return 1;
		return 0;
	}

	public function new(chart:Chart) {
		super();
		this.chart = chart;
	}

	override public function create() {
		super.create();

		Utils.mouseLock(false);
		Utils.setVolumeControl(false);

		if (chart == null)
			chart = Chart.create();

		lastBpm = chart.bpm;
		lastOffset = chart.offset;
		Conductor.instance.time = 0;
		Conductor.instance.updateBPM(chart.bpm);

		var gridWidth:Int = Constants.CHARTING_GRID_WIDTH * laneCount;
		gridX = Math.round(Constants.CHARTING_PANEL_RIGHT + (FlxG.width - Constants.CHARTING_PANEL_RIGHT - gridWidth) / 2);

		bg = new FlxSprite(gridX, 0);
		bg.makeGraphic(gridWidth, FlxG.height, 0xFF202020);
		bg.scrollFactor.set();
		for (i in 0...laneCount + 1)
			FlxSpriteUtil.drawRect(bg, Math.min(i * Constants.CHARTING_GRID_WIDTH, gridWidth - 1), 0, 1, FlxG.height, 0xFF333333);
		add(bg);

		waveform = new FlxWaveform(bg.x - Constants.CHARTING_WAVE_WIDTH, 0, Constants.CHARTING_WAVE_WIDTH, FlxG.height * 3);
		waveform.waveformOrientation = VERTICAL;
		waveform.flipY = true;
		waveform.waveformDrawBaseline = true;
		waveform.waveformDrawRMS = false;
		if (FlxG.sound.music != null)
			waveform.loadDataFromFlxSound(FlxG.sound.music);
		add(waveform);

		lines = new FlxTypedGroup<FlxSprite>();
		add(lines);

		curves = new FlxTypedGroup<Curve>();
		add(curves);

		holdNotes = new FlxTypedGroup<FlxSprite>();
		add(holdNotes);

		notes = new FlxTypedGroup<FlxSprite>();
		add(notes);

		strum = new FlxSprite(gridX - 10);
		strum.makeGraphic(gridWidth + 20, 2, 0xFFFF0000);
		add(strum);

		dummy = new FlxSprite();
		dummy.makeGraphic(Constants.CHARTING_GRID_WIDTH, Constants.CHARTING_NOTE_HEIGHT, 0xFFFFFFFF);
		dummy.alpha = 0.5;
		add(dummy);

		buildMenu();

		status = new FlxText(0, 0, -1, "", 8);
		status.alignment = RIGHT;
		status.scrollFactor.set();
		add(status);

		fileReference = new FileReference();

		layout();

		Conductor.instance.onBeatTick.add(beatHit);
	}

	override function destroy() {
		Conductor.instance.onBeatTick.remove(beatHit);
		Utils.setVolumeControl(true);

		super.destroy();
	}

	function makeLabel(x:Float, y:Float, text:String):FlxText
		return new FlxText(x, y, 0, text, 8);

	function makeInput(x:Float, y:Float, width:Int, text:String, onTextChanged:String->Void):FlxInputText {
		var input:FlxInputText = new FlxInputText(x, y, width, text, 8, 0xFFFFFFFF, 0xFF303030);
		input.onTextChange.add((text, _) -> onTextChanged(text));
		input.background = true;
		input.scrollFactor.set();
		return input;
	}

	function makeButton(x:Float, y:Float, width:Int, text:String, onClick:Void->Void):FlxUIButton {
		var button:FlxUIButton = new FlxUIButton(x, y, text, onClick);
		button.color = 0xFF303030;
		button.label.color = FlxColor.WHITE;
		button.resize(width, 16);
		button.label.size = 8;
		return button;
	}

	function makeStepper(x:Float, y:Float, width:Int, value:Float, amount:Float, onChange:Float->Void):{layout:UIRow, input:FlxInputText} {
		var layout:UIRow = new UIRow(x, y, 0);

		var input:FlxInputText = makeInput(0, 0, width - 40, Std.string(value), (text:String) -> {
			var parsed:Float = Std.parseFloat(text);
			if (!Math.isNaN(parsed) && parsed > 0)
				onChange(parsed);
		});
		function step(direction:Int) {
			var current:Float = Std.parseFloat(input.text);
			if (Math.isNaN(current))
				current = value;

			current = Math.max(amount, Math.round((current + direction * amount) * 100) / 100);
			input.text = Std.string(current);
			onChange(current);
		}

		layout.add(makeButton(0, 0, 18, "-", () -> step(-1)));
		layout.add(input);
		layout.add(makeButton(0, 0, 18, "+", () -> step(1)));

		return {layout: layout, input: input};
	}

	function buildMenu() {
		tabMenu = new FlxUITabMenu(null, [
			{name: 'song', label: "Song"},
			{name: 'edit', label: "Edit"},
			{name: 'note', label: "Note"},
			{name: 'help', label: "Help"}
		], true);
		tabMenu.resize(Constants.CHARTING_MENU_WIDTH, Constants.CHARTING_MENU_HEIGHT);
		tabMenu.setPosition(Constants.CHARTING_MENU_X, Constants.CHARTING_MENU_Y);
		tabMenu.getBack().color = 0xFF202020;

		function addTab(tab:FlxUI) {
			tabMenu.addGroup(tab);

			var button:FlxUIButton = cast tabMenu.getTab(tab.name);
			button.color = 0xFF303030;
		}

		var song:FlxUI = new FlxUI(null, tabMenu);
		song.name = 'song';

		var songLayout:UIColumn = new UIColumn(10, 10, 4);

		nameInput = makeInput(0, 0, 180, chart.name, (v:String) -> chart.name = v);
		titleInput = makeInput(0, 0, 180, chart.displayName, (v:String) -> chart.displayName = v);

		var bpmStepper = makeStepper(0, 0, 88, chart.bpm, 1, (v:Float) -> chart.bpm = v);
		bpmInput = bpmStepper.input;

		var scrollStepper = makeStepper(0, 0, 88, chart.scrollSpeed, 0.1, (v:Float) -> chart.scrollSpeed = v);
		scrollInput = scrollStepper.input;

		var bpmCol:UIColumn = new UIColumn(0, 0, 4);
		bpmCol.add(makeLabel(0, 0, "BPM"));
		bpmCol.add(bpmStepper.layout);

		var scrollCol:UIColumn = new UIColumn(0, 0, 4);
		scrollCol.add(makeLabel(0, 0, "Scroll speed"));
		scrollCol.add(scrollStepper.layout);

		var tempoRow:UIRow = new UIRow(0, 0, 4);
		tempoRow.add(bpmCol);
		tempoRow.add(scrollCol);

		offsetInput = makeInput(0, 0, 180, Std.string(chart.offset), (v:String) -> {
			var parsed:Float = Std.parseFloat(v);
			chart.offset = Math.isNaN(parsed) ? 0 : Math.max(0, parsed);
		});

		var songButtons:UIRow = new UIRow(0, 0, 4);
		songButtons.add(makeButton(0, 0, 88, "Save", saveChart));
		songButtons.add(makeButton(0, 0, 88, "Load", loadChart));

		songLayout.add(makeLabel(0, 0, "Song ID"));
		songLayout.add(nameInput);
		songLayout.add(makeLabel(0, 0, "Display Name"));
		songLayout.add(titleInput);
		songLayout.add(tempoRow);
		songLayout.add(makeLabel(0, 0, "Audio offset (ms)"));
		songLayout.add(offsetInput);
		songLayout.add(makeButton(0, 0, 180, "Set offset here", setOffsetHere));
		songLayout.add(songButtons);
		songLayout.add(makeButton(0, 0, 180, "Reload audio", reloadAudio));

		song.add(songLayout);
		addTab(song);

		var edit:FlxUI = new FlxUI(null, tabMenu);
		edit.name = 'edit';

		var editLayout:UIColumn = new UIColumn(10, 10, 4);

		playButton = makeButton(0, 0, 88, "Play", togglePlay);
		snapButton = makeButton(0, 0, 180, "", cycleSnap);
		metronomeButton = makeButton(0, 0, 180, "", toggleMetronome);
		hitsoundButton = makeButton(0, 0, 180, "", toggleHitsounds);

		var playbackButtons:UIRow = new UIRow(0, 0, 4);
		playbackButtons.add(playButton);
		playbackButtons.add(makeButton(0, 0, 88, "Restart", () -> seekStep(0)));

		var zoomButtons:UIRow = new UIRow(0, 0, 4);
		zoomButtons.add(makeButton(0, 0, 88, "Zoom -", () -> setZoom(zoom - 0.5)));
		zoomButtons.add(makeButton(0, 0, 88, "Zoom +", () -> setZoom(zoom + 0.5)));

		var historyButtons:UIRow = new UIRow(0, 0, 4);
		historyButtons.add(makeButton(0, 0, 88, "Undo", undo));
		historyButtons.add(makeButton(0, 0, 88, "Redo", redo));

		editLayout.add(playbackButtons);
		editLayout.add(snapButton);
		editLayout.add(zoomButtons);
		editLayout.add(metronomeButton);
		editLayout.add(hitsoundButton);
		editLayout.add(historyButtons);

		edit.add(editLayout);
		addTab(edit);

		var note:FlxUI = new FlxUI(null, tabMenu);
		note.name = 'note';

		var noteLayout:UIColumn = new UIColumn(10, 10, 4);

		easeDropDown = new FlxUIDropDownMenu(0, 0, FlxUIDropDownMenu.makeStrIdLabelArray([for (ease in Eases.list) ease.name], true), null,
			new FlxUIDropDownHeader(180));
		easeDropDown.color = 0xFF303030;
		easeDropDown.dropPanel.color = 0xFF303030;
		easeDropDown.header.text.color = FlxColor.WHITE;
		for (button in easeDropDown.list)
			button.label.color = FlxColor.WHITE;

		noteLayout.add(makeButton(0, 0, 180, "Make holds", makeHolds));
		noteLayout.add(makeButton(0, 0, 180, "Set ease", setEase));
		noteLayout.add(makeLabel(0, 0, "Ease"));
		noteLayout.add(easeDropDown);

		note.add(noteLayout);
		addTab(note);

		var help:FlxUI = new FlxUI(null, tabMenu);
		help.name = 'help';

		var helpText:FlxText = new FlxText(0, 0, 180,
			"Click  place / remove\n"
			+ "Ctrl+Click  select note\n"
			+ "Drag  move hold point\n"
			+ "Right click  remove hold point\n"
			+ "Middle drag  scrub\n"
			+ "1-8  place note at playhead\n"
			+ "Ctrl+Z / Ctrl+Y  undo / redo\n"
			+ "Wheel  scroll 4 steps\n"
			+ "Up / Down  1 step\n"
			+ "PgUp / PgDn  16 steps\n"
			+ "Home  go to start\n"
			+ "Ctrl+Wheel  zoom\n"
			+ "Space  play / pause\n"
			+ "Ctrl+S / Ctrl+O  save / load\n"
			+ "R  reload audio\n"
			+ "Esc  back to game",
			8);

		var helpLayout:UIColumn = new UIColumn(10, 10);
		helpLayout.add(helpText);

		help.add(helpLayout);
		addTab(help);

		updateButtonLabels();

		tabMenu.scrollFactor.set();
		add(tabMenu);
	}

	function updateButtonLabels() {
		playButton.label.text = playing ? "Pause" : "Play";
		snapButton.label.text = 'Snap: 1/${16 / snap()}';
		metronomeButton.label.text = 'Metronome: ${metronome ? "on" : "off"}';
		hitsoundButton.label.text = 'Hitsounds: ${hitsounds ? "on" : "off"}';
	}

	function cycleSnap() {
		snapIndex = (snapIndex + 1) % Constants.CHARTING_SNAPS.length;
		updateButtonLabels();
	}

	function toggleMetronome() {
		metronome = !metronome;
		updateButtonLabels();
	}

	function toggleHitsounds() {
		hitsounds = !hitsounds;
		updateButtonLabels();
	}

	function setZoom(value:Float) {
		zoom = FlxMath.bound(value, 0.5, 5);
		layout();
	}

	function togglePlay() {
		var music = FlxG.sound.music;
		if (music == null)
			return;

		playing = !playing;

		if (playing) {
			syncHitIndex();
			music.play();
		} else
			music.pause();

		updateButtonLabels();
	}

	function beatHit(beats:Int) {
		if (!playing || !metronome)
			return;

		FlxG.sound.play(beats % 4 == 0 ? 'assets/sounds/metronome1.ogg' : 'assets/sounds/metronome2.ogg', 0.4);
	}

	override function update(elapsed:Float) {
		super.update(elapsed);

		checkBpm();
		updatePlayback();
		handleKeys();
		handleWheel();
		updateScrub();

		updateStrum();
		updateLines();
		updateWaveform();
		updateMouse();
		updateStatus(elapsed);
	}

	function checkBpm() {
		if (chart.bpm == lastBpm && chart.offset == lastOffset)
			return;

		var offsetChanged:Bool = chart.offset != lastOffset;

		lastBpm = chart.bpm;
		lastOffset = chart.offset;
		Conductor.instance.updateBPM(chart.bpm);
		layout();
		if (offsetChanged)
			seekStep(curStep());
	}

	function setOffsetHere() {
		var music = FlxG.sound.music;
		if (music == null)
			return;

		chart.offset = Math.round(music.time);
		offsetInput.text = Std.string(chart.offset);
	}

	function updatePlayback() {
		if (!playing)
			return;

		var music = FlxG.sound.music;

		if (music == null || !music.playing) {
			playing = false;
			updateButtonLabels();
			return;
		}

		Conductor.instance.time = music.time - chart.offset;
		updateHitsounds();
	}

	function handleKeys() {
		if (FlxG.keys.pressed.CONTROL) {
			if (FlxG.keys.justPressed.S)
				saveChart();
			if (FlxG.keys.justPressed.O)
				loadChart();

			if (typing())
				return;

			if (FlxG.keys.justPressed.Z) {
				if (FlxG.keys.pressed.SHIFT)
					redo();
				else
					undo();
			}
			if (FlxG.keys.justPressed.Y)
				redo();

			return;
		}

		if (typing())
			return;

		if (FlxG.keys.justPressed.SPACE)
			togglePlay();
		if (FlxG.keys.justPressed.ESCAPE)
			FlxG.switchState(() -> new PlayState('', chart));
		if (FlxG.keys.justPressed.R)
			reloadAudio();
		if (FlxG.keys.justPressed.HOME)
			seekStep(0);
		if (FlxG.keys.justPressed.UP)
			seekStep(curStep() + 1);
		if (FlxG.keys.justPressed.DOWN)
			seekStep(curStep() - 1);
		if (FlxG.keys.justPressed.PAGEUP)
			seekStep(curStep() + 16);
		if (FlxG.keys.justPressed.PAGEDOWN)
			seekStep(curStep() - 16);

		for (lane in 0...Std.int(Math.min(laneCount, Constants.CHARTING_LANE_KEYS.length))) {
			if (FlxG.keys.anyJustPressed(Constants.CHARTING_LANE_KEYS[lane]))
				insertAtPlayhead(lane);
		}
	}

	function handleWheel() {
		if (FlxG.mouse.wheel == 0)
			return;

		if (FlxG.keys.pressed.CONTROL)
			setZoom(zoom + FlxG.mouse.wheel * 0.25);
		else
			seekStep(curStep() + FlxG.mouse.wheel * 4);
	}

	function updateScrub() {
		if (FlxG.mouse.justPressedMiddle) {
			scrubbing = true;
			scrubWasPlaying = playing;
			scrubStartY = FlxG.mouse.viewY;
			scrubStartTime = Conductor.instance.time;

			if (playing)
				togglePlay();
		}

		if (!scrubbing)
			return;

		if (FlxG.mouse.justReleasedMiddle) {
			scrubbing = false;

			if (scrubWasPlaying)
				togglePlay();
			return;
		}

		seekTime(scrubStartTime + (FlxG.mouse.viewY - scrubStartY) / spacing() * Conductor.instance.stepCrochet);
	}

	function updateStatus(elapsed:Float) {
		status.text = ''
			+ "-- song info --\n"
			+ 'id: ${chart.name}\n'
			+ 'display name: ${chart.displayName}\n'
			+ 'artist: ${chart.metadata.artist}\n'
			+ 'charter: ${chart.metadata.charter}\n'
			+ 'bpm: ${chart.bpm}\n\n'
			+ '-- editor --\n'
			+ '${Utils.formatTime(Conductor.instance.time)} / ${Utils.formatTime(FlxG.sound.music.length - chart.offset)}\n'
			+ 'beat ${Conductor.instance.beats} | step ${Conductor.instance.steps}\n'
			+ '';
		status.setPosition(FlxG.width - Constants.CHARTING_MENU_X - status.width, Constants.CHARTING_MENU_Y);
	}

	function layout() {
		updateGridSteps();
		updateWaveform(true);
		rebuildNotes();
	}

	function updateGridSteps() {
		var steps:Int = Constants.CHARTING_MIN_STEPS;

		if (FlxG.sound.music != null)
			steps = Math.ceil((FlxG.sound.music.length - chart.offset) / Conductor.instance.stepCrochet);

		// notes can go past the audio
		for (note in chart.notes) {
			var end:Float = note.time;

			if (note.holds != null) {
				for (hold in note.holds)
					end = Math.max(end, note.time + hold.time);
			}

			steps = Std.int(Math.max(steps, Math.ceil(end / Conductor.instance.stepCrochet)));
		}

		gridSteps = steps;
	}

	function updateStrum() {
		strum.y = Math.round(stepToY(timeToStep(Conductor.instance.time)) - strum.height / 2);
		FlxG.camera.scroll.y = strum.y - FlxG.height * 0.7;
	}

	function updateLines() {
		var top:Float = FlxG.camera.scroll.y;
		var first:Int = Std.int(Math.max(0, Math.floor((gridBottom() - top - FlxG.height) / spacing())));
		var last:Int = Std.int(Math.min(gridSteps, Math.ceil((gridBottom() - top) / spacing())));

		var used:Array<Int> = [0, 0, 0];

		for (step in first...last + 1) {
			var type:Int = step % 16 == 0 ? 2 : (step % 4 == 0 ? 1 : 0);
			var line:FlxSprite = getLine(type, used[type]);

			line.y = Math.round(stepToY(step) - line.height / 2);
			used[type]++;
		}

		for (type in 0...3)
			hideFrom(linePools[type], used[type]);
	}

	function getLine(type:Int, index:Int):FlxSprite {
		if (index >= linePools[type].length) {
			var line:FlxSprite = new FlxSprite(gridX);
			line.makeGraphic(Constants.CHARTING_GRID_WIDTH * laneCount, Constants.CHARTING_LINE_HEIGHTS[type], Constants.CHARTING_LINE_COLORS[type]);
			linePools[type].push(line);
			lines.add(line);
		}

		var line:FlxSprite = linePools[type][index];
		line.exists = true;
		return line;
	}

	function updateWaveform(force:Bool = false) {
		waveform.visible = FlxG.sound.music != null;
		if (!waveform.visible)
			return;

		var windowHeight:Float = FlxG.height * 3;
		var screenSteps:Float = FlxG.height / spacing();
		var chunk:Int = Std.int(Math.max(1, Math.floor(screenSteps / 2)));

		var centerY:Float = FlxG.camera.scroll.y + FlxG.height / 2;
		var centerStep:Float = (gridBottom() - centerY) / spacing();
		var bottom:Int = Std.int(Math.max(0, Math.floor((centerStep - screenSteps * 1.5) / chunk) * chunk));

		if (bottom == waveBottom && !force)
			return;

		waveBottom = bottom;

		waveform.waveformTime = bottom * Conductor.instance.stepCrochet + chart.offset;
		waveform.waveformDuration = windowHeight / spacing() * Conductor.instance.stepCrochet;
		waveform.y = stepToY(bottom) - windowHeight;
		waveform.generateWaveformBitmap();
	}

	function updateMouse() {
		var mouse = FlxG.mouse.getWorldPosition(FlxG.camera);

		hoverLane = Math.floor((mouse.x - gridX) / Constants.CHARTING_GRID_WIDTH);
		hoverStep = Math.round((gridBottom() - mouse.y) / spacing() / snap()) * snap();

		mouse.put();

		if (scrubbing)
			return;

		var onGrid:Bool = hoverLane >= 0 && hoverLane < laneCount && hoverStep >= 0 && hoverStep <= gridSteps;

		dummy.visible = onGrid;
		if (onGrid)
			dummy.setPosition(gridX + hoverLane * Constants.CHARTING_GRID_WIDTH, Math.round(stepToY(hoverStep) - Constants.CHARTING_NOTE_HEIGHT / 2));

		if (dragHold != null) {
			if (FlxG.mouse.justReleased) {
				dragHead = null;
				dragHold = null;
			} else if (onGrid)
				dragTo(hoverLane, hoverStep);

			return;
		}

		if (!onGrid)
			return;

		if (FlxG.mouse.justPressedRight)
			removeHold(hoverLane, hoverStep);

		if (!FlxG.mouse.justPressed)
			return;

		if (FlxG.keys.pressed.CONTROL) {
			toggleSelect(hoverLane, hoverStep);
			return;
		}

		var found:FoundHold = findHold(hoverLane, hoverStep);

		if (found == null) {
			selectedHold = null;
			toggleNote(hoverLane, hoverStep);
			return;
		}

		dragHead = found.head;
		dragHold = found.hold;
		dragChanged = false;

		selectedHold = found.hold;
		showEase(found.hold);
		rebuildNotes();
	}

	function findNote(lane:Int, step:Int):Int {
		var stepCrochet:Float = Conductor.instance.stepCrochet;

		for (i in 0...chart.notes.length) {
			var note:NoteData = chart.notes[i];

			if (note.lane == lane && Math.round(note.time / stepCrochet) == step)
				return i;
		}

		return -1;
	}

	function toggleNote(lane:Int, step:Int) {
		var index:Int = findNote(lane, step);

		commit();

		if (index >= 0) {
			selected.remove(chart.notes[index]);
			chart.notes.splice(index, 1);
		} else
			addNote(lane, step);

		rebuildNotes();
	}

	function toggleSelect(lane:Int, step:Int) {
		var index:Int = findNote(lane, step);
		if (index < 0)
			return;

		var data:NoteData = chart.notes[index];

		if (selected.contains(data)) {
			selected.remove(data);
			noteSprites[index].color = 0xFFFFFFFF;
		} else {
			selected.push(data);
			noteSprites[index].color = 0xFFFFFF00;
		}
	}

	function insertAtPlayhead(lane:Int) {
		var step:Int = Math.round(timeToStep(Conductor.instance.time) / snap()) * snap();
		step = Std.int(FlxMath.bound(step, 0, gridSteps));

		if (findNote(lane, step) >= 0)
			return;

		commit();
		addNote(lane, step);
		rebuildNotes();
	}

	function addNote(lane:Int, step:Int) {
		chart.notes.push({time: step * Conductor.instance.stepCrochet, lane: lane});
		chart.notes.sort(byTime);
	}

	function rebuildNotes() {
		var holdCount:Int = 0;

		for (i in 0...chart.notes.length) {
			var data:NoteData = chart.notes[i];

			var note:FlxSprite = getSprite(noteSprites, notes, i);
			note.setPosition(gridX + data.lane * Constants.CHARTING_GRID_WIDTH, noteY(data.time));
			note.color = selected.contains(data) ? 0xFFFFFF00 : 0xFFFFFFFF;

			if (data.holds == null)
				continue;

			var last:FlxSprite = note;

			for (hold in data.holds) {
				var point:FlxSprite = getSprite(holdSprites, holdNotes, holdCount);
				point.setPosition(gridX + hold.lane * Constants.CHARTING_GRID_WIDTH, noteY(data.time + hold.time));
				point.color = hold == selectedHold ? 0xFFFFFF00 : 0xFF999999;

				getCurve(holdCount).connect(last, point, Eases.get(hold.ease));

				last = point;
				holdCount++;
			}
		}

		hideFrom(noteSprites, chart.notes.length);
		hideFrom(holdSprites, holdCount);
		hideFrom(curvePool, holdCount);

		syncHitIndex();
	}

	function getSprite(pool:Array<FlxSprite>, group:FlxTypedGroup<FlxSprite>, index:Int):FlxSprite {
		if (index >= pool.length) {
			var sprite:FlxSprite = new FlxSprite();
			sprite.makeGraphic(Constants.CHARTING_GRID_WIDTH, Constants.CHARTING_NOTE_HEIGHT, 0xFFFFFFFF);
			pool.push(sprite);
			group.add(sprite);
		}

		var sprite:FlxSprite = pool[index];
		sprite.exists = true;
		return sprite;
	}

	function getCurve(index:Int):Curve {
		if (index >= curvePool.length) {
			var curve:Curve = new Curve();
			curve.samples = Constants.CHARTING_CURVE_SAMPLES;
			curvePool.push(curve);
			curves.add(curve);
		}

		var curve:Curve = curvePool[index];
		curve.exists = true;
		return curve;
	}

	function hideFrom<T:FlxSprite>(pool:Array<T>, from:Int) {
		for (i in from...pool.length)
			pool[i].exists = false;
	}

	function makeHolds() {
		if (selected.length < 2)
			return;

		// earliest note is the head
		var sorted:Array<NoteData> = selected.copy();
		sorted.sort(byTime);
		var head:NoteData = sorted.shift();

		commit();

		if (head.holds == null)
			head.holds = [];

		for (other in sorted) {
			var offset:Float = other.time - head.time;

			head.holds.push({time: offset, lane: other.lane, ease: 'linear'});

			if (other.holds != null) {
				for (hold in other.holds) {
					var moved:HoldPoint = copyHold(hold);
					moved.time += offset;
					head.holds.push(moved);
				}
			}

			chart.notes.remove(other);
		}

		head.holds.sort(byTime);

		selected = [];
		rebuildNotes();
	}

	function findHold(lane:Int, step:Int):FoundHold {
		var stepCrochet:Float = Conductor.instance.stepCrochet;

		for (note in chart.notes) {
			if (note.holds == null)
				continue;

			for (hold in note.holds) {
				if (hold.lane == lane && Math.round((note.time + hold.time) / stepCrochet) == step)
					return {head: note, hold: hold};
			}
		}

		return null;
	}

	function dragTo(lane:Int, step:Int) {
		var time:Float = step * Conductor.instance.stepCrochet - dragHead.time;

		if (time <= 0)
			return;

		for (other in dragHead.holds) {
			if (other != dragHold && Math.abs(other.time - time) < 1)
				return;
		}

		if (dragHold.lane == lane && Math.abs(dragHold.time - time) < 0.001)
			return;

		// one undo state per drag
		if (!dragChanged) {
			commit();
			dragChanged = true;
		}

		dragHold.lane = lane;
		dragHold.time = time;
		dragHead.holds.sort(byTime);

		rebuildNotes();
	}

	function removeHold(lane:Int, step:Int) {
		var found:FoundHold = findHold(lane, step);
		if (found == null)
			return;

		commit();

		found.head.holds.remove(found.hold);

		if (found.hold == selectedHold)
			selectedHold = null;
		if (found.head.holds.length == 0)
			Reflect.deleteField(found.head, 'holds');

		rebuildNotes();
	}

	function setEase() {
		if (selectedHold == null)
			return;

		var name:String = easeDropDown.selectedLabel;
		if (name == null || name == "")
			return;
		if ((selectedHold.ease ?? 'linear') == name)
			return;

		commit();

		selectedHold.ease = name;
		rebuildNotes();
	}

	function showEase(hold:HoldPoint)
		easeDropDown.selectedLabel = hold.ease ?? 'linear';

	function copyNote(note:NoteData):NoteData {
		var copy:NoteData = {time: note.time, lane: note.lane};

		if (note.holds != null)
			copy.holds = [for (hold in note.holds) copyHold(hold)];

		return copy;
	}

	function copyHold(hold:HoldPoint):HoldPoint {
		var copy:HoldPoint = {time: hold.time, lane: hold.lane};

		if (hold.ease != null)
			copy.ease = hold.ease;

		return copy;
	}

	function snapshot():Array<Dynamic>
		return [for (note in chart.notes) copyNote(note)];

	function clearSelection() {
		selected = [];
		selectedHold = null;
		dragHead = null;
		dragHold = null;
	}

	function restore(state:Array<Dynamic>) {
		clearSelection();

		chart.notes = [for (note in state) copyNote(note)];
		rebuildNotes();
	}

	function commit() {
		undoStack.push(snapshot());

		if (undoStack.length > Constants.CHARTING_MAX_UNDO)
			undoStack.shift();

		redoStack = [];
	}

	function undo() {
		if (undoStack.length == 0)
			return;

		redoStack.push(snapshot());
		restore(undoStack.pop());
	}

	function redo() {
		if (redoStack.length == 0)
			return;

		undoStack.push(snapshot());
		restore(redoStack.pop());
	}

	function seekStep(step:Int)
		seekTime(step * Conductor.instance.stepCrochet);

	function seekTime(time:Float) {
		time = FlxMath.bound(time, 0, gridSteps * Conductor.instance.stepCrochet);
		var music = FlxG.sound.music;

		Conductor.instance.time = time;

		if (music != null) {
			music.pause();
			music.time = Math.min(time + chart.offset, music.length);

			if (playing)
				music.play();
		}

		syncHitIndex();
	}

	function syncHitIndex() {
		var time:Float = Conductor.instance.time;

		nextHit = 0;
		while (nextHit < chart.notes.length && chart.notes[nextHit].time < time - 1)
			nextHit++;
	}

	function updateHitsounds() {
		var time:Float = Conductor.instance.time;
		var hit:Bool = false;

		while (nextHit < chart.notes.length && chart.notes[nextHit].time <= time) {
			hit = true;
			nextHit++;
		}

		if (hit && hitsounds)
			FlxG.sound.play('assets/sounds/hitsound.ogg', 0.7);
	}

	function saveChart()
		fileReference.save(haxe.Json.stringify(chart, null, "\t"), chart.name + '.json');

	function loadChart() {
		fileReference.addEventListener(Event.SELECT, onFileSelected);
		fileReference.browse([new FileFilter("Chart files", "*.json")]);
	}

	function onFileSelected(_) {
		fileReference.removeEventListener(Event.SELECT, onFileSelected);
		fileReference.addEventListener(Event.COMPLETE, onFileLoaded);
		fileReference.load();
	}

	function onFileLoaded(_) {
		fileReference.removeEventListener(Event.COMPLETE, onFileLoaded);

		var raw = haxe.Json.parse(fileReference.data.toString());

		chart = {
			name: raw?.name ?? "",
			displayName: raw?.displayName ?? "",
			metadata: {
				artist: raw?.metadata?.artist ?? "",
				charter: raw?.metadata?.charter ?? ""
			},
			offset: raw?.offset ?? 0,
			bpm: raw?.bpm ?? 120,
			scrollSpeed: raw?.scrollSpeed ?? 1,
			notes: [for (note in (raw?.notes ?? [])) loadNote(note)]
		};

		chart.notes.sort(byTime);

		undoStack = [];
		redoStack = [];
		clearSelection();

		nameInput.text = chart.name;
		titleInput.text = chart.displayName;
		bpmInput.text = Std.string(chart.bpm);
		offsetInput.text = Std.string(chart.offset);
		scrollInput.text = Std.string(chart.scrollSpeed);

		lastBpm = chart.bpm;
		lastOffset = chart.offset;
		Conductor.instance.updateBPM(chart.bpm);

		reloadAudio();
	}

	function loadNote(raw:Dynamic):NoteData {
		var data:NoteData = {time: raw.time, lane: raw.lane};

		if (raw.holds != null)
			data.holds = [for (hold in (raw.holds : Array<Dynamic>)) copyHold(hold)];

		return data;
	}

	function reloadAudio() {
		playing = false;
		updateButtonLabels();

		FlxG.sound.music?.stop();

		try {
			FlxG.sound.playMusic(Sound.fromFile('assets/data/${chart.name}/audio.ogg'), null, 0.7);
			FlxG.sound.music.pause();

			waveform.loadDataFromFlxSound(FlxG.sound.music);
		} catch (e) {
			FlxG.sound.music = null;
		}

		layout();
		seekStep(0);
	}
}