// SPDX-License-Identifier: MPL-2.0

module mizuki::visualization;

import std::math;
import std::io;
import mizuki::context;
import mizuki::font;
import tekuplus;

<* Size of a color in bytes *>
const int COLOR_SIZE = 4;

constset Color : uint
{
	WAVEFORM          = 0xff3ecf8e,
	VIDEO_PLAYHEAD    = 0xffffffff,
	AUDIO_PLAYHEAD    = 0xff29b6f6,
	QTR_SECONDS       = 0xff4a4a50,
	SECONDS           = 0xffa0a0a8,
	EVENT_DEACTIVATED = 0xffa0a0a8,
	EVENT_ACTIVATED   = 0xffa78bfa,
	EVENT_SHADE       = 0xff2a1d4d,
	EVENT_START       = 0xffa3e635,
	EVENT_END         = 0xffa3e635,
	SYL_TEXT          = 0xffffffff,
	KEYFRAME          = 0xffff954b,
}

constset ViewStyle : int
{
	WAVEFORM = 0,
	SPECTRUM = 1,
}

enum Playhead
{
	VIDEO,
	AUDIO
}

struct State
{
	int bmp_width;
	int bmp_height;
	int bmp_mid;
	int gutter_height;
	int gutter_half;
	int gutter_quarter;
	int wfv_height;
	int wfv_mid;
	long start_ms;
	long end_ms;
	long visible_duration_ms;
	sz effective_array_len;
	double ms_per_pixel;
}

<*
 Render the events view
 @param g_ctx : `context to use`
 @param bmp : `bitmap to draw on`
 @param [in] params : `visualization parameters`
*>
fn void render_events_view(GlobalContext* g_ctx, Bitmap* bmp, VisualizationEventsViewParams* params)
{
	if (!g_ctx.ffms.has_audio) return;
	if (bmp.width < 1 || bmp.height < 1 || bmp.pitch < 1) return;
	if (!math::is_finite(params.ms_per_pixel) || params.ms_per_pixel <= 0) return;

	short[] audio   = g_ctx.buffers.audio_buffer;
	bool is_stereo  = g_ctx.ffms.channel_count == 2;
	int sample_rate = g_ctx.ffms.sample_rate;
	if (audio.ptr == null || sample_rate == 0) return;

	sz effective_array_len = is_stereo ? audio.len / 2 : audio.len;
	State view             = prepare_state(
		bmp,
		params.ms_per_pixel,
		params.start_ms,
		effective_array_len,
		sample_rate,
	);

	int total_bytes = bmp.height * bmp.pitch;

	// Clear the bitmap
	mem::set(bmp.data, 0, total_bytes);

	// Draw selection shading behind everything else
	if ((params.event_bounds_len & 1) == 0 && params.selected_event_idx >= 0 && params.selected_event_idx < (params.event_bounds_len / 2))
	{
		draw_selection_shading(bmp, view, params.event_bounds[params.selected_event_idx * 2], params.event_bounds[params.selected_event_idx * 2 + 1]);
	}

	// Draw hashes for seconds and quarter-seconds
	draw_time_scale(bmp, view);

	// Draw keyframes
	if (g_ctx.ffms.kf_timecodes)
	{
		draw_keyframes(bmp, view, g_ctx.ffms.kf_timecodes);
	}

	// Draw the audio spectrum
	switch (params.style)
	{
		case WAVEFORM:
			draw_waveform(bmp, view, audio, is_stereo, sample_rate, params.amplitude_scale);
		case SPECTRUM:
			break;
	}

	// Draw event bounds over the spectrum
	draw_event_bounds(bmp, view, params.event_bounds, params.event_bounds_len, params.selected_event_idx);

	// Draw playheads
	draw_playhead(bmp, view, params.video_playhead_ms, Playhead.VIDEO);

	if (params.audio_playhead_ms < 0) return; // -1 hides audio playhead
	draw_playhead(bmp, view, params.audio_playhead_ms, Playhead.AUDIO);
}

<*
 Render the syllables view
 @param g_ctx : `context to use`
 @param bmp : `bitmap to draw on`
 @param [in] params : `visualization parameters`
