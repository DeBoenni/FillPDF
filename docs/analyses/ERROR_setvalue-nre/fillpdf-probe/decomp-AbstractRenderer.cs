using System;
using System.Collections.Generic;
using System.Text;
using iText.Commons.Datastructures;
using iText.Commons.Internal.Runtime;
using iText.Commons.Logs;
using iText.Commons.Utils;
using iText.IO.Util;
using iText.Kernel.Colors;
using iText.Kernel.Colors.Gradients;
using iText.Kernel.Font;
using iText.Kernel.Geom;
using iText.Kernel.Pdf;
using iText.Kernel.Pdf.Action;
using iText.Kernel.Pdf.Annot;
using iText.Kernel.Pdf.Canvas;
using iText.Kernel.Pdf.Extgstate;
using iText.Kernel.Pdf.Navigation;
using iText.Kernel.Pdf.Tagging;
using iText.Kernel.Pdf.Tagutils;
using iText.Kernel.Pdf.Xobject;
using iText.Layout.Borders;
using iText.Layout.Element;
using iText.Layout.Font;
using iText.Layout.Layout;
using iText.Layout.Minmaxwidth;
using iText.Layout.Properties;

namespace iText.Layout.Renderer;

/// <summary>
/// Defines the most common properties and behavior that are shared by most
/// <see cref="T:iText.Layout.Renderer.IRenderer" />
/// implementations.
/// </summary>
/// <remarks>
/// Defines the most common properties and behavior that are shared by most
/// <see cref="T:iText.Layout.Renderer.IRenderer" />
/// implementations. All default Renderers are subclasses of
/// this default implementation.
/// </remarks>
public abstract class AbstractRenderer : IRenderer, IPropertyContainer
{
	private static readonly LazyLogger LOGGER = new LazyLogger(typeof(AbstractRenderer));

	/// <summary>The overlap epsilon.</summary>
	public const float OVERLAP_EPSILON = 0.0001f;

	/// <summary>
	/// The maximum difference between
	/// <see cref="T:iText.Kernel.Geom.Rectangle" />
	/// coordinates to consider rectangles equal
	/// </summary>
	protected internal const float EPS = 0.0001f;

	/// <summary>The infinity value which is used while layouting</summary>
	protected internal const float INF = 1000000f;

	/// <summary>
	/// The common ordering index of top side in arrays of four elements which define top, right, bottom,
	/// left sides values (e.g. margins, borders, paddings).
	/// </summary>
	internal const int TOP_SIDE = 0;

	/// <summary>
	/// The common ordering index of right side in arrays of four elements which define top, right, bottom,
	/// left sides values (e.g. margins, borders, paddings).
	/// </summary>
	internal const int RIGHT_SIDE = 1;

	/// <summary>
	/// The common ordering index of bottom side in arrays of four elements which define top, right, bottom,
	/// left sides values (e.g. margins, borders, paddings).
	/// </summary>
	internal const int BOTTOM_SIDE = 2;

	/// <summary>
	/// The common ordering index of left side in arrays of four elements which define top, right, bottom,
	/// left sides values (e.g. margins, borders, paddings).
	/// </summary>
	internal const int LEFT_SIDE = 3;

	private const int ARC_RIGHT_DEGREE = 0;

	private const int ARC_TOP_DEGREE = 90;

	private const int ARC_LEFT_DEGREE = 180;

	private const int ARC_BOTTOM_DEGREE = 270;

	private const int ARC_QUARTER_CLOCKWISE_EXTENT = -90;

	private static readonly Tuple2<string, PdfDictionary> CHECK_TUPLE2_TYPE = new Tuple2<string, PdfDictionary>("", new PdfDictionary());

	protected internal IList<IRenderer> childRenderers = new List<IRenderer>();

	protected internal IList<IRenderer> positionedRenderers = new List<IRenderer>();

	protected internal IPropertyContainer modelElement;

	protected internal bool flushed;

	protected internal LayoutArea occupiedArea;

	protected internal IRenderer parent;

	protected internal IDictionary<int, object> properties = new Dictionary<int, object>();

	protected internal bool isLastRendererForModelElement = true;

	protected internal bool? isVerticalMode;

	private bool relativePositioningTranslationApplied;

	/// <summary>Creates a renderer.</summary>
	protected internal AbstractRenderer()
	{
	}

	/// <summary>Creates a renderer for the specified layout element.</summary>
	/// <param name="modelElement">the layout element that will be drawn by this renderer</param>
	protected internal AbstractRenderer(IElement modelElement)
	{
		this.modelElement = modelElement;
	}

	/// <summary>Creates a new renderer based on an instance of another renderer.</summary>
	/// <param name="other">renderer from which to copy essential properties</param>
	protected internal AbstractRenderer(AbstractRenderer other)
	{
		childRenderers = other.childRenderers;
		positionedRenderers = other.positionedRenderers;
		modelElement = other.modelElement;
		flushed = other.flushed;
		occupiedArea = ((other.occupiedArea != null) ? other.occupiedArea.Clone() : null);
		parent = other.parent;
		CommonsRuntime.AddAll<int, object>(properties, other.properties);
		isLastRendererForModelElement = other.isLastRendererForModelElement;
	}

