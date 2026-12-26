// SPDX-License-Identifier: MPL-2.0

const std = @import("std");
const font = @import("font.zig");
const common = @import("common.zig");
const frames = @import("frames.zig");
const logger = @import("logger.zig");
const context = @import("context.zig");

// Colors
const color_waveform: u32 = 0xff3ecf8e;
const color_v_playhead: u32 = 0xffffffff;
const color_a_playhead: u32 = 0xff29b6f6;
const color_qseconds: u32 = 0xff4a4a50;
const color_seconds: u32 = 0xffa0a0a8;
const color_event_deactivated: u32 = 0xff6b6b70;
const color_event_activated: u32 = 0xffa78bfa;
const color_event_shade: u32 = 0xff2a1d4d;
const color_event_start: u32 = 0xffa3e635;
const color_event_end: u32 = 0xfff53d3d;
const color_syl_text: u32 = 0xffffffff;
const color_kf: u32 = 0xffff954b;

pub const ViewStyle = enum {
    waveform,
    spectrum,
};

const State = struct {
    bmp_width_f: f64,
    bmp_height: u32,
    bmp_mid: u32,
    bmp_mid_i: i32,
    gutter_height: u32,
    gutter_half: u32,
    gutter_quarter: u32,
    wfv_height: u32,
    wvf_mid: u32,
    start_ms: f64,
    end_ms: f64,
    visible_duration_ms: f64,
    effective_arr_len: usize,
};

pub fn RenderEventsView(
    g_ctx: *context.GlobalContext,
    bmp: *frames.Bitmap,
    ms_per_pixel: f64,
    amplitude_scale: f64,
    start_time: f64,
    v_playhead_ms: f64,
    a_playhead_ms: f64,
    style: ViewStyle,
    event_bounds: [*]i64,
    event_bounds_len: usize,
    selected_event_idx: usize,
) void {
    if (bmp.*.width < 1 or bmp.*.height < 1 or bmp.*.pitch < 1) return;

    const audio_data = g_ctx.*.buffers.audio_buffer;
    const is_stereo = g_ctx.*.ffms.channel_count == 2;
    const sample_rate: f64 = @floatFromInt(g_ctx.*.ffms.sample_rate);
    if (sample_rate == 0) return;
    if (!std.math.isFinite(ms_per_pixel) or ms_per_pixel <= 0) return;

    const bmp_height_u: usize = @intCast(bmp.*.height);
    const bmp_pitch_u: usize = @intCast(bmp.*.pitch);

    if (audio_data) |audio| {
        const effective_arr_len: usize = if (is_stereo) audio.len / 2 else audio.len;
        const view = PrepareState(bmp, ms_per_pixel, start_time, effective_arr_len, sample_rate);

        // Clear the bitmap
        const bmp_total_bytes = bmp_height_u * bmp_pitch_u;
        @memset(bmp.*.data[0..bmp_total_bytes], 0);

        // Behind everything else, draw the shading for the selected event
        if ((event_bounds_len & 1) == 0 and selected_event_idx < (event_bounds_len / 2)) {
            const selected_event_start = @as(f64, @floatFromInt(event_bounds[selected_event_idx * 2]));
            const selected_event_end = @as(f64, @floatFromInt(event_bounds[selected_event_idx * 2 + 1]));
            DrawSelectionShading(
                bmp,
                view,
                ms_per_pixel,
                selected_event_start,
                selected_event_end,
            );
        }

        // Draw hashes for seconds and quarter-seconds in the gutter
        DrawTimeScale(
            bmp,
            view,
            ms_per_pixel,
        );

        // Draw keyframe indicators behind the spectrum
        if (g_ctx.*.ffms.kf_timecodes) |timecodes| {
            DrawKeyframes(
                bmp,
                view,
                ms_per_pixel,
                timecodes,
            );
        }

        switch (style) {
            .waveform => DrawWaveform(
                bmp,
                audio,
                is_stereo,
                amplitude_scale,
                sample_rate,
                view,
                ms_per_pixel,
            ),
            .spectrum => {
                // TODO
            },
        }

        // Draw event bounds over the spectrum
        DrawEventBounds(
            bmp,
            view,
            ms_per_pixel,
            event_bounds,
            event_bounds_len,
            selected_event_idx,
        );

        // Draw playheads over everything
        DrawVideoPlayhead(
            bmp,
            view,
            ms_per_pixel,
            v_playhead_ms,
        );

        if (a_playhead_ms >= 0) {
            DrawAudioPlayhead(
                bmp,
                view,
                ms_per_pixel,
                a_playhead_ms,
            );
        }
    }
}

