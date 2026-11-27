using System;
using System.Collections.Generic;
using System.Text;
using iText.Commons.Actions.Contexts;
using iText.Commons.Actions.Sequence;
using iText.Commons.Internal.Runtime;
using iText.Commons.Logs;
using iText.Commons.Utils;
using iText.IO.Font.Otf;
using iText.IO.Util;
using iText.Kernel.Geom;
using iText.Layout.Element;
using iText.Layout.Layout;
using iText.Layout.Minmaxwidth;
using iText.Layout.Properties;
using iText.Layout.Renderer.Typography;

namespace iText.Layout.Renderer;

public class LineRenderer : AbstractRenderer
{
	public class RendererGlyph
	{
		private Glyph glyph;

		private TextRenderer renderer;

		public RendererGlyph(Glyph glyph, TextRenderer textRenderer)
		{
			this.glyph = glyph;
			renderer = textRenderer;
		}

		/// <summary>Sets the glyph of the object.</summary>
		/// <param name="glyph">glyph</param>
		public virtual void SetGlyph(Glyph glyph)
		{
			this.glyph = glyph;
		}

		/// <summary>Retrieves the glyph of the object.</summary>
		/// <returns>glyph</returns>
		public virtual Glyph GetGlyph()
		{
			return glyph;
		}

		/// <summary>Sets the renderer of the object.</summary>
		/// <param name="renderer">renderer</param>
		public virtual void SetRenderer(TextRenderer renderer)
		{
			this.renderer = renderer;
		}

		/// <summary>Retrieves the renderer of the object.</summary>
		/// <returns>renderer</returns>
		public virtual TextRenderer GetRenderer()
		{
			return renderer;
		}
	}

	internal class LineAscentDescentState
	{
		internal float maxAscent;

		internal float maxDescent;

		internal float maxTextAscent;

		internal float maxTextDescent;

		internal LineAscentDescentState(float maxAscent, float maxDescent, float maxTextAscent, float maxTextDescent)
		{
			this.maxAscent = maxAscent;
			this.maxDescent = maxDescent;
			this.maxTextAscent = maxTextAscent;
			this.maxTextDescent = maxTextDescent;
		}
	}

	internal class LineSplitIntoGlyphsData
	{
		private readonly IList<RendererGlyph> lineGlyphs;

		private readonly IDictionary<TextRenderer, IList<IRenderer>> insertAfter;

		private readonly IList<IRenderer> starterNonTextRenderers;

		public LineSplitIntoGlyphsData()
		{
			lineGlyphs = new List<RendererGlyph>();
			insertAfter = new Dictionary<TextRenderer, IList<IRenderer>>();
			starterNonTextRenderers = new List<IRenderer>();
		}

		public virtual IList<RendererGlyph> GetLineGlyphs()
		{
			return lineGlyphs;
		}

		public virtual IList<IRenderer> GetInsertAfterAndRemove(TextRenderer afterRenderer)
		{
			return CommonsRuntime.JRemove<TextRenderer, IList<IRenderer>>(insertAfter, afterRenderer);
		}

		public virtual IList<IRenderer> GetStarterNonTextRenderers()
		{
			return starterNonTextRenderers;
		}

		public virtual void AddLineGlyph(RendererGlyph glyph)
		{
			lineGlyphs.Add(glyph);
		}

		public virtual void AddInsertAfter(TextRenderer afterRenderer, IRenderer toInsert)
		{
			if (afterRenderer == null)
			{
				starterNonTextRenderers.Add(toInsert);
				return;
			}
			if (!insertAfter.ContainsKey(afterRenderer))
			{
				CommonsRuntime.Put<TextRenderer, IList<IRenderer>>(insertAfter, afterRenderer, (IList<IRenderer>)new List<IRenderer>());
			}
			CommonsRuntime.Get<TextRenderer, IList<IRenderer>>(insertAfter, afterRenderer).Add(toInsert);
		}
	}

	private const float MIN_MAX_WIDTH_CORRECTION_EPS = 0.001f;

	private static readonly LazyLogger LOGGER = new LazyLogger(typeof(LineRenderer));

	protected internal float maxAscent;

	protected internal float maxDescent;

	protected internal byte[] levels;

	internal float maxTextAscent;

	internal float maxTextDescent;

	private float maxBlockAscent;

	private float maxBlockDescent;

	private bool childrenWithDifferentDirections;

