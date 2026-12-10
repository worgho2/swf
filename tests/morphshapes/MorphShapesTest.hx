import haxe.Json;
import openfl.display.MovieClip;
import openfl.utils.ByteArray;
import swf.SWFRoot;
import swf.exporters.AnimateLibraryExporter;
import swf.exporters.ShapeCommandExporter;
import swf.exporters.animate.AnimateLibrary;
import swf.exporters.animate.AnimateMorphShape;
import swf.exporters.animate.AnimateSpriteSymbol;
import swf.exporters.animate.AnimateSymbol;
import swf.tags.TagDefineMorphShape;

/**
	Morph shapes (DefineMorphShape, DefineMorphShape2), which the Animate
	exporter left out (the DDTank art has them as the masks of progress bars
	and in the loading screen's minigame), and the masks of the Animate
	timeline, against fixtures/morph.swf
	(fixtures/morph.xml, written by JPEXS: fixtures/build.sh).

	Neko, without lime's CFFI (the fixture is uncompressed):
		cd tests/morphshapes && haxe build.hxml && neko morphshapes-test.n
**/
@:access(swf.exporters.animate.AnimateLibrary)
@:access(swf.exporters.animate.AnimateSymbol)
@:access(openfl.display.DisplayObject)
class MorphShapesTest
{
	static var failures = 0;
	static var checks = 0;

	static function main()
	{
		var swf = new SWFRoot(ByteArray.fromBytes(sys.io.File.getBytes("fixtures/morph.swf")));

		// 1. The shape at a ratio, as the Flash Player (and Ruffle's
		// morph_shape.rs) interpolates it: every point between its start and
		// its end place, fill and line styles too (colors truncated per
		// channel). The fill path of a fillStyle0 runs backwards.
		var bar:TagDefineMorphShape = cast swf.getCharacter(2);
		equals("ratio 0 is the start shape",
			"fill 0000ff 255|move 0 0|line 0 20|line 20 20|line 20 0|line 0 0|end|line style 0 000000 0|move 0 0|line 20 0|line 20 20|line 0 20|line 0 0",
			shape(bar, 0));
		equals("ratio 32768 is half way, the colors too",
			"fill 7f007f 191|move 0 0|line 0 20|line 110 20|line 110 0|line 0 0|end|line style 1 000000 127|move 0 0|line 110 0|line 110 20|line 0 20|line 0 0",
			shape(bar, 32768));
		equals("ratio 65535 is the end shape",
			"fill ff0000 128|move 0 0|line 0 20|line 200 20|line 200 0|line 0 0|end|line style 2 000000 255|move 0 0|line 200 0|line 200 20|line 0 20|line 0 0",
			shape(bar, 65535));
		// A straight edge whose other end is a curve is the curve whose
		// control point is its middle; the line widens (DefineMorphShape2).
		var swap:TagDefineMorphShape = cast swf.getCharacter(3);
		equals("DefineMorphShape2 at 0",
			"fill 00ff00 255|move 0 0|curve 10 5 20 10|curve 10 0 0 0|end|line style 1 000000 255|move 0 0|curve 10 0 20 10|curve 10 5 0 0",
			shape(swap, 0));
		equals("DefineMorphShape2 at 16384",
			"fill 00ff00 255|move 0 0|curve 10 6.25 20 10|curve 10 1.25 0 0|end|line style 1.5 000000 255|move 0 0|curve 10 1.25 20 10|curve 10 6.25 0 0",
			shape(swap, 16384));
		equals("DefineMorphShape2 at 65535",
			"fill 00ff00 255|move 0 0|curve 10 10 20 10|curve 10 5 0 0|end|line style 3 000000 255|move 0 0|curve 10 5 20 10|curve 10 10 0 0",
			shape(swap, 65535));

		// 2. The exporter writes a morph shape (type 7) with the shape at every
		// ratio the timelines place it at, and the ratio of each PlaceObject
		// in its frame object: placed without one (none written, 0), then by
		// PlaceObject2 that only carry a ratio. A PlaceObject2 that places the
		// same character again with only a ratio is a change too (3 at 49152;
		// it used to be dropped).
		var json:Dynamic = Json.parse(new AnimateLibraryExporter(swf, null).json);
		var symbols:Array<Dynamic> = json.symbols;
		var byId = new Map<Int, Dynamic>();
		for (symbol in symbols) if (symbol.id != null) byId.set(symbol.id, symbol);
		equals("morph shape symbol", 7, byId.get(2).type);
		equals("its ratios", "0,32768,65535", (byId.get(2).ratios:Array<Int>).join(","));
		equals("a shape per ratio", 3, (byId.get(2).shapes:Array<Dynamic>).length);
		equals("DefineMorphShape2 too", "7 16384,49152", byId.get(3).type + " " + (byId.get(3).ratios:Array<Int>).join(","));
		equals("frame objects",
			"1: create 2 clip 2 ratio null, create 1 clip 0 ratio null, create 3 clip 0 ratio 16384|2: update 2 ratio 32768|3: update 2 ratio 65535, update 3 ratio 49152",
			[for (i in 0...3) (i + 1) + ": " + [for (o in (byId.get(4).frames[i].objects:Array<Dynamic>)) frameObject(o)].join(", ")].join("|"));

		// 3. At runtime the morph shape is an AnimateMorphShape whose ratio the
		// timeline sets frame by frame, forward and when it goes back to the
		// frame that placed it; as a mask it clips the bar.
		var library = new AnimateLibrary("morph", "morph");
		library.symbols = new Map();
		library.frameRate = 25;
		for (data in symbols)
		{
			var symbol:AnimateSymbol = switch (data.type)
			{
				case 4: library.__parseShape(data);
				case 5: library.__parseSprite(data);
				case 7: library.__parseMorphShape(data);
				default: null;
			}
			if (symbol != null && data.id != null) library.symbols.set(symbol.id, symbol);
		}
		var clip:MovieClip = cast cast(library.symbols.get(4), AnimateSpriteSymbol).__createObject(library);
		var seen = [];
		for (frame in [1, 2, 3, 1])
		{
			clip.gotoAndStop(frame);
			var mask:AnimateMorphShape = cast clip.getChildAt(0);
			var swapped:AnimateMorphShape = cast clip.getChildAt(2);
			seen.push(frame + ": " + mask.ratio + " " + Math.round(mask.width) + " " + swapped.ratio + (clip.getChildAt(1).clippingLayer == mask ? " masks" : ""));
		}
		equals("ratio and width by frame", "1: 0 20 16384 masks|2: 32768 113 16384 masks|3: 65535 203 49152 masks|1: 0 20 16384 masks", seen.join("|"));

		// 4. A clip layer is never drawn, also in a frame where no object is in
		// its depths yet (the mask of the loading screen's minigame,
		// asset.hamster.BoguAsset, is alone in the frame it stops at): OpenFL
		// draws a mask no object uses.
		var alone:MovieClip = cast cast(library.symbols.get(5), AnimateSpriteSymbol).__createObject(library);
		var masks = [];
		for (frame in [1, 2, 1])
		{
			alone.gotoAndStop(frame);
			var mask = alone.getChildAt(0);
			masks.push(frame + ": " + alone.numChildren + (mask.__isMask ? " hidden" : " drawn")
				+ (alone.numChildren > 1 && alone.getChildAt(1).clippingLayer == mask ? " masks" : ""));
		}
		equals("a mask alone is not drawn", "1: 1 hidden|2: 2 hidden masks|1: 1 hidden", masks.join("|"));

		// 5. A font bound to a class keeps the class name, as a bitmap or a
		// sprite does: ApplicationDomain.getDefinition finds it by that name
		// (the font of the DDTank game over, game.crazyTank.view.ExpViewFont1,
		// passed to Font.registerFont).
		var font = library.__parseFont({id: 9, className: "game.crazyTank.view.ExpViewFont1", name: "Cooper Std Black",
			advances: [], ascent: 0, bold: false, codes: [], descent: 0, italic: false, leading: 0});
		equals("a font keeps its class name", "game.crazyTank.view.ExpViewFont1", font.className);

		Sys.println('$checks checks, $failures failed');
		Sys.exit(failures == 0 ? 0 : 1);
	}

