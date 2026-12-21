package states;

import backend.Assets;
import backend.Paths;
import backend.plugins.StateManager;
import backend.utils.Callbacks;
import backend.utils.UIUtils;
import backend.utils.Utils;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.addons.ui.FlxUIButton;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import objects.Checkerboard;
import objects.ui.UIWrapper;

class SongSelectState extends FlxState {
	public static var lastSelectedSong:String;

	var checkerboardBg:Checkerboard;
	var background:FlxSprite;
	var songs:Array<Song> = [];
	var songItems:Array<SongItem> = [];
	var preview:SongPreviewContainer;

	var selected:SongItem;

	var tipText:FlxText;

	var noSongsUi:UIWrapper;

	override public function create() {
		super.create();

		Utils.mouseLock(false);

		songs = Paths.getAvailableSongs();

		checkerboardBg = new Checkerboard();
		add(checkerboardBg);

		background = new FlxSprite().makeGraphic(FlxG.width, FlxG.height);
		background.alpha = 0.4;
		background.visible = false;
		add(background);

		for (index => song in songs) {
			var item:SongItem = new SongItem(40, 60 + (100 * index), song);
			add(item);
			songItems.push(item);

			Callbacks.onClick(item, () -> select(item, song));
		}

		preview = new SongPreviewContainer(FlxG.width - 360, 60);
		preview.visible = false;
		add(preview);

		tipText = new FlxText(20, 0, -1, 'hi', 8);
		tipText.y = FlxG.height - tipText.height - 20;
		add(tipText);

		if (songs.length == 0) {
			var noSongText:FlxText = new FlxText(0, 0, -1, "No songs found, head to Browse menu to download songs.", 14);
			var noSongButton:FlxUIButton = UIUtils.makeButton(100, "Browse songs", () -> StateManager.switchTo(() -> new BrowseState()));
			noSongsUi = new UIWrapper();
			noSongsUi.column(0, 10, {hAlign: CENTER}, () -> {
				noSongsUi.item(noSongText);
				noSongsUi.item(noSongButton);
			});
			noSongsUi.screenCenter();
			add(noSongsUi);
		}

		if (lastSelectedSong != null) {
			for (item in songItems) {
				if (item.song.chart.name == lastSelectedSong) {
					select(item, item.song);
					break;
				}
			}
		}
	}

	override public function update(elapsed:Float) {
		super.update(elapsed);

		tipText.text = selected == null ? "Select a song to preview." : 'Previewing: ${selected.song.chart.displayName} - Press again to play.';
		checkerboardBg.visible = selected == null;

		if (FlxG.keys.justPressed.ESCAPE)
			StateManager.switchTo(() -> new MenuState());

		if (FlxG.keys.justPressed.ONE)
			FlxG.switchState(() -> new TestState());
	}

	function select(item:SongItem, song:Song) {
		if (selected == item) {
			FlxG.sound.music.stop();
			StateManager.switchTo(() -> new PlayState(song.chart.name));
			return;
		}

		if (selected != null)
			selected.setSelected(false);

		selected = item;
		selected.setSelected(true);
		lastSelectedSong = song.chart.name;

		var songId = song.path.split('/')[1];
		FlxG.sound.playMusic(Assets.song(songId));

		preview.visible = true;
		preview.loadSong(song);

		background.visible = false;

		var backgroundPath:String = song.path + "/background.png";
		if (Paths.isValidFile(backgroundPath)) {
			background.visible = true;
			background.loadGraphic(Assets.externalImage(backgroundPath));

			background.setGraphicSize(FlxG.width, FlxG.height);
			background.updateHitbox();
			background.screenCenter();
		}
	}
}

class SongItem extends FlxSpriteGroup {
	var bg:FlxSprite;
	var ui:UIWrapper;

	var playIndicator:FlxSpriteGroup;
	var playBg:FlxSprite;
	var playIcon:FlxSprite;
	var iconScale:Float;

	var largeImage:FlxSprite;
	var nameText:FlxText;
	var artistText:FlxText;

	var progress:Float = 0;
	var tween:FlxTween;

	public var song:Song;