	public override LayoutResult Layout(LayoutContext layoutContext)
	{
		int num = -1;
		Rectangle rectangle = layoutContext.GetArea().GetBBox().Clone();
		bool flag = layoutContext.IsClippedHeight();
		IList<Rectangle> floatRendererAreas = layoutContext.GetFloatRendererAreas();
		bool flag2 = IsVerticalWriting();
		WritingMode? writingMode = GetWritingMode(this);
		bool flag3 = false;
		OverflowPropertyValue? overflowPropertyValue = null;
		int num2 = (flag2 ? 104 : 103);
		bool flag4 = false;
		WritingMode? writingMode2 = writingMode;
		bool flag5 = false;
		if (floatRendererAreas != null)
		{
			float width = rectangle.GetWidth();
			float height = rectangle.GetHeight();
			FloatingHelper.AdjustLineAreaAccordingToFloats(floatRendererAreas, rectangle);
			if (width > rectangle.GetWidth() || height > rectangle.GetHeight())
			{
				flag5 = true;
				overflowPropertyValue = GetProperty<OverflowPropertyValue?>(103);
				flag4 = true;
				SetProperty(103, OverflowPropertyValue.FIT);
			}
		}
		bool flag6 = true.Equals(GetOwnProperty<bool?>(118));
		LineLayoutContext lineLayoutContext = ((layoutContext is LineLayoutContext) ? ((LineLayoutContext)layoutContext) : new LineLayoutContext(layoutContext));
		if (lineLayoutContext.GetTextIndent() != 0f)
		{
			if (flag2)
			{
				rectangle.MoveDown(lineLayoutContext.GetTextIndent()).SetHeight(rectangle.GetHeight() - lineLayoutContext.GetTextIndent());
			}
			else
			{
				rectangle.MoveRight(lineLayoutContext.GetTextIndent()).SetWidth(rectangle.GetWidth() - lineLayoutContext.GetTextIndent());
			}
		}
		occupiedArea = new LayoutArea(layoutContext.GetArea().GetPageNumber(), rectangle.Clone().MoveUp(rectangle.GetHeight()).SetHeight(0f)
			.SetWidth(0f));
		UpdateChildrenParent();
		TargetCounterHandler.AddPageByID(this);
		float num3 = 0f;
		if (RenderingMode.HTML_MODE.Equals(GetProperty<RenderingMode?>(123)) && HasChildRendererInHtmlMode())
		{
			float[] actualAscenderDescender = LineHeightHelper.GetActualAscenderDescender(this);
			maxAscent = actualAscenderDescender[0];
			maxDescent = actualAscenderDescender[1];
		}
		else
		{
			maxAscent = 0f;
			maxDescent = 0f;
		}
		maxTextAscent = 0f;
		maxTextDescent = 0f;
		maxBlockAscent = -1E+20f;
		maxBlockDescent = 1E+20f;
		int num4 = 0;
		MinMaxWidth minMaxWidth = new MinMaxWidth();
		AbstractWidthHandler abstractWidthHandler = (flag2 ? new MaxMaxWidthHandler(minMaxWidth) : ((!flag6) ? ((AbstractWidthHandler)new MaxSumWidthHandler(minMaxWidth)) : ((AbstractWidthHandler)new SumSumWidthHandler(minMaxWidth))));
		ResolveChildrenFonts();
		int totalNumberOfTrimmedGlyphs = TrimFirst();
		BaseDirection? baseDirection = ApplyOtf();
		UpdateBidiLevels(totalNumberOfTrimmedGlyphs, baseDirection);
		bool flag7 = false;
		TabStop tabStop = null;
		LineLayoutResult lineLayoutResult = null;
		bool flag8 = false;
		IDictionary<int, IRenderer> dictionary = (IDictionary<int, IRenderer>)new LinkedDictionary<int, IRenderer>();
		IList<IRenderer> list = new List<IRenderer>();
		IList<IRenderer> list2 = new List<IRenderer>();
		int num5 = 0;
		IDictionary<int, LayoutResult> dictionary2 = new Dictionary<int, LayoutResult>();
		IDictionary<int, LayoutResult> dictionary3 = new Dictionary<int, LayoutResult>();
		IDictionary<int, float[]> textRendererSequenceAscentDescent = new Dictionary<int, float[]>();
		LineAscentDescentState lineAscentDescentState = null;
		TextSequenceWordWrapping.MinMaxWidthOfTextRendererSequenceHelper minMaxWidthOfTextRendererSequenceHelper = null;
		float num6 = 0f;
		while (num4 < GetChildRenderers().Count)
		{
			IRenderer renderer = GetChildRenderers()[num4];
			IRenderer renderer2 = UnwrapChildRendererIfNeeded(renderer);
			writingMode2 = GetWritingMode(renderer2);
			bool flag9 = writingMode2 == writingMode;
			bool flag10 = IsChildVerticallyWritten(num4);
			LayoutResult layoutResult = null;
			Rectangle rectangle2 = ((!flag2) ? new Rectangle(rectangle.GetX() + num3, rectangle.GetY(), rectangle.GetWidth() - num3, rectangle.GetHeight()) : new Rectangle(rectangle.GetX(), rectangle.GetY(), rectangle.GetWidth(), rectangle.GetHeight() - num3));
			if (renderer2 is AbsolutelyPositionedRenderer)
			{
				renderer2.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), rectangle2), flag));
				num4++;
				continue;
			}
			RenderingMode? property = renderer2.GetProperty<RenderingMode?>(123);
			if (TextSequenceWordWrapping.IsTextRendererAndRequiresSpecialScriptPreLayoutProcessing(renderer2, flag9) && TypographyUtils.IsPdfCalligraphAvailable() && !flag2)
			{
				TextSequenceWordWrapping.ProcessSpecialScriptPreLayout(this, num4);
			}
			TextSequenceWordWrapping.ResetTextSequenceIfItEnded(dictionary2, specialScripts: true, renderer2, num4, minMaxWidthOfTextRendererSequenceHelper, flag6, abstractWidthHandler, flag9, flag2);
			TextSequenceWordWrapping.ResetTextSequenceIfItEnded(dictionary3, specialScripts: false, renderer2, num4, minMaxWidthOfTextRendererSequenceHelper, flag6, abstractWidthHandler, flag9, flag2);
			if (renderer2 is TextRenderer)
			{
				renderer2.DeleteOwnProperty(15);
				renderer2.DeleteOwnProperty(78);
			}
			else if (renderer2 is TabRenderer)
			{
				if (tabStop != null)
				{
					IRenderer renderer3 = GetChildRenderers()[num4 - 1];
					renderer3.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), rectangle2), flag));
					num3 += renderer3.GetOccupiedArea().GetBBox().GetWidth();
					abstractWidthHandler.UpdateMaxChildWidth(renderer3.GetOccupiedArea().GetBBox().GetWidth());
				}
				tabStop = CalculateTab(renderer2, num3, rectangle.GetWidth());
				if (num4 == GetChildRenderers().Count - 1)
				{
					tabStop = null;
				}
				if (tabStop != null)
				{
					num5 = num4;
					num4++;
					continue;
				}
			}
			if (tabStop != null && tabStop.GetTabAlignment() == TabAlignment.ANCHOR && renderer2 is TextRenderer)
			{
				renderer2.SetProperty(66, tabStop.GetTabAnchor());
			}
			object property2 = renderer.GetProperty<object>(77);
			bool flag11 = false;
			bool flag12 = renderer.HasOwnProperty(77);
			if (property2 is UnitValue && ((UnitValue)property2).IsPercentValue())
			{
				float normalizedChildWidth = ((UnitValue)property2).GetValue() / 100f * layoutContext.GetArea().GetBBox().GetWidth();
				normalizedChildWidth = DecreaseRelativeWidthByChildAdditionalWidth(renderer, normalizedChildWidth);
				if (normalizedChildWidth > 0f)
				{
					renderer.SetProperty(77, UnitValue.CreatePointValue(normalizedChildWidth));
					flag11 = true;
				}
			}
			FloatPropertyValue? property3 = renderer2.GetProperty<FloatPropertyValue?>(99);
			bool flag13 = renderer2 is AbstractRenderer && FloatingHelper.IsRendererFloating(renderer2, property3);
			if (flag13)
			{
				layoutResult = null;
				MinMaxWidth minMaxWidth2 = FloatingHelper.CalculateMinMaxWidthForFloat((AbstractRenderer)renderer2, property3);
				float maxWidth = minMaxWidth2.GetMaxWidth();
				if (!flag4 && num4 > 0)
				{
					overflowPropertyValue = GetProperty<OverflowPropertyValue?>(103);
					flag4 = true;
					SetProperty(103, OverflowPropertyValue.FIT);
				}
				if (!lineLayoutContext.IsFloatOverflowedToNextPageWithNothing() && CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)list2) && (!flag7 || maxWidth <= rectangle2.GetWidth()))
				{
					layoutResult = renderer2.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), layoutContext.GetArea().GetBBox().Clone()), null, floatRendererAreas, flag));
				}
				if (flag11)
				{
					if (flag12)
					{
						renderer2.SetProperty(77, property2);
					}
					else
					{
						renderer2.DeleteOwnProperty(77);
					}
				}
				float num7 = 0f;
				float num8 = 0f;
				if (layoutResult is MinMaxWidthLayoutResult)
				{
					if (!flag11)
					{
						num7 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth().GetMinWidth();
					}
					num8 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth().GetMaxWidth();
					abstractWidthHandler.UpdateMinChildWidth(num7 + 0.0001f);
					abstractWidthHandler.UpdateMaxChildWidth(num8 + 0.0001f);
				}
				else
				{
					abstractWidthHandler.UpdateMinChildWidth(minMaxWidth2.GetMinWidth() + 0.0001f);
					abstractWidthHandler.UpdateMaxChildWidth(minMaxWidth2.GetMaxWidth() + 0.0001f);
				}
				if (layoutResult == null && !lineLayoutContext.IsFloatOverflowedToNextPageWithNothing())
				{
					list2.Add(renderer2);
				}
				else if (lineLayoutContext.IsFloatOverflowedToNextPageWithNothing() || layoutResult.GetStatus() == 3)
				{
					CommonsRuntime.Put<int, IRenderer>(dictionary, num4, (IRenderer)null);
					list.Add(renderer2);
					lineLayoutContext.SetFloatOverflowedToNextPageWithNothing(floatOverflowedToNextPageWithNothing: true);
				}
				else if (layoutResult.GetStatus() == 2)
				{
					flag8 = true;
					if (renderer2 is TextRenderer)
					{
						LineRenderer[] array = SplitNotFittingFloat(num4, layoutResult);
						IRenderer splitRenderer = layoutResult.GetSplitRenderer();
						if (splitRenderer is TextRenderer)
						{
							((TextRenderer)splitRenderer).TrimFirst();
							((TextRenderer)splitRenderer).TrimLast();
						}
						splitRenderer.GetOccupiedArea().GetBBox().SetWidth(layoutContext.GetArea().GetBBox().GetWidth());
						lineLayoutResult = new LineLayoutResult(2, occupiedArea, array[0], array[1], null);
						break;
					}
					CommonsRuntime.Put<int, IRenderer>(dictionary, num4, layoutResult.GetSplitRenderer());
					list.Add(layoutResult.GetOverflowRenderer());
					AdjustLineOnFloatPlaced(rectangle, num4, property3, layoutResult.GetSplitRenderer().GetOccupiedArea().GetBBox());
				}
				else
				{
					flag8 = true;
					if (renderer2 is TextRenderer)
					{
						((TextRenderer)renderer2).TrimFirst();
						((TextRenderer)renderer2).TrimLast();
					}
					AdjustLineOnFloatPlaced(rectangle, num4, property3, renderer2.GetOccupiedArea().GetBBox());
				}
				num4++;
				if (flag7 || layoutResult == null || layoutResult.GetStatus() != 3 || !CommonsRuntime.IsEmpty<Rectangle>((ICollection<Rectangle>)floatRendererAreas) || !IsFirstOnRootArea())
				{
					continue;
				}
				break;
			}
			MinMaxWidth minMaxWidth3 = null;
			bool flag14 = IsInlineBlockChild(renderer2);
			if (flag14 && renderer2 is AbstractRenderer)
			{
				MinMaxWidth minMaxWidth4 = ((AbstractRenderer)renderer2).GetMinMaxWidth();
				if (!flag11)
				{
					minMaxWidth3 = minMaxWidth4;
				}
				float maxWidth2 = minMaxWidth4.GetMaxWidth();
				float num9 = layoutContext.GetArea().GetBBox().GetWidth() - lineLayoutContext.GetTextIndent();
				if (!flag6 && maxWidth2 > rectangle2.GetWidth() + 0.001f && rectangle2.GetWidth() != num9)
				{
					layoutResult = new LineLayoutResult(3, null, null, renderer2, renderer2);
				}
				else if (minMaxWidth3 != null)
				{
					maxWidth2 += 0.001f;
					float num10 = Math.Min(maxWidth2, num9);
					if (!AbstractRenderer.IsOverflowFit(GetProperty<OverflowPropertyValue?>(103)))
					{
						num10 = Math.Max(minMaxWidth3.GetMinWidth() + 0.001f, num10);
					}
					if (!flag10)
					{
						rectangle2.SetWidth(num10);
					}
					if (minMaxWidth3.GetMinWidth() > rectangle2.GetWidth())
					{
						LOGGER.Warn((Func<string>)(() => "Inline block element does not fit into parent element and will be clipped"));
						renderer2.SetProperty(26, true);
					}
				}
				if (minMaxWidth3 != null)
				{
					minMaxWidth3.SetChildrenMaxWidth(minMaxWidth3.GetChildrenMaxWidth() + 0.001f);
					minMaxWidth3.SetChildrenMinWidth(minMaxWidth3.GetChildrenMinWidth() + 0.001f);
				}
			}
			bool flag15 = false;
			if (layoutResult == null)
			{
				bool flag16 = renderer2 is TextRenderer && ((TextRenderer)renderer2).TextContainsSpecialScriptGlyphs(analyzeSpecialScriptsWordBreakPointsOnly: true);
				bool flag17 = RenderingMode.HTML_MODE == property && renderer2 is TextRenderer && !((TextRenderer)renderer2).TextContainsSpecialScriptGlyphs(analyzeSpecialScriptsWordBreakPointsOnly: true);
				if (!flag4 && (num4 > 0 || flag16 || flag17) && !flag3)
				{
					overflowPropertyValue = GetProperty<OverflowPropertyValue?>(num2);
					flag4 = true;
					SetProperty(num2, OverflowPropertyValue.FIT);
				}
				TextSequenceWordWrapping.PreprocessTextSequenceOverflow(this, flag3, renderer2, flag4, overflowPropertyValue, num2, flag9);
				layoutResult = renderer.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), rectangle2), flag));
				flag15 = TextSequenceWordWrapping.PostprocessTextSequenceOverflow(this, flag3, num4, renderer2, layoutResult, flag4, num2, flag9);
				TextSequenceWordWrapping.UpdateTextSequenceLayoutResults(dictionary3, specialScripts: false, renderer2, num4, layoutResult, flag9);
				TextSequenceWordWrapping.UpdateTextSequenceLayoutResults(dictionary2, specialScripts: true, renderer2, num4, layoutResult, flag9);
				if (layoutResult is MinMaxWidthLayoutResult && minMaxWidth3 != null)
				{
					MinMaxWidth minMaxWidth5 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth();
					minMaxWidth5.SetChildrenMaxWidth(minMaxWidth5.GetChildrenMaxWidth() + 0.001f);
					minMaxWidth5.SetChildrenMinWidth(minMaxWidth5.GetChildrenMinWidth() + 0.001f);
				}
			}
			if (flag11)
			{
				if (flag12)
				{
					renderer.SetProperty(77, property2);
				}
				else
				{
					renderer.DeleteOwnProperty(77);
				}
			}
			float num11 = 0f;
			float num12 = 0f;
			if (layoutResult is MinMaxWidthLayoutResult)
			{
				if (!flag11)
				{
					num11 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth().GetMinWidth();
				}
				num12 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth().GetMaxWidth();
			}
			else if (minMaxWidth3 != null)
			{
				num11 = minMaxWidth3.GetMinWidth();
				num12 = minMaxWidth3.GetMaxWidth();
			}
			float[] childAscentDescent = GetAscentDescentOfLayoutedChildRenderer(renderer2, layoutResult, property, flag14);
			lineAscentDescentState = TextSequenceWordWrapping.UpdateTextRendererSequenceAscentDescent(this, textRendererSequenceAscentDescent, num4, childAscentDescent, lineAscentDescentState, flag9);
			minMaxWidthOfTextRendererSequenceHelper = TextSequenceWordWrapping.UpdateTextRendererSequenceMinMaxWidth(this, abstractWidthHandler, num4, minMaxWidthOfTextRendererSequenceHelper, flag7, dictionary3, dictionary2, lineLayoutContext.GetTextIndent(), flag9);
			bool flag18 = layoutResult is TextLayoutResult && ((TextLayoutResult)layoutResult).IsSplitForcedByNewline();
			if (!flag15)
			{
				flag15 = layoutResult.GetStatus() != 1 || flag18;
			}
			if (!flag9 && layoutResult.GetStatus() == 2 && layoutResult is TextLayoutResult)
			{
				flag15 = false;
				TextRenderer textRenderer = (TextRenderer)layoutResult.GetOverflowRenderer();
				textRenderer.TrimFirst();
				CommonsRuntime.Add<IRenderer>(childRenderers, num4 + 1, (IRenderer)textRenderer);
			}
			if (ChildChangingWritingDirection(num4))
			{
				childrenWithDifferentDirections = true;
			}
			bool num13 = flag15 && layoutResult is TextLayoutResult;
			bool flag19 = false;
			if (num13)
			{
				bool num14 = ((TextLayoutResult)layoutResult).IsWordHasBeenSplit() && RenderingMode.HTML_MODE != property && renderer is TextRenderer && !((TextRenderer)renderer).TextContainsSpecialScriptGlyphs(analyzeSpecialScriptsWordBreakPointsOnly: true);
				bool flag20 = renderer2 is TextRenderer && !flag3 && !flag18 && ((TextRenderer)renderer2).TextContainsSpecialScriptGlyphs(analyzeSpecialScriptsWordBreakPointsOnly: true);
				bool flag21 = ((RenderingMode.HTML_MODE == property && flag9) || (renderer is FootnoteAnchorRenderer && renderer2 is TextRenderer)) && !flag18 && !flag3;
				if (num14)
				{
					flag19 = IsForceOverflowForTextRendererPartialResult(renderer2, flag4, overflowPropertyValue, layoutContext, rectangle, flag, num2);
				}
				else if (flag20)
				{
					bool isOverflowFit = (flag4 ? (overflowPropertyValue == OverflowPropertyValue.FIT) : AbstractRenderer.IsOverflowFit(GetProperty<OverflowPropertyValue?>(num2)));
					TextSequenceWordWrapping.LastFittingChildRendererData indexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts = TextSequenceWordWrapping.GetIndexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts(this, num4, dictionary2, flag, isOverflowFit);
					if (indexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts == null)
					{
						flag3 = true;
						flag15 = false;
						num = num4;
					}
					else
					{
						num3 -= TextSequenceWordWrapping.GetCurWidthRelayoutedTextSequenceDecrement(num4, indexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts.childIndex, dictionary2);
						num4 = indexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts.childIndex;
						layoutResult = indexAndLayoutResultOfTheLastTextRendererContainingSpecialScripts.childLayoutResult;
						CommonsRuntime.Put<int, LayoutResult>(dictionary2, num4, layoutResult);
						MinMaxWidth minMaxWidth6 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth();
						num11 = minMaxWidth6.GetMinWidth();
						num12 = minMaxWidth6.GetMaxWidth();
					}
				}
				else if (flag21)
				{
					bool isOverflowFit2 = (flag4 ? (overflowPropertyValue == OverflowPropertyValue.FIT) : AbstractRenderer.IsOverflowFit(GetProperty<OverflowPropertyValue?>(num2)));
					TextSequenceWordWrapping.LastFittingChildRendererData indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts = TextSequenceWordWrapping.GetIndexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts(this, num4, dictionary3, flag, isOverflowFit2, flag8 || flag5);
					if (indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts == null)
					{
						flag3 = true;
						flag15 = false;
						num = num4;
					}
					else
					{
						num3 -= TextSequenceWordWrapping.GetCurWidthRelayoutedTextSequenceDecrement(num4, indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childIndex, dictionary3);
						childAscentDescent = UpdateAscentDescentAfterTextRendererSequenceProcessing((indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childLayoutResult.GetStatus() == 3) ? (indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childIndex - 1) : indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childIndex, lineAscentDescentState, textRendererSequenceAscentDescent);
						num4 = indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childIndex;
						layoutResult = indexAndLayoutResultOfTheLastTextRendererWithNoSpecialScripts.childLayoutResult;
						if (num4 == 0 && 3 == layoutResult.GetStatus())
						{
							flag7 = false;
						}
						CommonsRuntime.Put<int, LayoutResult>(dictionary3, num4, layoutResult);
						MinMaxWidth minMaxWidth7 = ((MinMaxWidthLayoutResult)layoutResult).GetMinMaxWidth();
						num11 = minMaxWidth7.GetMinWidth();
						num12 = minMaxWidth7.GetMaxWidth();
					}
				}
			}
			if (num4 != num)
			{
				if (!flag19)
				{
					UpdateAscentDescentAfterChildLayout(childAscentDescent, renderer2, flag13);
				}
				num6 = ((!flag10) ? (maxAscent - maxDescent) : ((layoutResult == null || layoutResult.GetOccupiedArea() == null) ? Math.Max(num6, maxAscent - maxDescent) : Math.Max(num6, layoutResult.GetOccupiedArea().GetBBox().GetHeight())));
				float num15 = (flag7 ? 0f : lineLayoutContext.GetTextIndent());
				if (tabStop != null && (tabStop.GetTabAlignment() == TabAlignment.LEFT || flag15 || GetChildRenderers().Count - 1 == num4 || GetChildRenderers()[num4 + 1] is TabRenderer))
				{
					IRenderer renderer4 = GetChildRenderers()[num5];
					IList<IRenderer> list3 = new List<IRenderer>();
					CommonsRuntime.AddAll<IRenderer>(list3, (IEnumerable<IRenderer>)CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), num5 + 1, num4 + 1));
					float num16 = CalculateTab(rectangle, num3, tabStop, list3, renderer4);
					renderer4.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), rectangle2), flag));
					float num17 = 0f;
					foreach (IRenderer item in list3)
					{
						item.Move(num16 + num17, 0f);
						num17 += item.GetOccupiedArea().GetBBox().GetWidth();
					}
					if (layoutResult.GetSplitRenderer() != null)
					{
						layoutResult.GetSplitRenderer().Move(num16 + num17 - layoutResult.GetSplitRenderer().GetOccupiedArea().GetBBox()
							.GetWidth(), 0f);
					}
					float num18 = num16 + layoutResult.GetOccupiedArea().GetBBox().GetWidth();
					num3 = ((tabStop.GetTabAlignment() != TabAlignment.RIGHT || !(num3 + num18 < tabStop.GetTabPosition())) ? (num3 + num18) : tabStop.GetTabPosition());
					abstractWidthHandler.UpdateMinChildWidth(num11 + num15);
					abstractWidthHandler.UpdateMaxChildWidth(num16 + num12 + num15);
					tabStop = null;
				}
				else if (tabStop == null)
				{
					if (layoutResult.GetOccupiedArea() != null && layoutResult.GetOccupiedArea().GetBBox() != null)
					{
						num3 += (flag2 ? layoutResult.GetOccupiedArea().GetBBox().GetHeight() : layoutResult.GetOccupiedArea().GetBBox().GetWidth());
					}
					abstractWidthHandler.UpdateMinChildWidth(num11 + num15);
					abstractWidthHandler.UpdateMaxChildWidth(num12 + num15);
				}
				if (!flag19)
				{
					if (childrenWithDifferentDirections && layoutResult.GetOccupiedArea() != null)
					{
						occupiedArea.SetBBox(Rectangle.GetCommonRectangle(occupiedArea.GetBBox(), layoutResult.GetOccupiedArea().GetBBox()));
					}
					else if (flag2)
					{
						float val = Math.Max(occupiedArea.GetBBox().GetWidth(), (layoutResult.GetStatus() == 3) ? 0f : layoutResult.GetOccupiedArea().GetBBox().GetWidth());
						float num19 = Math.Max(maxAscent - maxDescent, val);
						occupiedArea.SetBBox(new Rectangle(rectangle.GetX(), rectangle.GetY() + rectangle.GetHeight() - num3, num19, num3));
						abstractWidthHandler.UpdateMaxChildWidth(num19);
						abstractWidthHandler.UpdateMinChildWidth(num19);
					}
					else
					{
						occupiedArea.SetBBox(new Rectangle(rectangle.GetX(), rectangle.GetY() + rectangle.GetHeight() - num6, num3, num6));
					}
				}
			}
			if (flag15)
			{
				LineRenderer[] array2 = Split();
				array2[0].SetChildRenderers(CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), 0, num4));
				if (flag19)
				{
					array2[1].AddChildRenderer(renderer);
				}
				else
				{
					bool flag22 = true.Equals(GetPropertyAsBoolean(26));
					bool flag23 = flag14 && (IsFirstOnRootArea() || IsInsideFlexContainer());
					if ((layoutResult.GetStatus() == 2 && (!flag14 || flag22 || flag23)) || layoutResult.GetStatus() == 1)
					{
						IRenderer splitRenderer2 = layoutResult.GetSplitRenderer();
						array2[0].AddChild(splitRenderer2);
						if (splitRenderer2.GetParent() != array2[0] && array2[0].childRenderers.Contains(splitRenderer2))
						{
							splitRenderer2.SetParent(array2[0]);
						}
						flag7 = true;
					}
					if (layoutResult.GetOverflowRenderer() != null)
					{
						if (flag14 && !flag22 && !flag23)
						{
							array2[1].AddChildRenderer(renderer);
						}
						else if (flag14 && CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)layoutResult.GetOverflowRenderer().GetChildRenderers()) && layoutResult.GetStatus() == 2)
						{
							LOGGER.Warn((Func<string>)(() => "Inline block element does not fit into parent element and will be clipped"));
						}
						else
						{
							array2[1].AddChildRenderer(layoutResult.GetOverflowRenderer());
						}
					}
				}
				array2[1].AddAllChildRenderers(CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), num4 + 1, GetChildRenderers().Count));
				ReplaceSplitRendererKidFloats(dictionary, array2[0]);
				array2[0].RemoveAllChildRenderers(list2);
				array2[1].AddAllChildRenderers(0, list2);
				if (CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)array2[1].GetChildRenderers()) && CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)list))
				{
					array2[1] = null;
				}
				IRenderer renderer5 = ((layoutResult.GetStatus() == 3) ? layoutResult.GetCauseOfNothing() : renderer);
				lineLayoutResult = ((array2[1] == null) ? new LineLayoutResult(1, occupiedArea, array2[0], array2[1], renderer5) : ((!(flag7 || flag8)) ? new LineLayoutResult(3, null, null, array2[1], (renderer5 is AreaBreakRenderer) ? renderer5 : null) : new LineLayoutResult(2, occupiedArea, array2[0], array2[1], renderer5)));
				lineLayoutResult.SetFloatsOverflowedToNextPage(list);
				if (flag18)
				{
					lineLayoutResult.SetSplitForcedByNewline(isSplitForcedByNewline: true);
				}
				break;
			}
			if (num4 == num)
			{
				num = -1;
				continue;
			}
			flag7 = true;
			num4++;
		}
		TextSequenceWordWrapping.ResetTextSequenceIfItEnded(dictionary2, specialScripts: true, null, num4, minMaxWidthOfTextRendererSequenceHelper, flag6, abstractWidthHandler, sameDirection: true, flag2);
		TextSequenceWordWrapping.ResetTextSequenceIfItEnded(dictionary3, specialScripts: false, null, num4, minMaxWidthOfTextRendererSequenceHelper, flag6, abstractWidthHandler, sameDirection: true, flag2);
		if (lineLayoutResult == null)
		{
			bool flag24 = CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)list2) && CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)list);
			if (((flag7 || flag8) && flag24) || CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)GetChildRenderers()))
			{
				lineLayoutResult = new LineLayoutResult(1, occupiedArea, null, null);
			}
			else if (flag24)
			{
				lineLayoutResult = new LineLayoutResult(1, occupiedArea, null, null);
			}
			else if (flag7 || flag8)
			{
				LineRenderer[] array3 = Split();
				array3[0].AddAllChildRenderers(CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), 0, num4));
				ReplaceSplitRendererKidFloats(dictionary, array3[0]);
				array3[0].RemoveAllChildRenderers(list2);
				array3[1].AddAllChildRenderers(list2);
				lineLayoutResult = new LineLayoutResult(2, occupiedArea, array3[0], array3[1], null);
				lineLayoutResult.SetFloatsOverflowedToNextPage(list);
			}
			else
			{
				IRenderer cause = (CommonsRuntime.IsEmpty<IRenderer>((ICollection<IRenderer>)list2) ? list[0] : list2[0]);
				lineLayoutResult = new LineLayoutResult(3, null, null, this, cause);
			}
		}
		LineRenderer lineRenderer = (LineRenderer)lineLayoutResult.GetSplitRenderer();
		if (lineRenderer == null && lineLayoutResult.GetStatus() == 1)
		{
			lineRenderer = this;
		}
		if (baseDirection.HasValue && baseDirection != BaseDirection.NO_BIDI && lineRenderer != null)
		{
			LineSplitIntoGlyphsData lineSplitIntoGlyphsData = SplitLineIntoGlyphs(lineRenderer);
			byte[] array4 = new byte[lineSplitIntoGlyphsData.GetLineGlyphs().Count];
			if (levels != null)
			{
				Array.Copy(levels, 0, array4, 0, lineSplitIntoGlyphsData.GetLineGlyphs().Count);
			}
			int[] array5 = ((!flag2) ? TypographyUtils.ReorderLine(lineSplitIntoGlyphsData.GetLineGlyphs(), array4, levels) : new DefaultTypographyApplier().ReorderLine(lineSplitIntoGlyphsData.GetLineGlyphs(), array4, levels));
			if (array5 != null)
			{
				Reorder(lineRenderer, lineSplitIntoGlyphsData, array5);
				AdjustChildPositionsAfterReordering(lineRenderer.GetChildRenderers(), occupiedArea.GetBBox().GetLeft());
			}
			if (lineLayoutResult.GetStatus() == 2 && levels != null)
			{
				LineRenderer lineRenderer2 = (LineRenderer)lineLayoutResult.GetOverflowRenderer();
				lineRenderer2.levels = new byte[levels.Length - array4.Length];
				Array.Copy(levels, array4.Length, lineRenderer2.levels, 0, lineRenderer2.levels.Length);
				if (lineRenderer2.levels.Length == 0)
				{
					lineRenderer2.levels = null;
				}
			}
		}
		if (flag7 || flag8)
		{
			if (flag2)
			{
				lineRenderer.AdjustChildrenXLineVerticalWritingMode(minMaxWidth);
			}
			else if (writingMode == writingMode2 && !childrenWithDifferentDirections)
			{
				lineRenderer.AdjustChildrenYLine().AdjustChildrenXLine();
			}
			else
			{
				lineRenderer.AdjustChildrenYLineMixedWritingModes();
			}
			lineRenderer.AdjustChildrenBasedOnWritingMode();
			lineRenderer.TrimLast();
			lineLayoutResult.SetMinMaxWidth(minMaxWidth);
		}
		if (flag4)
		{
			SetProperty(num2, overflowPropertyValue);
			if (lineLayoutResult.GetSplitRenderer() != null)
			{
				lineLayoutResult.GetSplitRenderer().SetProperty(num2, overflowPropertyValue);
			}
			if (lineLayoutResult.GetOverflowRenderer() != null)
			{
				lineLayoutResult.GetOverflowRenderer().SetProperty(num2, overflowPropertyValue);
			}
		}
		return lineLayoutResult;
	}

	public virtual float GetMaxAscent()
	{
		return maxAscent;
	}

	public virtual float GetMaxDescent()
	{
		return maxDescent;
	}

	public virtual float GetYLine()
	{
		return occupiedArea.GetBBox().GetY() - maxDescent;
	}

	protected internal override bool AllowLastYLineRecursiveExtraction()
	{
		return !IsVerticalWriting();
	}

	public virtual float GetLeadingValue(Leading leading)
	{
		return leading.GetLeadingType() switch
		{
			1 => Math.Max(leading.GetValue(), maxBlockAscent - maxBlockDescent), 
			2 => GetTopLeadingIndent(leading) + GetBottomLeadingIndent(leading), 
			_ => throw new InvalidOperationException(), 
		};
	}

	public override void DrawChildren(DrawContext drawContext)
	{
		ICollection<IPropertyContainer> collection = new HashSet<IPropertyContainer>();
		for (int num = childRenderers.Count - 1; num >= 0; num--)
		{
			IRenderer renderer = childRenderers[num];
			if (renderer is AbstractRenderer)
			{
				AbstractRenderer abstractRenderer = (AbstractRenderer)renderer;
				if (collection.Contains(abstractRenderer.GetModelElement()))
				{
					abstractRenderer.isLastRendererForModelElement = false;
				}
				else
				{
					collection.Add(abstractRenderer.GetModelElement());
				}
			}
		}
		base.DrawChildren(drawContext);
	}

	public override IRenderer GetNextRenderer()
	{
		return new LineRenderer();
	}

	protected internal override float? GetFirstYLineRecursively()
	{
		return GetYLine();
	}

	protected internal override float? GetLastYLineRecursively()
	{
		if (!AllowLastYLineRecursiveExtraction())
		{
			return null;
		}
		return GetYLine();
	}

	/// <summary>Justifies words equally inside a single line.</summary>
	/// <remarks>Justifies words equally inside a single line. The behavior is similar to CSS "align-text: justify".
	///     </remarks>
	/// <param name="availableSpace">space available along the main axis of a layout box</param>
	public virtual void Justify(float availableSpace)
	{
		float num = GetPropertyAsFloat(61).Value;
		IRenderer lastNonFloatChildRenderer = GetLastNonFloatChildRenderer();
		IRenderer lastChildTextRenderer = GetLastChildTextRenderer();
		if (lastNonFloatChildRenderer == null)
		{
			return;
		}
		bool flag = IsVerticalWriting();
		float num2 = ((!flag) ? (occupiedArea.GetBBox().GetX() + availableSpace - lastNonFloatChildRenderer.GetOccupiedArea().GetBBox().GetX() - lastNonFloatChildRenderer.GetOccupiedArea().GetBBox().GetWidth()) : (availableSpace - occupiedArea.GetBBox().GetHeight()));
		int numberOfSpaces = GetNumberOfSpaces();
		int num3 = BaseCharactersCount();
		float num4 = num2 / (num * (float)numberOfSpaces + (1f - num) * (float)(num3 - 1));
		if (float.IsInfinity(num4) || float.IsNaN(num4))
		{
			num4 = 0f;
		}
		float num5 = num * num4;
		float num6 = (1f - num) * num4;
		float num7 = ((!flag) ? occupiedArea.GetBBox().GetX() : occupiedArea.GetBBox().GetTop());
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (FloatingHelper.IsRendererFloating(childRenderer))
			{
				continue;
			}
			float top;
			if (flag)
			{
				top = childRenderer.GetOccupiedArea().GetBBox().GetTop();
				childRenderer.Move(0f, num7 - top);
			}
			else
			{
				top = childRenderer.GetOccupiedArea().GetBBox().GetX();
				childRenderer.Move(num7 - top, 0f);
			}
			top = num7;
			if (childRenderer is TextRenderer && GetWritingMode(childRenderer) == GetWritingMode(this))
			{
				float num8 = ((TextRenderer)childRenderer).GetPropertyAsFloat(29, 1f).Value;
				float? propertyAsFloat = ((TextRenderer)childRenderer).GetPropertyAsFloat(15);
				float? propertyAsFloat2 = ((TextRenderer)childRenderer).GetPropertyAsFloat(78);
				childRenderer.SetProperty(15, ((!propertyAsFloat.HasValue) ? 0f : propertyAsFloat.Value) + num6 / num8);
				childRenderer.SetProperty(78, ((!propertyAsFloat2.HasValue) ? 0f : propertyAsFloat2.Value) + num5 / num8);
				float num9 = (float)((childRenderer == lastChildTextRenderer) ? (((TextRenderer)childRenderer).LineLength() - 1) : ((TextRenderer)childRenderer).LineLength()) * num6 + num5 * (float)((TextRenderer)childRenderer).GetNumberOfSpaces();
				if (flag)
				{
					childRenderer.GetOccupiedArea().GetBBox().SetHeight(childRenderer.GetOccupiedArea().GetBBox().GetHeight() + num9);
					childRenderer.GetOccupiedArea().GetBBox().MoveDown(num9);
				}
				else
				{
					childRenderer.GetOccupiedArea().GetBBox().SetWidth(childRenderer.GetOccupiedArea().GetBBox().GetWidth() + num9);
				}
			}
			num7 = ((!flag) ? (top + childRenderer.GetOccupiedArea().GetBBox().GetWidth()) : (top - childRenderer.GetOccupiedArea().GetBBox().GetHeight()));
		}
		if (flag)
		{
			GetOccupiedArea().GetBBox().MoveDown(num2);
			GetOccupiedArea().GetBBox().SetHeight(availableSpace);
		}
		else
		{
			GetOccupiedArea().GetBBox().SetWidth(availableSpace);
		}
	}

	protected internal virtual int GetNumberOfSpaces()
	{
		int num = 0;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer && !FloatingHelper.IsRendererFloating(renderer) && GetWritingMode(renderer) == GetWritingMode(this))
			{
				num += ((TextRenderer)renderer).GetNumberOfSpaces();
			}
		}
		return num;
	}

	/// <summary>Gets the total lengths of characters in this line.</summary>
	/// <remarks>
	/// Gets the total lengths of characters in this line. Other elements (images, tables) are not taken
	/// into account.
	/// </remarks>
	/// <returns>the total lengths of characters in this line.</returns>
	protected internal virtual int Length()
	{
		int num = 0;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer && !FloatingHelper.IsRendererFloating(renderer))
			{
				num += ((TextRenderer)renderer).LineLength();
			}
		}
		return num;
	}

	/// <summary>Returns the number of base characters, i.e. non-mark characters</summary>
	/// <returns>the number of base non-mark characters</returns>
	protected internal virtual int BaseCharactersCount()
	{
		int num = 0;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer && !FloatingHelper.IsRendererFloating(renderer) && GetWritingMode(renderer) == GetWritingMode(this))
			{
				num += ((TextRenderer)renderer).BaseCharactersCount();
			}
		}
		return num;
	}

	public override string ToString()
	{
		StringBuilder stringBuilder = new StringBuilder();
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			stringBuilder.Append(childRenderer.ToString());
		}
		return stringBuilder.ToString();
	}

	protected internal virtual LineRenderer CreateSplitRenderer()
	{
		return (LineRenderer)GetNextRenderer();
	}

	protected internal virtual LineRenderer CreateOverflowRenderer()
	{
		return (LineRenderer)GetNextRenderer();
	}

	protected internal virtual LineRenderer[] Split()
	{
		LineRenderer lineRenderer = CreateSplitRenderer();
		lineRenderer.occupiedArea = occupiedArea.Clone();
		lineRenderer.parent = parent;
		lineRenderer.maxAscent = maxAscent;
		lineRenderer.maxDescent = maxDescent;
		lineRenderer.maxTextAscent = maxTextAscent;
		lineRenderer.maxTextDescent = maxTextDescent;
		lineRenderer.maxBlockAscent = maxBlockAscent;
		lineRenderer.maxBlockDescent = maxBlockDescent;
		lineRenderer.levels = levels;
		lineRenderer.AddAllProperties(GetOwnProperties());
		LineRenderer lineRenderer2 = CreateOverflowRenderer();
		lineRenderer2.parent = parent;
		lineRenderer2.AddAllProperties(GetOwnProperties());
		return new LineRenderer[2] { lineRenderer, lineRenderer2 };
	}

	protected internal virtual LineRenderer AdjustChildrenYLine()
	{
		if (RenderingMode.HTML_MODE == GetProperty<RenderingMode?>(123) && HasInlineBlocksWithVerticalAlignment())
		{
			InlineVerticalAlignmentHelper.AdjustChildrenYLineHtmlMode(this);
		}
		else
		{
			AdjustChildrenYLineDefaultMode();
		}
		return this;
	}

	protected internal virtual void ApplyLeading(float delta)
	{
		occupiedArea.GetBBox().MoveUp(delta);
		occupiedArea.GetBBox().DecreaseHeight(delta);
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (!FloatingHelper.IsRendererFloating(childRenderer))
			{
				childRenderer.Move(0f, delta);
			}
		}
	}

	protected internal virtual LineRenderer TrimLast()
	{
		int num = GetChildRenderers().Count;
		IRenderer renderer = null;
		while (--num >= 0)
		{
			renderer = GetChildRenderers()[num];
			if (!FloatingHelper.IsRendererFloating(renderer))
			{
				break;
			}
		}
		renderer = UnwrapChildRendererIfNeeded(renderer);
		if (renderer is TextRenderer && num >= 0)
		{
			float num2 = ((TextRenderer)renderer).TrimLast();
			if (IsVerticalWriting())
			{
				occupiedArea.GetBBox().SetHeight(occupiedArea.GetBBox().GetHeight() - num2);
				occupiedArea.GetBBox().SetY(occupiedArea.GetBBox().GetY() + num2);
			}
			else
			{
				occupiedArea.GetBBox().SetWidth(occupiedArea.GetBBox().GetWidth() - num2);
			}
		}
		return this;
	}

	public virtual bool ContainsImage()
	{
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (UnwrapChildRendererIfNeeded(childRenderer) is ImageRenderer)
			{
				return true;
			}
		}
		return false;
	}

	public override MinMaxWidth GetMinMaxWidth()
	{
		return ((LineLayoutResult)Layout(new LayoutContext(new LayoutArea(1, new Rectangle(MinMaxWidthUtils.GetInfWidth(), 1000000f))))).GetMinMaxWidth();
	}

	/// <summary><inheritDoc /></summary>
	protected internal override float? RetrieveResolvedDeclaredHeight()
	{
		return ((AbstractRenderer)parent).RetrieveResolvedDeclaredHeight();
	}

	internal virtual bool HasChildRendererInHtmlMode()
	{
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (RenderingMode.HTML_MODE.Equals(childRenderer.GetProperty<RenderingMode?>(123)))
			{
				return true;
			}
		}
		return false;
	}

	internal virtual float GetTopLeadingIndent(Leading leading)
	{
		switch (leading.GetLeadingType())
		{
		case 1:
			return (Math.Max(leading.GetValue(), maxBlockAscent - maxBlockDescent) - occupiedArea.GetBBox().GetHeight()) / 2f;
		case 2:
		{
			UnitValue property = GetProperty(24, UnitValue.CreatePointValue(0f));
			if (!property.IsPointValue())
			{
				LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 24 })));
			}
			float num = ((maxTextAscent == 0f && maxTextDescent == 0f && Math.Abs(maxAscent) + Math.Abs(maxDescent) != 0f && !ContainsImage()) ? (property.GetValue() * 0.8f) : maxTextAscent);
			float num2 = ((maxTextAscent == 0f && maxTextDescent == 0f && Math.Abs(maxAscent) + Math.Abs(maxDescent) != 0f && !ContainsImage()) ? ((0f - property.GetValue()) * 0.2f) : maxTextDescent);
			return Math.Max(num + (num - num2) * (leading.GetValue() - 1f) / 2f, maxBlockAscent) - maxAscent;
		}
		default:
			throw new InvalidOperationException();
		}
	}

	internal virtual float GetBottomLeadingIndent(Leading leading)
	{
		switch (leading.GetLeadingType())
		{
		case 1:
			return (Math.Max(leading.GetValue(), maxBlockAscent - maxBlockDescent) - occupiedArea.GetBBox().GetHeight()) / 2f;
		case 2:
		{
			UnitValue property = GetProperty(24, UnitValue.CreatePointValue(0f));
			if (!property.IsPointValue())
			{
				LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { 24 })));
			}
			float num = ((maxTextAscent == 0f && maxTextDescent == 0f && !ContainsImage()) ? (property.GetValue() * 0.8f) : maxTextAscent);
			float num2 = ((maxTextAscent == 0f && maxTextDescent == 0f && !ContainsImage()) ? ((0f - property.GetValue()) * 0.2f) : maxTextDescent);
			return Math.Max(0f - num2 + (num - num2) * (leading.GetValue() - 1f) / 2f, 0f - maxBlockDescent) + maxDescent;
		}
		default:
			throw new InvalidOperationException();
		}
	}

	internal static LineSplitIntoGlyphsData SplitLineIntoGlyphs(LineRenderer toSplit)
	{
		LineSplitIntoGlyphsData lineSplitIntoGlyphsData = new LineSplitIntoGlyphsData();
		bool flag = false;
		TextRenderer afterRenderer = null;
		foreach (IRenderer childRenderer in toSplit.GetChildRenderers())
		{
			if (flag)
			{
				break;
			}
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer)
			{
				TextRenderer textRenderer = (TextRenderer)renderer;
				GlyphLine line = textRenderer.line;
				for (int i = line.GetStart(); i < line.GetEnd(); i++)
				{
					if (TextUtil.IsNewLine(line.Get(i)))
					{
						flag = true;
						break;
					}
					lineSplitIntoGlyphsData.AddLineGlyph(new RendererGlyph(line.Get(i), textRenderer));
				}
				afterRenderer = textRenderer;
			}
			else
			{
				lineSplitIntoGlyphsData.AddInsertAfter(afterRenderer, childRenderer);
			}
		}
		return lineSplitIntoGlyphsData;
	}

	internal static void Reorder(LineRenderer toProcess, LineSplitIntoGlyphsData splitLineIntoGlyphsResult, int[] newOrder)
	{
		toProcess.SetChildRenderers(splitLineIntoGlyphsResult.GetStarterNonTextRenderers());
		IList<RendererGlyph> lineGlyphs = splitLineIntoGlyphsResult.GetLineGlyphs();
		int num = 0;
		for (int num2 = num; num2 < lineGlyphs.Count; num2 = num)
		{
			TextRenderer renderer = lineGlyphs[num2].GetRenderer();
			TextRenderer textRenderer = new TextRenderer(renderer).RemoveReversedRanges();
			toProcess.AddChildRenderer(textRenderer);
			toProcess.AddAllChildRenderers(splitLineIntoGlyphsResult.GetInsertAfterAndRemove(renderer));
			textRenderer.line = new GlyphLine(textRenderer.line);
			IList<Glyph> list = new List<Glyph>();
			bool flag = false;
			for (int i = num2; i < lineGlyphs.Count && lineGlyphs[i].GetRenderer() == renderer; i++)
			{
				list.Add(lineGlyphs[i].GetGlyph());
				if (i + 1 < lineGlyphs.Count && lineGlyphs[i + 1].GetRenderer() == renderer && newOrder[i] == newOrder[i + 1] + 1 && !TextUtil.IsSpaceOrWhitespace(lineGlyphs[i + 1].GetGlyph()) && !TextUtil.IsSpaceOrWhitespace(lineGlyphs[i].GetGlyph()))
				{
					flag = true;
					continue;
				}
				if (flag)
				{
					textRenderer.InitReversedRanges().Add(new int[2]
					{
						num - num2,
						i - num2
					});
					flag = false;
				}
				num = i + 1;
			}
			textRenderer.line.SetGlyphs(list);
		}
	}

	internal static void AdjustChildPositionsAfterReordering(IList<IRenderer> children, float initialXPos)
	{
		float num = initialXPos;
		foreach (IRenderer child in children)
		{
			if (FloatingHelper.IsRendererFloating(child))
			{
				continue;
			}
			float num2;
			if (child is TextRenderer)
			{
				num2 = ((TextRenderer)child).CalculateLineWidth();
				UnitValue[] margins = ((TextRenderer)child).GetMargins();
				if (!margins[1].IsPointValue())
				{
					LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { "right margin" })));
				}
				if (!margins[3].IsPointValue())
				{
					LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { "left margin" })));
				}
				UnitValue[] paddings = ((TextRenderer)child).GetPaddings();
				if (!paddings[1].IsPointValue())
				{
					LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { "right padding" })));
				}
				if (!paddings[3].IsPointValue())
				{
					LOGGER.Error((Func<string>)(() => MessageFormatUtil.Format("Property {0} in percents is not supported", new object[1] { "left padding" })));
				}
				num2 += margins[1].GetValue() + margins[3].GetValue() + paddings[1].GetValue() + paddings[3].GetValue();
				((TextRenderer)child).occupiedArea.GetBBox().SetX(num).SetWidth(num2);
			}
			else
			{
				num2 = child.GetOccupiedArea().GetBBox().GetWidth();
				child.Move(num - child.GetOccupiedArea().GetBBox().GetX(), 0f);
			}
			num += num2;
		}
	}

	private static IRenderer UnwrapChildRendererIfNeeded(IRenderer childRenderer)
	{
		IRenderer result = childRenderer;
		if (childRenderer is FootnoteAnchorRenderer)
		{
			result = ((FootnoteAnchorRenderer)childRenderer).footnoteAnchor;
		}
		return result;
	}

	private static WritingMode? GetWritingMode(IRenderer renderer)
	{
		WritingMode? property = renderer.GetProperty<WritingMode?>(169);
		if (property.HasValue && renderer.GetProperty<VerticalTextOrientation?>(170) == VerticalTextOrientation.UPRIGHT)
		{
			return property;
		}
		return WritingMode.HORIZONTAL_TB;
	}

	private bool IsChildVerticallyWritten(int childIndex)
	{
		if (childRenderers.Count > childIndex && childRenderers[childIndex] is AbstractRenderer)
		{
			return ((AbstractRenderer)childRenderers[childIndex]).IsVerticalWriting();
		}
		return false;
	}

	private bool ChildChangingWritingDirection(int childIndex)
	{
		if (childRenderers.Count > childIndex + 1 && childRenderers[childIndex] is AbstractRenderer && childRenderers[childIndex + 1] is AbstractRenderer)
		{
			AbstractRenderer renderer = (AbstractRenderer)childRenderers[childIndex];
			AbstractRenderer renderer2 = (AbstractRenderer)childRenderers[childIndex + 1];
			return GetWritingMode(renderer) != GetWritingMode(renderer2);
		}
		return false;
	}

	private LineRenderer[] SplitNotFittingFloat(int childPos, LayoutResult childResult)
	{
		LineRenderer[] array = Split();
		array[0].AddAllChildRenderers(CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), 0, childPos));
		array[0].AddChildRenderer(childResult.GetSplitRenderer());
		array[1].AddChildRenderer(childResult.GetOverflowRenderer());
		array[1].AddAllChildRenderers(CommonsRuntime.SubList<IRenderer>(GetChildRenderers(), childPos + 1, GetChildRenderers().Count));
		return array;
	}

	private void AdjustLineOnFloatPlaced(Rectangle layoutBox, int childPos, FloatPropertyValue? kidFloatPropertyVal, Rectangle justPlacedFloatBox)
	{
		if (justPlacedFloatBox.GetBottom() >= layoutBox.GetTop() || justPlacedFloatBox.GetTop() < layoutBox.GetTop())
		{
			return;
		}
		float width = justPlacedFloatBox.GetWidth();
		if (kidFloatPropertyVal.Equals(FloatPropertyValue.LEFT))
		{
			layoutBox.SetWidth(layoutBox.GetWidth() - width).MoveRight(width);
			occupiedArea.GetBBox().MoveRight(width);
			for (int i = 0; i < childPos; i++)
			{
				IRenderer renderer = GetChildRenderers()[i];
				if (!FloatingHelper.IsRendererFloating(renderer))
				{
					renderer.Move(width, 0f);
				}
			}
		}
		else
		{
			layoutBox.SetWidth(layoutBox.GetWidth() - width);
		}
	}

	private void ReplaceSplitRendererKidFloats(IDictionary<int, IRenderer> floatsToNextPageSplitRenderers, LineRenderer splitRenderer)
	{
		foreach (KeyValuePair<int, IRenderer> floatsToNextPageSplitRenderer in floatsToNextPageSplitRenderers)
		{
			if (floatsToNextPageSplitRenderer.Value != null)
			{
				splitRenderer.SetChildRenderer(floatsToNextPageSplitRenderer.Key, floatsToNextPageSplitRenderer.Value);
			}
			else
			{
				splitRenderer.SetChildRenderer(floatsToNextPageSplitRenderer.Key, null);
			}
		}
		for (int num = splitRenderer.GetChildRenderers().Count - 1; num >= 0; num--)
		{
			if (splitRenderer.GetChildRenderers()[num] == null)
			{
				splitRenderer.RemoveChildRenderer(num);
			}
		}
	}

	private IRenderer GetLastNonFloatChildRenderer()
	{
		IRenderer result = null;
		for (int num = GetChildRenderers().Count - 1; num >= 0; num--)
		{
			IRenderer renderer = GetChildRenderers()[num];
			if (!FloatingHelper.IsRendererFloating(renderer))
			{
				result = renderer;
				break;
			}
		}
		return result;
	}

	private IRenderer GetLastChildTextRenderer()
	{
		IRenderer result = null;
		for (int num = GetChildRenderers().Count - 1; num >= 0; num--)
		{
			IRenderer renderer = GetChildRenderers()[num];
			if (!FloatingHelper.IsRendererFloating(renderer) && renderer is TextRenderer && GetWritingMode(renderer) == GetWritingMode(this))
			{
				result = renderer;
				break;
			}
		}
		return result;
	}

	private TabStop GetNextTabStop(float curWidth)
	{
		SortedDictionary<float, TabStop> property = GetProperty<SortedDictionary<float, TabStop>>(69);
		KeyValuePair<float, TabStop>? keyValuePair = null;
		TabStop result = null;
		if (property != null)
		{
			keyValuePair = CommonsRuntime.HigherEntry<float, TabStop>(property, curWidth);
		}
		if (keyValuePair.HasValue)
		{
			result = keyValuePair.Value.Value;
		}
		return result;
	}

	/// <summary>Calculates and sets encountered tab size.</summary>
	/// <remarks>
	/// Calculates and sets encountered tab size.
	/// Returns null, if processing is finished and layout can be performed for the tab renderer;
	/// otherwise, in case when the tab should be processed after the next element in the line,
	/// this method returns corresponding tab stop.
	/// </remarks>
	private TabStop CalculateTab(IRenderer childRenderer, float curWidth, float lineWidth)
	{
		TabStop nextTabStop = GetNextTabStop(curWidth);
		if (nextTabStop == null)
		{
			ProcessDefaultTab(childRenderer, curWidth, lineWidth);
			return null;
		}
		childRenderer.SetProperty(68, nextTabStop.GetTabLeader());
		childRenderer.SetProperty(77, UnitValue.CreatePointValue(nextTabStop.GetTabPosition() - curWidth));
		childRenderer.SetProperty(85, UnitValue.CreatePointValue(maxAscent - maxDescent));
		if (nextTabStop.GetTabAlignment() == TabAlignment.LEFT)
		{
			return null;
		}
		return nextTabStop;
	}

	/// <summary>Calculates and sets tab size with the account of the element that is next in the line after the tab.
	///     </summary>
	/// <remarks>
	/// Calculates and sets tab size with the account of the element that is next in the line after the tab.
	/// Returns resulting width of the tab.
	/// </remarks>
	private float CalculateTab(Rectangle layoutBox, float curWidth, TabStop tabStop, IList<IRenderer> affectedRenderers, IRenderer tabRenderer)
	{
		float num = 0f;
		foreach (IRenderer affectedRenderer in affectedRenderers)
		{
			num += affectedRenderer.GetOccupiedArea().GetBBox().GetWidth();
		}
		float num2 = 0f;
		switch (tabStop.GetTabAlignment())
		{
		case TabAlignment.RIGHT:
			num2 = tabStop.GetTabPosition() - curWidth - num;
			break;
		case TabAlignment.CENTER:
			num2 = tabStop.GetTabPosition() - curWidth - num / 2f;
			break;
		case TabAlignment.ANCHOR:
		{
			float num3 = -1f;
			float num4 = 0f;
			foreach (IRenderer affectedRenderer2 in affectedRenderers)
			{
				num3 = ((TextRenderer)affectedRenderer2).GetTabAnchorCharacterPosition();
				if (-1f != num3)
				{
					break;
				}
				num4 += affectedRenderer2.GetOccupiedArea().GetBBox().GetWidth();
			}
			if (num3 == -1f)
			{
				num3 = 0f;
			}
			num2 = tabStop.GetTabPosition() - curWidth - num3 - num4;
			break;
		}
		}
		if (num2 < 0f)
		{
			num2 = 0f;
		}
		if (curWidth + num2 + num > layoutBox.GetWidth())
		{
			num2 -= curWidth + num + num2 - layoutBox.GetWidth();
		}
		tabRenderer.SetProperty(77, UnitValue.CreatePointValue(num2));
		tabRenderer.SetProperty(85, UnitValue.CreatePointValue(maxAscent - maxDescent));
		return num2;
	}

	private void ProcessDefaultTab(IRenderer tabRenderer, float curWidth, float lineWidth)
	{
		float? propertyAsFloat = GetPropertyAsFloat(67);
		float? num = propertyAsFloat - curWidth % propertyAsFloat;
		if (curWidth + num > lineWidth)
		{
			num = lineWidth - curWidth;
		}
		tabRenderer.SetProperty(77, UnitValue.CreatePointValue(num.Value));
		tabRenderer.SetProperty(85, UnitValue.CreatePointValue(maxAscent - maxDescent));
	}

	private void UpdateChildrenParent()
	{
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			childRenderer.SetParent(this);
		}
	}

	/// <summary>Trim first child text renderers.</summary>
	/// <returns>total number of trimmed glyphs.</returns>
	internal virtual int TrimFirst()
	{
		int num = 0;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (FloatingHelper.IsRendererFloating(childRenderer))
			{
				continue;
			}
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			bool flag;
			if (renderer is TextRenderer)
			{
				TextRenderer textRenderer = (TextRenderer)renderer;
				GlyphLine text = textRenderer.GetText();
				if (text != null)
				{
					int start = text.GetStart();
					textRenderer.TrimFirst();
					int num2 = textRenderer.GetText().GetStart() - start;
					num += num2;
				}
				flag = textRenderer.Length() > 0;
			}
			else
			{
				flag = true;
			}
			if (flag)
			{
				break;
			}
		}
		return num;
	}

	/// <summary>Apply OTF features and return the last(!) base direction of child renderer</summary>
	/// <returns>the last(!) base direction of child renderer.</returns>
	private BaseDirection? ApplyOtf()
	{
		BaseDirection? baseDirection = GetProperty<BaseDirection?>(7);
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer)
			{
				((TextRenderer)renderer).ApplyOtf();
				if (!baseDirection.HasValue || baseDirection == BaseDirection.NO_BIDI)
				{
					baseDirection = childRenderer.GetOwnProperty<BaseDirection?>(7);
				}
			}
		}
		return baseDirection;
	}

	internal static bool IsChildFloating(IRenderer childRenderer)
	{
		FloatPropertyValue? property = childRenderer.GetProperty<FloatPropertyValue?>(99);
		if (childRenderer is AbstractRenderer)
		{
			return FloatingHelper.IsRendererFloating(childRenderer, property);
		}
		return false;
	}

	internal static bool IsInlineBlockChild(IRenderer child)
	{
		if (!(child is BlockRenderer))
		{
			return child is TableRenderer;
		}
		return true;
	}

	/// <summary>Checks if the word that's been split when has been layouted on this line can fit the next line without splitting.
	///     </summary>
	/// <param name="childRenderer">the childRenderer containing the split word</param>
	/// <param name="wasOverflowChanged">
	/// true if
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_X" />
	/// or
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_Y" />
	/// has been changed
	/// during layouting of
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// </param>
	/// <param name="oldOverflow">
	/// the value of
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_X" />
	/// or
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_Y" />
	/// before it's been changed during layouting of
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// or null if
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_X" />
	/// or
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_Y" />
	/// hasn't been changed
	/// </param>
	/// <param name="layoutContext">
	///
	/// <see cref="T:iText.Layout.Layout.LayoutContext" />
	/// </param>
	/// <param name="layoutBox">current layoutBox</param>
	/// <param name="wasParentsHeightClipped">true if layoutBox's height has been clipped</param>
	/// <param name="overflowProperty">
	/// either
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_X" />
	/// for horizontal text
	/// or
	/// <see cref="F:iText.Layout.Properties.Property.OVERFLOW_Y" />
	/// for vertical text
	/// </param>
	/// <returns>true if the split word can fit the next line without splitting</returns>
	internal virtual bool IsForceOverflowForTextRendererPartialResult(IRenderer childRenderer, bool wasOverflowChanged, OverflowPropertyValue? oldOverflow, LayoutContext layoutContext, Rectangle layoutBox, bool wasParentsHeightClipped, int overflowProperty)
	{
		if (wasOverflowChanged)
		{
			SetProperty(overflowProperty, oldOverflow);
		}
		LayoutResult layoutResult = childRenderer.Layout(new LayoutContext(new LayoutArea(layoutContext.GetArea().GetPageNumber(), layoutBox), wasParentsHeightClipped));
		if (wasOverflowChanged)
		{
			SetProperty(overflowProperty, OverflowPropertyValue.FIT);
		}
		if (layoutResult is TextLayoutResult)
		{
			return !((TextLayoutResult)layoutResult).IsWordHasBeenSplit();
		}
		return false;
	}

	/// <summary>
	/// Extracts ascender and descender of an already layouted
	/// <see cref="T:iText.Layout.Renderer.IRenderer">childRenderer</see>.
	/// </summary>
	/// <param name="childRenderer">an already layouted child whose ascender and descender are to be extracted</param>
	/// <param name="childResult">
	///
	/// <see cref="T:iText.Layout.Layout.LayoutResult" />
	/// of the childRenderer based on which ascender and descender are defined
	/// </param>
	/// <param name="childRenderingMode">
	///
	/// <see cref="!:iText.Layout.Properties.RenderingMode?">rendering mode</see>
	/// </param>
	/// <param name="isInlineBlockChild">
	/// true if childRenderer
	/// <see cref="M:iText.Layout.Renderer.LineRenderer.IsInlineBlockChild(iText.Layout.Renderer.IRenderer)" />
	/// </param>
	/// <returns>a two-element float array where first element is ascender value and second element is descender value
	///     </returns>
	internal virtual float[] GetAscentDescentOfLayoutedChildRenderer(IRenderer childRenderer, LayoutResult childResult, RenderingMode? childRenderingMode, bool isInlineBlockChild)
	{
		float num = 0f;
		float num2 = 0f;
		if (childRenderer is ILeafElementRenderer && childResult.GetStatus() != 3)
		{
			if (RenderingMode.HTML_MODE == childRenderingMode && childRenderer is TextRenderer)
			{
				return LineHeightHelper.GetActualAscenderDescender((TextRenderer)childRenderer);
			}
			num = ((ILeafElementRenderer)childRenderer).GetAscent();
			num2 = ((ILeafElementRenderer)childRenderer).GetDescent();
		}
		else if (isInlineBlockChild && childResult.GetStatus() != 3)
		{
			if (childRenderer is AbstractRenderer)
			{
				float? lastYLineRecursively = ((AbstractRenderer)childRenderer).GetLastYLineRecursively();
				if (!lastYLineRecursively.HasValue)
				{
					num = childRenderer.GetOccupiedArea().GetBBox().GetHeight();
				}
				else
				{
					num = childRenderer.GetOccupiedArea().GetBBox().GetTop() - lastYLineRecursively.Value;
					num2 = 0f - (lastYLineRecursively.Value - childRenderer.GetOccupiedArea().GetBBox().GetBottom());
				}
			}
			else
			{
				num = childRenderer.GetOccupiedArea().GetBBox().GetHeight();
			}
		}
		return new float[2] { num, num2 };
	}

	/// <summary>
	/// Updates
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxAscent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxDescent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxTextAscent" />
	/// and
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxTextDescent" />
	/// after a
	/// <see cref="T:iText.Layout.Renderer.TextRenderer" />
	/// sequence has been fully processed.
	/// </summary>
	/// <param name="newChildPos">
	/// position of the last
	/// <see cref="T:iText.Layout.Renderer.TextRenderer" />
	/// child of the
	/// sequence to remain on the line
	/// </param>
	/// <param name="lineAscentDescentStateBeforeTextRendererSequence">
	/// a
	/// <see cref="T:iText.Layout.Renderer.LineRenderer.LineAscentDescentState" />
	/// containing
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// 's maxAscent, maxDescent,
	/// maxTextAscent, maxTextDescent before
	/// <see cref="T:iText.Layout.Renderer.TextRenderer" />
	/// sequence start
	/// </param>
	/// <param name="textRendererSequenceAscentDescent">
	/// a
	/// <see cref="!:System.Collections.IDictionary&lt;K, V&gt;" />
	/// with
	/// <see cref="T:iText.Layout.Renderer.TextRenderer" />
	/// children's
	/// positions as keys
	/// and float arrays consisting of maxAscent, maxDescent,
	/// maxTextAscent,
	/// maxTextDescent of the corresponding
	/// <see cref="T:iText.Layout.Renderer.TextRenderer" />
	/// children.
	/// </param>
	/// <returns>
	/// a two-element float array where first element is a new
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// 's ascender
	/// and second element is a new
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// 's descender
	/// </returns>
	internal virtual float[] UpdateAscentDescentAfterTextRendererSequenceProcessing(int newChildPos, LineAscentDescentState lineAscentDescentStateBeforeTextRendererSequence, IDictionary<int, float[]> textRendererSequenceAscentDescent)
	{
		float val = lineAscentDescentStateBeforeTextRendererSequence.maxAscent;
		float val2 = lineAscentDescentStateBeforeTextRendererSequence.maxDescent;
		float val3 = lineAscentDescentStateBeforeTextRendererSequence.maxTextAscent;
		float val4 = lineAscentDescentStateBeforeTextRendererSequence.maxTextDescent;
		foreach (KeyValuePair<int, float[]> item in textRendererSequenceAscentDescent)
		{
			if (item.Key <= newChildPos)
			{
				val = Math.Max(val, item.Value[0]);
				val2 = Math.Min(val2, item.Value[1]);
				val3 = Math.Max(val3, item.Value[0]);
				val4 = Math.Min(val4, item.Value[1]);
			}
		}
		maxAscent = val;
		maxDescent = val2;
		maxTextAscent = val3;
		maxTextDescent = val4;
		return new float[2] { maxAscent, maxDescent };
	}

	/// <summary>
	/// Update
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxAscent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxDescent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxTextAscent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxTextDescent" />
	/// ,
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxBlockAscent" />
	/// and
	/// <see cref="F:iText.Layout.Renderer.LineRenderer.maxBlockDescent" />
	/// after child's layout.
	/// </summary>
	/// <param name="childAscentDescent">
	/// a two-element float array where first element is ascender of a layouted child
	/// and second element is descender of a layouted child
	/// </param>
	/// <param name="childRenderer">
	/// the layouted
	/// <see cref="T:iText.Layout.Renderer.IRenderer">childRenderer</see>
	/// of current
	/// <see cref="T:iText.Layout.Renderer.LineRenderer" />
	/// </param>
	/// <param name="isChildFloating">
	/// true if
	/// <see cref="M:iText.Layout.Renderer.LineRenderer.IsChildFloating(iText.Layout.Renderer.IRenderer)" />
	/// </param>
	internal virtual void UpdateAscentDescentAfterChildLayout(float[] childAscentDescent, IRenderer childRenderer, bool isChildFloating)
	{
		float val = childAscentDescent[0];
		float val2 = childAscentDescent[1];
		maxAscent = Math.Max(maxAscent, val);
		if (childRenderer is TextRenderer)
		{
			maxTextAscent = Math.Max(maxTextAscent, val);
		}
		else if (!isChildFloating)
		{
			maxBlockAscent = Math.Max(maxBlockAscent, val);
		}
		maxDescent = Math.Min(maxDescent, val2);
		if (childRenderer is TextRenderer)
		{
			maxTextDescent = Math.Min(maxTextDescent, val2);
		}
		else if (!isChildFloating)
		{
			maxBlockDescent = Math.Min(maxBlockDescent, val2);
		}
	}

	private void UpdateBidiLevels(int totalNumberOfTrimmedGlyphs, BaseDirection? baseDirection)
	{
		if (totalNumberOfTrimmedGlyphs != 0 && levels != null)
		{
			levels = JavaUtil.ArraysCopyOfRange<byte>(levels, totalNumberOfTrimmedGlyphs, levels.Length);
		}
		IList<int> list = null;
		if (levels != null || !baseDirection.HasValue || baseDirection == BaseDirection.NO_BIDI)
		{
			return;
		}
		list = new List<int>();
		bool flag = false;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (flag)
			{
				break;
			}
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (!(renderer is TextRenderer))
			{
				continue;
			}
			GlyphLine text = ((TextRenderer)renderer).GetText();
			for (int i = text.GetStart(); i < text.GetEnd(); i++)
			{
				Glyph glyph = text.Get(i);
				if (TextUtil.IsNewLine(glyph))
				{
					flag = true;
					break;
				}
				int item = (glyph.HasValidUnicode() ? glyph.GetUnicode() : glyph.GetUnicodeChars()[0]);
				list.Add(item);
			}
		}
		if (!CommonsRuntime.IsEmpty<int>((ICollection<int>)list))
		{
			SequenceId sequenceId = GetPdfDocument()?.GetDocumentIdWrapper();
			IMetaInfo metaInfo = GetProperty<MetaInfoContainer>(135)?.GetMetaInfo();
			if (IsVerticalWriting())
			{
				levels = new DefaultTypographyApplier().GetBidiLevels(baseDirection, ArrayUtil.ToIntArray(list), sequenceId, metaInfo);
			}
			else
			{
				levels = TypographyUtils.GetBidiLevels(baseDirection, ArrayUtil.ToIntArray(list), sequenceId, metaInfo);
			}
		}
		else
		{
			levels = null;
		}
	}

	/// <summary>While resolving TextRenderer may split into several ones with different fonts.</summary>
	private void ResolveChildrenFonts()
	{
		IList<IRenderer> list = new List<IRenderer>(GetChildRenderers().Count);
		bool flag = false;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (childRenderer is TextRenderer)
			{
				if (((TextRenderer)childRenderer).ResolveFonts(list))
				{
					flag = true;
				}
			}
			else if (childRenderer is FootnoteAnchorRenderer)
			{
				((FootnoteAnchorRenderer)childRenderer).ResolveFonts(list);
			}
			else
			{
				list.Add(childRenderer);
			}
		}
		if (flag)
		{
			SetChildRenderers(list);
		}
	}

	private float DecreaseRelativeWidthByChildAdditionalWidth(IRenderer childRenderer, float normalizedChildWidth)
	{
		if (childRenderer is AbstractRenderer)
		{
			Rectangle rectangle = new Rectangle(normalizedChildWidth, 0f);
			((AbstractRenderer)childRenderer).ApplyMargins(rectangle, reverse: false);
			if (!AbstractRenderer.IsBorderBoxSizing(childRenderer))
			{
				((AbstractRenderer)childRenderer).ApplyBorderBox(rectangle, reverse: false);
				((AbstractRenderer)childRenderer).ApplyPaddings(rectangle, reverse: false);
			}
			normalizedChildWidth = rectangle.GetWidth();
		}
		return normalizedChildWidth;
	}

	private void AdjustChildrenYLineDefaultMode()
	{
		float num = occupiedArea.GetBBox().GetY() + occupiedArea.GetBBox().GetHeight() - maxAscent;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (!FloatingHelper.IsRendererFloating(childRenderer))
			{
				IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
				if (renderer is ILeafElementRenderer)
				{
					float descent = ((ILeafElementRenderer)renderer).GetDescent();
					childRenderer.Move(0f, num - childRenderer.GetOccupiedArea().GetBBox().GetBottom() + descent);
				}
				else
				{
					float? num2 = ((IsInlineBlockChild(childRenderer) && childRenderer is AbstractRenderer) ? ((AbstractRenderer)childRenderer).GetLastYLineRecursively() : ((float?)null));
					childRenderer.Move(0f, num - ((!num2.HasValue) ? childRenderer.GetOccupiedArea().GetBBox().GetBottom() : num2.Value));
				}
			}
		}
	}

	private bool HasInlineBlocksWithVerticalAlignment()
	{
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (childRenderer.HasProperty(136) && InlineVerticalAlignmentType.BASELINE != childRenderer.GetProperty<InlineVerticalAlignment>(136).GetType())
			{
				return true;
			}
		}
		return false;
	}

	private void AdjustChildrenXLineVerticalWritingMode(MinMaxWidth minMaxWidth)
	{
		float width = GetOccupiedArea().GetBBox().GetWidth();
		bool flag = false;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			float width2 = renderer.GetOccupiedArea().GetBBox().GetWidth();
			renderer.Move((width - width2) / 2f, 0f);
			flag = flag || (renderer is TextRenderer && ((TextRenderer)renderer).GetPropertyAsFloat(72) != 0f);
		}
		if (flag || HasInlineBlocksWithVerticalAlignment())
		{
			InlineVerticalAlignmentHelper.AdjustChildrenXLineVerticalText(this, minMaxWidth);
		}
	}

	private void AdjustChildrenYLineMixedWritingModes()
	{
		float num = 0f;
		IList<TextRenderer> list = new List<TextRenderer>();
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(childRenderer);
			if (renderer is TextRenderer)
			{
				num = Math.Max(num, renderer.GetOccupiedArea().GetBBox().GetHeight());
				list.Add((TextRenderer)renderer);
			}
		}
		foreach (TextRenderer item in list)
		{
			float height = item.GetOccupiedArea().GetBBox().GetHeight();
			item.Move(0f, height - num);
		}
	}

	private void AdjustChildrenXLine()
	{
		if (RenderingMode.SVG_MODE != GetProperty<RenderingMode?>(123))
		{
			return;
		}
		float num = GetChildRenderers()[0].GetOccupiedArea().GetBBox().GetLeft() + ((TextRenderer)GetParent().GetChildRenderers()[0]).GetPropertyAsFloat(34, 0f).Value;
		float[] minMaxX = GetMinMaxX();
		float num2 = minMaxX[0];
		float num3 = num - num2;
		float num4 = ApplyTextAnchor(minMaxX[1] - minMaxX[0]);
		num3 += num4;
		foreach (IRenderer childRenderer in GetChildRenderers())
		{
			if (UnwrapChildRendererIfNeeded(childRenderer) is TextRenderer)
			{
				childRenderer.Move(num3, 0f);
			}
		}
	}

	private void AdjustChildrenBasedOnWritingMode()
	{
		int start = 0;
		bool flag = false;
		IPropertyContainer propertyContainer = null;
		for (int i = 0; i < GetChildRenderers().Count; i++)
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(GetChildRenderers()[i]);
			if (GetWritingMode(renderer) == WritingMode.VERTICAL_RL)
			{
				IPropertyContainer propertyContainer2 = renderer.GetModelElement();
				if (!flag)
				{
					propertyContainer = propertyContainer2;
				}
				else if (propertyContainer != propertyContainer2)
				{
					CorrectLinesForRtlMode(start, i);
					propertyContainer = propertyContainer2;
					start = i;
				}
				flag = true;
			}
			else
			{
				if (flag)
				{
					CorrectLinesForRtlMode(start, i);
				}
				start = i + 1;
				flag = false;
			}
		}
		if (flag)
		{
			CorrectLinesForRtlMode(start, GetChildRenderers().Count);
		}
	}

	private void CorrectLinesForRtlMode(int start, int end)
	{
		if (start < GetChildRenderers().Count)
		{
			Rectangle rectangle = GetChildRenderers()[start].GetOccupiedArea().GetBBox();
			for (int i = start + 1; i < end; i++)
			{
				rectangle = Rectangle.GetCommonRectangle(rectangle, GetChildRenderers()[i].GetOccupiedArea().GetBBox());
			}
			float num = rectangle.GetX() + rectangle.GetWidth() / 2f;
			for (int j = start; j < end; j++)
			{
				IRenderer renderer = GetChildRenderers()[j];
				float num2 = renderer.GetOccupiedArea().GetBBox().GetX() + renderer.GetOccupiedArea().GetBBox().GetWidth() / 2f;
				renderer.Move(2f * (num - num2), 0f);
			}
		}
	}

	private float[] GetMinMaxX()
	{
		float num = float.MaxValue;
		float num2 = float.Epsilon;
		for (int i = 0; i < GetChildRenderers().Count; i++)
		{
			IRenderer renderer = UnwrapChildRendererIfNeeded(GetChildRenderers()[i]);
			if (renderer is TextRenderer)
			{
				TextRenderer textRenderer = (TextRenderer)renderer;
				float num3 = textRenderer.GetOccupiedArea().GetBBox().GetX();
				if (textRenderer.IsRelativePosition())
				{
					num3 += textRenderer.GetPropertyAsFloat(34, 0f).Value;
				}
				if (num3 < num)
				{
					num = num3;
				}
				float width = textRenderer.GetOccupiedArea().GetBBox().GetWidth();
				if (num3 + width > num2)
				{
					num2 = num3 + width;
				}
			}
		}
		return new float[2] { num, num2 };
	}

	private float ApplyTextAnchor(float textWidth)
	{
		return GetProperty(155, (TextAnchor?)TextAnchor.START).Value switch
		{
			TextAnchor.END => 0f - textWidth, 
			TextAnchor.MIDDLE => (0f - textWidth) / 2f, 
			_ => 0f, 
		};
	}

	private bool IsInsideFlexContainer()
	{
		bool flag = false;
		IRenderer renderer = this;
		while (!flag && renderer.GetParent() != null)
		{
			IRenderer renderer2 = renderer.GetParent();
			if (renderer2 is FlexContainerRenderer)
			{
				flag = true;
			}
			renderer = renderer2;
		}
		return flag;
	}
}
You are not using the latest version of the tool, please update.
Latest version is '11.2.0.10050' (yours is '9.1.0.7988')
