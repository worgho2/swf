package swf.tags;

import swf.SWFData;
import swf.data.SWFFillStyle;
import swf.data.SWFGradient;
import swf.data.SWFGradientRecord;
import swf.data.SWFLineStyle;
import swf.data.SWFMatrix;
import swf.data.SWFMorphFillStyle;
import swf.data.SWFMorphLineStyle;
import swf.data.SWFRectangle;
import swf.data.SWFShape;
import swf.data.SWFShapeRecord;
import swf.data.SWFShapeRecordCurvedEdge;
import swf.data.SWFShapeRecordEnd;
import swf.data.SWFShapeRecordStraightEdge;
import swf.data.SWFShapeRecordStyleChange;
import swf.exporters.core.IShapeExporter;
import swf.utils.StringUtils;
import openfl.errors.Error;

class TagDefineMorphShape implements IDefinitionTag
{
	public static inline var TYPE:Int = 46;

	public var startBounds:SWFRectangle;
	public var endBounds:SWFRectangle;
	public var startEdges:SWFShape;
	public var endEdges:SWFShape;
	public var type(default, null):Int;
	public var name(default, null):String;
	public var version(default, null):Int;
	public var level(default, null):Int;
	public var characterId:Int;
	public var morphFillStyles(default, null):Array<SWFMorphFillStyle>;
	public var morphLineStyles(default, null):Array<SWFMorphLineStyle>;
	public var exportHandler:IShapeExporter;

	private var exportShape:SWFShape;

	public function new()
	{
		type = TYPE;
		name = "DefineMorphShape";
		version = 3;
		level = 1;

		morphFillStyles = new Array<SWFMorphFillStyle>();
		morphLineStyles = new Array<SWFMorphLineStyle>();

		exportShape = new SWFShape();
	}

	public function parse(data:SWFData, length:Int, version:Int, async:Bool = false):Void
	{
		characterId = data.readUI16();
		startBounds = data.readRECT();
		endBounds = data.readRECT();
		var offset:Int = data.readUI32();
		var i:Int;
		// MorphFillStyleArray
		var fillStyleCount:Int = data.readUI8();
		if (fillStyleCount == 0xff)
		{
			fillStyleCount = data.readUI16();
		}
		for (i in 0...fillStyleCount)
		{
			morphFillStyles.push(data.readMORPHFILLSTYLE());
		}
		// MorphLineStyleArray
		var lineStyleCount:Int = data.readUI8();
		if (lineStyleCount == 0xff)
		{
			lineStyleCount = data.readUI16();
		}
		for (i in 0...lineStyleCount)
		{
			morphLineStyles.push(data.readMORPHLINESTYLE());
		}
		startEdges = data.readSHAPE();
		endEdges = data.readSHAPE();
	}

	public function publish(data:SWFData, version:Int):Void
	{
		var body:SWFData = new SWFData();
		body.writeUI16(characterId);
		body.writeRECT(startBounds);
		body.writeRECT(endBounds);
		var startBytes:SWFData = new SWFData();
		var i:Int;
		// MorphFillStyleArray
		var fillStyleCount:Int = morphFillStyles.length;
		if (fillStyleCount > 0xfe)
		{
			startBytes.writeUI8(0xff);
			startBytes.writeUI16(fillStyleCount);
		}
		else
		{
			startBytes.writeUI8(fillStyleCount);
		}
		for (i in 0...fillStyleCount)
		{
			startBytes.writeMORPHFILLSTYLE(morphFillStyles[i]);
		}
		// MorphLineStyleArray
		var lineStyleCount:Int = morphLineStyles.length;
		if (lineStyleCount > 0xfe)
		{
			startBytes.writeUI8(0xff);
			startBytes.writeUI16(lineStyleCount);
		}
		else
		{
			startBytes.writeUI8(lineStyleCount);
		}
		for (i in 0...lineStyleCount)
		{
			startBytes.writeMORPHLINESTYLE(morphLineStyles[i]);
		}
		startBytes.writeSHAPE(startEdges);
		body.writeUI32(startBytes.length);
		body.writeBytes(startBytes);
		body.writeSHAPE(endEdges);
		data.writeTagHeader(type, body.length);
		data.writeBytes(body);
	}

	public function clone():IDefinitionTag
	{
		var tag:TagDefineMorphShape = new TagDefineMorphShape();
		throw(new Error("Not implemented yet."));
		return tag;
	}

	/**
		Exports the shape at `ratio`, from 0 (the start shape) to 1 (the end
		shape), to `exportHandler`.
	**/
	public function export(ratio:Float = 0):Void
	{
		var shape = getShape(Math.round(Math.max(0, Math.min(1, ratio)) * 65535));
		exportShape = shape;
		shape.export(exportHandler);
	}