pub fn RenderSyllablesView(
    g_ctx: *context.GlobalContext,
    bmp: *frames.Bitmap,
    ms_per_pixel: f64,
    amplitude_scale: f64,
    start_time: f64,
    v_playhead_ms: f64,
    a_playhead_ms: f64,
    style: ViewStyle,
    event_start: i64,
    event_end: i64,
    syls: [*]frames.SyllableInfo,
    syls_len: usize,
) void {
    const audio_data = g_ctx.*.buffers.audio_buffer;
    const is_stereo = g_ctx.*.ffms.channel_count == 2;
    const sample_rate: f64 = @floatFromInt(g_ctx.*.ffms.sample_rate);
    if (sample_rate == 0) return;
    if (!std.math.isFinite(ms_per_pixel) or ms_per_pixel <= 0) return;

    const bmp_width_u: usize = @intCast(bmp.*.width);
    const bmp_height_u: usize = @intCast(bmp.*.height);
    const bmp_pitch_u: usize = @intCast(bmp.*.pitch);

    if (bmp_height_u < 1 or bmp_width_u < 1 or bmp_pitch_u < 1) return;

    if (audio_data) |audio| {
        const effective_arr_len: usize = if (is_stereo) audio.len / 2 else audio.len;
        const view = PrepareState(bmp, ms_per_pixel, start_time, effective_arr_len, sample_rate);

        // Clear the bitmap
        const bmp_total_bytes = bmp_height_u * bmp_pitch_u;
        @memset(bmp.*.data[0..bmp_total_bytes], 0);

        // Behind everything else, draw the shading for the selected event
        DrawSelectionShading(
            bmp,
            view,
            ms_per_pixel,
            @floatFromInt(event_start),
            @floatFromInt(event_end),
        );

        // Draw hashes for seconds and quarter-seconds in the gutter
        DrawTimeScale(
            bmp,
            view,
            ms_per_pixel,
        );

        switch (style) {
            .waveform => DrawWaveform(
                bmp,
                audio,
                is_stereo,
                amplitude_scale,
                sample_rate,
                view,
                ms_per_pixel,
            ),
            .spectrum => {
                // TODO
            },
        }

        // Draw event bounds over the spectrum
        var event_bounds = [_]i64{ event_start, event_end };
        DrawEventBound(
            bmp,
            view,
            ms_per_pixel,
            &event_bounds,
            0,
            false,
        );

        DrawSyllablePositions(
            bmp,
            view,
            ms_per_pixel,
            @floatFromInt(event_start),
            @floatFromInt(event_end),
            syls,
            syls_len,
        );

        DrawSyllableText(
            bmp,
            view,
            ms_per_pixel,
            @floatFromInt(event_start),
            @floatFromInt(event_end),
            syls,
            syls_len,
        );

        // Draw playheads over everything
        DrawVideoPlayhead(
            bmp,
            view,
            ms_per_pixel,
            v_playhead_ms,
        );

        if (a_playhead_ms >= 0) {
            DrawAudioPlayhead(
                bmp,
                view,
                ms_per_pixel,
                a_playhead_ms,
            );
        }
    }
}