*>
fn void render_syllables_view(GlobalContext* g_ctx, Bitmap* bmp, VisualizationSyllablesViewParams* params)
{
	if (!g_ctx.ffms.has_audio) return;
	if (bmp.width < 1 || bmp.height < 1 || bmp.pitch < 1) return;
	if (!math::is_finite(params.ms_per_pixel) || params.ms_per_pixel <= 0) return;

	short[] audio   = g_ctx.buffers.audio_buffer;
	bool is_stereo  = g_ctx.ffms.channel_count == 2;
	int sample_rate = g_ctx.ffms.sample_rate;
	if (audio.ptr == null || sample_rate == 0) return;

	sz effective_array_len = is_stereo ? audio.len / 2 : audio.len;
	State view             = prepare_state(
		bmp,
		params.ms_per_pixel,
		params.start_ms,
		effective_array_len,
		sample_rate,
	);

	int total_bytes = bmp.height * bmp.pitch;

	// Clear the bitmap
	mem::set(bmp.data, 0, total_bytes);

	// Draw selection shading behind everything else
	draw_selection_shading(bmp, view, params.event_start_ms, params.event_end_ms);

	// Draw hashes for seconds and quarter-seconds
	draw_time_scale(bmp, view);

	// Draw the audio spectrum
	switch (params.style)
	{
		case WAVEFORM:
			draw_waveform(bmp, view, audio, is_stereo, sample_rate, params.amplitude_scale);
		case SPECTRUM:
			break;
	}

	// Draw event bounds over the spectrum
	draw_event_bound(bmp, view, params.event_start_ms, params.event_end_ms, false);

	// Draw syllable positions
	draw_syllable_positions(bmp, view, params);

	// Draw syllable text
	draw_syllable_text(bmp, view, params);

	// Draw playheads
	draw_playhead(bmp, view, params.video_playhead_ms, Playhead.VIDEO);

	if (params.audio_playhead_ms < 0) return; // -1 hides audio playhead
	draw_playhead(bmp, view, params.audio_playhead_ms, Playhead.AUDIO);
}

<*
 Draw halftone shading behind a selection
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param start_ms : `time the selection starts at`
 @param end_ms : `time the selection ends at`
*>
fn void draw_selection_shading(Bitmap* bmp, State view, long start_ms, long end_ms) @local
{
	if (end_ms <= start_ms) return;
	if (end_ms < view.start_ms || start_ms > view.end_ms) return;

	double start_diff = (double)(start_ms - view.start_ms);
	double end_diff   = (double)(end_ms - view.start_ms);

	int left  = (int)math::max(0.0, start_diff / view.ms_per_pixel + 1);
	int right = (int)math::min((double)view.bmp_width, end_diff / view.ms_per_pixel);
	if (right <= left) return;

	int top    = view.gutter_half;
	int bottom = view.bmp_height > view.gutter_half ? view.bmp_height - view.gutter_half : view.bmp_height;
	if (bottom <= top) return;

	const int CELL_SIZE = 4;
	for (int y = top; y < bottom; y++)
	{
		int dot_y = y % CELL_SIZE;
		if (dot_y < 1 || dot_y > 2) continue;

		int cell_y    = y / CELL_SIZE;
		char* row_ptr = bmp.data + (y * bmp.pitch);

		for (int x = left; x < right; x++)
		{
			int dot_x = x % CELL_SIZE;
			if (dot_x < 1 || dot_x > 2) continue;

			int cell_x = x / CELL_SIZE;
			if (((cell_x + cell_y) & 1) != 0) continue;

			uint* px = (uint*)(row_ptr + x * COLOR_SIZE);
			*px = (uint)Color.EVENT_SHADE;
		}
	}
}

