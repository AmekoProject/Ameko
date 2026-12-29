// SPDX-License-Identifier: MPL-2.0

module mizuki::visualization;

import std::math;
import mizuki::font;
import tekuplus;

<*
 Draw a 1-pixel wide vertical line
 @param this : `bitmap to draw on`
 @param x : `x-coordinate to draw the line at`
 @param y1 : `y-coordinate to start the line at`
 @param y2 : `y-coordinate to end the line at (inclusive)`
 @param color : `color to make the line`
*>
fn void Bitmap.draw_line_v(Bitmap* this, int x, int y1, int y2, Color color)
{
	if (x < 0 || x >= this.width) return;
	if (y1 > y2) @swap(y1, y2);
	if (y1 >= this.height) return;
	if (y1 < 0) y1 = 0;
	if (y2 >= this.height) y2 = this.height - 1;

	for (int y = y1; y <= y2; y++)
	{
		char* row_ptr = this.data + (y * this.pitch);
		uint* px      = (uint*)(row_ptr + x * COLOR_SIZE);
		*px = (uint)color;
	}
}

<*
 Draw a 1-pixel tall horizontal line
 @param this : `bitmap to draw on`
 @param y : `y-coordinate to draw the line at`
 @param x1 : `x-coordinate to start the line at`
 @param x2 : `x-coordinate to end the line at (inclusive)`
 @param color : `color to make the line`
*>
fn void Bitmap.draw_line_h(Bitmap* this, int y, int x1, int x2, Color color)
{
	if (y < 0 || y >= this.height) return;
	if (x1 > x2) @swap(x1, x2);
	if (x1 >= this.width) return;
	if (x1 < 0) x1 = 0;
	if (x2 >= this.width) x2 = this.width - 1;

	char* row_ptr = this.data + (y * this.pitch);
	for (int x = x1; x <= x2; x++)
	{
		uint* px = (uint*)(row_ptr + x * COLOR_SIZE);
		*px = (uint)color;
	}
}

<*
 Draw a 1-pixel wide vertical dashed line
 @param this : `bitmap to draw on`
 @param x : `x-coordinate to draw the line at`
 @param y1 : `y-coordinate to start the line at`
 @param y2 : `y-coordinate to end the line at (inclusive)`
 @param dash_px : `length of the dash in pixels`
 @param gap_px : `length of the gap between dashes in pixels`
 @param color : `color to make the line`
*>
fn void Bitmap.draw_dashed_v(Bitmap* this, int x, int y1, int y2, int dash_px, int gap_px, Color color)
{
	if (y1 > y2) @swap(y1, y2);
	for (int y_start = y1; y_start < y2; y_start += dash_px + gap_px)
	{
		int y_end = math::min(y_start + dash_px, y2);
		this.draw_line_v(x, y_start, y_end, color);
	}
}

<*
 Draw a 1-pixel tall horizontal dashed line
 @param this : `bitmap to draw on`
 @param y : `y-coordinate to draw the line at`
 @param x1 : `x-coordinate to start the line at`
 @param x2 : `x-coordinate to end the line at (inclusive)`
 @param dash_px : `length of the dash in pixels`
 @param gap_px : `length of the gap between dashes in pixels`
 @param color : `color to make the line`
*>
fn void Bitmap.draw_dashed_h(Bitmap* this, int y, int x1, int x2, int dash_px, int gap_px, Color color)
{
	if (x1 > x2) @swap(x1, x2);
	for (int x_start = x1; x_start < x2; x_start += dash_px + gap_px)
	{
		int x_end = math::min(x_start + dash_px, x2);
		this.draw_line_h(y, x_start, x_end, color);
	}
}

<*
 Draw a single pixel
 @param this : `bitmap to draw on`
 @param x : `x-coordinate to place the pixel`
 @param y : `y-coordinate to place the pixel`
 @param color : `color to make the pixel`
*>
fn void Bitmap.draw_pixel(Bitmap* this, int x, int y, Color color)
{
	if (x < 0 || x >= this.width) return;
    if (y < 0 || y >= this.height) return;

    char* row_ptr = this.data + (y * this.pitch);
    uint* px = (uint*)(row_ptr + x * COLOR_SIZE);

    *px = (uint)color;
}

<*
 Draw a string
 @param this : `bitmap to draw on`
 @param x : `x position to start at`
 @param y : `y position`
 @param text : `text to draw`
 @param color : `color to draw the text in`
*>
fn void Bitmap.draw_text(Bitmap* this, int x, int y, String text, Color color)
{
	int cx = x;
	StringIterator it = text.iterator();
	while (try codepoint = it.next())
	{
		if (cx > this.width) break;
		Glyph glyph = font::lookup(codepoint);
		this.draw_glyph(cx, y, glyph, color);
		cx += glyph.width + 1;
	}
}

<*
 Draw a string clipped between minimim and maximum x values
 @param this : `bitmap to draw on`
 @param x : `x position to start at`
 @param y : `y position`
 @param min_x : `left bound`
 @param max_x : `right bound`
 @param text : `text to draw`
 @param color : `color to draw the text in`