fn PrepareState(
    bmp: *frames.Bitmap,
    ms_per_pixel: f64,
    start_time: f64,
    effective_arr_len: usize,
    sample_rate: f64,
) State {
    const bmp_width_f: f64 = @floatFromInt(bmp.*.width);
    const bmp_height: u32 = @intCast(bmp.*.height);
    const bmp_mid: u32 = @divFloor(bmp_height, 2);
    const bmp_mid_i: i32 = @intCast(bmp_mid);
    const gutter_height: u32 = if (bmp_height >= 128) 26 else if (bmp_height >= 64) 18 else 0;
    const gutter_half: u32 = @divFloor(gutter_height, 2);
    const gutter_quarter: u32 = @divFloor(gutter_height, 4);
    const wfv_height: u32 = bmp_height - (gutter_height * 2);
    const wvf_mid: u32 = @divFloor(wfv_height, 2);
    const total_duration_ms: f64 = (@as(f64, @floatFromInt(effective_arr_len)) * 1000.0) / sample_rate;
    const visible_duration_ms = bmp_width_f * ms_per_pixel;

    var start_ms = start_time;
    if (total_duration_ms > visible_duration_ms) {
        const max_start_ms = total_duration_ms - visible_duration_ms;
        if (start_ms > max_start_ms) {
            start_ms = max_start_ms;
        }
    } else {
        start_ms = 0.0;
    }

    start_ms = @max(0.0, start_ms);
    const end_ms = start_ms + visible_duration_ms;

    return .{
        .bmp_width_f = bmp_width_f,
        .bmp_height = bmp_height,
        .bmp_mid = bmp_mid,
        .bmp_mid_i = bmp_mid_i,
        .gutter_height = gutter_height,
        .gutter_half = gutter_half,
        .gutter_quarter = gutter_quarter,
        .wfv_height = wfv_height,
        .wvf_mid = wvf_mid,
        .start_ms = start_ms,
        .end_ms = end_ms,
        .visible_duration_ms = visible_duration_ms,
        .effective_arr_len = effective_arr_len,
    };
}

/// Draw the waveform audio visualization
fn DrawWaveform(
    bmp: *frames.Bitmap,
    audio: []i16,
    is_stereo: bool,
    amplitude_scale: f64,
    sample_rate: f64,
    view: State,
    ms_per_pixel: f64,
) void {
    const bmp_width_u: usize = @intCast(bmp.*.width);
    const effective_arr_len = view.effective_arr_len;

    for (0..bmp_width_u) |x| {
        const xf: f64 = @floatFromInt(x);
        const s0: usize = @intFromFloat(@floor((view.start_ms + xf * ms_per_pixel) * sample_rate / 1000.0));
        var s1: usize = @intFromFloat(@floor((view.start_ms + (xf + 1) * ms_per_pixel) * sample_rate / 1000.0));
        s1 = @min(@max(s1, s0 + 1), effective_arr_len); // ensure at least 1 sample

        if (s0 >= effective_arr_len) break;

        var peak_min: i32 = 0;
        var peak_max: i32 = 0;

        var i = s0;
        if (is_stereo) {
            while (i < s1) : (i += 1) {
                const left = audio[2 * i];
                const right = audio[2 * i + 1];
                const mono: i32 = (@as(i32, left) + @as(i32, right)) >> 1;

                if (mono > peak_max) peak_max = mono;
                if (mono < peak_min) peak_min = mono;
            }
        } else {
            while (i < s1) : (i += 1) {
                const mono = @as(i32, audio[i]);

                if (mono > peak_max) peak_max = mono;
                if (mono < peak_min) peak_min = mono;
            }
        }

        const mid_f: f64 = @floatFromInt(view.wvf_mid);
        const min_f: f64 = @floatFromInt(peak_min);
        const max_f: f64 = @floatFromInt(peak_max);

        const scaled_min_f: f64 = (min_f * amplitude_scale * mid_f) / 0x8000;
        const scaled_max_f: f64 = (max_f * amplitude_scale * mid_f) / 0x8000;

        const clamped_min_i: i32 = @intFromFloat(std.math.clamp(scaled_min_f, -mid_f, mid_f));
        const clamped_max_i: i32 = @intFromFloat(std.math.clamp(scaled_max_f, -mid_f, mid_f));

        const min_y: u32 = @intCast(view.bmp_mid_i - clamped_min_i);
        const max_y: u32 = @intCast(view.bmp_mid_i - clamped_max_i);

        DrawLine(bmp, @intCast(x), min_y, max_y, color_waveform);
    }
}