<*
 Draw hashes and labels indicating seconds and quarter-seconds in the gutter
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
*>
fn void draw_time_scale(Bitmap* bmp, State view) @local
{
	double pixels_per_sec = 1000.0 / view.ms_per_pixel;
	if (pixels_per_sec < 5.0) return;

	bool can_draw_qsecs   = pixels_per_sec > 50.0;
	bool can_draw_labels  = view.gutter_half >= (int)tekuplus::GLYPH_HEIGHT;
	bool can_draw_qlabels = can_draw_labels && pixels_per_sec > 115.0;

	char[16] label_buffer = {};

	double t = math::ceil(view.start_ms / 1000.0) * 1000.0;
	for (; t <= view.end_ms; t += 1000.0)
	{
		double delta = t - view.start_ms;
		int x        = (int)(delta / view.ms_per_pixel);
		if (x < 0 || x > view.bmp_width) continue;

		draw_line_v(bmp, x, view.gutter_half, view.gutter_height, Color.SECONDS);
		draw_line_v(bmp, x, view.bmp_height - view.gutter_height, view.bmp_height - view.gutter_half, Color.SECONDS);

		if (can_draw_labels)
		{
			String label = format_seconds(&label_buffer, (long)t);
			int lx = center_label(x, label);
			draw_text(bmp, lx, 0, label, Color.SECONDS);
		}
	}

	if (!can_draw_qsecs) return;

	t = math::ceil(view.start_ms / 250.0) * 250.0;
	for (; t <= view.end_ms; t += 250.0)
	{
		if ((t % 1000.0) == 0) continue;
		double delta = t - view.start_ms;
		int x        = (int)(delta / view.ms_per_pixel);
		if (x < 0 || x > view.bmp_width) continue;

		draw_line_v(bmp, x, view.gutter_half, view.gutter_half + view.gutter_quarter, Color.QTR_SECONDS);
		draw_line_v(bmp, x, view.bmp_height - view.gutter_half - view.gutter_quarter, view.bmp_height - view.gutter_half, Color.QTR_SECONDS);

		if (can_draw_qlabels)
		{
			String label = format_qtr_seconds(&label_buffer, (long)t);
			int lx = center_label(x, label);
			draw_text(bmp, lx, 0, label, Color.QTR_SECONDS);
		}
	}
}

<*
 Draw keyframe indicators
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param timecodes : `array of keyframe timecodes`
*>
fn void draw_keyframes(Bitmap* bmp, State view, long[] timecodes) @local
{
	foreach (t : timecodes)
	{
		if (t < view.start_ms || t > view.end_ms) continue;

		long delta = t - view.start_ms;
		int x      = (int)(delta / view.ms_per_pixel);
		if (x < 0 || x > view.bmp_width) continue;

		draw_line_v(bmp, x, 0, view.bmp_height, Color.KEYFRAME);
	}
}

<*
 Draw bounding boxes around all events
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param timecodes : `pointer to an array of start/end timecodes`
 @param timecodes_len : `length of the array`
 @param selected_idx : `index of the selected event`
*>
fn void draw_event_bounds(Bitmap* bmp, State view, long* timecodes, int timecodes_len, int selected_idx) @local
{
	if ((timecodes_len & 1) != 0 || selected_idx < 0 || selected_idx >= timecodes_len / 2) return;

	int selected_pair_idx = selected_idx * 2;

	for (int i = 0; i < timecodes_len; i += 2)
	{
		if (i == selected_pair_idx) continue;
		draw_event_bound(bmp, view, timecodes[i], timecodes[i + 1], false);
	}

	draw_event_bound(bmp, view, timecodes[selected_pair_idx], timecodes[selected_pair_idx + 1], true);
}

<*
 Draw a bounding box around a single event
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param start : `start time of the event`
 @param end : `end time of the event`
 @param is_active : `if the event is active`
*>
fn void draw_event_bound(Bitmap* bmp, State view, long start, long end, bool is_active) @local
{
	if (end < start) return;
	if (end < view.start_ms || start > view.end_ms) return;

	Color start_color = is_active ? Color.EVENT_START : Color.EVENT_DEACTIVATED;
	Color end_color   = is_active ? Color.EVENT_END : Color.EVENT_DEACTIVATED;
	Color bord_color  = is_active ? Color.EVENT_ACTIVATED : Color.EVENT_DEACTIVATED;

	int start_x = (int)((double)(start - view.start_ms) / view.ms_per_pixel) + 1; // Place adjacent event bounds next to each other
	int end_x   = (int)((double)(end - view.start_ms) / view.ms_per_pixel);

	// Draw the starting post
	if (start_x >= 0)
	{
		draw_line_v(bmp, start_x, view.gutter_half, view.bmp_height - view.gutter_half, start_color);
	}
	// If we can, make the post thicker
	if (++start_x >= 0 && start_x < view.bmp_width && start_x < end_x)
	{
		draw_line_v(bmp, start_x, view.gutter_half, view.bmp_height - view.gutter_half, start_color);
	}

	// Draw the ending post
	if (end_x < view.bmp_width)
	{
		draw_line_v(bmp, end_x, view.gutter_half, view.bmp_height - view.gutter_half, end_color);
	}
	// If we can, make the post thicker
	if (--end_x >= 0 && end_x > start_x)
	{
		draw_line_v(bmp, end_x, view.gutter_half, view.bmp_height - view.gutter_half, end_color);
	}

	// Draw the border
	draw_line_h(bmp, view.gutter_half, start_x, end_x, bord_color);
	draw_line_h(bmp, view.bmp_height - view.gutter_half, start_x, end_x, bord_color);
}

