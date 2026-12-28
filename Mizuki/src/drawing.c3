// SPDX-License-Identifier: MPL-2.0

module mizuki;

import std::math;
import mizuki::font;
import tekuplus;

<* Size of a color in bytes *>
const int COLOR_SIZE = 4;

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