/// Draw hashes for seconds and quarter-seconds in the gutter
fn DrawTimeScale(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
) void {
    // Draw seconds hashes
    const pixels_per_sec = 1000.0 / ms_per_pixel;
    if (pixels_per_sec < 5.0) return;

    // Only draw if there's enough room
    const can_draw_qsecs = pixels_per_sec > 50;
    const can_draw_labels = view.gutter_half >= font.glyph_height;
    const can_draw_qlabels = can_draw_labels and pixels_per_sec > 115;

    var label_buf: [16]u8 = undefined;

    var t = std.math.ceil(view.start_ms / 1000.0) * 1000.0;
    while (t <= view.end_ms) : (t += 1000.0) {
        const delta = t - view.start_ms;
        const x_f = delta / ms_per_pixel;
        if (x_f >= 0 and x_f < view.bmp_width_f) {
            const x: u32 = @intFromFloat(x_f);
            DrawLine(bmp, x, view.gutter_half, view.gutter_height, color_seconds);
            DrawLine(bmp, x, view.bmp_height - view.gutter_height, view.bmp_height - view.gutter_half, color_seconds);

            if (can_draw_labels) {
                const label = FormatSeconds(&label_buf, t);
                const lx = LabelXPos(x, label);
                DrawText(bmp, lx, 0, label, color_seconds);
            }
        }
    }

    // Draw quarter-seconds hashes
    if (!can_draw_qsecs) return;

    t = std.math.ceil(view.start_ms / 250.0) * 250.0;
    while (t <= view.end_ms) : (t += 250.0) {
        if (@rem(t, 1000.0) == 0) continue;
        const delta = t - view.start_ms;
        const x_f = delta / ms_per_pixel;
        if (x_f >= 0 and x_f < view.bmp_width_f) {
            const x: u32 = @intFromFloat(x_f);
            DrawLine(bmp, x, view.gutter_half, view.gutter_half + view.gutter_quarter, color_qseconds);
            DrawLine(bmp, x, view.bmp_height - view.gutter_half - view.gutter_quarter, view.bmp_height - view.gutter_half, color_qseconds);

            if (can_draw_qlabels) {
                const label = FormatQuarter(&label_buf, t);
                const lx = LabelXPos(x, label);
                DrawText(bmp, lx, 0, label, color_qseconds);
            }
        }
    }
}

/// Draw keyframe indicators
fn DrawKeyframes(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    timecodes: []c_longlong,
) void {
    for (timecodes) |kf| {
        const t: f64 = @floatFromInt(kf);
        if (t < view.start_ms or t > view.end_ms) continue;

        const delta = t - view.start_ms;
        const x_f = delta / ms_per_pixel;
        if (x_f >= 0 and x_f < view.bmp_width_f) {
            const x: u32 = @intFromFloat(x_f);
            DrawLine(bmp, x, 0, view.bmp_height, color_kf);
        }
    }
}

/// Draw bounding boxes around all events
fn DrawEventBounds(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    event_bounds: [*]i64,
    event_bounds_len: usize,
    selected_event_idx: usize,
) void {
    if ((event_bounds_len & 1) != 0 or selected_event_idx >= (event_bounds_len / 2))
        return;

    const selected_event_pair_idx = selected_event_idx * 2;

    var ei: usize = 0;
    while (ei < event_bounds_len) : (ei += 2) {
        if (ei == selected_event_pair_idx)
            continue;

        DrawEventBound(
            bmp,
            view,
            ms_per_pixel,
            event_bounds,
            ei,
            false,
        );
    }

    if (selected_event_pair_idx < event_bounds_len) {
        DrawEventBound(
            bmp,
            view,
            ms_per_pixel,
            event_bounds,
            selected_event_pair_idx,
            true,
        );
    }
}

