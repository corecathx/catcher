package objects;

import flixel.FlxSprite;
import flixel.math.FlxMath;
import flixel.util.FlxColor;
import haxe.io.Bytes;
import lime.graphics.Image;
import lime.graphics.PixelFormat;
import openfl.geom.Rectangle;
import openfl.utils.ByteArray;
import sys.io.Process;
import sys.thread.Deque;
import sys.thread.Mutex;
import sys.thread.Thread;

enum VideoSize {
	FIT;
	STRETCH;
}

typedef VideoInfo = {
	w:Int,
	h:Int,
	fps:Float,
	length:Float
}

class Video extends FlxSprite {
	public static var ffmpegPath:String = 'ffmpeg';
	public static var ffprobePath:String = 'ffprobe';

	public static var scaleFlags:String = 'fast_bilinear';

	public var loop:Bool = false;
	public var loaded:Bool = false;
	public var playing:Bool = false;
	public var paused:Bool = false;
	public var fps:Float = 30;
	public var playbackRate(default, set):Float = 1;

	public var fileFound(default, null):Bool = false;
	public var ready(get, never):Bool;

	public var length(default, null):Float = 0;
	public var time(get, never):Float;

	public var progress(get, never):Float;

	public var onLoaded:Void->Void;
	public var onComplete:Void->Void;

	var filePath:String;
	var sourceWidth:Int;
	var sourceHeight:Int;
	var videoWidth:Int;
	var videoHeight:Int;
	var frameSize:Int;
	var frameTime:Float = 1 / 30;
	var rect:Rectangle;

	var sizeMode:VideoSize = FIT;
	var letterbox:Bool = false;

	var directCopy:Bool = false;
	var pixFormat:String = 'bgra';
	var image:Image;
	var imageBytes:Bytes;

	var preloadAmount:Int;
	var bufferAmount:Int;

	var process:Process;
	var lock:Mutex = new Mutex();
	var running:Bool = false;
	var readyFrames:Deque<Bytes>;
	var freeFrames:Deque<Bytes>;
	var framesRead:Int = 0;
	var ended:Bool = false;
	var stopReading:Bool = false;
	var sessionId:Int = 0;

	var timer:Float = 0;
	var framesPlayed:Int = 0;
	var startTime:Float = 0;
	var announceLoad:Bool = false;

	public function load(path:String, preload:Int = 8, buffer:Int = 16, ?w:Int, ?h:Int, size:VideoSize = FIT):Video {
		killProcess();
		loaded = false;
		fileFound = false;
		playing = false;
		paused = false;
		sizeMode = size;

		filePath = path;
		bufferAmount = Std.int(Math.max(2, buffer));
		preloadAmount = Std.int(Math.min(preload, bufferAmount));

		var info:VideoInfo = getInfo(path);
		if (info == null) {
			trace('couldn\'t read video: $path');
			return this;
		}
		fileFound = true;

		fps = info.fps;
		if (Math.isNaN(fps) || fps <= 0)
			fps = 30;
		frameTime = 1 / fps;
		length = info.length;

		sourceWidth = info.w;
		sourceHeight = info.h;
		videoWidth = w ?? (h != null ? Math.round(h * info.w / info.h) : info.w);
		videoHeight = h ?? (w != null ? Math.round(w * info.h / info.w) : info.h);

		letterbox = sizeMode == FIT && w != null && h != null;

		frameSize = videoWidth * videoHeight * 4;
		rect = new Rectangle(0, 0, videoWidth, videoHeight);
		makeGraphic(videoWidth, videoHeight, FlxColor.BLACK, true);
		setupCopy();

		resetTime();
		announceLoad = true;

		startProcess();
		return this;
	}

	public function play() {
		playing = true;
		paused = false;
	}

	public function pause()
		paused = true;

	public function stop() {
		playing = false;
		loaded = false;
		killProcess();
		resetTime();
	}

	public function seek(ms:Float) {
		if (filePath == null || rect == null)
			return;

		killProcess();

		startTime = length > 0 ? FlxMath.bound(ms, 0, length) : Math.max(0, ms);
		framesPlayed = 0;
		timer = 0;
		loaded = false;

		startProcess();
	}

	override function update(elapsed:Float) {
		super.update(elapsed);

		if (!running)
			return;

		if (!loaded) {
			if (framesRead < preloadAmount && !ended)
				return;

			loaded = true;

			if (announceLoad) {
				announceLoad = false;
				if (onLoaded != null)
					onLoaded();
			}
			return;
		}

		if (!playing || paused)
			return;

		timer += elapsed * playbackRate;
		var newest:Bytes = null;

		while (timer >= frameTime) {
			var wasEnded:Bool = ended;
			var frame:Bytes = readyFrames.pop(false);

			if (frame == null) {
				if (wasEnded) {
					if (newest != null)
						updateFrame(newest);
					videoEnded();
					return;
				}

				timer = frameTime;
				break;
			}

			timer -= frameTime;
			framesPlayed++;

			if (newest != null)
				freeFrames.add(newest);

			newest = frame;
		}

		if (newest != null)
			updateFrame(newest);
	}

	function setupCopy() {
		directCopy = false;
		pixFormat = 'bgra';
		image = pixels.image;
		imageBytes = null;

		if (image == null || image.buffer == null || image.buffer.data == null)
			return;
		if (image.buffer.data.length != frameSize)
			return;

		var format:PixelFormat = image.format;
		if (format != PixelFormat.BGRA32 && format != PixelFormat.RGBA32)
			return;

		directCopy = true;
		imageBytes = image.buffer.data.buffer;
		if (format == PixelFormat.RGBA32)
			pixFormat = 'rgba';
	}