	/**
		The shape at `ratio` (0 to 65535, the ratio of a PlaceObject): fill
		styles, line styles and edges interpolated between the start and the end
		shapes as the Flash Player does, after Ruffle's MorphShape
		(core/src/display_object/morph_shape.rs, build_morph_frame). Edges are
		paired in order; a style change on one side only is taken alone, and
		the pen of both sides is followed so that every point is interpolated
		where it is, not by its delta (deltas truncated one by one drift).
	**/
	public function getShape(ratio:Int):SWFShape
	{
		var b:Float = ratio / 65535.0;
		var a:Float = 1.0 - b;
		var shape = new SWFShape();
		for (fillStyle in morphFillStyles)
		{
			shape.fillStyles.push(lerpFill(fillStyle, a, b));
		}
		for (lineStyle in morphLineStyles)
		{
			shape.lineStyles.push(lerpLine(lineStyle, a, b));
		}

		var starts = startEdges.records;
		var ends = endEdges.records;
		var si = 0, ei = 0;
		var startX = 0, startY = 0, endX = 0, endY = 0;
		while (si < starts.length && ei < ends.length)
		{
			var s = starts[si];
			var e = ends[ei];
			if (s.type == SWFShapeRecord.TYPE_END || e.type == SWFShapeRecord.TYPE_END)
			{
				break;
			}
			var sChange = s.type == SWFShapeRecord.TYPE_STYLECHANGE;
			var eChange = e.type == SWFShapeRecord.TYPE_STYLECHANGE;
			if (sChange && eChange)
			{
				var startChange:SWFShapeRecordStyleChange = cast s;
				var endChange:SWFShapeRecordStyleChange = cast e;
				var change = styleChange(startChange);
				if (startChange.stateMoveTo || endChange.stateMoveTo)
				{
					if (startChange.stateMoveTo)
					{
						startX = startChange.moveDeltaX;
						startY = startChange.moveDeltaY;
					}
					if (endChange.stateMoveTo)
					{
						endX = endChange.moveDeltaX;
						endY = endChange.moveDeltaY;
					}
					change.stateMoveTo = true;
					change.moveDeltaX = lerpTwips(startX, endX, a, b);
					change.moveDeltaY = lerpTwips(startY, endY, a, b);
				}
				shape.records.push(change);
				si++;
				ei++;
			}
			else if (sChange)
			{
				var startChange:SWFShapeRecordStyleChange = cast s;
				var change = styleChange(startChange);
				if (startChange.stateMoveTo)
				{
					startX = startChange.moveDeltaX;
					startY = startChange.moveDeltaY;
					change.stateMoveTo = true;
					change.moveDeltaX = lerpTwips(startX, endX, a, b);
					change.moveDeltaY = lerpTwips(startY, endY, a, b);
				}
				shape.records.push(change);
				si++;
			}
			else if (eChange)
			{
				// Styles are only in the start edges: a style change of the end
				// edges only moves the pen.
				var endChange:SWFShapeRecordStyleChange = cast e;
				if (endChange.stateMoveTo)
				{
					endX = endChange.moveDeltaX;
					endY = endChange.moveDeltaY;
					var change = new SWFShapeRecordStyleChange();
					change.stateMoveTo = true;
					change.moveDeltaX = lerpTwips(startX, endX, a, b);
					change.moveDeltaY = lerpTwips(startY, endY, a, b);
					shape.records.push(change);
				}
				ei++;
			}
			else
			{
				shape.records.push(lerpEdge(startX, startY, endX, endY, s, e, a, b));
				startX += edgeDX(s);
				startY += edgeDY(s);
				endX += edgeDX(e);
				endY += edgeDY(e);
				si++;
				ei++;
			}
		}
		shape.records.push(new SWFShapeRecordEnd());
		return shape;
	}

	private static function styleChange(record:SWFShapeRecordStyleChange):SWFShapeRecordStyleChange
	{
		var change:SWFShapeRecordStyleChange = cast record.clone();
		// Morph shapes have no new styles; the pen is set by the caller.
		change.stateNewStyles = false;
		change.stateMoveTo = false;
		change.moveDeltaX = 0;
		change.moveDeltaY = 0;
		return change;
	}

	private static function edgeDX(record:SWFShapeRecord):Int
	{
		if (record.type == SWFShapeRecord.TYPE_CURVEDEDGE)
		{
			var curve:SWFShapeRecordCurvedEdge = cast record;
			return curve.controlDeltaX + curve.anchorDeltaX;
		}
		var line:SWFShapeRecordStraightEdge = cast record;
		return (line.generalLineFlag || !line.vertLineFlag) ? line.deltaX : 0;
	}