/// Draw bounding boxes around an event
fn DrawEventBound(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    event_bounds: [*]i64,
    event_start_idx: usize,
    is_active: bool,
) void {
    const evt_start_ms: f64 = @floatFromInt(event_bounds[event_start_idx]);
    const evt_end_ms: f64 = @floatFromInt(event_bounds[event_start_idx + 1]);

    if (evt_end_ms < evt_start_ms)
        return;

    if ((evt_start_ms < view.start_ms and evt_end_ms < view.start_ms) or (evt_start_ms > view.end_ms and evt_end_ms > view.end_ms))
        return;

    const start_x = ((evt_start_ms - view.start_ms) / ms_per_pixel) + 1; // Place adjacent event bounds next to each other
    const end_x = (evt_end_ms - view.start_ms) / ms_per_pixel;

    // Draw starting post
    if (start_x >= 0 and start_x < view.bmp_width_f) {
        const color = if (is_active) color_event_start else color_event_deactivated;
        DrawLine(bmp, @intFromFloat(start_x), view.gutter_half, view.bmp_height - view.gutter_half, color);
    }
    // Make thicker if we can
    if (start_x + 1 >= 0 and start_x + 1 < view.bmp_width_f and start_x + 1 < end_x) {
        const color = if (is_active) color_event_start else color_event_deactivated;
        DrawLine(bmp, @intFromFloat(start_x + 1), view.gutter_half, view.bmp_height - view.gutter_half, color);
    }

    if (evt_start_ms == evt_end_ms or start_x == end_x) return; // Stop here if 0-duration or 0-width

    // Draw ending post
    if (end_x >= 0 and end_x < view.bmp_width_f) {
        const color = if (is_active) color_event_end else color_event_deactivated;
        DrawLine(bmp, @intFromFloat(end_x), view.gutter_half, view.bmp_height - view.gutter_half, color);
    }
    // Make thicker if we can
    if (end_x >= 1 and end_x - 1 < view.bmp_width_f and end_x - 1 > start_x + 1) {
        const color = if (is_active) color_event_end else color_event_deactivated;
        DrawLine(bmp, @intFromFloat(end_x - 1), view.gutter_half, view.bmp_height - view.gutter_half, color);
    }

    const start_x_u: usize = @intFromFloat(std.math.clamp(start_x, 0, view.bmp_width_f));
    const end_x_u: usize = @intFromFloat(std.math.clamp(end_x, 0, view.bmp_width_f));

    if (start_x_u >= end_x_u)
        return;

    // Draw border
    for (start_x_u..end_x_u) |x| {
        const color = if (is_active) color_event_activated else color_event_deactivated;
        DrawLine(bmp, @intCast(x), view.gutter_half, view.gutter_half + 1, color);
        DrawLine(bmp, @intCast(x), view.bmp_height - view.gutter_half - 1, view.bmp_height - view.gutter_half, color);
    }
}