<*
 Draw syllable boundary positions
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param params : `visualization parameters`
*>
fn void draw_syllable_positions(Bitmap* bmp, State view, VisualizationSyllablesViewParams* params) @local
{
	if (params.syllables_len < 1) return;
	if (params.event_end_ms <= params.event_start_ms) return;
	if (params.event_end_ms < view.start_ms || params.event_start_ms > view.end_ms) return;

	long rolling_start_time = params.event_start_ms + params.syllables[0].duration_ms;
	for (sz i = 1; i < params.syllables_len; i++)
	{
		if (rolling_start_time >= params.event_end_ms || rolling_start_time >= view.end_ms) break;

		long delta = rolling_start_time - view.start_ms;
		int x      = (int)(delta / view.ms_per_pixel);

		draw_dashed_v(bmp, x, view.gutter_half, view.bmp_height - view.gutter_half, 6, 4, Color.KEYFRAME);
		
		rolling_start_time += params.syllables[i].duration_ms;
	}
}

<*
 Draw syllable inner text at the center of the syllable
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param params : `visualization parameters`
*>
fn void draw_syllable_text(Bitmap* bmp, State view, VisualizationSyllablesViewParams* params) @local
{
	if (params.syllables_len < 1) return;
	if (params.event_end_ms <= params.event_start_ms) return;
	if (params.event_end_ms < view.start_ms || params.event_start_ms > view.end_ms) return;

	// "Fake" syllable
	if (params.syllables_len == 1)
	{
		SyllableInfo syl = params.syllables[0];
		String text = ((ZString)&syl.text).str_view();
		if (text.len == 0) return;

		int event_start_x = (int)math::max(0d, ((double)(params.event_start_ms - view.start_ms) / view.ms_per_pixel) - 1);
		int event_end_x = (int)math::min((double)view.bmp_width, ((double)(params.event_end_ms - view.start_ms) / view.ms_per_pixel) + 1);
		if (event_start_x >= event_end_x) return;

		int x = (int)(((params.event_start_ms + ((double)(params.event_end_ms - params.event_start_ms) / 2.0)) - view.start_ms) / view.ms_per_pixel);
		int lx = center_label(math::clamp(x, 0, view.bmp_width), text);

		draw_clipped_text(bmp, lx, view.gutter_height + 2, event_start_x, event_end_x, text, Color.SYL_TEXT);
		return;
	}

	// "Real" syllables
	long rolling_start_time = params.event_start_ms;
	for (sz i = 0; i < params.syllables_len; i++)
	{
		SyllableInfo syl = params.syllables[i];
		if (syl.duration_ms <= 0) continue;

		long syl_start_time = rolling_start_time;
		long syl_end_time = rolling_start_time + syl.duration_ms;
		rolling_start_time = syl_end_time;

		if (syl_start_time >= params.event_end_ms || syl_start_time >= view.end_ms || syl_end_time < view.start_ms) continue;
		String text = ((ZString)&syl.text).str_view();
		if (text.len == 0) continue;

		// Visible boundaries of the syl
		int syl_start_x = (int)math::max(0d, ((double)(syl_start_time - view.start_ms) / view.ms_per_pixel) - 1);
		int syl_end_x = (int)math::min((double)view.bmp_width, ((double)(syl_end_time - view.start_ms) / view.ms_per_pixel) + 1);
		if (syl_start_x >= syl_end_x) continue;

		int x = (int)(((syl_start_time + ((double)(syl_end_time - syl_start_time) / 2.0)) - view.start_ms) / view.ms_per_pixel);
		int lx = center_label(math::max(0, x), text);

		draw_clipped_text(bmp, lx, view.gutter_height + 2, syl_start_x, syl_end_x, text, Color.SYL_TEXT);
	}
}