	private static function edgeDY(record:SWFShapeRecord):Int
	{
		if (record.type == SWFShapeRecord.TYPE_CURVEDEDGE)
		{
			var curve:SWFShapeRecordCurvedEdge = cast record;
			return curve.controlDeltaY + curve.anchorDeltaY;
		}
		var line:SWFShapeRecordStraightEdge = cast record;
		return (line.generalLineFlag || line.vertLineFlag) ? line.deltaY : 0;
	}

	/**
		An edge between two pairs of points: a straight edge stays straight when
		both are; otherwise both are curves, a straight edge being the curve
		whose control point is its middle (morph_shape.rs, lerp_edges).
	**/
	private static function lerpEdge(startX:Int, startY:Int, endX:Int, endY:Int, s:SWFShapeRecord, e:SWFShapeRecord, a:Float, b:Float):SWFShapeRecord
	{
		var penX = lerpTwips(startX, endX, a, b);
		var penY = lerpTwips(startY, endY, a, b);
		var sCurve = s.type == SWFShapeRecord.TYPE_CURVEDEDGE;
		var eCurve = e.type == SWFShapeRecord.TYPE_CURVEDEDGE;
		if (!sCurve && !eCurve)
		{
			var anchorX = lerpTwips(startX + edgeDX(s), endX + edgeDX(e), a, b);
			var anchorY = lerpTwips(startY + edgeDY(s), endY + edgeDY(e), a, b);
			var line = new SWFShapeRecordStraightEdge();
			line.deltaX = anchorX - penX;
			line.deltaY = anchorY - penY;
			line.generalLineFlag = true;
			line.vertLineFlag = false;
			return line;
		}
		var startControlX:Int, startControlY:Int, endControlX:Int, endControlY:Int;
		if (sCurve)
		{
			var curve:SWFShapeRecordCurvedEdge = cast s;
			startControlX = startX + curve.controlDeltaX;
			startControlY = startY + curve.controlDeltaY;
		}
		else
		{
			startControlX = startX + Std.int(edgeDX(s) / 2);
			startControlY = startY + Std.int(edgeDY(s) / 2);
		}
		if (eCurve)
		{
			var curve:SWFShapeRecordCurvedEdge = cast e;
			endControlX = endX + curve.controlDeltaX;
			endControlY = endY + curve.controlDeltaY;
		}
		else
		{
			endControlX = endX + Std.int(edgeDX(e) / 2);
			endControlY = endY + Std.int(edgeDY(e) / 2);
		}
		var controlX = lerpTwips(startControlX, endControlX, a, b);
		var controlY = lerpTwips(startControlY, endControlY, a, b);
		var anchorX = lerpTwips(startX + edgeDX(s), endX + edgeDX(e), a, b);
		var anchorY = lerpTwips(startY + edgeDY(s), endY + edgeDY(e), a, b);
		var curve = new SWFShapeRecordCurvedEdge();
		curve.controlDeltaX = controlX - penX;
		curve.controlDeltaY = controlY - penY;
		curve.anchorDeltaX = anchorX - controlX;
		curve.anchorDeltaY = anchorY - controlY;
		return curve;
	}

	/** Rounded half away from zero, as Rust's f32::round. **/
	private static function lerpTwips(start:Float, end:Float, a:Float, b:Float):Int
	{
		var value = start * a + end * b;
		return value < 0 ? -Std.int(Math.ffloor(-value + 0.5)) : Std.int(Math.ffloor(value + 0.5));
	}

	/** A channel: truncated and clamped, as Rust's `as u8`. **/
	private static function lerpByte(start:Int, end:Int, a:Float, b:Float):Int
	{
		var value = start * a + end * b;
		return value <= 0 ? 0 : (value >= 255 ? 255 : Std.int(value));
	}

	/** Colors are ARGB, as SWFData.readRGBA gives them. **/
	private static function lerpColor(start:Int, end:Int, a:Float, b:Float):Int
	{
		return (lerpByte((start >>> 24) & 0xff, (end >>> 24) & 0xff, a, b) << 24)
			| (lerpByte((start >> 16) & 0xff, (end >> 16) & 0xff, a, b) << 16)
			| (lerpByte((start >> 8) & 0xff, (end >> 8) & 0xff, a, b) << 8)
			| lerpByte(start & 0xff, end & 0xff, a, b);
	}