	function updateFrame(bytes:Bytes) {
		if (directCopy) {
			imageBytes.blit(0, bytes, 0, frameSize);
			image.version++;
			image.dirty = true;
		} else {
			var data:ByteArray = ByteArray.fromBytes(bytes);
			data.position = 0;
			pixels.setPixels(rect, data);
		}

		dirty = true;
		freeFrames.add(bytes);
	}

	function videoEnded() {
		if (!loop) {
			playing = false;
			if (onComplete != null)
				onComplete();
			return;
		}

		killProcess();
		resetTime();
		loaded = false;
		startProcess();
	}

	function resetTime() {
		timer = 0;
		framesPlayed = 0;
		startTime = 0;
	}

	function startProcess() {
		sessionId++;
		var id:Int = sessionId;

		running = true;
		stopReading = false;
		ended = false;
		framesRead = 0;

		readyFrames = new Deque<Bytes>();
		freeFrames = new Deque<Bytes>();

		var args:Array<String> = ['-loglevel', 'quiet', '-nostdin'];

		if (startTime > 0)
			args = args.concat(['-ss', Std.string(startTime / 1000)]);

		args = args.concat(['-i', filePath, '-an', '-sn', '-dn']);

		if (videoWidth != sourceWidth || videoHeight != sourceHeight) {
			var filter:String = letterbox ? 'scale=$videoWidth:$videoHeight:force_original_aspect_ratio=decrease:flags=$scaleFlags,pad=$videoWidth:$videoHeight:(ow-iw)/2:(oh-ih)/2:black' : 'scale=$videoWidth:$videoHeight:flags=$scaleFlags';

			args = args.concat(['-vf', filter]);
		}

		args = args.concat(['-sws_flags', scaleFlags, '-f', 'rawvideo', '-pix_fmt', pixFormat, '-']);

		var queue:Deque<Bytes> = readyFrames;
		var free:Deque<Bytes> = freeFrames;
		var size:Int = frameSize;
		var amount:Int = bufferAmount;
		var path:String = ffmpegPath;

		Thread.create(() -> {
			var proc:Process = null;
			try {
				proc = new Process(path, args);
			} catch (e) {}

			if (proc == null) {
				if (id == sessionId)
					ended = true;
				return;
			}

			lock.acquire();
			if (id != sessionId) {
				lock.release();
				closeProcess(proc);
				return;
			}
			process = proc;
			lock.release();

			var allocated:Int = 0;

			try {
				while (id == sessionId && !stopReading) {
					var buf:Bytes = free.pop(false);

					if (buf == null) {
						if (allocated < amount) {
							buf = Bytes.alloc(size);
							allocated++;
						} else
							buf = free.pop(true);
					}

					if (id != sessionId || stopReading)
						break;

					proc.stdout.readFullBytes(buf, 0, size);

					if (id != sessionId)
						break;

					queue.add(buf);
					framesRead++;
				}
			} catch (e) {}

			if (id == sessionId)
				ended = true;
		});
	}

	function killProcess() {
		if (!running)
			return;

		running = false;

		lock.acquire();
		sessionId++;
		stopReading = true;
		var p:Process = process;
		process = null;
		lock.release();

		freeFrames.add(Bytes.alloc(0));

		if (p != null)
			Thread.create(() -> closeProcess(p));
	}

	static function closeProcess(p:Process) {
		try {
			p.kill();
			p.close();
		} catch (e) {}
	}

	function getInfo(path:String):VideoInfo {
		try {
			var p:Process = new Process(ffprobePath, [
				'-v',
				'error',
				'-select_streams',
				'v:0',
				'-show_entries',
				'stream=width,height,r_frame_rate:format=duration',
				'-of',
				'csv=p=0',
				path
			]);
			var output:String = StringTools.trim(p.stdout.readAll().toString());
			var code:Int = p.exitCode();
			p.close();

			if (code != 0 || output == "")
				return null;

			var lines:Array<String> = output.split('\n');
			var parts:Array<String> = StringTools.trim(lines[0]).split(',');
			var rate:Array<String> = parts[2].split('/');

			var fps:Float = Std.parseFloat(rate[0]);
			if (rate.length == 2)
				fps /= Std.parseFloat(rate[1]);

			var length:Float = lines.length > 1 ? Std.parseFloat(StringTools.trim(lines[1])) * 1000 : 0;
			if (Math.isNaN(length))
				length = 0;

			return {
				w: Std.parseInt(parts[0]),
				h: Std.parseInt(parts[1]),
				fps: fps,
				length: length
			};
		} catch (e)
			return null;
	}

	function get_ready():Bool
		return fileFound && loaded;

	function get_time():Float {
		var t:Float = startTime + (framesPlayed * frameTime + timer) * 1000;
		return length > 0 ? Math.min(t, length) : t;
	}

	function get_progress():Float
		return length > 0 ? time / length : 0;

	function set_playbackRate(value:Float):Float
		return playbackRate = Math.max(0, value);

	override function destroy() {
		killProcess();
		onLoaded = null;
		onComplete = null;
		image = null;
		imageBytes = null;
		super.destroy();
	}
}