<*
 Draw a playhead indicating the current video/audio time
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param ms : `timestamp to draw at`
 @param type : `type of playhead`
*>
fn void draw_playhead(Bitmap* bmp, State view, long ms, Playhead type) @local
{
	if (ms < view.start_ms || ms > view.end_ms) return;

	long delta = ms - view.start_ms;
	int x      = (int)(delta / view.ms_per_pixel);

	Color color = type == Playhead.VIDEO ? Color.VIDEO_PLAYHEAD : Color.AUDIO_PLAYHEAD;
	draw_line_v(bmp, x, 0, view.bmp_height, color);
}

<*
 Prepare the visualization state
 @param bmp : `the bitmap in use`
 @param ms_per_pixel : `horizontal scale factor`
 @param start_ms : `time at x=0`
 @param effective_array_len : `effective length of the array when considering channel count`
 @param sample_rate : `sample rate of the audio`
 @return `constructed struct`
*>
fn State prepare_state(Bitmap* bmp, double ms_per_pixel, long start_ms, sz effective_array_len, int sample_rate) @local
{
	int gutter_height = bmp.height >= 128 ? 26 : bmp.height >= 64 ? 18 : 0;
	int wfv_height    = bmp.height - (gutter_height * 2);

	long total_duration_ms   = (long)(effective_array_len * 1000.0 / sample_rate);
	long visible_duration_ms = (long)(bmp.width * ms_per_pixel);

	// Clamp the starting position when at the edges of the file
	if (total_duration_ms > visible_duration_ms)
	{
		long max_start_ms = total_duration_ms - visible_duration_ms;
		if (start_ms > max_start_ms) start_ms = max_start_ms;
		start_ms = math::max(0L, start_ms);
	}
	else
	{
		start_ms = 0;
	}

	return {
		.bmp_width = bmp.width,
		.bmp_height = bmp.height,
		.bmp_mid = bmp.height / 2,
		.gutter_height = gutter_height,
		.gutter_half = gutter_height / 2,
		.gutter_quarter = gutter_height / 4,
		.wfv_height = wfv_height,
		.wfv_mid = wfv_height / 2,
		.start_ms = start_ms,
		.end_ms = start_ms + visible_duration_ms,
		.visible_duration_ms = visible_duration_ms,
		.effective_array_len = effective_array_len,
		.ms_per_pixel = ms_per_pixel,
	};
}

<*
 Draw the waveform audio visualization
 @param bmp : `bitmap to draw on`
 @param view : `visualization state`
 @param audio : `audio data`
 @param is_stereo : `if the audio is stereo`
 @param sample_rate : `sample rate of the audio`
 @param amplitude_scale : `vertical scale factor`
*>
fn void draw_waveform(Bitmap* bmp, State view, short[] audio, bool is_stereo, int sample_rate, double amplitude_scale) @local
{
	for (int x = 0; x < bmp.width; x++)
	{
		double t0 = (double)view.start_ms + (double)x * view.ms_per_pixel;
		double t1 = (double)view.start_ms + (double)(x + 1) * view.ms_per_pixel;

		sz s0 = (sz)math::floor(t0 * sample_rate / 1000.0);
		sz s1 = (sz)math::floor(t1 * sample_rate / 1000.0);
		s1 = math::min(math::max(s1, s0 + 1), view.effective_array_len); // Ensure at least 1 sample

		if (s0 >= view.effective_array_len) break;

		int peak_min = 0;
		int peak_max = 0;

		if (is_stereo)
		{
			for (sz i = s0; i < s1; i++)
			{
				short left  = audio[2 * i];
				short right = audio[2 * i + 1];
				int mono    = ((int)left + (int)right) >> 1;

				if (mono > peak_max) peak_max = mono;
				if (mono < peak_min) peak_min = mono;
			}
		}
		else
		{
			for (sz i = s0; i < s1; i++)
			{
				int mono = (int)audio[i];

				if (mono > peak_max) peak_max = mono;
				if (mono < peak_min) peak_min = mono;
			}
		}

		int mid      = view.wfv_mid;
		int center_y = view.gutter_height + view.wfv_mid;
		int min_y    = center_y - (int)math::clamp((peak_min * amplitude_scale * mid) / 0x8000, -mid, mid);
		int max_y    = center_y - (int)math::clamp((peak_max * amplitude_scale * mid) / 0x8000, -mid, mid);

		draw_line_v(bmp, x, min_y, max_y, Color.WAVEFORM);
	}
}

