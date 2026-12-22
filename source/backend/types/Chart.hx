package backend.types;

import haxe.Json;
import objects.play.Note.NoteData;
import sys.io.File;

typedef ChartMetadata = {
	var artist:String;
	var charter:String;
}

@:structInit
class Chart {
	public var name:String;
	public var displayName:String;
	public var metadata:ChartMetadata;

	public var offset:Float = 0;
	public var bpm:Float;
	public var scrollSpeed:Float;
	public var notes:Array<NoteData>;

	public static function create():Chart {
		return {
			name: "new-chart",
			displayName: "New Chart",
			metadata: {
				artist: '',
				charter: ''
			},
			offset: 0,
			bpm: 120,
			scrollSpeed: 1,
			notes: []
		};
	}

	public static function load(songId:String):Chart {
		return _load(Paths.song(songId) + "/chart.json", songId);
	}

	public static function loadFile(filePath:String):Chart {
		return _load(filePath);
	}

	public static function fromJson(data:String):Chart {
		var parsed:Dynamic = Json.parse(data);
		var nt:Array<Dynamic> = parsed?.notes ?? [];

		return {
			name: parsed?.name ?? "song-id",
			displayName: parsed?.displayName ?? "Song Name",
			metadata: {
				artist: parsed?.metadata?.artist ?? "Unknown Artist",
				charter: parsed?.metadata?.charter ?? "Unknown Charter"
			},
			offset: parsed?.offset ?? 0,
			bpm: parsed?.bpm ?? 120,
			scrollSpeed: parsed?.scrollSpeed ?? 1,
			notes: [
				for (note in nt)
					{
						time: note.time,
						lane: note.lane,
						holds: note.holds
					}
			]
		};
	}

	static function _load(path:String, fallbackName:String = "song-id"):Chart {
		var chart:Chart = fromJson(File.getContent(path));

		if (chart.name == "song-id")
			chart.name = fallbackName;

		return chart;
	}
}