/// Shade the background of the selection
fn DrawSelectionShading(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    start_ms: f64,
    end_ms: f64,
) void {
    if (end_ms < start_ms) return;
    if ((start_ms < view.start_ms and end_ms < view.start_ms) or (start_ms > view.end_ms and end_ms > view.end_ms))
        return;

    const start_x = @max(0.0, ((start_ms - view.start_ms) / ms_per_pixel) + 1.0);
    const end_x = @min(view.bmp_width_f, (end_ms - view.start_ms) / ms_per_pixel);
    if (end_x <= start_x) return;

    const x_start: usize = @intFromFloat(start_x);
    const x_end: usize = @intFromFloat(end_x);
    const y_start: u32 = view.gutter_half;
    const y_end: u32 = if (view.bmp_height > view.gutter_half) view.bmp_height - view.gutter_half else view.bmp_height;
    if (y_end <= y_start)
        return;

    const width: usize = @intCast(bmp.width);
    const pitch: usize = @intCast(bmp.pitch);
    const cell_size: usize = 4;

    var x: usize = x_start;
    while (x < x_end and x < width) : (x += 1) {
        var y: u32 = y_start;
        while (y < y_end) : (y += 1) {
            const cell_x: usize = x / cell_size;
            const cell_y: usize = @as(usize, y) / cell_size;
            const dot_x: usize = x % cell_size;
            const dot_y: usize = @as(usize, y) % cell_size;
            const is_halftone = (((cell_x + cell_y) & 1) == 0) and dot_x >= 1 and dot_x <= 2 and dot_y >= 1 and dot_y <= 2;

            if (!is_halftone)
                continue;

            const row_ptr = bmp.data + (@as(usize, @intCast(y)) * pitch);
            const px_ptr: *u32 = @ptrCast(@alignCast(row_ptr + x * 4));
            px_ptr.* = color_event_shade;
        }
    }
}

/// Draw syllable position indicators
fn DrawSyllablePositions(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    event_start_ms: f64,
    event_end_ms: f64,
    syls: [*]frames.SyllableInfo,
    syls_len: usize,
) void {
    if (syls_len < 1)
        return;

    if (event_end_ms < event_start_ms)
        return;

    if ((event_start_ms < view.start_ms and event_end_ms < view.start_ms) or (event_start_ms > view.end_ms and event_end_ms > view.end_ms))
        return;

    var rolling_start_time: f64 = event_start_ms + @as(f64, @floatFromInt(syls[0].duration));
    var si: usize = 1; // Skip the first syl, which always starts at the event start time
    while (si < syls_len) : (si += 1) {
        if (rolling_start_time >= event_end_ms or rolling_start_time >= view.end_ms)
            break;

        const x = ((rolling_start_time - view.start_ms) / ms_per_pixel);

        // Draw dotted line
        if (x >= 0 and x < view.bmp_width_f) {
            const dash_len: u32 = 6;
            const gap_len: u32 = 4;

            var y: u32 = view.gutter_half;
            while (y < view.bmp_height - view.gutter_half) {
                const y_end = @min(y + dash_len, view.bmp_height - view.gutter_half);
                DrawLine(bmp, @intFromFloat(x), y, y_end, color_kf);
                y += dash_len + gap_len;
            }
        }

        rolling_start_time += @floatFromInt(syls[si].duration);
    }
}

/// Draw syllable text content
fn DrawSyllableText(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    event_start_ms: f64,
    event_end_ms: f64,
    syls: [*]frames.SyllableInfo,
    syls_len: usize,
) void {
    if (syls_len <= 0 or event_end_ms < event_start_ms)
        return;

    if ((event_start_ms < view.start_ms and event_end_ms < view.start_ms) or (event_start_ms > view.end_ms and event_end_ms > view.end_ms))
        return;

    // "Fake" syllable
    if (syls_len == 1) {
        const syl = syls[0];
        const text: []const u8 = std.mem.sliceTo(&syl.text, 0);
        if (text.len == 0)
            return;

        const event_start_x: f64 = @max(0, ((event_start_ms - view.start_ms) / ms_per_pixel) - 1);
        const event_end_x: f64 = @min(view.bmp_width_f, ((event_end_ms - view.start_ms) / ms_per_pixel) + 1);

        if (event_start_x >= event_end_x)
            return;

        const x = ((event_start_ms + ((event_end_ms - event_start_ms) / 2.0)) - view.start_ms) / ms_per_pixel;
        const lx = LabelXPos(@intFromFloat(@max(0, @min(x, view.bmp_width_f))), text);

        DrawClippedText(
            bmp,
            lx,
            view.gutter_height + 2,
            @intFromFloat(event_start_x),
            @intFromFloat(event_end_x),
            text,
            color_syl_text,
        );
        return;
    }

    // "Real" syllables
    var rolling_start_time: f64 = event_start_ms;
    var si: usize = 0;
    while (si < syls_len) : (si += 1) {
        const syl = syls[si];
        if (syl.duration <= 0)
            continue;

        const syl_start_time = rolling_start_time;
        const syl_end_time: f64 = syl_start_time + @as(f64, @floatFromInt(syl.duration));
        rolling_start_time = syl_end_time;

        if (syl_start_time >= event_end_ms or syl_start_time >= view.end_ms or syl_end_time < view.start_ms)
            continue;

        const text: []const u8 = std.mem.sliceTo(&syl.text, 0);
        if (text.len == 0)
            continue;

        // Visible boundaries of the syl
        const syl_start_x: f64 = @max(0, ((syl_start_time - view.start_ms) / ms_per_pixel) - 1);
        const syl_end_x: f64 = @min(view.bmp_width_f, ((syl_end_time - view.start_ms) / ms_per_pixel) + 1);

        if (syl_start_x >= syl_end_x)
            continue;

        const x = ((syl_start_time + @divFloor(syl_end_time - syl_start_time, 2)) - view.start_ms) / ms_per_pixel;
        const lx = LabelXPos(@intFromFloat(@max(0, x)), text);

        DrawClippedText(
            bmp,
            lx,
            view.gutter_height + 2,
            @intFromFloat(syl_start_x),
            @intFromFloat(syl_end_x),
            text,
            color_syl_text,
        );
    }
}