*>
fn void Bitmap.draw_clipped_text(Bitmap* this, int x, int y, int min_x, int max_x, String text, Color color)
{
	int cx = x;
	StringIterator it = text.iterator();
	while (try codepoint = it.next())
	{
		Glyph glyph = font::lookup(codepoint);
		if (cx + glyph.width >= max_x) return;

		if (cx >= min_x) this.draw_glyph(cx, y, glyph, color);
		cx += glyph.width + 1;
	}
}

<*
 Draw a glyph
 @param this : `bitmap to draw on`
 @param x : `x position`
 @param y : `y position`
 @param glyph : `glyph to draw`
 @param color : `color to draw the glyph in`
 @require tekuplus::GLYPH_HEIGHT <= 16 : `font must be 16 or fewer pixels tall`
*>
fn void Bitmap.draw_glyph(Bitmap* this, int x, int y, Glyph glyph, Color color)
{
	foreach (int col, ushort bits : glyph.columns[:glyph.width])
	{
		int px = x + col;
		if (px < 0) continue;
		if (px >= this.width) break;

		for (int row = 0; row < (int)tekuplus::GLYPH_HEIGHT; row++)
		{
			int py = y + row;
			if (py < 0) continue;
			if (py >= this.height) break;

			// Column-major: bit 0 = top pixel of the column
			ushort mask = 1 << row;
			if ((bits & mask) != 0)
			{
				char* row_ptr = this.data + (py * this.pitch);
				*(uint*)(row_ptr + px * COLOR_SIZE) = (uint)color;
			}
		}
	}
}

<*
 Icy Pink color scheme: violet through magenta to a pale pink.
 Modeled on Aegisub's "Icy Blue", using the same 0-255 HSL scale
 @param t : `intensity from 0 to 1`
 @return `ARGB color`
*>
fn uint icy_pink(double t)
{
	const double HUE_START        = 191.0; // violet, same as Icy Blue
	const double HUE_END          = 234.0; // pink
	const double SATURATION_START = 127.0;
	const double SATURATION_END   = 255.0;
	const double LIGHTNESS_PEAK   = 235.0; // 255 is pure white
	const double LIGHTNESS_GAMMA  = 0.8;   // below 1 lifts the midtones for dark backgrounds

	double h = (HUE_START + (HUE_END - HUE_START) * t) / 255.0;
	double s = (SATURATION_START + (SATURATION_END - SATURATION_START) * t) / 255.0;
	double l = LIGHTNESS_PEAK * math::pow(t, LIGHTNESS_GAMMA) / 255.0;

	double q = l < 0.5 ? l * (1.0 + s) : l + s - l * s;
	double p = 2.0 * l - q;

	uint r = hue_channel(p, q, h + 1.0 / 3.0);
	uint g = hue_channel(p, q, h);
	uint b = hue_channel(p, q, h - 1.0 / 3.0);

	return 0xff000000 | (r << 16) | (g << 8) | b;
}

<*
 Calculates an 8-bit color channel using
 the hue interpolation step of the HSL-to-RGB conversion algorithm.
 @param p : `the lower interpolation value in the normalized range [0, 1]`
 @param q : `the upper interpolation value in the normalized range [0, 1]`
 @param h : `The hue position for this channel expressed as a fraction of a full hue rotation`
 @return `the resulting channel intensity, scaled and clamped to [0, 255]`
*>
fn uint hue_channel(double p, double q, double h)
{
	if (h < 0.0) h += 1.0;
	if (h > 1.0) h -= 1.0;

	double v = p;
	if (6.0 * h < 1.0)
	{
		v = p + (q - p) * 6.0 * h;
	}
	else if (2.0 * h < 1.0)
	{
		v = q;
	}
	else if (3.0 * h < 2.0)
	{
		v = p + (q - p) * (2.0 / 3.0 - h) * 6.0;
	}

	return (uint)math::clamp(v * 255.0, 0.0, 255.0);
}

<*
 Give a color an alpha value, premultiplying its channels
 @param color : `opaque ARGB color`
 @param alpha : `0 (transparent) to 255 (opaque)`
 @return `premultiplied ARGB color`
*>
fn uint premultiply(uint color, uint alpha)
{
	uint r = (((color >> 16) & 0xff) * alpha + 127) / 255;
	uint g = (((color >> 8) & 0xff) * alpha + 127) / 255;
	uint b = ((color & 0xff) * alpha + 127) / 255;

	return (alpha << 24) | (r << 16) | (g << 8) | b;
}

<*
 Composite a premultiplied color over another
 @param src : `color on top`
 @param dst : `color underneath`
 @return `blended color`
*>
fn uint blend_over(uint src, uint dst)
{
	uint inv = 255 - (src >> 24);

	uint a = (((dst >> 24) & 0xff) * inv + 127) / 255;
	uint r = (((dst >> 16) & 0xff) * inv + 127) / 255;
	uint g = (((dst >> 8) & 0xff) * inv + 127) / 255;
	uint b = ((dst & 0xff) * inv + 127) / 255;

	return src + ((a << 24) | (r << 16) | (g << 8) | b);
}
