package swf.exporters.animate;

import openfl.display.DisplayObject;
import openfl.display.Shape;

/**
	A DefineMorphShape or DefineMorphShape2: the shape at each ratio the
	PlaceObjects of the SWF use (AnimateLibraryExporter interpolates them as
	the Flash Player does), drawn by an AnimateMorphShape.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
@:access(swf.exporters.animate.AnimateShapeSymbol)
class AnimateMorphShapeSymbol extends AnimateSymbol
{
	/** The ratios, ascending, and the shape of each. **/
	public var ratios:Array<Int>;
	public var commands:Array<Array<AnimateShapeCommand>>;

	private var rendered:Array<Shape>;

	public function new()
	{
		super();
	}

	private override function __createObject(library:AnimateLibrary):DisplayObject
	{
		return new AnimateMorphShape(this, library);
	}

	/**
		The shape at ratio into graphics. A ratio the exporter did not see
		(none should be asked) takes the nearest one.
	**/
	private function __draw(graphics:openfl.display.Graphics, ratio:Int, library:AnimateLibrary):Void
	{
		if (ratios == null || ratios.length == 0) return;
		var index = 0;
		for (i in 1...ratios.length)
		{
			if (Math.abs(ratios[i] - ratio) < Math.abs(ratios[index] - ratio)) index = i;
		}
		if (rendered == null) rendered = [];
		var shape = rendered[index];
		if (shape == null)
		{
			shape = new Shape();
			AnimateShapeSymbol.__draw(shape.graphics, commands[index], library);
			rendered[index] = shape;
		}
		graphics.copyFrom(shape.graphics);
	}
}