/// Draw the current video time
fn DrawVideoPlayhead(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    playhead_ms: f64,
) void {
    if (playhead_ms < view.start_ms or playhead_ms > view.end_ms) return;

    const delta = playhead_ms - view.start_ms;
    const x_f = delta / ms_per_pixel;
    if (x_f >= 0 and x_f < view.bmp_width_f) {
        const x: u32 = @intFromFloat(x_f);
        DrawLine(bmp, x, 0, view.bmp_height, color_v_playhead);
    }
}

/// Draw the current audio time
fn DrawAudioPlayhead(
    bmp: *frames.Bitmap,
    view: State,
    ms_per_pixel: f64,
    playhead_ms: f64,
) void {
    if (playhead_ms < view.start_ms or playhead_ms > view.end_ms) return;

    const delta = playhead_ms - view.start_ms;
    const x_f = delta / ms_per_pixel;
    if (x_f >= 0 and x_f < view.bmp_width_f) {
        const x: u32 = @intFromFloat(x_f);
        DrawLine(bmp, x, 0, view.bmp_height, color_a_playhead);
    }
}

/// Draw a 1-px wide vertical line at position x
fn DrawLine(
    bmp: *frames.Bitmap,
    x: u32,
    y1_in: u32,
    y2_in: u32,
    color: u32,
) void {
    const w: usize = @intCast(bmp.width);
    const h: u32 = @intCast(bmp.height);
    const pitch: usize = @intCast(bmp.pitch);

    if (x >= w) return;

    var y1 = y1_in;
    var y2 = y2_in;

    if (y1 > y2) {
        const tmp = y1;
        y1 = y2;
        y2 = tmp;
    }

    if (y1 >= h) return;
    if (y2 >= h) y2 = h - 1;

    const pixel_size = 4; // 32-bit
    var y = y1;

    while (y <= y2) : (y += 1) {
        const row_ptr = bmp.data + (@as(usize, @intCast(y)) * pitch);
        const px_ptr: *u32 = @ptrCast(@alignCast(row_ptr + x * pixel_size));
        px_ptr.* = color;
    }
}

/// Draw a string at pixel position (x, y)
fn DrawText(bmp: *frames.Bitmap, x: u32, y: u32, text: []const u8, color: u32) void {
    const uni_view = std.unicode.Utf8View.init(text) catch return; // draw nothing if malformed
    const bmp_w: u32 = @intCast(bmp.width);
    var cx = x;

    var it = uni_view.iterator();
    while (it.nextCodepoint()) |cp| {
        if (cx > bmp_w) break;

        const glyph = font.Lookup(cp);
        DrawGlyph(bmp, cx, y, glyph, color);
        cx += glyph.width + 1;
    }
}

