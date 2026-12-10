package swf.exporters.animate;

import openfl.display.Shape;

/**
	The display object of a morph shape (flash.display.MorphShape): a Shape
	whose graphics are the shape at its ratio, which the timeline sets from
	the PlaceObject of each frame (0, the start shape, when it gives none).
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
@:access(swf.exporters.animate.AnimateMorphShapeSymbol)
class AnimateMorphShape extends Shape
{
	public var ratio(get, set):Int;

	private var __library:AnimateLibrary;
	private var __ratio:Int;
	private var __symbol:AnimateMorphShapeSymbol;

	public function new(symbol:AnimateMorphShapeSymbol, library:AnimateLibrary)
	{
		super();
		__symbol = symbol;
		__library = library;
		__ratio = -1;
		set_ratio(0);
	}

	private function get_ratio():Int
	{
		return __ratio;
	}

	private function set_ratio(value:Int):Int
	{
		if (value != __ratio)
		{
			__ratio = value;
			__symbol.__draw(graphics, value, __library);
		}
		return value;
	}
}