	/// <summary><inheritDoc /></summary>
	public virtual void AddChild(IRenderer renderer)
	{
		int? property = renderer.GetProperty<int?>(52);
		bool flag = VerticalCoordinateMissingForAbsolutePosition(renderer);
		bool flag2 = HorizontalCoordinateMissingForAbsolutePosition(renderer);
		if (!property.HasValue || property == 2 || property == 1)
		{
			childRenderers.Add(renderer);
		}
		else if (property == 4)
		{
			AbstractRenderer abstractRenderer = this;
			while (abstractRenderer.parent is AbstractRenderer)
			{
				abstractRenderer = (AbstractRenderer)abstractRenderer.parent;
			}
			if (abstractRenderer == this)
			{
				positionedRenderers.Add(renderer);
			}
			else
			{
				abstractRenderer.AddChild(renderer);
			}
		}
		else if (property == 3)
		{
			AbstractRenderer abstractRenderer2 = this;
			while (!abstractRenderer2.IsPositioned() && !(flag && flag2))
			{
				IRenderer renderer2 = abstractRenderer2.parent;
				if (!(renderer2 is AbstractRenderer))
				{
					break;
				}
				abstractRenderer2 = (AbstractRenderer)renderer2;
			}
			if (abstractRenderer2 == this)
			{
				positionedRenderers.Add(renderer);
			}
			else
			{
				abstractRenderer2.AddChild(renderer);
			}
		}
		if (property.HasValue && property == 3 && !(this is FlexContainerRenderer) && !(this is GridContainerRenderer) && !(this is GridItemRenderer) && (flag || flag2))
		{
			childRenderers.Add(new AbsolutelyPositionedRenderer(renderer, flag, flag2));
		}
		if (!(renderer is AbstractRenderer) || ((AbstractRenderer)renderer).IsPositioned() || CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)((AbstractRenderer)renderer).positionedRenderers))
		{
			return;
		}
		int num = 0;
		IList<IRenderer> list = ((AbstractRenderer)renderer).positionedRenderers;
		while (num < list.Count)
		{
			if (VerticalCoordinateMissingForAbsolutePosition(list[num]) && HorizontalCoordinateMissingForAbsolutePosition(list[num]))
			{
				num++;
				continue;
			}
			positionedRenderers.Add(list[num]);
			CommonsRuntime.JRemoveAt<IRenderer>(list, num);
		}
	}

	/// <summary><inheritDoc /></summary>
	public virtual IPropertyContainer GetModelElement()
	{
		return modelElement;
	}

	/// <summary><inheritDoc /></summary>
	public virtual IList<IRenderer> GetChildRenderers()
	{
		return childRenderers;
	}

	/// <summary>
	/// Gets the fixed positioned child
	/// <see cref="T:iText.Layout.Renderer.IRenderer" />
	/// s.
	/// </summary>
	/// <returns>
	/// a list of direct fixed positioned child
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// of this instance
	/// </returns>
	public virtual IEnumerable<IRenderer> GetPositionenRenderers()
	{
		return positionedRenderers;
	}

	/// <summary><inheritDoc /></summary>
	public virtual bool HasProperty(int property)
	{
		if (!HasOwnProperty(property) && (modelElement == null || !modelElement.HasProperty(property)))
		{
			if (parent != null && Property.IsPropertyInherited(property))
			{
				return parent.HasProperty(property);
			}
			return false;
		}
		return true;
	}

	/// <summary><inheritDoc /></summary>
	public virtual bool HasOwnProperty(int property)
	{
		return properties.ContainsKey(property);
	}

	/// <summary>
	/// Checks if this renderer or its model element have the specified property,
	/// i.e. if it was set to this very element or its very model element earlier.
	/// </summary>
	/// <param name="property">the property to be checked</param>
	/// <returns>
	///
	/// <see langword="true" />
	/// if this instance or its model element have given own property,
	/// <see langword="false" />
	/// otherwise
	/// </returns>
	public virtual bool HasOwnOrModelProperty(int property)
	{
		return HasOwnOrModelProperty(this, property);
	}

	/// <summary><inheritDoc /></summary>
	public virtual void DeleteOwnProperty(int property)
	{
		CommonsRuntime.JRemove<int, object>(properties, property);
	}

	/// <summary>
	/// Deletes property from this very renderer, or in case the property is specified on its model element, the
	/// property of the model element is deleted
	/// </summary>
	/// <param name="property">the property key to be deleted</param>
	public virtual void DeleteProperty(int property)
	{
		if (properties.ContainsKey(property))
		{
			CommonsRuntime.JRemove<int, object>(properties, property);
		}
		else if (modelElement != null)
		{
			modelElement.DeleteOwnProperty(property);
		}
	}

	/// <summary><inheritDoc /></summary>
	public virtual T1 GetOwnProperty<T1>(int property)
	{
		return (T1)CommonsRuntime.Get<int, object>(properties, property);
	}

	/// <summary><inheritDoc /></summary>
	public virtual T1 GetProperty<T1>(int property, T1 defaultValue)
	{
		T1 property2 = GetProperty<T1>(property);
		if (property2 == null)
		{
			return defaultValue;
		}
		return property2;
	}

	/// <summary><inheritDoc /></summary>
	public virtual T1 GetProperty<T1>(int key)
	{
		object obj;
		if ((obj = CommonsRuntime.Get<int, object>(properties, key)) != null || properties.ContainsKey(key))
		{
			return (T1)obj;
		}
		if (modelElement != null && ((obj = modelElement.GetProperty<T1>(key)) != null || modelElement.HasProperty(key)))
		{
			return (T1)obj;
		}
		if (parent != null && Property.IsPropertyInherited(key) && (obj = parent.GetProperty<T1>(key)) != null)
		{
			return (T1)obj;
		}
		obj = GetDefaultProperty<T1>(key);
		if (obj != null)
		{
			return (T1)obj;
		}
		if (modelElement == null)
		{
			return (T1)(object)null;
		}
		return modelElement.GetDefaultProperty<T1>(key);
	}

	/// <summary><inheritDoc /></summary>
	public virtual void SetProperty(int property, object value)
	{
		CommonsRuntime.Put<int, object>(properties, property, value);
	}

	/// <summary><inheritDoc /></summary>
	public virtual T1 GetDefaultProperty<T1>(int property)
	{
		return (T1)(object)null;
	}

	/// <summary>Returns a property with a certain key, as a font object.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// </returns>
	public virtual PdfFont GetPropertyAsFont(int property)
	{
		return GetProperty<PdfFont>(property);
	}

	/// <summary>Returns a property with a certain key, as a color.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Colors.Color" />
	/// </returns>
	public virtual Color GetPropertyAsColor(int property)
	{
		return GetProperty<Color>(property);
	}

	/// <summary>
	/// Returns a property with a certain key, as a
	/// <see cref="T:iText.Layout.Properties.TransparentColor" />.
	/// </summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Layout.Properties.TransparentColor" />
	/// </returns>
	public virtual TransparentColor GetPropertyAsTransparentColor(int property)
	{
		return GetProperty<TransparentColor>(property);
	}

	/// <summary>Returns a property with a certain key, as a floating point value.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="!:float?" />
	/// </returns>
	public virtual float? GetPropertyAsFloat(int property)
	{
		return NumberUtil.AsFloat(GetProperty<object>(property));
	}

	/// <summary>Returns a property with a certain key, as a floating point value.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <param name="defaultValue">default value to be returned if property is not found</param>
	/// <returns>
	/// a
	/// <see cref="!:float?" />
	/// </returns>
	public virtual float? GetPropertyAsFloat(int property, float? defaultValue)
	{
		return NumberUtil.AsFloat(GetProperty(property, (object)defaultValue));
	}

	/// <summary>Returns a property with a certain key, as a boolean value.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="!:bool?" />
	/// </returns>
	public virtual bool? GetPropertyAsBoolean(int property)
	{
		return GetProperty<bool?>(property);
	}

	/// <summary>Returns a property with a certain key, as a unit value.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Layout.Properties.UnitValue" />
	/// </returns>
	public virtual UnitValue GetPropertyAsUnitValue(int property)
	{
		return GetProperty<UnitValue>(property);
	}

	/// <summary>Returns a property with a certain key, as an integer value.</summary>
	/// <param name="property">
	/// an
	/// <see cref="T:iText.Layout.Properties.Property">enum value</see>
	/// </param>
	/// <returns>
	/// a
	/// <see cref="!:int?" />
	/// </returns>
	public virtual int? GetPropertyAsInteger(int property)
	{
		return NumberUtil.AsInteger(GetProperty<object>(property));
	}

	/// <summary>Returns a string representation of the renderer.</summary>
	/// <returns>
	/// a
	/// <see cref="T:System.String" />
	/// </returns>
	/// <seealso cref="M:System.Object.ToString" />
	public override string ToString()
	{
		StringBuilder stringBuilder = new StringBuilder();
		foreach (IRenderer childRenderer in childRenderers)
		{
			stringBuilder.Append(childRenderer.ToString());
		}
		return stringBuilder.ToString();
	}

	/// <summary><inheritDoc /></summary>
	public virtual LayoutArea GetOccupiedArea()
	{
		return occupiedArea;
	}

	/// <summary><inheritDoc /></summary>
	public virtual void Draw(DrawContext drawContext)
	{
		ApplyDestinationsAndAnnotation(drawContext);
		bool num = IsRelativePosition();
		if (num)
		{
			ApplyRelativePositioningTranslation(reverse: false);
		}
		BeginElementOpacityApplying(drawContext);
		DrawBackground(drawContext);
		DrawBorder(drawContext);
		DrawChildren(drawContext);
		DrawPositionedChildren(drawContext);
		EndElementOpacityApplying(drawContext);
		if (num)
		{
			ApplyRelativePositioningTranslation(reverse: true);
		}
		flushed = true;
	}

	/// <summary>
	/// Draws a background layer if it is defined by a key
	/// <see cref="F:iText.Layout.Properties.Property.BACKGROUND" />
	/// in either the layout element or this
	/// <see cref="T:iText.Layout.Renderer.IRenderer" />
	/// itself.
	/// </summary>
	/// <param name="drawContext">the context (canvas, document, etc.) of this drawing operation.</param>
	public virtual void DrawBackground(DrawContext drawContext)
	{
		Background property = GetProperty<Background>(6);
		IList<BackgroundImage> property2 = GetProperty<IList<BackgroundImage>>(90);
		if (property == null && property2 == null)
		{
			return;
		}
		Rectangle occupiedAreaBBox = GetOccupiedAreaBBox();
		bool num = drawContext.IsTaggingEnabled();
		if (num)
		{
			drawContext.GetCanvas().OpenTag(new CanvasArtifact());
		}
		Rectangle backgroundArea = GetBackgroundArea(ApplyMargins(occupiedAreaBBox, reverse: false));
		if (backgroundArea.GetWidth() <= 0f || backgroundArea.GetHeight() <= 0f)
		{
			LOGGER.Info((Func<string>)(() => MessageFormatUtil.Format("The {0} rectangle has negative or zero sizes. It will not be displayed.", new object[1] { "background" })));
		}
		else
		{
			bool flag = false;
			if (property != null)
			{
				Rectangle rectangle = ApplyBackgroundBoxProperty(backgroundArea.Clone(), property.GetBackgroundClip());
				flag = ClipBackgroundArea(drawContext, rectangle);
				DrawColorBackground(property, drawContext, rectangle);
			}
			if (property2 != null)
			{
				flag = DrawBackgroundImagesList(property2, flag, drawContext, backgroundArea);
			}
			if (flag)
			{
				drawContext.GetCanvas().RestoreState();
			}
		}
		if (num)
		{
			drawContext.GetCanvas().CloseTag();
		}
	}

	/// <summary>
	/// Create a
	/// <see cref="T:iText.Kernel.Pdf.Xobject.PdfFormXObject" />
	/// with the given area and containing a gradient inside.
	/// </summary>
	/// <param name="gradientBuilder">the gradient builder</param>
	/// <param name="xObjectArea">the result object area</param>
	/// <param name="document">the pdf document</param>
	/// <returns>the xObject with a specified area and a gradient</returns>
	public static PdfFormXObject CreateXObject(IGradientBuilder gradientBuilder, Rectangle xObjectArea, PdfDocument document)
	{
		Rectangle rectangle = new Rectangle(0f, 0f, xObjectArea.GetWidth(), xObjectArea.GetHeight());
		PdfFormXObject pdfFormXObject = new PdfFormXObject(rectangle);
		if (gradientBuilder != null)
		{
			Color color = gradientBuilder.BuildColor(rectangle, null, document);
			if (color != null)
			{
				new PdfCanvas(pdfFormXObject, document).SetColor(color, fill: true).Rectangle(rectangle).Fill();
			}
		}
		return pdfFormXObject;
	}

	/// <summary>
	/// Create a
	/// <see cref="T:iText.Kernel.Pdf.Xobject.PdfFormXObject" />
	/// with the given area and containing a linear gradient inside.
	/// </summary>
	/// <param name="linearGradientBuilder">the linear gradient builder</param>
	/// <param name="xObjectArea">the result object area</param>
	/// <param name="document">the pdf document</param>
	/// <returns>the xObject with a specified area and a linear gradient</returns>
	[Obsolete("use CreateXObject(iText.Kernel.Colors.Gradients.IGradientBuilder, iText.Kernel.Geom.Rectangle, iText.Kernel.Pdf.PdfDocument) instead")]
	public static PdfFormXObject CreateXObject(AbstractLinearGradientBuilder linearGradientBuilder, Rectangle xObjectArea, PdfDocument document)
	{
		return CreateXObject((IGradientBuilder)linearGradientBuilder, xObjectArea, document);
	}

	/// <summary>
	/// Apply
	/// <c>Property.OPACITY</c>
	/// property if specified by setting corresponding values in graphic state dictionary
	/// opacity will be applied to all elements drawn after calling this method and before
	/// calling
	/// <see cref="M:iText.Layout.Renderer.AbstractRenderer.EndElementOpacityApplying(iText.Layout.Renderer.DrawContext)" />.
	/// </summary>
	/// <param name="drawContext">the context (canvas, document, etc.) of this drawing operation.</param>
	protected internal virtual void BeginElementOpacityApplying(DrawContext drawContext)
	{
		float? propertyAsFloat = GetPropertyAsFloat(92);
		if (propertyAsFloat.HasValue && propertyAsFloat < 1f)
		{
			PdfExtGState pdfExtGState = new PdfExtGState();
			pdfExtGState.SetStrokeOpacity(propertyAsFloat.Value).SetFillOpacity(propertyAsFloat.Value);
			drawContext.GetCanvas().SaveState().SetExtGState(pdfExtGState);
		}
	}

	/// <summary>
	/// <see cref="M:iText.Layout.Renderer.AbstractRenderer.BeginElementOpacityApplying(iText.Layout.Renderer.DrawContext)" />.
	/// </summary>
	/// <param name="drawContext">the context (canvas, document, etc.) of this drawing operation.</param>
	protected internal virtual void EndElementOpacityApplying(DrawContext drawContext)
	{
		float? propertyAsFloat = GetPropertyAsFloat(92);
		if (propertyAsFloat.HasValue && propertyAsFloat < 1f)
		{
			drawContext.GetCanvas().RestoreState();
		}
	}

	private void DrawColorBackground(Background background, DrawContext drawContext, Rectangle colorBackgroundArea)
	{
		double num = (double)colorBackgroundArea.GetWidth() + (double)background.GetExtraLeft() + (double)background.GetExtraRight();
		double num2 = (double)colorBackgroundArea.GetHeight() + (double)background.GetExtraTop() + (double)background.GetExtraBottom();
		if (num < 9.999999747378752E-05 || num2 < 9.999999747378752E-05)
		{
			LOGGER.Info((Func<string>)(() => MessageFormatUtil.Format("The {0} rectangle has negative or zero sizes. It will not be displayed.", new object[1] { "background" })));
		}
		else
		{
			TransparentColor transparentColor = new TransparentColor(background.GetColor(), background.GetOpacity());
			drawContext.GetCanvas().SaveState().SetFillColor(transparentColor.GetColor());
			transparentColor.ApplyFillTransparency(drawContext.GetCanvas());
			drawContext.GetCanvas().Rectangle((double)colorBackgroundArea.GetX() - (double)background.GetExtraLeft(), (double)colorBackgroundArea.GetY() - (double)background.GetExtraBottom(), num, num2).Fill()
				.RestoreState();
		}
	}

	private Rectangle ApplyBackgroundBoxProperty(Rectangle rectangle, BackgroundBox clip)
	{
		if (BackgroundBox.PADDING_BOX == clip)
		{
			ApplyBorderBox(rectangle, reverse: false);
		}
		else if (BackgroundBox.CONTENT_BOX == clip)
		{
			ApplyBorderBox(rectangle, reverse: false);
			ApplyPaddings(rectangle, reverse: false);
		}
		return rectangle;
	}

	private bool DrawBackgroundImagesList(IList<BackgroundImage> backgroundImagesList, bool backgroundAreaIsClipped, DrawContext drawContext, Rectangle backgroundArea)
	{
		for (int num = backgroundImagesList.Count - 1; num >= 0; num--)
		{
			BackgroundImage backgroundImage = backgroundImagesList[num];
			if (backgroundImage != null && backgroundImage.IsBackgroundSpecified())
			{
				if (!backgroundAreaIsClipped)
				{
					backgroundAreaIsClipped = ClipBackgroundArea(drawContext, backgroundArea);
				}
				DrawBackgroundImage(backgroundImage, drawContext, backgroundArea);
			}
		}
		return backgroundAreaIsClipped;
	}

	private void DrawBackgroundImage(BackgroundImage backgroundImage, DrawContext drawContext, Rectangle backgroundArea)
	{
		Rectangle rectangle = ApplyBackgroundBoxProperty(backgroundArea.Clone(), backgroundImage.GetBackgroundOrigin());
		float[] array = backgroundImage.CalculateBackgroundImageSize(rectangle.GetWidth(), rectangle.GetHeight());
		PdfXObject pdfXObject = backgroundImage.GetImage();
		if (pdfXObject == null)
		{
			pdfXObject = backgroundImage.GetForm();
		}
		UnitValue unitValue = UnitValue.CreatePointValue(0f);
		UnitValue unitValue2 = UnitValue.CreatePointValue(0f);
		if (pdfXObject == null)
		{
			IGradientBuilder gradientBuilder = backgroundImage.GetGradientBuilder();
			if (gradientBuilder == null)
			{
				return;
			}
			backgroundImage.GetBackgroundPosition().CalculatePositionValues(0f, 0f, unitValue, unitValue2);
			pdfXObject = CreateXObject(gradientBuilder, rectangle, drawContext.GetDocument());
		}
		else
		{
			backgroundImage.GetBackgroundPosition().CalculatePositionValues(rectangle.GetWidth() - array[0], rectangle.GetHeight() - array[1], unitValue, unitValue2);
		}
		Rectangle rectangle2 = new Rectangle(rectangle.GetLeft() + unitValue.GetValue(), rectangle.GetTop() - array[1] - unitValue2.GetValue(), array[0], array[1]);
		if (rectangle2.GetWidth() <= 0f || rectangle2.GetHeight() <= 0f)
		{
			LOGGER.Info((Func<string>)(() => MessageFormatUtil.Format("The {0} rectangle has negative or zero sizes. It will not be displayed.", new object[1] { "background-image" })));
		}
		else
		{
			Rectangle rectangle3 = ApplyBackgroundBoxProperty(backgroundArea.Clone(), backgroundImage.GetBackgroundClip());
			drawContext.GetCanvas().SaveState().Rectangle(rectangle3)
				.Clip()
				.EndPath();
			DrawPdfXObject(rectangle2, backgroundImage, drawContext, pdfXObject, backgroundArea, rectangle);
			drawContext.GetCanvas().RestoreState();
		}
	}

	private static void DrawPdfXObject(Rectangle imageRectangle, BackgroundImage backgroundImage, DrawContext drawContext, PdfXObject backgroundXObject, Rectangle backgroundArea, Rectangle originBackgroundArea)
	{
		BlendMode blendMode = backgroundImage.GetBlendMode();
		if (blendMode != BlendMode.NORMAL)
		{
			drawContext.GetCanvas().SetExtGState(new PdfExtGState().SetBlendMode(blendMode.GetPdfRepresentation()));
		}
		Point point = backgroundImage.GetRepeat().PrepareRectangleToDrawingAndGetWhitespace(imageRectangle, originBackgroundArea, backgroundImage.GetBackgroundSize());
		float x = imageRectangle.GetX();
		int num = 1;
		bool firstDraw = true;
		bool flag;
		bool flag2;
		do
		{
			DrawPdfXObjectHorizontally(imageRectangle, backgroundImage, drawContext, backgroundXObject, backgroundArea, firstDraw, (float)point.GetX());
			firstDraw = false;
			imageRectangle.SetX(x);
			flag = imageRectangle.Overlaps(backgroundArea, 0.0001f);
			flag2 = ((num % 2 != 1) ? imageRectangle.MoveUp((imageRectangle.GetHeight() + (float)point.GetY()) * (float)num).Overlaps(backgroundArea, 0.0001f) : imageRectangle.MoveDown((imageRectangle.GetHeight() + (float)point.GetY()) * (float)num).Overlaps(backgroundArea, 0.0001f));
			num++;
		}
		while (!backgroundImage.GetRepeat().IsNoRepeatOnYAxis() && (flag || flag2));
	}

	private static void DrawPdfXObjectHorizontally(Rectangle imageRectangle, BackgroundImage backgroundImage, DrawContext drawContext, PdfXObject backgroundXObject, Rectangle backgroundArea, bool firstDraw, float xWhitespace)
	{
		bool flag = firstDraw;
		int num = 1;
		bool flag2;
		bool flag3;
		do
		{
			if (imageRectangle.Overlaps(backgroundArea, 0.0001f) || flag)
			{
				drawContext.GetCanvas().AddXObjectFittedIntoRectangle(backgroundXObject, imageRectangle);
				flag = false;
			}
			flag2 = imageRectangle.Overlaps(backgroundArea, 0.0001f);
			flag3 = ((num % 2 != 1) ? imageRectangle.MoveLeft((imageRectangle.GetWidth() + xWhitespace) * (float)num).Overlaps(backgroundArea, 0.0001f) : imageRectangle.MoveRight((imageRectangle.GetWidth() + xWhitespace) * (float)num).Overlaps(backgroundArea, 0.0001f));
			num++;
		}
		while (!backgroundImage.GetRepeat().IsNoRepeatOnXAxis() && (flag2 || flag3));
	}

	/// <summary>Evaluate the actual background</summary>
	/// <param name="occupiedAreaWithMargins">the current occupied area with applied margins</param>
	/// <returns>the actual background area</returns>
	protected internal virtual Rectangle GetBackgroundArea(Rectangle occupiedAreaWithMargins)
	{
		return occupiedAreaWithMargins;
	}

	protected internal virtual bool ClipBorderArea(DrawContext drawContext, Rectangle outerBorderBox)
	{
		return ClipArea(drawContext, outerBorderBox, clipInner: true, considerBordersBeforeOuterClipping: false, considerBordersBeforeInnerClipping: true);
	}

	protected internal virtual bool ClipBackgroundArea(DrawContext drawContext, Rectangle outerBorderBox)
	{
		return ClipArea(drawContext, outerBorderBox, clipInner: false, considerBordersBeforeOuterClipping: false, considerBordersBeforeInnerClipping: false);
	}

	protected internal virtual bool ClipBackgroundArea(DrawContext drawContext, Rectangle outerBorderBox, bool considerBordersBeforeClipping)
	{
		return ClipArea(drawContext, outerBorderBox, clipInner: false, considerBordersBeforeClipping, considerBordersBeforeInnerClipping: false);
	}

	private bool ClipArea(DrawContext drawContext, Rectangle outerBorderBox, bool clipInner, bool considerBordersBeforeOuterClipping, bool considerBordersBeforeInnerClipping)
	{
		float[] borderWidths = new float[4];
		float[] array = new float[4]
		{
			outerBorderBox.GetTop(),
			outerBorderBox.GetRight(),
			outerBorderBox.GetBottom(),
			outerBorderBox.GetLeft()
		};
		bool flag = false;
		BorderRadius[] borderRadii = GetBorderRadii();
		float[] array2 = CalculateRadii(borderRadii, outerBorderBox, horizontal: false);
		float[] array3 = CalculateRadii(borderRadii, outerBorderBox, horizontal: true);
		for (int i = 0; i < 4; i++)
		{
			array2[i] = Math.Min(array2[i], outerBorderBox.GetHeight() / 2f);
			array3[i] = Math.Min(array3[i], outerBorderBox.GetWidth() / 2f);
			if (!flag && (0f != array2[i] || 0f != array3[i]))
			{
				flag = true;
			}
		}
		if (flag)
		{
			float[] cornersX = new float[4]
			{
				array[3] + array3[0],
				array[1] - array3[1],
				array[1] - array3[2],
				array[3] + array3[3]
			};
			float[] cornersY = new float[4]
			{
				array[0] - array2[0],
				array[0] - array2[1],
				array[2] + array2[2],
				array[2] + array2[3]
			};
			PdfCanvas canvas = drawContext.GetCanvas();
			canvas.SaveState();
			if (considerBordersBeforeOuterClipping)
			{
				borderWidths = DecreaseBorderRadiiWithBorders(array3, array2, array, cornersX, cornersY);
			}
			ClipOuterArea(canvas, array3, array2, array, cornersX, cornersY);
			if (considerBordersBeforeInnerClipping)
			{
				borderWidths = DecreaseBorderRadiiWithBorders(array3, array2, array, cornersX, cornersY);
			}
			if (clipInner)
			{
				ClipInnerArea(canvas, array3, array2, array, cornersX, cornersY, borderWidths);
			}
		}
		return flag;
	}

	private void ClipOuterArea(PdfCanvas canvas, float[] horizontalRadii, float[] verticalRadii, float[] outerBox, float[] cornersX, float[] cornersY)
	{
		double num = outerBox[0];
		double num2 = outerBox[1];
		double num3 = outerBox[2];
		double num4 = outerBox[3];
		if (0f != horizontalRadii[0] || 0f != verticalRadii[0])
		{
			double y = (double)cornersY[0] - (double)verticalRadii[0];
			double x = (double)cornersX[0] + (double)horizontalRadii[0];
			canvas.MoveTo(num4, num3).ArcContinuous(num4, y, x, num, 180.0, -90.0).LineTo(num2, num)
				.LineTo(num2, num3)
				.LineTo(num4, num3);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[1] || 0f != verticalRadii[1])
		{
			double x2 = (double)cornersX[1] - (double)horizontalRadii[1];
			double y2 = (double)cornersY[1] - (double)verticalRadii[1];
			canvas.MoveTo(num4, num).ArcContinuous(x2, num, num2, y2, 90.0, -90.0).LineTo(num2, num3)
				.LineTo(num4, num3)
				.LineTo(num4, num);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[2] || 0f != verticalRadii[2])
		{
			double y3 = (double)cornersY[2] + (double)verticalRadii[2];
			double x3 = (double)cornersX[2] - (double)horizontalRadii[2];
			canvas.MoveTo(num2, num).ArcContinuous(num2, y3, x3, num3, 0.0, -90.0).LineTo(num4, num3)
				.LineTo(num4, num)
				.LineTo(num2, num);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[3] || 0f != verticalRadii[3])
		{
			double x4 = (double)cornersX[3] + (double)horizontalRadii[3];
			double y4 = (double)cornersY[3] + (double)verticalRadii[3];
			canvas.MoveTo(num2, num3).ArcContinuous(x4, num3, num4, y4, 270.0, -90.0).LineTo(num4, num)
				.LineTo(num2, num)
				.LineTo(num2, num3);
			canvas.Clip().EndPath();
		}
	}

	private void ClipInnerArea(PdfCanvas canvas, float[] horizontalRadii, float[] verticalRadii, float[] outerBox, float[] cornersX, float[] cornersY, float[] borderWidths)
	{
		double num = outerBox[0];
		double num2 = outerBox[1];
		double num3 = outerBox[2];
		double num4 = outerBox[3];
		double num5 = cornersX[0];
		double num6 = cornersY[0];
		double num7 = cornersX[1];
		double num8 = cornersY[1];
		double num9 = cornersX[2];
		double num10 = cornersY[2];
		double num11 = cornersX[3];
		double num12 = cornersY[3];
		double num13 = borderWidths[0];
		double num14 = borderWidths[1];
		double num15 = borderWidths[2];
		double num16 = borderWidths[3];
		if (0f != horizontalRadii[0] || 0f != verticalRadii[0])
		{
			canvas.Arc(num4, num6 - (double)verticalRadii[0], num5 + (double)horizontalRadii[0], num, 180.0, -90.0).LineTo(num7, num).LineTo(num2, num8)
				.LineTo(num2, num10)
				.LineTo(num9, num3)
				.LineTo(num11, num3)
				.LineTo(num4, num12)
				.LineTo(num4, num6)
				.LineTo(num4 - num16, num6)
				.LineTo(num4 - num16, num3 - num15)
				.LineTo(num2 + num14, num3 - num15)
				.LineTo(num2 + num14, num + num13)
				.LineTo(num4 - num16, num + num13)
				.LineTo(num4 - num16, num6);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[1] || 0f != verticalRadii[1])
		{
			canvas.Arc(num7 - (double)horizontalRadii[1], num, num2, num8 - (double)verticalRadii[1], 90.0, -90.0).LineTo(num2, num10).LineTo(num9, num3)
				.LineTo(num11, num3)
				.LineTo(num4, num12)
				.LineTo(num4, num6)
				.LineTo(num5, num)
				.LineTo(num7, num)
				.LineTo(num7, num + num13)
				.LineTo(num4 - num16, num + num13)
				.LineTo(num4 - num16, num3 - num15)
				.LineTo(num2 + num14, num3 - num15)
				.LineTo(num2 + num14, num + num13)
				.LineTo(num7, num + num13);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[2] || 0f != verticalRadii[2])
		{
			canvas.Arc(num2, num10 + (double)verticalRadii[2], num9 - (double)horizontalRadii[2], num3, 0.0, -90.0).LineTo(num11, num3).LineTo(num4, num12)
				.LineTo(num4, num6)
				.LineTo(num5, num)
				.LineTo(num7, num)
				.LineTo(num2, num8)
				.LineTo(num2, num10)
				.LineTo(num2 + num14, num10)
				.LineTo(num2 + num14, num + num13)
				.LineTo(num4 - num16, num + num13)
				.LineTo(num4 - num16, num3 - num15)
				.LineTo(num2 + num14, num3 - num15)
				.LineTo(num2 + num14, num10);
			canvas.Clip().EndPath();
		}
		if (0f != horizontalRadii[3] || 0f != verticalRadii[3])
		{
			canvas.Arc(num11 + (double)horizontalRadii[3], num3, num4, num12 + (double)verticalRadii[3], 270.0, -90.0).LineTo(num4, num6).LineTo(num5, num)
				.LineTo(num7, num)
				.LineTo(num2, num8)
				.LineTo(num2, num10)
				.LineTo(num9, num3)
				.LineTo(num11, num3)
				.LineTo(num11, num3 - num15)
				.LineTo(num2 + num14, num3 - num15)
				.LineTo(num2 + num14, num + num13)
				.LineTo(num4 - num16, num + num13)
				.LineTo(num4 - num16, num3 - num15)
				.LineTo(num11, num3 - num15);
			canvas.Clip().EndPath();
		}
	}

	private float[] DecreaseBorderRadiiWithBorders(float[] horizontalRadii, float[] verticalRadii, float[] outerBox, float[] cornersX, float[] cornersY)
	{
		Border[] borders = GetBorders();
		float[] array = new float[4];
		if (borders[0] != null)
		{
			array[0] = borders[0].GetWidth();
			outerBox[0] -= borders[0].GetWidth();
			if (cornersY[1] > outerBox[0])
			{
				cornersY[1] = outerBox[0];
			}
			if (cornersY[0] > outerBox[0])
			{
				cornersY[0] = outerBox[0];
			}
			verticalRadii[0] = Math.Max(0f, verticalRadii[0] - borders[0].GetWidth());
			verticalRadii[1] = Math.Max(0f, verticalRadii[1] - borders[0].GetWidth());
		}
		if (borders[1] != null)
		{
			array[1] = borders[1].GetWidth();
			outerBox[1] -= borders[1].GetWidth();
			if (cornersX[1] > outerBox[1])
			{
				cornersX[1] = outerBox[1];
			}
			if (cornersX[2] > outerBox[1])
			{
				cornersX[2] = outerBox[1];
			}
			horizontalRadii[1] = Math.Max(0f, horizontalRadii[1] - borders[1].GetWidth());
			horizontalRadii[2] = Math.Max(0f, horizontalRadii[2] - borders[1].GetWidth());
		}
		if (borders[2] != null)
		{
			array[2] = borders[2].GetWidth();
			outerBox[2] += borders[2].GetWidth();
			if (cornersY[2] < outerBox[2])
			{
				cornersY[2] = outerBox[2];
			}
			if (cornersY[3] < outerBox[2])
			{
				cornersY[3] = outerBox[2];
			}
			verticalRadii[2] = Math.Max(0f, verticalRadii[2] - borders[2].GetWidth());
			verticalRadii[3] = Math.Max(0f, verticalRadii[3] - borders[2].GetWidth());
		}
		if (borders[3] != null)
		{
			array[3] = borders[3].GetWidth();
			outerBox[3] += borders[3].GetWidth();
			if (cornersX[3] < outerBox[3])
			{
				cornersX[3] = outerBox[3];
			}
			if (cornersX[0] < outerBox[3])
			{
				cornersX[0] = outerBox[3];
			}
			horizontalRadii[3] = Math.Max(0f, horizontalRadii[3] - borders[3].GetWidth());
			horizontalRadii[0] = Math.Max(0f, horizontalRadii[0] - borders[3].GetWidth());
		}
		return array;
	}

	/// <summary>
	/// Performs the drawing operation for all
	/// <see cref="T:iText.Layout.Renderer.IRenderer">children</see>
	/// of this renderer.
	/// </summary>
	/// <param name="drawContext">the context (canvas, document, etc.) of this drawing operation.</param>
	public virtual void DrawChildren(DrawContext drawContext)
	{
		IList<IRenderer> list = new List<IRenderer>();
		foreach (IRenderer childRenderer in childRenderers)
		{
			Transform property = childRenderer.GetProperty<Transform>(53);
			RootRenderer rootRenderer = GetRootRenderer();
			IList<IRenderer> waitingDrawing = ((rootRenderer != null && !rootRenderer.waitingDrawingElements.Contains(childRenderer)) ? rootRenderer.waitingDrawingElements : list);
			ProcessWaitingDrawing(childRenderer, property, waitingDrawing);
			if (!FloatingHelper.IsRendererFloating(childRenderer) && property == null)
			{
				childRenderer.Draw(drawContext);
			}
		}
		foreach (IRenderer item in list)
		{
			item.Draw(drawContext);
		}
	}

	/// <summary>
	/// Performs the drawing operation for the border of this renderer, if defined by the
	/// <see cref="F:iText.Layout.Properties.Property.BORDER_TOP" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.BORDER_RIGHT" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.BORDER_BOTTOM" />
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.BORDER_LEFT" />
	/// values in either
	/// the layout element or this
	/// <see cref="T:iText.Layout.Renderer.IRenderer" />
	/// itself.
	/// </summary>
	/// <param name="drawContext">the context (canvas, document, etc.) of this drawing operation</param>
	public virtual void DrawBorder(DrawContext drawContext)
	{
		Border[] borders = GetBorders();
		bool flag = false;
		Border[] array = borders;
		foreach (Border border in array)
		{
			flag = flag || border != null;
		}
		if (!flag)
		{
			return;
		}
		float num = ((borders[0] != null) ? borders[0].GetWidth() : 0f);
		float num2 = ((borders[1] != null) ? borders[1].GetWidth() : 0f);
		float num3 = ((borders[2] != null) ? borders[2].GetWidth() : 0f);
		float num4 = ((borders[3] != null) ? borders[3].GetWidth() : 0f);
		Rectangle borderAreaBBox = GetBorderAreaBBox();
		if (borderAreaBBox.GetWidth() < 0f || borderAreaBBox.GetHeight() < 0f)
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("The {0} rectangle has negative size. It will not be displayed.", new object[1] { "border" })));
			return;
		}
		float x = borderAreaBBox.GetX();
		float y = borderAreaBBox.GetY();
		float num5 = borderAreaBBox.GetX() + borderAreaBBox.GetWidth();
		float num6 = borderAreaBBox.GetY() + borderAreaBBox.GetHeight();
		bool flag2 = drawContext.IsTaggingEnabled();
		PdfCanvas canvas = drawContext.GetCanvas();
		if (flag2)
		{
			canvas.OpenTag(new CanvasArtifact());
		}
		Rectangle rectangle = ApplyMargins(occupiedArea.GetBBox().Clone(), GetMargins(), reverse: false);
		bool flag3 = ClipBorderArea(drawContext, rectangle);
		BorderRadius[] borderRadii = GetBorderRadii();
		float[] array2 = CalculateRadii(borderRadii, rectangle, horizontal: false);
		float[] array3 = CalculateRadii(borderRadii, rectangle, horizontal: true);
		for (int num7 = 0; num7 < 4; num7++)
		{
			array2[num7] = Math.Min(array2[num7], rectangle.GetHeight() / 2f);
			array3[num7] = Math.Min(array3[num7], rectangle.GetWidth() / 2f);
		}
		if (borders[0] != null)
		{
			if (0f != array3[0] || 0f != array2[0] || 0f != array3[1] || 0f != array2[1])
			{
				borders[0].Draw(canvas, x, num6, num5, num6, array3[0], array2[0], array3[1], array2[1], Border.Side.TOP, num4, num2);
			}
			else
			{
				borders[0].Draw(canvas, x, num6, num5, num6, Border.Side.TOP, num4, num2);
			}
		}
		if (borders[1] != null)
		{
			if (0f != array3[1] || 0f != array2[1] || 0f != array3[2] || 0f != array2[2])
			{
				borders[1].Draw(canvas, num5, num6, num5, y, array3[1], array2[1], array3[2], array2[2], Border.Side.RIGHT, num, num3);
			}
			else
			{
				borders[1].Draw(canvas, num5, num6, num5, y, Border.Side.RIGHT, num, num3);
			}
		}
		if (borders[2] != null)
		{
			if (0f != array3[2] || 0f != array2[2] || 0f != array3[3] || 0f != array2[3])
			{
				borders[2].Draw(canvas, num5, y, x, y, array3[2], array2[2], array3[3], array2[3], Border.Side.BOTTOM, num2, num4);
			}
			else
			{
				borders[2].Draw(canvas, num5, y, x, y, Border.Side.BOTTOM, num2, num4);
			}
		}
		if (borders[3] != null)
		{
			if (0f != array3[3] || 0f != array2[3] || 0f != array3[0] || 0f != array2[0])
			{
				borders[3].Draw(canvas, x, y, x, num6, array3[3], array2[3], array3[0], array2[0], Border.Side.LEFT, num3, num);
			}
			else
			{
				borders[3].Draw(canvas, x, y, x, num6, Border.Side.LEFT, num3, num);
			}
		}
		if (flag3)
		{
			drawContext.GetCanvas().RestoreState();
		}
		if (flag2)
		{
			canvas.CloseTag();
		}
	}

	/// <summary>
	/// Indicates whether this renderer is flushed or not, i.e. if
	/// <see cref="M:iText.Layout.Renderer.AbstractRenderer.Draw(iText.Layout.Renderer.DrawContext)" />
	/// has already
	/// been called.
	/// </summary>
	/// <returns>whether the renderer has been flushed</returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.Draw(iText.Layout.Renderer.DrawContext)" />
	public virtual bool IsFlushed()
	{
		return flushed;
	}

	/// <summary><inheritDoc /></summary>
	public virtual IRenderer SetParent(IRenderer parent)
	{
		this.parent = parent;
		return this;
	}

	/// <summary><inheritDoc /></summary>
	public virtual IRenderer GetParent()
	{
		return parent;
	}

	/// <summary><inheritDoc /></summary>
	public virtual void Move(float dxRight, float dyUp)
	{
		if (occupiedArea == null)
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Occupied area has not been initialized. {0}", new object[1] { "Moving won't be performed." })));
			return;
		}
		occupiedArea.GetBBox().MoveRight(dxRight);
		occupiedArea.GetBBox().MoveUp(dyUp);
		foreach (IRenderer childRenderer in childRenderers)
		{
			childRenderer.Move(dxRight, dyUp);
		}
		foreach (IRenderer positionedRenderer in positionedRenderers)
		{
			positionedRenderer.Move(dxRight, dyUp);
		}
	}

	/// <summary>
	/// Gets all rectangles that this
	/// <see cref="T:iText.Layout.Renderer.IRenderer" />
	/// can draw upon in the given area.
	/// </summary>
	/// <param name="area">
	/// a physical area on the
	/// <see cref="T:iText.Layout.Renderer.DrawContext" />
	/// </param>
	/// <returns>
	/// a list of
	/// <see cref="T:iText.Kernel.Geom.Rectangle">rectangles</see>
	/// </returns>
	public virtual IList<Rectangle> InitElementAreas(LayoutArea area)
	{
		return JavaCollectionsUtil.SingletonList<Rectangle>(area.GetBBox());
	}

	/// <summary>
	/// Gets the bounding box that contains all content written to the
	/// <see cref="T:iText.Layout.Renderer.DrawContext" />
	/// by this
	/// <see cref="T:iText.Layout.Renderer.IRenderer" />.
	/// </summary>
	/// <returns>
	/// the smallest
	/// <see cref="T:iText.Kernel.Geom.Rectangle" />
	/// that surrounds the content
	/// </returns>
	public virtual Rectangle GetOccupiedAreaBBox()
	{
		return occupiedArea.GetBBox().Clone();
	}

	/// <summary>Gets the border box of a renderer.</summary>
	/// <remarks>
	/// Gets the border box of a renderer.
	/// This is a box used to draw borders.
	/// </remarks>
	/// <returns>border box of a renderer</returns>
	public virtual Rectangle GetBorderAreaBBox()
	{
		Rectangle occupiedAreaBBox = GetOccupiedAreaBBox();
		ApplyMargins(occupiedAreaBBox, reverse: false);
		ApplyBorderBox(occupiedAreaBBox, reverse: false);
		return occupiedAreaBBox;
	}

	public virtual Rectangle GetInnerAreaBBox()
	{
		Rectangle occupiedAreaBBox = GetOccupiedAreaBBox();
		ApplyMargins(occupiedAreaBBox, reverse: false);
		ApplyBorderBox(occupiedAreaBBox, reverse: false);
		ApplyPaddings(occupiedAreaBBox, reverse: false);
		return occupiedAreaBBox;
	}

	/// <summary>Applies margins, borders and paddings of the renderer on the given rectangle.</summary>
	/// <param name="rect">a rectangle margins, borders and paddings will be applied on.</param>
	/// <param name="reverse">
	/// indicates whether margins, borders and paddings will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	internal virtual Rectangle ApplyMarginsBordersPaddings(Rectangle rect, bool reverse)
	{
		ApplyMargins(rect, reverse);
		ApplyBorderBox(rect, reverse);
		ApplyPaddings(rect, reverse);
		return rect;
	}

	/// <summary>Applies margins of the renderer on the given rectangle</summary>
	/// <param name="rect">a rectangle margins will be applied on.</param>
	/// <param name="reverse">
	/// indicates whether margins will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.GetMargins" />
	public virtual Rectangle ApplyMargins(Rectangle rect, bool reverse)
	{
		return ApplyMargins(rect, GetMargins(), reverse);
	}

	/// <summary>
	/// Applies the border box of the renderer on the given rectangle
	/// If the border of a certain side is null, the side will remain as it was.
	/// </summary>
	/// <param name="rect">a rectangle the border box will be applied on.</param>
	/// <param name="reverse">
	/// indicates whether the border box will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.GetBorders" />
	public virtual Rectangle ApplyBorderBox(Rectangle rect, bool reverse)
	{
		Border[] borders = GetBorders();
		return ApplyBorderBox(rect, borders, reverse);
	}

	/// <summary>Applies paddings of the renderer on the given rectangle</summary>
	/// <param name="rect">a rectangle paddings will be applied on.</param>
	/// <param name="reverse">
	/// indicates whether paddings will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.GetPaddings" />
	public virtual Rectangle ApplyPaddings(Rectangle rect, bool reverse)
	{
		return ApplyPaddings(rect, GetPaddings(), reverse);
	}

	public virtual bool IsFirstOnRootArea()
	{
		return IsFirstOnRootArea(checkRootAreaOnly: false);
	}

	protected internal virtual void ApplyDestinationsAndAnnotation(DrawContext drawContext)
	{
		ApplyDestination(drawContext.GetDocument());
		ApplyAction(drawContext.GetDocument());
		ApplyLinkAnnotation(drawContext.GetDocument());
	}

	protected internal static bool IsBorderBoxSizing(IRenderer renderer)
	{
		BoxSizingPropertyValue? property = renderer.GetProperty<BoxSizingPropertyValue?>(105);
		if (property.HasValue)
		{
			return property.Equals(BoxSizingPropertyValue.BORDER_BOX);
		}
		return false;
	}

	protected internal virtual bool IsOverflowProperty(OverflowPropertyValue? equalsTo, int overflowProperty)
	{
		return IsOverflowProperty(equalsTo, GetProperty<OverflowPropertyValue?>(overflowProperty));
	}

	protected internal static bool IsOverflowProperty(OverflowPropertyValue? equalsTo, IRenderer renderer, int overflowProperty)
	{
		return IsOverflowProperty(equalsTo, renderer.GetProperty<OverflowPropertyValue?>(overflowProperty));
	}

	protected internal static bool IsOverflowProperty(OverflowPropertyValue? equalsTo, OverflowPropertyValue? rendererOverflowProperty)
	{
		if (!equalsTo.Equals(rendererOverflowProperty))
		{
			if (equalsTo.Equals(OverflowPropertyValue.FIT))
			{
				return !rendererOverflowProperty.HasValue;
			}
			return false;
		}
		return true;
	}

	protected internal static bool IsOverflowFit(OverflowPropertyValue? rendererOverflowProperty)
	{
		if (rendererOverflowProperty.HasValue)
		{
			return OverflowPropertyValue.FIT.Equals(rendererOverflowProperty);
		}
		return true;
	}

	/// <summary>Replaces given property own value with the given value.</summary>
	/// <param name="property">the property to be replaced</param>
	/// <param name="replacementValue">the value with which property will be replaced</param>
	/// <typeparam name="T">the type associated with the property</typeparam>
	/// <returns>previous property value</returns>
	internal virtual T ReplaceOwnProperty<T>(int property, T replacementValue)
	{
		T ownProperty = GetOwnProperty<T>(property);
		SetProperty(property, replacementValue);
		return ownProperty;
	}

	/// <summary>Returns back own value of the given property.</summary>
	/// <param name="property">the property to be returned back</param>
	/// <param name="prevValue">the value which will be returned back</param>
	/// <typeparam name="T">the type associated with the property</typeparam>
	internal virtual void ReturnBackOwnProperty<T>(int property, T prevValue)
	{
		if (prevValue == null)
		{
			DeleteOwnProperty(property);
		}
		else
		{
			SetProperty(property, prevValue);
		}
	}

	/// <summary>Checks if this renderer has intrinsic aspect ratio.</summary>
	/// <returns>true, if aspect ratio is defined for this renderer, false otherwise</returns>
	internal virtual bool HasAspectRatio()
	{
		return false;
	}

	/// <summary>Gets intrinsic aspect ratio for this renderer.</summary>
	/// <returns>aspect ratio, if it is defined for this renderer, null otherwise</returns>
	internal virtual float? GetAspectRatio()
	{
		return null;
	}

	internal static void ProcessWaitingDrawing(IRenderer child, Transform transformProp, IList<IRenderer> waitingDrawing)
	{
		if (FloatingHelper.IsRendererFloating(child) || transformProp != null)
		{
			waitingDrawing.Add(child);
		}
		Border property = child.GetProperty<Border>(106);
		if (property != null && child is AbstractRenderer)
		{
			AbstractRenderer abstractRenderer = (AbstractRenderer)child;
			if (abstractRenderer.IsRelativePosition())
			{
				abstractRenderer.ApplyRelativePositioningTranslation(reverse: false);
			}
			Div div = new Div().SetNeutralRole();
			if (transformProp != null)
			{
				div.SetProperty(53, transformProp);
			}
			div.SetBorder(property);
			float num = property.GetWidth();
			if (abstractRenderer.GetPropertyAsFloat(107).HasValue)
			{
				num += abstractRenderer.GetPropertyAsFloat(107).Value;
			}
			DivRenderer divRenderer = new DivRenderer(div);
			divRenderer.SetParent(abstractRenderer.GetParent());
			Rectangle rectangle = abstractRenderer.ApplyMargins(abstractRenderer.occupiedArea.Clone().GetBBox(), reverse: false).MoveLeft(num).MoveDown(num);
			rectangle.SetWidth(rectangle.GetWidth() + 2f * num).SetHeight(rectangle.GetHeight() + 2f * num);
			divRenderer.occupiedArea = new LayoutArea(abstractRenderer.GetOccupiedArea().GetPageNumber(), rectangle);
			float width = divRenderer.GetProperty<Border>(13).GetWidth();
			float width2 = divRenderer.GetProperty<Border>(10).GetWidth();
			float width3 = divRenderer.GetProperty<Border>(11).GetWidth();
			float width4 = divRenderer.GetProperty<Border>(12).GetWidth();
			if (rectangle.GetWidth() >= width3 + width4 && rectangle.GetHeight() >= width + width2)
			{
				waitingDrawing.Add(divRenderer);
			}
			if (abstractRenderer.IsRelativePosition())
			{
				abstractRenderer.ApplyRelativePositioningTranslation(reverse: true);
			}
		}
	}

	/// <summary>Retrieves element's fixed content box width, if it's set.</summary>
	/// <remarks>
	/// Retrieves element's fixed content box width, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.MIN_WIDTH" />
	/// ,
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.MAX_WIDTH" />
	/// properties.
	/// </remarks>
	/// <param name="parentBoxWidth">
	/// width of the parent element content box.
	/// If element has relative width, it will be
	/// calculated relatively to this parameter.
	/// </param>
	/// <returns>element's fixed content box width or null if it's not set.</returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.HasAbsoluteUnitValue(System.Int32)" />
	protected internal virtual float? RetrieveWidth(float parentBoxWidth)
	{
		float? num = RetrieveUnitValue(parentBoxWidth, 80);
		float? num2 = RetrieveUnitValue(parentBoxWidth, 79);
		if (num2.HasValue && num.HasValue && num > num2)
		{
			num2 = num;
		}
		float? num3 = RetrieveUnitValue(parentBoxWidth, 77);
		if (num3.HasValue)
		{
			if (num2.HasValue)
			{
				num3 = ((num3 > num2) ? num2 : num3);
			}
			if (num.HasValue)
			{
				num3 = ((num3 < num) ? num : num3);
			}
		}
		else if (num2.HasValue)
		{
			num3 = ((num2 < parentBoxWidth) ? num2 : ((float?)null));
		}
		if (num3.HasValue && IsBorderBoxSizing(this))
		{
			num3 -= CalculatePaddingBorderWidth(this);
		}
		if (!num3.HasValue)
		{
			return null;
		}
		return Math.Max(0f, num3.Value);
	}

	/// <summary>Retrieves element's fixed content box max width, if it's set.</summary>
	/// <remarks>
	/// Retrieves element's fixed content box max width, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.MIN_WIDTH" />
	/// properties.
	/// </remarks>
	/// <param name="parentBoxWidth">
	/// width of the parent element content box.
	/// If element has relative width, it will be
	/// calculated relatively to this parameter.
	/// </param>
	/// <returns>element's fixed content box max width or null if it's not set.</returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.HasAbsoluteUnitValue(System.Int32)" />
	protected internal virtual float? RetrieveMaxWidth(float parentBoxWidth)
	{
		float? num = RetrieveUnitValue(parentBoxWidth, 79);
		if (num.HasValue)
		{
			float? num2 = RetrieveUnitValue(parentBoxWidth, 80);
			if (num2.HasValue && num2 > num)
			{
				num = num2;
			}
			if (IsBorderBoxSizing(this))
			{
				num -= CalculatePaddingBorderWidth(this);
			}
			if (!(num > 0f))
			{
				return 0f;
			}
			return num;
		}
		return null;
	}

	/// <summary>Retrieves element's fixed content box max width, if it's set.</summary>
	/// <remarks>
	/// Retrieves element's fixed content box max width, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <param name="parentBoxWidth">
	/// width of the parent element content box.
	/// If element has relative width, it will be
	/// calculated relatively to this parameter.
	/// </param>
	/// <returns>element's fixed content box max width or null if it's not set.</returns>
	/// <seealso cref="M:iText.Layout.Renderer.AbstractRenderer.HasAbsoluteUnitValue(System.Int32)" />
	protected internal virtual float? RetrieveMinWidth(float parentBoxWidth)
	{
		float? num = RetrieveUnitValue(parentBoxWidth, 80);
		if (num.HasValue)
		{
			if (IsBorderBoxSizing(this))
			{
				num -= CalculatePaddingBorderWidth(this);
			}
			if (!(num > 0f))
			{
				return 0f;
			}
			return num;
		}
		return null;
	}

	/// <summary>Updates fixed content box width value for this renderer.</summary>
	/// <remarks>
	/// Updates fixed content box width value for this renderer.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <param name="updatedWidthValue">element's new fixed content box width.</param>
	protected internal virtual void UpdateWidth(UnitValue updatedWidthValue)
	{
		if (updatedWidthValue.IsPointValue() && IsBorderBoxSizing(this))
		{
			updatedWidthValue.SetValue(updatedWidthValue.GetValue() + CalculatePaddingBorderWidth(this));
		}
		SetProperty(77, updatedWidthValue);
	}

	/// <summary>Retrieves the element's fixed content box height, if it's set.</summary>
	/// <remarks>
	/// Retrieves the element's fixed content box height, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.MIN_HEIGHT" />
	/// ,
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.MAX_HEIGHT" />
	/// properties.
	/// </remarks>
	/// <returns>element's fixed content box height or null if it's not set.</returns>
	protected internal virtual float? RetrieveHeight()
	{
		float? num = null;
		UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(27);
		float? num2 = ((parent == null) ? ((float?)null) : ((AbstractRenderer)parent).RetrieveResolvedDeclaredHeight());
		float? num3 = null;
		float? num4 = null;
		if (propertyAsUnitValue != null)
		{
			if (!num2.HasValue)
			{
				if (propertyAsUnitValue.IsPercentValue())
				{
					num = null;
				}
				else
				{
					UnitValue propertyAsUnitValue2 = GetPropertyAsUnitValue(85);
					if (propertyAsUnitValue2 != null && propertyAsUnitValue2.IsPointValue())
					{
						num3 = propertyAsUnitValue2.GetValue();
					}
					UnitValue propertyAsUnitValue3 = GetPropertyAsUnitValue(84);
					if (propertyAsUnitValue3 != null && propertyAsUnitValue3.IsPointValue())
					{
						num4 = propertyAsUnitValue3.GetValue();
					}
					num = propertyAsUnitValue.GetValue();
				}
			}
			else
			{
				num3 = RetrieveUnitValue(num2.Value, 85);
				num4 = RetrieveUnitValue(num2.Value, 84);
				num = RetrieveUnitValue(num2.Value, 27);
			}
			if (num4.HasValue && num3.HasValue && num3 > num4)
			{
				num4 = num3;
			}
			if (num.HasValue)
			{
				if (num4.HasValue)
				{
					num = ((num > num4) ? num4 : num);
				}
				if (num3.HasValue)
				{
					num = ((num < num3) ? num3 : num);
				}
			}
			if (num.HasValue && IsBorderBoxSizing(this))
			{
				num -= CalculatePaddingBorderHeight(this);
			}
		}
		if (!num.HasValue)
		{
			return null;
		}
		return Math.Max(0f, num.Value);
	}

	/// <summary>Calculates the element corner's border radii.</summary>
	/// <param name="radii">defines border radii of the element</param>
	/// <param name="area">defines the area of the element</param>
	/// <param name="horizontal">defines whether horizontal or vertical radii should be calculated</param>
	/// <returns>the element corner's border radii.</returns>
	private float[] CalculateRadii(BorderRadius[] radii, Rectangle area, bool horizontal)
	{
		float[] array = new float[4];
		for (int i = 0; i < 4; i++)
		{
			if (radii[i] != null)
			{
				UnitValue unitValue = (horizontal ? radii[i].GetHorizontalRadius() : radii[i].GetVerticalRadius());
				if (unitValue != null)
				{
					if (unitValue.GetUnitType() == 2)
					{
						array[i] = unitValue.GetValue() * (horizontal ? area.GetWidth() : area.GetHeight()) / 100f;
					}
					else
					{
						array[i] = unitValue.GetValue();
					}
				}
				else
				{
					array[i] = 0f;
				}
			}
			else
			{
				array[i] = 0f;
			}
		}
		return array;
	}

	/// <summary>Updates fixed content box height value for this renderer.</summary>
	/// <remarks>
	/// Updates fixed content box height value for this renderer.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <param name="updatedHeight">element's new fixed content box height, shall be not null.</param>
	protected internal virtual void UpdateHeight(UnitValue updatedHeight)
	{
		if (IsBorderBoxSizing(this) && updatedHeight.IsPointValue())
		{
			updatedHeight.SetValue(updatedHeight.GetValue() + CalculatePaddingBorderHeight(this));
		}
		SetProperty(27, updatedHeight);
	}

	/// <summary>Retrieve element's content box max-height, if it's set.</summary>
	/// <remarks>
	/// Retrieve element's content box max-height, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <returns>element's content box max-height or null if it's not set</returns>
	protected internal virtual float? RetrieveMaxHeight()
	{
		float? num = null;
		float? num2 = null;
		float? num3 = RetrieveDirectParentDeclaredHeight();
		UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(84);
		if (propertyAsUnitValue != null)
		{
			if (!num3.HasValue)
			{
				if (propertyAsUnitValue.IsPercentValue())
				{
					num = null;
				}
				else
				{
					num2 = RetrieveMinHeight();
					UnitValue propertyAsUnitValue2 = GetPropertyAsUnitValue(85);
					if (propertyAsUnitValue2 != null && propertyAsUnitValue2.IsPointValue())
					{
						num2 = propertyAsUnitValue2.GetValue();
					}
					num = propertyAsUnitValue.GetValue();
				}
			}
			else
			{
				num = RetrieveUnitValue(num3.Value, 84);
			}
			if (num.HasValue)
			{
				if (num2.HasValue && num2 > num)
				{
					num = num2;
				}
				if (IsBorderBoxSizing(this))
				{
					num -= CalculatePaddingBorderHeight(this);
				}
				if (!(num > 0f))
				{
					return 0f;
				}
				return num;
			}
		}
		return RetrieveHeight();
	}

	/// <summary>Updates content box max-height value for this renderer.</summary>
	/// <remarks>
	/// Updates content box max-height value for this renderer.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <param name="updatedMaxHeight">element's new content box max-height, shall be not null.</param>
	protected internal virtual void UpdateMaxHeight(UnitValue updatedMaxHeight)
	{
		if (IsBorderBoxSizing(this) && updatedMaxHeight.IsPointValue())
		{
			updatedMaxHeight.SetValue(updatedMaxHeight.GetValue() + CalculatePaddingBorderHeight(this));
		}
		SetProperty(84, updatedMaxHeight);
	}

	/// <summary>Retrieves element's content box min-height, if it's set.</summary>
	/// <remarks>
	/// Retrieves element's content box min-height, if it's set.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <returns>element's content box min-height or null if it's not set.</returns>
	protected internal virtual float? RetrieveMinHeight()
	{
		float? num = null;
		float? num2 = RetrieveDirectParentDeclaredHeight();
		UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(this, 85);
		if (propertyAsUnitValue != null)
		{
			num = (num2.HasValue ? RetrieveUnitValue(num2.Value, 85) : ((!propertyAsUnitValue.IsPercentValue()) ? new float?(propertyAsUnitValue.GetValue()) : ((float?)null)));
			if (num.HasValue)
			{
				if (IsBorderBoxSizing(this))
				{
					num -= CalculatePaddingBorderHeight(this);
				}
				if (!(num > 0f))
				{
					return 0f;
				}
				return num;
			}
		}
		return RetrieveHeight();
	}

	/// <summary>Updates content box min-height value for this renderer.</summary>
	/// <remarks>
	/// Updates content box min-height value for this renderer.
	/// Takes into account
	/// <see cref="F:iText.Layout.Properties.Property.BOX_SIZING" />
	/// property value.
	/// </remarks>
	/// <param name="updatedMinHeight">element's new content box min-height, shall be not null.</param>
	protected internal virtual void UpdateMinHeight(UnitValue updatedMinHeight)
	{
		if (IsBorderBoxSizing(this) && updatedMinHeight.IsPointValue())
		{
			updatedMinHeight.SetValue(updatedMinHeight.GetValue() + CalculatePaddingBorderHeight(this));
		}
		SetProperty(85, updatedMinHeight);
	}

	protected internal virtual float? RetrieveUnitValue(float baseValue, int property)
	{
		return RetrieveUnitValue(baseValue, property, pointOnly: false);
	}

	protected internal virtual float? RetrieveUnitValue(float baseValue, int property, bool pointOnly)
	{
		UnitValue property2 = GetProperty<UnitValue>(property);
		if (pointOnly && property2.GetUnitType() == 1)
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { property })));
		}
		if (property2 != null)
		{
			if (property2.GetUnitType() == 2)
			{
				return (property2.GetValue() != 100f) ? (baseValue * property2.GetValue() / 100f) : baseValue;
			}
			return property2.GetValue();
		}
		return null;
	}

	protected internal virtual IDictionary<int, object> GetOwnProperties()
	{
		return properties;
	}

	protected internal virtual void AddAllProperties(IDictionary<int, object> properties)
	{
		CommonsRuntime.AddAll<int, object>(this.properties, properties);
	}

	/// <summary>Gets the first yLine of the nested children recursively.</summary>
	/// <remarks>
	/// Gets the first yLine of the nested children recursively. E.g. for a list, this will be the yLine of the
	/// first item (if the first item is indeed a paragraph).
	/// NOTE: this method will not go further than the first child.
	/// </remarks>
	/// <returns>the first y line of the nested children, null if there is no text found</returns>
	protected internal virtual float? GetFirstYLineRecursively()
	{
		if (CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)childRenderers))
		{
			return null;
		}
		return ((AbstractRenderer)childRenderers[0]).GetFirstYLineRecursively();
	}

	protected internal virtual float? GetLastYLineRecursively()
	{
		if (!AllowLastYLineRecursiveExtraction())
		{
			return null;
		}
		for (int num = childRenderers.Count - 1; num >= 0; num--)
		{
			IRenderer renderer = childRenderers[num];
			if (renderer is AbstractRenderer)
			{
				float? lastYLineRecursively = ((AbstractRenderer)renderer).GetLastYLineRecursively();
				if (lastYLineRecursively.HasValue)
				{
					return lastYLineRecursively;
				}
			}
		}
		return null;
	}

	protected internal virtual bool AllowLastYLineRecursiveExtraction()
	{
		if (!IsOverflowProperty(OverflowPropertyValue.HIDDEN, 103))
		{
			return !IsOverflowProperty(OverflowPropertyValue.HIDDEN, 104);
		}
		return false;
	}

	/// <summary>Applies given margins on the given rectangle</summary>
	/// <param name="rect">a rectangle margins will be applied on.</param>
	/// <param name="margins">the margins to be applied on the given rectangle</param>
	/// <param name="reverse">
	/// indicates whether margins will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	protected internal virtual Rectangle ApplyMargins(Rectangle rect, UnitValue[] margins, bool reverse)
	{
		if (!margins[0].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 46 })));
		}
		if (!margins[1].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 45 })));
		}
		if (!margins[2].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 43 })));
		}
		if (!margins[3].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 44 })));
		}
		return rect.ApplyMargins(margins[0].GetValue(), margins[1].GetValue(), margins[2].GetValue(), margins[3].GetValue(), reverse);
	}

	/// <summary>
	/// Returns margins of the renderer
	/// [0] - top; [1] - right; [2] - bottom; [3] - left
	/// </summary>
	/// <returns>
	/// a
	/// <c>float[]</c>
	/// margins of the renderer
	/// </returns>
	protected internal virtual UnitValue[] GetMargins()
	{
		return GetMargins(this);
	}

	/// <summary>
	/// Returns paddings of the renderer
	/// [0] - top; [1] - right; [2] - bottom; [3] - left
	/// </summary>
	/// <returns>
	/// a
	/// <c>float[]</c>
	/// paddings of the renderer
	/// </returns>
	protected internal virtual UnitValue[] GetPaddings()
	{
		return GetPaddings(this);
	}

	/// <summary>Applies given paddings to the given rectangle.</summary>
	/// <param name="rect">a rectangle paddings will be applied on.</param>
	/// <param name="paddings">the paddings to be applied on the given rectangle</param>
	/// <param name="reverse">
	/// indicates whether paddings will be applied
	/// inside (in case of false) or outside (in case of true) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	protected internal virtual Rectangle ApplyPaddings(Rectangle rect, UnitValue[] paddings, bool reverse)
	{
		if (paddings[0] != null && !paddings[0].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 50 })));
		}
		if (paddings[1] != null && !paddings[1].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 49 })));
		}
		if (paddings[2] != null && !paddings[2].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 47 })));
		}
		if (paddings[3] != null && !paddings[3].IsPointValue())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 48 })));
		}
		return rect.ApplyMargins((paddings[0] != null) ? paddings[0].GetValue() : 0f, (paddings[1] != null) ? paddings[1].GetValue() : 0f, (paddings[2] != null) ? paddings[2].GetValue() : 0f, (paddings[3] != null) ? paddings[3].GetValue() : 0f, reverse);
	}

	protected internal virtual void ApplyAbsolutePosition(Rectangle parentRect)
	{
		float? propertyAsFloat = GetPropertyAsFloat(73);
		float? propertyAsFloat2 = GetPropertyAsFloat(14);
		float? propertyAsFloat3 = GetPropertyAsFloat(34);
		float? num = GetPropertyAsFloat(54);
		if (!num.HasValue && !propertyAsFloat3.HasValue && BaseDirection.RIGHT_TO_LEFT == GetProperty<BaseDirection?>(7))
		{
			num = 0f;
		}
		try
		{
			if (num.HasValue)
			{
				Move(parentRect.GetRight() - num.Value - occupiedArea.GetBBox().GetRight(), 0f);
			}
			if (propertyAsFloat3.HasValue)
			{
				Move(parentRect.GetLeft() + propertyAsFloat3.Value - occupiedArea.GetBBox().GetLeft(), 0f);
			}
			if (propertyAsFloat.HasValue)
			{
				Move(0f, parentRect.GetTop() - propertyAsFloat.Value - occupiedArea.GetBBox().GetTop());
			}
			if (propertyAsFloat2.HasValue)
			{
				Move(0f, parentRect.GetBottom() + propertyAsFloat2.Value - occupiedArea.GetBBox().GetBottom());
			}
			if (!propertyAsFloat3.HasValue && !num.HasValue)
			{
				float? propertyAsFloat4 = GetPropertyAsFloat(163);
				if (!propertyAsFloat4.HasValue)
				{
					Move(parentRect.GetLeft() - occupiedArea.GetBBox().GetLeft(), 0f);
				}
				else
				{
					Move(propertyAsFloat4.Value - occupiedArea.GetBBox().GetX(), 0f);
				}
			}
			if (!propertyAsFloat.HasValue && !propertyAsFloat2.HasValue)
			{
				float? propertyAsFloat5 = GetPropertyAsFloat(162);
				if (!propertyAsFloat5.HasValue)
				{
					Move(0f, parentRect.GetTop() - occupiedArea.GetBBox().GetTop());
				}
				else
				{
					Move(0f, propertyAsFloat5.Value - occupiedArea.GetBBox().GetHeight() - occupiedArea.GetBBox().GetY());
				}
			}
		}
		catch (Exception)
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Occupied area has not been initialized. {0}", new object[1] { "Absolute positioning might be applied incorrectly." })));
		}
	}

	/// <summary>Applies the given border box (borders) on the given rectangle</summary>
	/// <param name="rect">a rectangle paddings will be applied on.</param>
	/// <param name="borders">
	/// the
	/// <see cref="T:iText.Layout.Borders.Border">borders</see>
	/// to be applied on the given rectangle
	/// </param>
	/// <param name="reverse">
	/// indicates whether the border box will be applied
	/// inside (in case of false) or outside (in case of false) the rectangle.
	/// </param>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle">border box</see>
	/// of the renderer
	/// </returns>
	protected internal virtual Rectangle ApplyBorderBox(Rectangle rect, Border[] borders, bool reverse)
	{
		float topIndent = ((borders[0] != null) ? borders[0].GetWidth() : 0f);
		float rightIndent = ((borders[1] != null) ? borders[1].GetWidth() : 0f);
		float bottomIndent = ((borders[2] != null) ? borders[2].GetWidth() : 0f);
		float leftIndent = ((borders[3] != null) ? borders[3].GetWidth() : 0f);
		return rect.ApplyMargins(topIndent, rightIndent, bottomIndent, leftIndent, reverse);
	}

	protected internal virtual void ApplyRelativePositioningTranslation(bool reverse)
	{
		if (reverse == relativePositioningTranslationApplied)
		{
			float num = GetPropertyAsFloat(73, 0f).Value;
			float num2 = GetPropertyAsFloat(14, 0f).Value;
			float num3 = GetPropertyAsFloat(34, 0f).Value;
			float num4 = GetPropertyAsFloat(54, 0f).Value;
			int num5 = ((!reverse) ? 1 : (-1));
			float num6 = ((num3 != 0f) ? (num3 * (float)num5) : ((0f - num4) * (float)num5));
			float num7 = ((num != 0f) ? ((0f - num) * (float)num5) : (num2 * (float)num5));
			if (num6 != 0f || num7 != 0f)
			{
				Move(num6, num7);
			}
			relativePositioningTranslationApplied = !reverse;
		}
	}

	protected internal virtual void ApplyDestination(PdfDocument document)
	{
		ICollection<object> property = GetProperty<ICollection<object>>(17);
		if (property == null)
		{
			return;
		}
		foreach (object item in property)
		{
			string text = null;
			PdfDictionary pdfDictionary = null;
			if (item == null)
			{
				continue;
			}
			if (item is string)
			{
				text = (string)item;
			}
			else if (((object)CHECK_TUPLE2_TYPE).GetType().Equals(item.GetType()))
			{
				Tuple2<string, PdfDictionary> obj = (Tuple2<string, PdfDictionary>)item;
				text = obj.GetFirst();
				pdfDictionary = obj.GetSecond();
			}
			if (text != null)
			{
				int pageNumber = occupiedArea.GetPageNumber();
				if (pageNumber < 1 || pageNumber > document.GetNumberOfPages())
				{
					string logMessageArg = "Property.DESTINATION, which specifies this element location as destination, see ElementPropertyContainer.setDestination.";
					LOGGER.Warn((Func<string>)(() => MessageFormatUtil.Format("Unable to apply page dependent property, because the page on which element is drawn is unknown. Usually this means that element was added to the Canvas instance that was created not with constructor taking PdfPage as argument. Not processed property: {0}", new object[1] { logMessageArg })));
					return;
				}
				PdfArray pdfArray = new PdfArray();
				pdfArray.Add(document.GetPage(pageNumber).GetPdfObject());
				pdfArray.Add(PdfName.XYZ);
				pdfArray.Add(new PdfNumber(occupiedArea.GetBBox().GetX()));
				pdfArray.Add(new PdfNumber(occupiedArea.GetBBox().GetY() + occupiedArea.GetBBox().GetHeight()));
				pdfArray.Add(new PdfNumber(0));
				document.AddNamedDestination(text, pdfArray.MakeIndirect(document));
			}
			bool flag = document.GetPdfVersion().CompareTo(PdfVersion.PDF_2_0) >= 0;
			if (pdfDictionary != null && flag && document.IsTagged())
			{
				PdfStructureDestination pdfStructureDestination = PdfStructureDestination.CreateFit(GetCurrentStructElem(document));
				pdfDictionary.Put(PdfName.SD, pdfStructureDestination.GetPdfObject());
			}
		}
		DeleteProperty(17);
	}

	protected internal virtual void ApplyAction(PdfDocument document)
	{
		PdfAction property = GetProperty<PdfAction>(1);
		if (property == null)
		{
			return;
		}
		PdfLinkAnnotation pdfLinkAnnotation = GetProperty<PdfLinkAnnotation>(88);
		if (pdfLinkAnnotation == null)
		{
			pdfLinkAnnotation = (PdfLinkAnnotation)new PdfLinkAnnotation(new Rectangle(0f, 0f, 0f, 0f)).SetFlags(4);
			Border property2 = GetProperty<Border>(11);
			if (property2 != null)
			{
				pdfLinkAnnotation.SetBorder(new PdfArray(new float[3]
				{
					0f,
					0f,
					property2.GetWidth()
				}));
			}
			else
			{
				pdfLinkAnnotation.SetBorder(new PdfArray(new float[3]));
			}
			SetProperty(88, pdfLinkAnnotation);
		}
		pdfLinkAnnotation.SetAction(property);
	}

	protected internal virtual void ApplyLinkAnnotation(PdfDocument document)
	{
		PdfLinkAnnotation property = GetProperty<PdfLinkAnnotation>(88);
		if (property == null)
		{
			return;
		}
		int pageNumber = occupiedArea.GetPageNumber();
		if (pageNumber < 1 || pageNumber > document.GetNumberOfPages())
		{
			string logMessageArg = "Property.LINK_ANNOTATION, which specifies a link associated with this element content area, see com.itextpdf.layout.element.Link.";
			LOGGER.Warn((Func<string>)(() => MessageFormatUtil.Format("Unable to apply page dependent property, because the page on which element is drawn is unknown. Usually this means that element was added to the Canvas instance that was created not with constructor taking PdfPage as argument. Not processed property: {0}", new object[1] { logMessageArg })));
			return;
		}
		property = (PdfLinkAnnotation)PdfAnnotation.MakeAnnotation((PdfDictionary)property.GetPdfObject().Clone());
		Rectangle rectangle = CalculateAbsolutePdfBBox();
		property.SetRectangle(new PdfArray(rectangle));
		PdfPage page = document.GetPage(pageNumber);
		if (page.IsFlushed())
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Page was flushed. {0} will not be performed.", new object[1] { "link annotation applying" })));
		}
		else
		{
			page.AddAnnotation(property);
		}
	}

	/// <summary>Retrieve the resolved height declaration.</summary>
	/// <remarks>
	/// Retrieve the resolved height declaration.
	/// If it has a relative height declaration,
	/// <see cref="M:iText.Layout.Renderer.AbstractRenderer.RetrieveHeight" />
	/// is called.
	/// </remarks>
	/// <returns>
	///
	/// <see langword="null" />
	/// if no height declaration is set on the parent, or if its own height declaration
	/// cannot be resolved. The float value of the resolved height otherwise
	/// </returns>
	protected internal virtual float? RetrieveResolvedDeclaredHeight()
	{
		if (GetProperty<UnitValue>(27) != null)
		{
			UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(this, 27);
			if (propertyAsUnitValue.IsPointValue())
			{
				return propertyAsUnitValue.GetValue();
			}
			return RetrieveHeight();
		}
		return null;
	}

	/// <summary>Retrieve the direct parent's absolute height property</summary>
	/// <returns>the direct parent's absolute height property value if it exists, null otherwise</returns>
	private float? RetrieveDirectParentDeclaredHeight()
	{
		if (parent != null && parent.GetProperty<UnitValue>(27) != null)
		{
			UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(parent, 27);
			if (propertyAsUnitValue.IsPointValue())
			{
				return propertyAsUnitValue.GetValue();
			}
		}
		return null;
	}

	protected internal virtual void UpdateHeightsOnSplit(bool wasHeightClipped, AbstractRenderer splitRenderer, AbstractRenderer overflowRenderer)
	{
		UpdateHeightsOnSplit(occupiedArea.GetBBox().GetHeight(), wasHeightClipped, splitRenderer, overflowRenderer, enlargeOccupiedAreaOnHeightWasClipped: true);
	}

	internal virtual void UpdateHeightsOnSplit(float usedHeight, bool wasHeightClipped, AbstractRenderer splitRenderer, AbstractRenderer overflowRenderer, bool enlargeOccupiedAreaOnHeightWasClipped)
	{
		if (wasHeightClipped)
		{
			LOGGER.Warn((Func<string>)(() => "Element content was clipped because some height properties are set."));
			if (enlargeOccupiedAreaOnHeightWasClipped)
			{
				float? num = RetrieveMaxHeight();
				splitRenderer.occupiedArea.GetBBox().MoveDown(num.Value - usedHeight).SetHeight(num.Value);
				usedHeight = num.Value;
			}
		}
		if (overflowRenderer == null || IsKeepTogether())
		{
			return;
		}
		float? num2 = ((parent == null) ? ((float?)null) : ((AbstractRenderer)parent).RetrieveResolvedDeclaredHeight());
		UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(this, 84);
		if (propertyAsUnitValue != null)
		{
			if (propertyAsUnitValue.IsPointValue())
			{
				UnitValue updatedMaxHeight = UnitValue.CreatePointValue((RetrieveMaxHeight() - usedHeight).Value);
				overflowRenderer.UpdateMaxHeight(updatedMaxHeight);
			}
			else if (num2.HasValue)
			{
				float num3 = usedHeight / num2.Value * 100f;
				float value = propertyAsUnitValue.GetValue() - num3;
				overflowRenderer.UpdateMinHeight(UnitValue.CreatePercentValue(value));
			}
		}
		UnitValue propertyAsUnitValue2 = GetPropertyAsUnitValue(this, 85);
		if (propertyAsUnitValue2 != null)
		{
			if (propertyAsUnitValue2.IsPointValue())
			{
				UnitValue updatedMinHeight = UnitValue.CreatePointValue((RetrieveMinHeight() - usedHeight).Value);
				overflowRenderer.UpdateMinHeight(updatedMinHeight);
			}
			else if (num2.HasValue)
			{
				float num4 = usedHeight / num2.Value * 100f;
				float value2 = propertyAsUnitValue2.GetValue() - num4;
				overflowRenderer.UpdateMinHeight(UnitValue.CreatePercentValue(value2));
			}
		}
		UnitValue propertyAsUnitValue3 = GetPropertyAsUnitValue(this, 27);
		if (propertyAsUnitValue3 != null)
		{
			if (propertyAsUnitValue3.IsPointValue())
			{
				UnitValue updatedHeight = UnitValue.CreatePointValue((RetrieveHeight() - usedHeight).Value);
				overflowRenderer.UpdateHeight(updatedHeight);
			}
			else if (num2.HasValue)
			{
				float num5 = usedHeight / num2.Value * 100f;
				float value3 = propertyAsUnitValue3.GetValue() - num5;
				overflowRenderer.UpdateMinHeight(UnitValue.CreatePercentValue(value3));
			}
		}
	}

	/// <summary>Calculates min and max width values for current renderer.</summary>
	/// <returns>
	/// instance of
	/// <see cref="T:iText.Layout.Minmaxwidth.MinMaxWidth" />
	/// </returns>
	public virtual MinMaxWidth GetMinMaxWidth()
	{
		return MinMaxWidthUtils.CountDefaultMinMaxWidth(this);
	}

	/// <summary>Calculates min and max width values for current renderer.</summary>
	/// <param name="areaMaxWidth">max width of the area on which current renderer will be laid out</param>
	/// <returns>
	/// instance of
	/// <see cref="T:iText.Layout.Minmaxwidth.MinMaxWidth" />
	/// </returns>
	public virtual MinMaxWidth GetMinMaxWidth(float? areaMaxWidth)
	{
		if (areaMaxWidth.HasValue)
		{
			return MinMaxWidthUtils.CountDefaultMinMaxWidth(this, areaMaxWidth.Value);
		}
		return GetMinMaxWidth();
	}

	protected internal virtual bool SetMinMaxWidthBasedOnFixedWidth(MinMaxWidth minMaxWidth)
	{
		if (HasAbsoluteUnitValue(77))
		{
			float? num = RetrieveWidth(0f);
			if (num.HasValue)
			{
				minMaxWidth.SetChildrenMaxWidth(num.Value);
				minMaxWidth.SetChildrenMinWidth(num.Value);
				return true;
			}
		}
		return false;
	}

	protected internal virtual bool IsNotFittingHeight(LayoutArea layoutArea)
	{
		if (!IsPositioned())
		{
			return occupiedArea.GetBBox().GetHeight() > layoutArea.GetBBox().GetHeight();
		}
		return false;
	}

	protected internal virtual bool IsNotFittingWidth(LayoutArea layoutArea)
	{
		if (!IsPositioned())
		{
			return occupiedArea.GetBBox().GetWidth() > layoutArea.GetBBox().GetWidth();
		}
		return false;
	}

	protected internal virtual bool IsNotFittingLayoutArea(LayoutArea layoutArea)
	{
		if (!IsNotFittingHeight(layoutArea))
		{
			return IsNotFittingWidth(layoutArea);
		}
		return true;
	}

	/// <summary>Indicates whether the renderer's position is fixed or not.</summary>
	/// <returns>
	/// a
	/// <c>boolean</c>
	/// </returns>
	protected internal virtual bool IsPositioned()
	{
		return !IsStaticLayout();
	}

	/// <summary>Indicates whether the renderer's position is fixed or not.</summary>
	/// <returns>
	/// a
	/// <c>boolean</c>
	/// </returns>
	protected internal virtual bool IsFixedLayout()
	{
		object property = GetProperty<object>(52);
		return Convert.ToInt32(4).Equals(property);
	}

	protected internal virtual bool IsStaticLayout()
	{
		object property = GetProperty<object>(52);
		if (property != null)
		{
			return Convert.ToInt32(1).Equals(property);
		}
		return true;
	}

	protected internal virtual bool IsRelativePosition()
	{
		int? propertyAsInteger = GetPropertyAsInteger(52);
		return Convert.ToInt32(2).Equals(propertyAsInteger);
	}

	protected internal virtual bool IsAbsolutePosition()
	{
		int? propertyAsInteger = GetPropertyAsInteger(52);
		return Convert.ToInt32(3).Equals(propertyAsInteger);
	}

	protected internal virtual bool IsKeepTogether()
	{
		return IsKeepTogether(null);
	}

	internal virtual bool IsKeepTogether(IRenderer causeOfNothing)
	{
		if (true.Equals(GetPropertyAsBoolean(32)))
		{
			return !(causeOfNothing is AreaBreakRenderer);
		}
		return false;
	}

	protected internal virtual void AlignChildHorizontally(IRenderer childRenderer, Rectangle currentArea)
	{
		float width = currentArea.GetWidth();
		HorizontalAlignment? property = childRenderer.GetProperty<HorizontalAlignment?>(28);
		if (!property.HasValue || property == HorizontalAlignment.LEFT)
		{
			return;
		}
		float num = width - childRenderer.GetOccupiedArea().GetBBox().GetWidth();
		if (!(num > 0f))
		{
			return;
		}
		try
		{
			if (property.HasValue)
			{
				switch (property.GetValueOrDefault())
				{
				case HorizontalAlignment.RIGHT:
					childRenderer.Move(num, 0f);
					break;
				case HorizontalAlignment.CENTER:
					childRenderer.Move(num / 2f, 0f);
					break;
				}
			}
		}
		catch (NullReferenceException)
		{
			LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Occupied area has not been initialized. {0}", new object[1] { "Some of the children might not end up aligned horizontally." })));
		}
	}

	/// <summary>Gets borders of the element in the specified order: top, right, bottom, left.</summary>
	/// <returns>
	/// an array of BorderDrawer objects.
	/// In case when certain border isn't set <c>Property.BORDER</c> is used,
	/// and if <c>Property.BORDER</c> is also not set then <c>null</c> is returned
	/// on position of this border
	/// </returns>
	protected internal virtual Border[] GetBorders()
	{
		return GetBorders(this);
	}

	/// <summary>Gets border radii of the element in the specified order: top-left, top-right, bottom-right, bottom-left.
	///     </summary>
	/// <returns>
	/// an array of BorderRadius objects.
	/// In case when certain border radius isn't set <c>Property.BORDER_RADIUS</c> is used,
	/// and if <c>Property.BORDER_RADIUS</c> is also not set then <c>null</c> is returned
	/// on position of this border radius
	/// </returns>
	protected internal virtual BorderRadius[] GetBorderRadii()
	{
		return GetBorderRadii(this);
	}

	protected internal virtual AbstractRenderer SetBorders(Border border, int borderNumber)
	{
		switch (borderNumber)
		{
		case 0:
			SetProperty(13, border);
			break;
		case 1:
			SetProperty(12, border);
			break;
		case 2:
			SetProperty(10, border);
			break;
		case 3:
			SetProperty(11, border);
			break;
		}
		return this;
	}

	/// <summary>
	/// Calculates the bounding box of the content in the coordinate system of the pdf entity on which content is placed,
	/// e.g. document page or form xObject.
	/// </summary>
	/// <remarks>
	/// Calculates the bounding box of the content in the coordinate system of the pdf entity on which content is placed,
	/// e.g. document page or form xObject. This is particularly useful for the cases when element is nested in the rotated
	/// element.
	/// </remarks>
	/// <returns>
	/// a
	/// <see cref="T:iText.Kernel.Geom.Rectangle" />
	/// which is a bbox of the content not relative to the parent's layout area but rather to
	/// some pdf entity coordinate system.
	/// </returns>
	protected internal virtual Rectangle CalculateAbsolutePdfBBox()
	{
		Rectangle occupiedAreaBBox = GetOccupiedAreaBBox();
		IList<Point> points = RectangleToPointsList(occupiedAreaBBox);
		AbstractRenderer abstractRenderer = this;
		while (abstractRenderer.parent != null)
		{
			if (abstractRenderer is BlockRenderer && abstractRenderer.GetProperty<float?>(55).HasValue)
			{
				AffineTransform transform = ((BlockRenderer)abstractRenderer).CreateRotationTransformInsideOccupiedArea();
				TransformPoints(points, transform);
			}
			if (abstractRenderer.GetProperty<Transform>(53) != null && (abstractRenderer is BlockRenderer || abstractRenderer is ImageRenderer || abstractRenderer is TableRenderer))
			{
				AffineTransform transform2 = abstractRenderer.CreateTransformationInsideOccupiedArea();
				TransformPoints(points, transform2);
			}
			abstractRenderer = (AbstractRenderer)abstractRenderer.parent;
		}
		return CalculateBBox(points);
	}

	/// <summary>Calculates bounding box around points.</summary>
	/// <param name="points">list of the points calculated bbox will enclose.</param>
	/// <returns>array of float values which denote left, bottom, right, top lines of bbox in this specific order</returns>
	protected internal virtual Rectangle CalculateBBox(IList<Point> points)
	{
		return Rectangle.CalculateBBox(points);
	}

	protected internal virtual IList<Point> RectangleToPointsList(Rectangle rect)
	{
		return JavaUtil.ArraysAsList<Point>(rect.ToPointsArray());
	}

	protected internal virtual IList<Point> TransformPoints(IList<Point> points, AffineTransform transform)
	{
		foreach (Point point in points)
		{
			transform.Transform(point, point);
		}
		return points;
	}

	/// <summary>
	/// This method calculates the shift needed to be applied to the points in order to position
	/// upper and left borders of their bounding box at the given lines.
	/// </summary>
	/// <param name="left">x coordinate at which points bbox left border is to be aligned</param>
	/// <param name="top">y coordinate at which points bbox upper border is to be aligned</param>
	/// <param name="points">the points, which bbox will be aligned at the given position</param>
	/// <returns>
	/// array of two floats, where first element denotes x-coordinate shift and the second
	/// element denotes y-coordinate shift which are needed to align points bbox at the given lines.
	/// </returns>
	protected internal virtual float[] CalculateShiftToPositionBBoxOfPointsAt(float left, float top, IList<Point> points)
	{
		double num = double.MaxValue;
		double num2 = double.MinValue;
		foreach (Point point in points)
		{
			num = Math.Min(point.GetX(), num);
			num2 = Math.Max(point.GetY(), num2);
		}
		float num3 = (float)((double)left - num);
		float num4 = (float)((double)top - num2);
		return new float[2] { num3, num4 };
	}

	/// <summary>Check if corresponding property has point value.</summary>
	/// <param name="property">
	///
	/// <see cref="T:iText.Layout.Properties.Property" />
	/// </param>
	/// <returns>false if property value either null, or percent, otherwise true.</returns>
	protected internal virtual bool HasAbsoluteUnitValue(int property)
	{
		return GetProperty<UnitValue>(property)?.IsPointValue() ?? false;
	}

	/// <summary>Check if corresponding property has relative value.</summary>
	/// <param name="property">
	///
	/// <see cref="T:iText.Layout.Properties.Property" />
	/// </param>
	/// <returns>false if property value either null, or point, otherwise true.</returns>
	protected internal virtual bool HasRelativeUnitValue(int property)
	{
		return GetProperty<UnitValue>(property)?.IsPercentValue() ?? false;
	}

	internal virtual bool IsFirstOnRootArea(bool checkRootAreaOnly)
	{
		bool flag = true;
		IRenderer renderer = this;
		while (flag && renderer.GetParent() != null)
		{
			IRenderer renderer2 = renderer.GetParent();
			if (renderer2 is RootRenderer)
			{
				flag = ((RootRenderer)renderer2).currentArea.IsEmptyArea();
			}
			else
			{
				if (renderer2.GetOccupiedArea() == null)
				{
					break;
				}
				if (!checkRootAreaOnly)
				{
					flag = renderer2.GetOccupiedArea().GetBBox().GetHeight() < 0.0001f;
				}
			}
			renderer = renderer2;
		}
		return flag;
	}

	/// <summary>Gets pdf document from root renderers.</summary>
	/// <returns>PdfDocument, or null if there are no document</returns>
	internal virtual PdfDocument GetPdfDocument()
	{
		RootRenderer rootRenderer = GetRootRenderer();
		if (rootRenderer is DocumentRenderer)
		{
			return ((DocumentRenderer)rootRenderer).document.GetPdfDocument();
		}
		if (rootRenderer is CanvasRenderer)
		{
			return ((CanvasRenderer)rootRenderer).canvas.GetPdfDocument();
		}
		return null;
	}

	internal virtual RootRenderer GetRootRenderer()
	{
		IRenderer renderer = this;
		while (renderer is AbstractRenderer)
		{
			if (renderer is RootRenderer)
			{
				return (RootRenderer)renderer;
			}
			renderer = ((AbstractRenderer)renderer).GetParent();
		}
		return null;
	}

	internal static float CalculateAdditionalWidth(AbstractRenderer renderer)
	{
		Rectangle rectangle = new Rectangle(0f, 0f);
		renderer.ApplyMargins(rectangle, reverse: true);
		renderer.ApplyBorderBox(rectangle, reverse: true);
		renderer.ApplyPaddings(rectangle, reverse: true);
		return rectangle.GetWidth();
	}

	internal static bool VerticalCoordinateMissingForAbsolutePosition(IRenderer renderer)
	{
		if (!renderer.HasProperty(73))
		{
			return !renderer.HasProperty(14);
		}
		return false;
	}

	internal static bool HorizontalCoordinateMissingForAbsolutePosition(IRenderer renderer)
	{
		if (!renderer.HasProperty(34))
		{
			return !renderer.HasProperty(54);
		}
		return false;
	}

	internal static float? GetPropertyAsFloat(IRenderer renderer, int property)
	{
		return NumberUtil.AsFloat(renderer.GetProperty<object>(property));
	}

	/// <summary>
	/// Returns the property of the renderer as a UnitValue if it exists and is a UnitValue,
	/// <see langword="null" />
	/// otherwise.
	/// </summary>
	/// <param name="renderer">renderer to retrieve the property from</param>
	/// <param name="property">key for the property to retrieve</param>
	/// <returns>
	/// UnitValue if the property is present and is a UnitValue,
	/// <see langword="null" />
	/// otherwise
	/// </returns>
	internal static UnitValue GetPropertyAsUnitValue(IRenderer renderer, int property)
	{
		return renderer.GetProperty<UnitValue>(property);
	}

	internal virtual void ShrinkOccupiedAreaForAbsolutePosition()
	{
		if (IsAbsolutePosition())
		{
			float? propertyAsFloat = GetPropertyAsFloat(34);
			float? propertyAsFloat2 = GetPropertyAsFloat(54);
			UnitValue property = GetProperty<UnitValue>(77);
			if (!propertyAsFloat.HasValue && !propertyAsFloat2.HasValue && property == null)
			{
				occupiedArea.GetBBox().SetWidth(0f);
			}
		}
	}

	internal virtual void DrawPositionedChildren(DrawContext drawContext)
	{
		foreach (IRenderer positionedRenderer in positionedRenderers)
		{
			positionedRenderer.Draw(drawContext);
		}
	}

	internal virtual FontCharacteristics CreateFontCharacteristics()
	{
		FontCharacteristics fontCharacteristics = new FontCharacteristics();
		if (HasProperty(95))
		{
			fontCharacteristics.SetFontWeight((string)GetProperty<object>(95));
		}
		if (HasProperty(94))
		{
			fontCharacteristics.SetFontStyle((string)GetProperty<object>(94));
		}
		return fontCharacteristics;
	}

	/// <summary>
	/// Gets any valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// for this renderer, based on
	/// <see cref="F:iText.Layout.Properties.Property.FONT" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.FONT_PROVIDER" />
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.FONT_SET" />
	/// properties.
	/// </summary>
	/// <remarks>
	/// Gets any valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// for this renderer, based on
	/// <see cref="F:iText.Layout.Properties.Property.FONT" />
	/// ,
	/// <see cref="F:iText.Layout.Properties.Property.FONT_PROVIDER" />
	/// and
	/// <see cref="F:iText.Layout.Properties.Property.FONT_SET" />
	/// properties.
	/// This method will not change font property of renderer. Also, it is not guarantied that returned font will contain
	/// all glyphs used in renderer or its children.
	/// <para />
	/// This method is usually needed for evaluating some layout characteristics like ascender or descender.
	/// </remarks>
	/// <returns>
	/// a valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// instance based on renderer
	/// <see cref="F:iText.Layout.Properties.Property.FONT" />
	/// property.
	/// </returns>
	internal virtual PdfFont ResolveFirstPdfFont()
	{
		object property = GetProperty<object>(20);
		if (property is PdfFont)
		{
			return (PdfFont)property;
		}
		if (property is string[])
		{
			FontProvider property2 = GetProperty<FontProvider>(91);
			if (property2 == null)
			{
				throw new InvalidOperationException("FontProvider and FontSet are empty. Cannot resolve font family name (see ElementPropertyContainer#setFontFamily) without initialized FontProvider (see RootElement#setFontProvider).");
			}
			FontSet property3 = GetProperty<FontSet>(98);
			if (property2.GetFontSet().IsEmpty() && (property3 == null || property3.IsEmpty()))
			{
				throw new InvalidOperationException("FontProvider and FontSet are empty. Cannot resolve font family name (see ElementPropertyContainer#setFontFamily) without initialized FontProvider (see RootElement#setFontProvider).");
			}
			FontCharacteristics fc = CreateFontCharacteristics();
			return ResolveFirstPdfFont((string[])property, property2, fc, property3);
		}
		throw new InvalidOperationException("String[] or PdfFont expected as value of FONT property");
	}

	/// <summary>
	/// Get first valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// for this renderer, based on given font-families, font provider and font characteristics.
	/// </summary>
	/// <remarks>
	/// Get first valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// for this renderer, based on given font-families, font provider and font characteristics.
	/// This method will not change font property of renderer. Also, it is not guarantied that returned font will contain
	/// all glyphs used in renderer or its children.
	/// <para />
	/// This method is usually needed for evaluating some layout characteristics like ascender or descender.
	/// </remarks>
	/// <returns>
	/// a valid
	/// <see cref="T:iText.Kernel.Font.PdfFont" />
	/// instance based on renderer
	/// <see cref="F:iText.Layout.Properties.Property.FONT" />
	/// property.
	/// </returns>
	internal virtual PdfFont ResolveFirstPdfFont(string[] font, FontProvider provider, FontCharacteristics fc, FontSet additionalFonts)
	{
		FontSelector fontSelector = provider.GetFontSelector(JavaUtil.ArraysAsList<string>(font), fc, additionalFonts);
		return provider.GetPdfFont(fontSelector.BestMatch(), additionalFonts);
	}

	internal static Border[] GetBorders(IRenderer renderer)
	{
		Border property = renderer.GetProperty<Border>(13);
		Border property2 = renderer.GetProperty<Border>(12);
		Border property3 = renderer.GetProperty<Border>(10);
		Border property4 = renderer.GetProperty<Border>(11);
		return new Border[4] { property, property2, property3, property4 };
	}

	internal virtual void ApplyAbsolutePositionIfNeeded(LayoutContext layoutContext)
	{
		if (IsAbsolutePosition())
		{
			ApplyAbsolutePosition((layoutContext is PositionedLayoutContext) ? ((PositionedLayoutContext)layoutContext).GetParentOccupiedArea().GetBBox() : layoutContext.GetArea().GetBBox());
		}
	}

	internal virtual void PreparePositionedRendererAndAreaForLayout(IRenderer childPositionedRenderer, Rectangle fullBbox, Rectangle parentBbox)
	{
		float? propertyAsFloat = GetPropertyAsFloat(childPositionedRenderer, 34);
		float? propertyAsFloat2 = GetPropertyAsFloat(childPositionedRenderer, 54);
		float? propertyAsFloat3 = GetPropertyAsFloat(childPositionedRenderer, 73);
		float? propertyAsFloat4 = GetPropertyAsFloat(childPositionedRenderer, 14);
		childPositionedRenderer.SetParent(this);
		AdjustPositionedRendererLayoutBoxWidth(childPositionedRenderer, fullBbox, propertyAsFloat, propertyAsFloat2);
		if (Convert.ToInt32(3).Equals(childPositionedRenderer.GetProperty<int?>(52)))
		{
			UpdateMinHeightForAbsolutelyPositionedRenderer(childPositionedRenderer, parentBbox, propertyAsFloat3, propertyAsFloat4);
		}
	}

	private void UpdateMinHeightForAbsolutelyPositionedRenderer(IRenderer renderer, Rectangle parentRendererBox, float? top, float? bottom)
	{
		if (top.HasValue && bottom.HasValue && !renderer.HasProperty(27))
		{
			UnitValue propertyAsUnitValue = GetPropertyAsUnitValue(renderer, 84);
			UnitValue propertyAsUnitValue2 = GetPropertyAsUnitValue(renderer, 85);
			float num = Math.Max(0f, parentRendererBox.GetTop() - top.Value - parentRendererBox.GetBottom() - bottom.Value);
			Rectangle rectangle = new Rectangle(0f, 0f);
			if (!IsBorderBoxSizing(renderer))
			{
				ApplyPaddings(rectangle, GetPaddings(renderer), reverse: true);
				ApplyBorderBox(rectangle, GetBorders(renderer), reverse: true);
			}
			ApplyMargins(rectangle, GetMargins(renderer), reverse: true);
			num -= rectangle.GetHeight();
			if (propertyAsUnitValue2 != null)
			{
				num = Math.Max(num, propertyAsUnitValue2.GetValue());
			}
			if (propertyAsUnitValue != null)
			{
				num = Math.Min(num, propertyAsUnitValue.GetValue());
			}
			renderer.SetProperty(85, UnitValue.CreatePointValue(num));
			renderer.SetProperty(27, UnitValue.CreatePointValue(num));
		}
	}

	private void AdjustPositionedRendererLayoutBoxWidth(IRenderer renderer, Rectangle fullBbox, float? left, float? right)
	{
		if (left.HasValue)
		{
			fullBbox.SetWidth(fullBbox.GetWidth() - left.Value).SetX(fullBbox.GetX() + left.Value);
		}
		if (right.HasValue)
		{
			fullBbox.SetWidth(fullBbox.GetWidth() - right.Value);
		}
		if (!left.HasValue && !right.HasValue && !renderer.HasProperty(77))
		{
			MinMaxWidth minMaxWidth = ((renderer is BlockRenderer) ? ((BlockRenderer)renderer).GetMinMaxWidth() : null);
			if (minMaxWidth != null && minMaxWidth.GetMaxWidth() < fullBbox.GetWidth())
			{
				fullBbox.SetWidth(minMaxWidth.GetMaxWidth() + 0.0001f);
			}
		}
	}

	internal static float CalculatePaddingBorderWidth(AbstractRenderer renderer)
	{
		Rectangle rectangle = new Rectangle(0f, 0f);
		renderer.ApplyBorderBox(rectangle, reverse: true);
		renderer.ApplyPaddings(rectangle, reverse: true);
		return rectangle.GetWidth();
	}

	internal static float CalculatePaddingBorderHeight(AbstractRenderer renderer)
	{
		Rectangle rectangle = new Rectangle(0f, 0f);
		renderer.ApplyBorderBox(rectangle, reverse: true);
		renderer.ApplyPaddings(rectangle, reverse: true);
		return rectangle.GetHeight();
	}

	/// <summary>
	/// This method creates
	/// <see cref="T:iText.Kernel.Geom.AffineTransform" />
	/// instance that could be used
	/// to transform content inside the occupied area,
	/// considering the centre of the occupiedArea as the origin of a coordinate system for transformation.
	/// </summary>
	/// <returns>
	///
	/// <see cref="T:iText.Kernel.Geom.AffineTransform" />
	/// that transforms the content and places it inside occupied area.
	/// </returns>
	private AffineTransform CreateTransformationInsideOccupiedArea()
	{
		Rectangle rectangle = ApplyMargins(occupiedArea.Clone().GetBBox(), reverse: false);
		float x = rectangle.GetX();
		float y = rectangle.GetY();
		float height = rectangle.GetHeight();
		float width = rectangle.GetWidth();
		AffineTransform translateInstance = AffineTransform.GetTranslateInstance(-1f * (x + width / 2f), -1f * (y + height / 2f));
		translateInstance.PreConcatenate(Transform.GetAffineTransform(GetProperty<Transform>(53), width, height));
		translateInstance.PreConcatenate(AffineTransform.GetTranslateInstance(x + width / 2f, y + height / 2f));
		return translateInstance;
	}

	protected internal virtual void BeginTransformationIfApplied(PdfCanvas canvas)
	{
		if (GetProperty<Transform>(53) != null)
		{
			AffineTransform transform = CreateTransformationInsideOccupiedArea();
			canvas.SaveState().ConcatMatrix(transform);
		}
	}

	protected internal virtual void EndTransformationIfApplied(PdfCanvas canvas)
	{
		if (GetProperty<Transform>(53) != null)
		{
			canvas.RestoreState();
		}
	}

	/// <summary>
	/// Add the specified
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderer</see>
	/// to the end of children list and update its
	/// parent link to
	/// <c>this</c>.
	/// </summary>
	/// <param name="child">
	/// the
	/// <see cref="T:iText.Layout.Renderer.IRenderer">child renderer</see>
	/// to add
	/// </param>
	internal virtual void AddChildRenderer(IRenderer child)
	{
		child.SetParent(this);
		childRenderers.Add(child);
	}

	/// <summary>
	/// Add the specified collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// to the end of children list and
	/// update their parent links to
	/// <c>this</c>.
	/// </summary>
	/// <param name="children">
	/// the collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">child renderers</see>
	/// to add
	/// </param>
	internal virtual void AddAllChildRenderers(IList<IRenderer> children)
	{
		if (children != null)
		{
			SetThisAsParent(children);
			CommonsRuntime.AddAll<IRenderer>(childRenderers, (IEnumerable<IRenderer>)children);
		}
	}

	/// <summary>
	/// Inserts the specified collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// at the specified space of
	/// children list and update their parent links to
	/// <c>this</c>.
	/// </summary>
	/// <param name="index">index at which to insert the first element from the specified collection</param>
	/// <param name="children">
	/// the collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">child renderers</see>
	/// to add
	/// </param>
	internal virtual void AddAllChildRenderers(int index, IList<IRenderer> children)
	{
		SetThisAsParent(children);
		CommonsRuntime.AddAll<IRenderer>(childRenderers, index, children);
	}

	/// <summary>
	/// Set the specified collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// as the children for
	/// <c>this</c>
	/// element.
	/// </summary>
	/// <remarks>
	/// Set the specified collection of
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// as the children for
	/// <c>this</c>
	/// element. That meant that the old collection would be cleaned, all parent links in old
	/// children to
	/// <c>this</c>
	/// would be erased (i.e. set to
	/// <see langword="null" />
	/// ) and then the specified
	/// list of children would be added similar to
	/// <see cref="!:AddAllChildRenderers(System.Collections.Generic.IList&lt;E&gt;)" />.
	/// </remarks>
	/// <param name="children">
	/// the collection of children
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// to be set
	/// </param>
	internal virtual void SetChildRenderers(IList<IRenderer> children)
	{
		RemoveThisFromParents(childRenderers);
		childRenderers.Clear();
		AddAllChildRenderers(children);
	}

	/// <summary>
	/// Remove the child
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderer</see>
	/// at the specified place.
	/// </summary>
	/// <remarks>
	/// Remove the child
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderer</see>
	/// at the specified place. If the removed renderer has
	/// the parent link set to
	/// <c>this</c>
	/// and it would not present in the children list after
	/// removal, then the parent link of the removed renderer would be erased (i.e. set to
	/// <see langword="null" />
	/// ).
	/// </remarks>
	/// <param name="index">the index of the renderer to be removed</param>
	/// <returns>the removed renderer</returns>
	internal virtual IRenderer RemoveChildRenderer(int index)
	{
		IRenderer renderer = CommonsRuntime.JRemoveAt<IRenderer>(childRenderers, index);
		RemoveThisFromParent(renderer);
		return renderer;
	}

	/// <summary>
	/// Remove the children
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// which are contains in the specified collection.
	/// </summary>
	/// <remarks>
	/// Remove the children
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderers</see>
	/// which are contains in the specified collection.
	/// If some of the removed renderers has the parent link set to
	/// <c>this</c>
	/// , then
	/// the parent link of the removed renderer would be erased (i.e. set to
	/// <see langword="null" />
	/// ).
	/// </remarks>
	/// <param name="children">the collections of renderers to be removed from children list</param>
	/// <returns>
	///
	/// <see langword="true" />
	/// if the children list has been changed
	/// </returns>
	internal virtual bool RemoveAllChildRenderers(ICollection<IRenderer> children)
	{
		RemoveThisFromParents(children);
		return CommonsRuntime.RemoveAll<IRenderer>(childRenderers, children);
	}

	/// <summary>
	/// Update the child
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderer</see>
	/// at the specified place with the specified one.
	/// </summary>
	/// <remarks>
	/// Update the child
	/// <see cref="T:iText.Layout.Renderer.IRenderer">renderer</see>
	/// at the specified place with the specified one.
	/// If the removed renderer has the parent link set to
	/// <c>this</c>
	/// , then it would be erased
	/// (i.e. set to
	/// <see langword="null" />
	/// ).
	/// </remarks>
	/// <param name="index">the index of the renderer to be updated</param>
	/// <param name="child">the renderer to be set</param>
	/// <returns>the removed renderer</returns>
	internal virtual IRenderer SetChildRenderer(int index, IRenderer child)
	{
		child?.SetParent(this);
		IRenderer renderer = (childRenderers[index] = child);
		IRenderer renderer3 = renderer;
		RemoveThisFromParent(renderer3);
		return renderer3;
	}

	/// <summary>
	/// Sets current
	/// <see cref="T:iText.Layout.Renderer.AbstractRenderer" />
	/// as parent to renderers in specified collection.
	/// </summary>
	/// <param name="children">the collection of renderers to set the parent renderer on</param>
	internal virtual void SetThisAsParent(ICollection<IRenderer> children)
	{
		foreach (IRenderer child in children)
		{
			child.SetParent(this);
		}
	}

	internal virtual bool LogWarningIfGetNextRendererNotOverridden(Type baseClass, Type rendererClass)
	{
		//IL_000a: Unknown result type (might be due to invalid IL or missing references)
		if (baseClass != rendererClass)
		{
			new LazyLogger(baseClass).Warn((Func<string>)(() => MessageFormatUtil.Format("If a renderer overflows, iText uses this method to create another renderer for the overflow part. So if one wants to extend the renderer, one should override this method: otherwise the default method will be used and thus the default rather than the custom renderer will be created.", Array.Empty<object>())));
			return false;
		}
		return true;
	}

	internal virtual bool IsRendererInSplitRendererTree(IRenderer positionedRenderer, IRenderer splitRenderer)
	{
		foreach (IRenderer childRenderer in splitRenderer.GetChildRenderers())
		{
			if (childRenderer is AbsolutelyPositionedRenderer && ((AbsolutelyPositionedRenderer)childRenderer).GetWrappedRenderer() == positionedRenderer)
			{
				return true;
			}
			if (IsRendererInSplitRendererTree(positionedRenderer, childRenderer))
			{
				return true;
			}
		}
		return false;
	}

	internal virtual bool IsVerticalWriting()
	{
		if (!isVerticalMode.HasValue)
		{
			WritingMode? property = GetProperty<WritingMode?>(169);
			isVerticalMode = (property == WritingMode.VERTICAL_LR || property == WritingMode.VERTICAL_RL) && GetProperty<VerticalTextOrientation?>(170) == VerticalTextOrientation.UPRIGHT;
		}
		return isVerticalMode.Value;
	}

	private void RemoveThisFromParent(IRenderer toRemove)
	{
		if (toRemove != null && this == toRemove.GetParent() && !childRenderers.Contains(toRemove))
		{
			toRemove.SetParent(null);
		}
	}

	private void RemoveThisFromParents(ICollection<IRenderer> children)
	{
		foreach (IRenderer child in children)
		{
			if (child != null && this == child.GetParent())
			{
				child.SetParent(null);
			}
		}
	}

	private static UnitValue[] GetMargins(IRenderer renderer)
	{
		return new UnitValue[4]
		{
			renderer.GetProperty<UnitValue>(46),
			renderer.GetProperty<UnitValue>(45),
			renderer.GetProperty<UnitValue>(43),
			renderer.GetProperty<UnitValue>(44)
		};
	}

	private static BorderRadius[] GetBorderRadii(IRenderer renderer)
	{
		BorderRadius property = renderer.GetProperty<BorderRadius>(110);
		BorderRadius property2 = renderer.GetProperty<BorderRadius>(111);
		BorderRadius property3 = renderer.GetProperty<BorderRadius>(112);
		BorderRadius property4 = renderer.GetProperty<BorderRadius>(113);
		return new BorderRadius[4] { property, property2, property3, property4 };
	}

	private static UnitValue[] GetPaddings(IRenderer renderer)
	{
		return new UnitValue[4]
		{
			renderer.GetProperty<UnitValue>(50),
			renderer.GetProperty<UnitValue>(49),
			renderer.GetProperty<UnitValue>(47),
			renderer.GetProperty<UnitValue>(48)
		};
	}

	private static bool HasOwnOrModelProperty(IRenderer renderer, int property)
	{
		if (!renderer.HasOwnProperty(property))
		{
			if (renderer.GetModelElement() != null)
			{
				return renderer.GetModelElement().HasProperty(property);
			}
			return false;
		}
		return true;
	}

	private static PdfStructElem GetCurrentStructElem(PdfDocument document)
	{
		TagStructureContext tagStructureContext = document.GetTagStructureContext();
		TagTreePointer autoTaggingPointer = tagStructureContext.GetAutoTaggingPointer();
		return tagStructureContext.GetPointerStructElem(autoTaggingPointer);
	}

	public abstract IRenderer GetNextRenderer();

	public abstract LayoutResult Layout(LayoutContext arg1);
}
You are not using the latest version of the tool, please update.
Latest version is '11.2.0.10050' (yours is '9.1.0.7988')