<*
 Draw a 1-pixel wide vertical line
 @param bmp : `bitmap to draw on`
 @param x : `x-coordinate to draw the line at`
 @param y1 : `y-coordinate to start the line at`
 @param y2 : `y-coordinate to end the line at (inclusive)`
 @param color : `color to make the line`
*>
fn void draw_line_v(Bitmap* bmp, int x, int y1, int y2, Color color) @local
{
	if (x < 0 || x >= bmp.width) return;
	if (y1 > y2) @swap(y1, y2);
	if (y1 >= bmp.height) return;
	if (y1 < 0) y1 = 0;
	if (y2 >= bmp.height) y2 = bmp.height - 1;

	for (int y = y1; y <= y2; y++)
	{
		char* row_ptr = bmp.data + (y * bmp.pitch);
		uint* px      = (uint*)(row_ptr + x * COLOR_SIZE);
		*px = (uint)color;
	}
}

<*
 Draw a 1-pixel tall horizontal line
 @param bmp : `bitmap to draw on`
 @param y : `y-coordinate to draw the line at`
 @param x1 : `x-coordinate to start the line at`
 @param x2 : `x-coordinate to end the line at (inclusive)`
 @param color : `color to make the line`
*>
fn void draw_line_h(Bitmap* bmp, int y, int x1, int x2, Color color) @local
{
	if (y < 0 || y >= bmp.height) return;
	if (x1 > x2) @swap(x1, x2);
	if (x1 >= bmp.width) return;
	if (x1 < 0) x1 = 0;
	if (x2 >= bmp.width) x2 = bmp.width - 1;

	char* row_ptr = bmp.data + (y * bmp.pitch);
	for (int x = x1; x <= x2; x++)
	{
		uint* px = (uint*)(row_ptr + x * COLOR_SIZE);
		*px = (uint)color;
	}
}

<*
 Draw a 1-pixel wide vertical dashed line
 @param bmp : `bitmap to draw on`
 @param x : `x-coordinate to draw the line at`
 @param y1 : `y-coordinate to start the line at`
 @param y2 : `y-coordinate to end the line at (inclusive)`
 @param dash_px : `length of the dash in pixels`
 @param gap_px : `length of the gap between dashes in pixels`
 @param color : `color to make the line`
*>
fn void draw_dashed_v(Bitmap* bmp, int x, int y1, int y2, int dash_px, int gap_px, Color color) @local
{
	if (y1 > y2) @swap(y1, y2);
	for (int y_start = y1; y_start < y2; y_start += dash_px + gap_px)
	{
		int y_end = math::min(y_start + dash_px, y2);
		draw_line_v(bmp, x, y_start, y_end, color);
	}
}

<*
 Draw a 1-pixel tall horizontal dashed line
 @param bmp : `bitmap to draw on`
 @param y : `y-coordinate to draw the line at`
 @param x1 : `x-coordinate to start the line at`
 @param x2 : `x-coordinate to end the line at (inclusive)`
 @param dash_px : `length of the dash in pixels`
 @param gap_px : `length of the gap between dashes in pixels`
 @param color : `color to make the line`
*>
fn void draw_dashed_h(Bitmap* bmp, int y, int x1, int x2, int dash_px, int gap_px, Color color) @local
{
	if (x1 > x2) @swap(x1, x2);
	for (int x_start = x1; x_start < x2; x_start += dash_px + gap_px)
	{
		int x_end = math::min(x_start + dash_px, x2);
		draw_line_h(bmp, y, x_start, x_end, color);
	}
}

<*
 Draw a string
 @param bmp : `bitmap to draw on`
 @param x : `x position to start at`
 @param y : `y position`
 @param text : `text to draw`
 @param color : `color to draw the text in`