	public function new(x:Float, y:Float, song:Song) {
		super(x, y);

		this.song = song;

		largeImage = new FlxSprite().loadGraphic(Assets.externalImage(song.iconPath) ?? Assets.image('placeholder-song'));
		largeImage.setGraphicSize(80);
		largeImage.updateHitbox();
		nameText = new FlxText(0, 0, -1, song.chart.displayName, 14);
		artistText = new FlxText(0, 0, -1, song.chart?.metadata?.artist ?? "", 10);
		artistText.color = FlxColor.GRAY;

		playBg = new FlxSprite().makeGraphic(16, 1);
		playBg.color = 0xFF80D0FF;
		playIcon = new FlxSprite().loadGraphic(Assets.image('icons/play'));
		playIcon.setGraphicSize(12);
		playIcon.updateHitbox();
		iconScale = playIcon.scale.x;

		playIndicator = new FlxSpriteGroup();
		playIndicator.add(playBg);
		playIndicator.add(playIcon);

		ui = new UIWrapper();
		ui.row(0, 0, () -> {
			ui.item(playIndicator);
			ui.row(10, 5, {vAlign: CENTER}, () -> {
				ui.item(largeImage);
				ui.column(6, () -> {
					ui.item(nameText);
					ui.item(artistText);
				});
			});
		});

		bg = new FlxSprite().makeGraphic(Std.int(ui.width - 16), Std.int(ui.height));
		bg.alpha = 0.08;

		playBg.makeGraphic(16, Std.int(bg.height));
		playIcon.y = playBg.y + (playBg.height - playIcon.height) / 2;

		add(bg);
		add(ui);

		setProgress(0);
	}

	override function update(elapsed:Float) {
		super.update(elapsed);
		bg.alpha = FlxG.mouse.overlaps(this) ? 0.16 : 0.08;
	}

	public function setSelected(value:Bool) {
		if (tween != null)
			tween.cancel();

		tween = FlxTween.num(progress, value ? 1 : 0, 0.2, {ease: FlxEase.quadOut}, setProgress);
	}

	function setProgress(value:Float) {
		progress = value;

		playBg.scale.x = value;
		playBg.updateHitbox();

		playIcon.scale.x = iconScale * value;
		playIcon.updateHitbox();
		playIcon.x = playBg.x + (playBg.width - playIcon.width) / 2;

		playIndicator.visible = value > 0;

		ui.refresh();
		bg.x = x + playBg.width;
	}

	override function destroy() {
		if (tween != null)
			tween.cancel();

		super.destroy();
	}
}

class SongPreviewContainer extends FlxSpriteGroup {
	var bg:FlxSprite;
	var banner:FlxSprite;
	var icon:FlxSprite;
	var ui:UIWrapper;

	var nameText:FlxText;
	var artistText:FlxText;
	var statsText:FlxText;

	public function new(x:Float, y:Float) {
		super(x, y);

		bg = new FlxSprite().makeGraphic(320, Std.int(FlxG.height * 0.7), FlxColor.BLACK);
		bg.alpha = 0.7;
		add(bg);

		banner = new FlxSprite().makeGraphic(320, 150, 0xFF303030);
		add(banner);

		icon = new FlxSprite().makeGraphic(96, 96, 0xFF505050);

		nameText = new FlxText(0, 0, 296, "", 18);
		artistText = new FlxText(0, 0, 296, "", 10);
		artistText.color = FlxColor.GRAY;

		statsText = new FlxText(0, 0, 296, "", 10);
		statsText.color = FlxColor.GRAY;

		ui = new UIWrapper();
		ui.x = 12;
		ui.y = 110;

		ui.column(8, () -> {
			ui.item(icon);
			ui.item(nameText);
			ui.item(artistText);
			ui.item(statsText);
		});

		add(ui);
	}

	public function loadSong(song:Song) {
		var backgroundPath:String = song.path + "/background.png";

		banner.clipRect = null;

		if (Paths.isValidFile(backgroundPath)) {
			banner.loadGraphic(Assets.externalImage(backgroundPath));

			var sourceWidth:Float = banner.frameWidth;
			var sourceHeight:Float = banner.frameHeight;

			var scale:Float = Math.max(320 / sourceWidth, 150 / sourceHeight);

			var cropWidth:Float = 320 / scale;
			var cropHeight:Float = 150 / scale;

			var cropX:Float = (sourceWidth - cropWidth) / 2;
			var cropY:Float = (sourceHeight - cropHeight) / 2;

			banner.clipRect = new FlxRect(cropX, cropY, cropWidth, cropHeight);

			banner.scale.set(scale, scale);
			banner.updateHitbox();
		} else {
			banner.makeGraphic(320, 150, 0xFF303030);
		}

		icon.loadGraphic(Assets.externalImage(song.iconPath) ?? Assets.image('placeholder-song'));
		icon.setGraphicSize(96);
		icon.updateHitbox();

		nameText.text = song.chart.displayName;
		artistText.text = song.chart?.metadata?.artist ?? "";
		statsText.text = '${song.chart.bpm} BPM - ${song.chart.notes.length} notes';

		ui.refresh();
	}
}
