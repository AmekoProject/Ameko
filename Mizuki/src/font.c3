// SPDX-License-Identifier: MPL-2.0

module mizuki::font;

import tekuplus;

excuse GLYPH_NOT_FOUND @local;

macro half_tofu() => create_half_glyph(tekuplus::TOFU_HALF_GLYPH);
macro wide_tofu() => create_wide_glyph(tekuplus::TOFU_WIDE_GLYPH);

struct Glyph
{
	int width;
	WideGlyph columns;
}

<*
 Look up a glyph. Falls back to a tofu box if the font doesn't cover it
 @param codepoint : `unicode codepoint`
 @return `glyph data`
*>
fn Glyph lookup(Char32 codepoint)
{
	return lookup_half(codepoint) ?? lookup_wide(codepoint) ?? (codepoint < 0x2E80 ? half_tofu() : wide_tofu());
}

fn Glyph create_half_glyph(HalfGlyph bytes) @local
{
	WideGlyph columns = {};
	columns[0:tekuplus::HALF_GLYPH_WIDTH] = bytes[..];
	return { .width = tekuplus::HALF_GLYPH_WIDTH, .columns = columns };
}

fn Glyph create_wide_glyph(WideGlyph bytes) @local
{
	return { .width = tekuplus::WIDE_GLYPH_WIDTH, .columns = bytes };
}

fn Glyph? lookup_half(Char32 codepoint) @local
{
	foreach (HalfRun run : tekuplus::HALF_RUNS)
	{
		if (codepoint >= run.base && codepoint < run.base + run.glyphs.len)
		{
			return create_half_glyph(run.glyphs[codepoint - run.base]);
		}
	}

	sz lo = 0;
	sz hi = tekuplus::HALF_SPARSE.len;
	while (lo < hi)
	{
		sz mid                = lo + (hi - lo) / 2;
		HalfSparseEntry entry = tekuplus::HALF_SPARSE[mid];
		if (entry.codepoint == codepoint) return create_half_glyph(entry.glyph);
		if (entry.codepoint < codepoint)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	return GLYPH_NOT_FOUND~;
}

fn Glyph? lookup_wide(Char32 codepoint) @local
{
	foreach (WideRun run : tekuplus::WIDE_RUNS)
	{
		if (codepoint >= run.base && codepoint < run.base + run.glyphs.len)
		{
			return create_wide_glyph(run.glyphs[codepoint - run.base]);
		}
	}

	sz lo = 0;
	sz hi = tekuplus::WIDE_SPARSE.len;
	while (lo < hi)
	{
		sz mid                = lo + (hi - lo) / 2;
		WideSparseEntry entry = tekuplus::WIDE_SPARSE[mid];
		if (entry.codepoint == codepoint) return create_wide_glyph(entry.glyph);
		if (entry.codepoint < codepoint)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	return GLYPH_NOT_FOUND~;
}