*>
fn void draw_text(Bitmap* bmp, int x, int y, String text, Color color) @local
{
	int cx = x;
	StringIterator it = text.iterator();
	while (try codepoint = it.next())
	{
		if (cx > bmp.width) break;
		Glyph glyph = font::lookup(codepoint);
		draw_glyph(bmp, cx, y, glyph, color);
		cx += glyph.width + 1;
	}
}

<*
 Draw a string clipped between minimim and maximum x values
 @param bmp : `bitmap to draw on`
 @param x : `x position to start at`
 @param y : `y position`
 @param min_x : `left bound`
 @param max_x : `right bound`
 @param text : `text to draw`
 @param color : `color to draw the text in`
*>
fn void draw_clipped_text(Bitmap* bmp, int x, int y, int min_x, int max_x, String text, Color color) @local
{
	int cx = x;
	StringIterator it = text.iterator();
	while (try codepoint = it.next())
	{
		Glyph glyph = font::lookup(codepoint);
		if (cx + glyph.width >= max_x) return;

		if (cx >= min_x) draw_glyph(bmp, cx, y, glyph, color);
		cx += glyph.width + 1;
	}
}

<*
 Draw a glyph
 @param bmp : `bitmap to draw on`
 @param x : `x position`
 @param y : `y position`
 @param glyph : `glyph to draw`
 @param color : `color to draw the glyph in`
 @require tekuplus::GLYPH_HEIGHT <= 16 : `font must be 16 or fewer pixels tall`
*>
fn void draw_glyph(Bitmap* bmp, int x, int y, Glyph glyph, Color color) @local
{
	foreach (int col, ushort bits : glyph.columns[:glyph.width])
	{
		int px = x + col;
		if (px < 0) continue;
		if (px >= bmp.width) break;

		for (int row = 0; row < (int)tekuplus::GLYPH_HEIGHT; row++)
		{
			int py = y + row;
			if (py < 0) continue;
			if (py >= bmp.height) break;

			// Column-major: bit 0 = top pixel of the column
			ushort mask = 1 << row;
			if ((bits & mask) != 0)
			{
				char* row_ptr = bmp.data + (py * bmp.pitch);
				*(uint*)(row_ptr + px * COLOR_SIZE) = (uint)color;
			}
		}
	}
}

<*
 Calculate the left x position as to center a label on the given x position
 @param x : `desired center x position`
 @param text : `text to center`
 @return `left x position to start drawing from`
*>
fn int center_label(int x, String text) @local
{
	int width = 0;
	int n = 0;
	StringIterator it = text.iterator();
	
	while (try codepoint = it.next())
	{
		Glyph glyph = font::lookup(codepoint);
		width += glyph.width;
		n++;
	}

	// Account for gaps
	if (n > 0) width += n - 1;

	int half = width / 2;
	return (half > x) ? 0 : x - half;
}

<*
 Format a time in (h:)mm:ss format
 @param buffer : `buffer to write into`
 @param total_ms : `total milliseconds to format`
 @return `string wrapper around the buffer`
*>
fn String format_seconds(char[] buffer, long total_ms) @local
{
	if (total_ms == 0) return (String)io::bprintf(buffer, "0") ?? "";

	long total_secs = (long)math::round(total_ms / 1000.0);
	long hours = total_secs / 3600;
	long minutes = (total_secs % 3600) / 60;
	long seconds = total_secs % 60;
	
	if (hours > 0)
	{
		return (String)io::bprintf(buffer, "%d:%02d:%02d", hours, minutes, seconds) ?? "";
	}

	return (String)io::bprintf(buffer, "%02d:%02d", minutes, seconds) ?? "";
}

<*
 Format a time in quarter-seconds
 @param buffer : `buffer to write into`
 @param total_ms : `total milliseconds to format`
 @return `string wrapper around the buffer`
*>
fn String format_qtr_seconds(char[] buffer, long total_ms) @local
{
	double rem = total_ms % 1000.0;

	if (rem < 375.0) return (String)io::bprintf(buffer, ".25") ?? "";
	if (rem < 625.0) return (String)io::bprintf(buffer, ".50") ?? "";
	return (String)io::bprintf(buffer, ".75") ?? "";
}