	static function shape(tag:TagDefineMorphShape, ratio:Int):String
	{
		var handler = new ShapeCommandExporter(null);
		tag.getShape(ratio).export(handler);
		var out = [];
		for (command in handler.commands)
		{
			switch (command)
			{
				case BeginFill(color, alpha):
					out.push("fill " + StringTools.hex(color, 6).toLowerCase() + " " + Math.round(alpha * 255));
				case EndFill:
					out.push("end");
				case LineStyle(thickness, color, alpha, _, _, _, _, _):
					if (thickness != null) out.push("line style " + thickness + " " + StringTools.hex(color, 6).toLowerCase() + " " + Math.round(alpha * 255));
				case MoveTo(x, y):
					out.push("move " + x + " " + y);
				case LineTo(x, y):
					out.push("line " + x + " " + y);
				case CurveTo(cx, cy, x, y):
					out.push("curve " + cx + " " + cy + " " + x + " " + y);
				default:
					out.push(Std.string(command));
			}
		}
		return out.join("|");
	}

	static function frameObject(o:Dynamic):String
	{
		var type = o.type == 0 ? "create" : (o.type == 1 ? "update" : "destroy");
		return type + " " + o.symbol + (o.type == 0 ? " clip " + o.clipDepth : "") + " ratio " + o.ratio;
	}

	static function equals(what:String, want:Dynamic, got:Dynamic)
	{
		checks++;
		if (want != got)
		{
			failures++;
			Sys.println('FAIL $what\n  want: ' + Std.string(want).split("\n").join("\\n") + "\n  got:  " + Std.string(got).split("\n").join("\\n"));
		}
	}
}