	/** Element by element, as morph_shape.rs (lerp_matrix) does. **/
	private static function lerpMatrix(start:SWFMatrix, end:SWFMatrix, a:Float, b:Float):SWFMatrix
	{
		var matrix = new SWFMatrix();
		matrix.scaleX = start.scaleX * a + end.scaleX * b;
		matrix.scaleY = start.scaleY * a + end.scaleY * b;
		matrix.rotateSkew0 = start.rotateSkew0 * a + end.rotateSkew0 * b;
		matrix.rotateSkew1 = start.rotateSkew1 * a + end.rotateSkew1 * b;
		matrix.translateX = lerpTwips(start.translateX, end.translateX, a, b);
		matrix.translateY = lerpTwips(start.translateY, end.translateY, a, b);
		return matrix;
	}

	private static function lerpFill(fill:SWFMorphFillStyle, a:Float, b:Float):SWFFillStyle
	{
		var fillStyle = new SWFFillStyle();
		fillStyle.type = fill.type;
		switch (fill.type)
		{
			case 0x00:
				fillStyle.rgb = lerpColor(fill.startColor, fill.endColor, a, b);
			case 0x10, 0x12, 0x13:
				fillStyle.gradientMatrix = lerpMatrix(fill.startGradientMatrix, fill.endGradientMatrix, a, b);
				var gradient = new SWFGradient();
				gradient.spreadMode = fill.gradient.spreadMode;
				gradient.interpolationMode = fill.gradient.interpolationMode;
				if (fill.type == 0x13)
				{
					gradient.focalPoint = fill.gradient.startFocalPoint * a + fill.gradient.endFocalPoint * b;
				}
				for (record in fill.gradient.records)
				{
					var gradientRecord = new SWFGradientRecord();
					gradientRecord.ratio = lerpByte(record.startRatio, record.endRatio, a, b);
					gradientRecord.color = lerpColor(record.startColor, record.endColor, a, b);
					gradient.records.push(gradientRecord);
				}
				fillStyle.gradient = gradient;
			case 0x40, 0x41, 0x42, 0x43:
				fillStyle.bitmapId = fill.bitmapId;
				fillStyle.bitmapMatrix = lerpMatrix(fill.startBitmapMatrix, fill.endBitmapMatrix, a, b);
		}
		return fillStyle;
	}

	private static function lerpLine(line:SWFMorphLineStyle, a:Float, b:Float):SWFLineStyle
	{
		var lineStyle = new SWFLineStyle();
		lineStyle.width = lerpTwips(line.startWidth, line.endWidth, a, b);
		lineStyle.hasFillFlag = line.hasFillFlag;
		if (line.hasFillFlag)
		{
			lineStyle.fillType = lerpFill(line.fillType, a, b);
			lineStyle.color = line.fillType.type == 0x00 ? lineStyle.fillType.rgb : 0xff000000;
		}
		else
		{
			lineStyle.color = lerpColor(line.startColor, line.endColor, a, b);
		}
		lineStyle.startCapsStyle = line.startCapsStyle;
		lineStyle.endCapsStyle = line.endCapsStyle;
		lineStyle.jointStyle = line.jointStyle;
		lineStyle.noHScaleFlag = line.noHScaleFlag;
		lineStyle.noVScaleFlag = line.noVScaleFlag;
		lineStyle.pixelHintingFlag = line.pixelHintingFlag;
		lineStyle.noClose = line.noClose;
		lineStyle.miterLimitFactor = line.miterLimitFactor;
		return lineStyle;
	}

	public function toString(indent:Int = 0):String
	{
		var i:Int;
		var indent2:String = StringUtils.repeat(indent + 2);
		var indent4:String = StringUtils.repeat(indent + 4);
		var str:String = Tag.toStringCommon(type, name, indent) + "ID: " + characterId;
		str += "\n" + indent2 + "Bounds:";
		str += "\n" + indent4 + "StartBounds: " + startBounds.toString();
		str += "\n" + indent4 + "EndBounds: " + endBounds.toString();
		if (morphFillStyles.length > 0)
		{
			str += "\n" + indent2 + "FillStyles:";
			for (i in 0...morphFillStyles.length)
			{
				str += "\n" + indent4 + "[" + (i + 1) + "] " + morphFillStyles[i].toString();
			}
		}
		if (morphLineStyles.length > 0)
		{
			str += "\n" + indent2 + "LineStyles:";
			for (i in 0...morphLineStyles.length)
			{
				str += "\n" + indent4 + "[" + (i + 1) + "] " + morphLineStyles[i].toString();
			}
		}
		str += startEdges.toString(indent + 2);
		str += endEdges.toString(indent + 2);
		return str;
	}
}
