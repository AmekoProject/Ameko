// SPDX-License-Identifier: MPL-2.0

module mizuki::context;

import std::collections;
import mizuki::ffms;
import mizuki::libass;
import mizuki::buffers;
import mizuki::preview;
import mizuki::visualization;
import c;

struct FfmsContext
{
	c::ffms::Index* index;
	c::ffms::VideoSource* video_source;
	c::ffms::AudioSource* audio_source;
	char[128] colorspace_buffer;
	char color_space;
	CInt video_color_space;
	CInt video_color_range;

	CInt[] keyframes;
	long[] timecodes;
	long[] midcodes;
	long[] kf_timecodes;
	long[] kf_midcodes;
	long[] frame_intervals;
	int frame_count;

	int frame_width;
	int frame_height;
	int frame_pitch;

	bool has_audio;
	TrackInfo[] track_info;
	int channel_count;
	int sample_rate;
	long sample_count;
}

struct LibassContext
{
	c::libass::Renderer* renderer;
	c::libass::SubtitleTrack* track;
	uint current_hash;

	AssProfilePoint[] profile_points;
	HashSet{ulong} profiler_seen_fonts;
}

struct BuffersContext
{
	long max_size;
	long total_size;
	List{FrameGroup*} frame_buffers;
	short[] audio_buffer;
	AudioFrame* audio_frame;
	List{Bitmap*} viz_buffers;
	int max_texture_size;
}


struct VisualizationContext
{
	SpectrumCache cache;
}

struct GlobalContext
{
	FfmsContext ffms;
	LibassContext libass;
	BuffersContext buffers;
	VisualizationContext visualization;
}

struct PreviewContext
{
	c::libass::Library* library;
	c::libass::Renderer* renderer;
	c::libass::SubtitleTrack* track;
	int frame_width;
	int frame_height;
	Bitmap* frame;
}

fn GlobalContext* create_context()
{
	GlobalContext* ctx = mem::new(GlobalContext);
	ctx.buffers.frame_buffers.init(mem);
	ctx.buffers.viz_buffers.init(mem);
	ctx.libass.profiler_seen_fonts.init(mem);
	ctx.buffers.max_texture_size = 1024; // Minumum max size permitted by OpenGL 150 Core
	return ctx;
}

fn void destroy_context(GlobalContext* ctx)
{
	if (!ctx) return;

	buffers::free_video_buffers(ctx);
	buffers::free_audio_buffer(ctx);
	buffers::free_visualization_buffers(ctx);

	ctx.libass.profiler_seen_fonts.free();
	ctx.visualization.cache.clear();
	
	mem::free(ctx);
	ctx = null;
}

fn PreviewContext* create_preview_context(int frame_width, int frame_height)
{
	PreviewContext* ctx = mem::new(PreviewContext);
	preview::initialize(ctx);
	preview::configure_renderer(ctx, frame_width, frame_height);	
	ctx.frame = buffers::allocate_bitmap(frame_width, frame_height);
	ctx.frame_width = frame_width;
	ctx.frame_height = frame_height;
	return ctx;
}

fn void destroy_preview_context(PreviewContext* ctx)
{
	if (!ctx) return;

	buffers::free_bitmap(ctx.frame);
	preview::deinitialize(ctx);

	mem::free(ctx);
	ctx = null;
}