/// Draw a string at pixel position (x, y), restricted between min_x and max_x
fn DrawClippedText(bmp: *frames.Bitmap, x: u32, y: u32, min_x: u32, max_x: u32, text: []const u8, color: u32) void {
    const uni_view = std.unicode.Utf8View.init(text) catch return; // draw nothing if malformed
    const bmp_w: u32 = @intCast(bmp.width);
    var cx = x;

    var it = uni_view.iterator();
    while (it.nextCodepoint()) |cp| {
        if (cx > bmp_w) break;

        const glyph = font.Lookup(cp);
        const new_x = cx + glyph.width; // Right edge of this syl

        if (new_x >= max_x) {
            return;
        }
        if (cx <= min_x) {
            cx = new_x + 1;
            continue;
        }

        DrawGlyph(bmp, cx, y, glyph, color);
        cx += glyph.width + 1;
    }
}

/// Draw a single glyph at pixel position (x, y), clipped to bitmap bounds.
fn DrawGlyph(bmp: *frames.Bitmap, x: u32, y: u32, glyph: font.Glyph, color: u32) void {
    comptime std.debug.assert(font.glyph_height <= 16); // For the u16 shift below

    const bmp_w: u32 = @intCast(bmp.width);
    const bmp_h: u32 = @intCast(bmp.height);
    const pitch: usize = @intCast(bmp.pitch);

    for (0..glyph.width) |col| {
        const px = x + @as(u32, @intCast(col));
        if (px >= bmp_w) break;
        const bits = glyph.columns[col];
        for (0..font.glyph_height) |row| {
            const py = y + @as(u32, @intCast(row));
            if (py >= bmp_h) break;

            // Column-major: bit 0 = top pixel of the column.
            const mask: u16 = @as(u16, 1) << @intCast(row);
            if ((bits & mask) != 0) {
                const row_ptr = bmp.data + (@as(usize, py) * pitch);
                const px_ptr: *u32 = @ptrCast(@alignCast(row_ptr + px * 4));
                px_ptr.* = color;
            }
        }
    }
}

/// Format a timestamp in milliseconds as "MM:SS" or "H:MM:SS" (if >= 60 m)
/// Writes into `buf`, returns the used slice.
fn FormatSeconds(buf: []u8, t_ms: f64) []u8 {
    const t_s: u32 = @intFromFloat(@round(t_ms / 1000.0));
    const hours = t_s / 3600;
    const minutes = (t_s % 3600) / 60;
    const secs = t_s % 60;
    if (hours > 0) {
        return std.fmt.bufPrint(buf, "{}:{d:0>2}:{d:0>2}", .{ hours, minutes, secs }) catch buf[0..0];
    } else {
        return std.fmt.bufPrint(buf, "{}:{d:0>2}", .{ minutes, secs }) catch buf[0..0];
    }
}

/// Format a quarter-second offset as ".25", ".50", or ".75"
fn FormatQuarter(buf: []u8, t_ms: f64) []u8 {
    const rem = @rem(t_ms, 1000.0);
    const label: []const u8 = if (rem < 375.0)
        ".25"
    else if (rem < 625.0)
        ".50"
    else
        ".75";
    @memcpy(buf[0..label.len], label);
    return buf[0..label.len];
}

/// Compute the left x to draw `text` centered on tick position `x`
fn LabelXPos(x: u32, text: []const u8) u32 {
    const uni_view = std.unicode.Utf8View.init(text) catch return 0; // draw nothing if malformed
    var w: u32 = 0;
    var n: u32 = 0;

    var it = uni_view.iterator();
    while (it.nextCodepoint()) |cp| {
        const glyph = font.Lookup(cp);
        w += glyph.width;
        n += 1;
    }

    // Account for gaps
    if (n > 0)
        w += n - 1;

    const half = w / 2;
    return if (half > x) 0 else x - half;
}
