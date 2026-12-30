// SPDX-License-Identifier: MPL-2.0

module mizuki::buffers;

import std::collections;
import std::math;
import std::io;
import mizuki::libass;
import mizuki::ffms;
import mizuki::visualization;
import mizuki::context;
import mizuki::log;

const int MAX_VIZ_BUFFERS = 16;

<*
 Initialize the buffer ring
 @param g_ctx : `context to initialize buffers for`
 @param buffer_count : `number of buffers to start with`
 @param max_cache_size_mb : `maximum cache size in megabytes`
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @param pitch : `frame pitch`

 @require pitch > 0 : `frame must have a non-zero pitch`
 @require width > 0, height > 0 : `frame must have a non-zero size`
 @require buffer_count > 0 : `must have at least 1 initial buffer`
 @require (max_cache_size_mb * 1024 * 1024) >= height * pitch * buffer_count * 2 : `max cache size must be big enough to store the initial buffers`
 @ensure g_ctx.buffers.frame_buffers.size == buffer_count : `failed to initialize buffer ring`
*>
fn void init_video_buffers(GlobalContext* g_ctx, int buffer_count, int max_cache_size_mb, int width, int height, int pitch)
{
	BuffersContext* ctx = &g_ctx.buffers;
	ctx.frame_buffers.init(mem);
	ctx.max_size = max_cache_size_mb * (long)math::pow(1024, 2);
	for (int i = 0; i < buffer_count; i++)
	{
		ctx.frame_buffers.push(allocate_video_frame(width, height, pitch, ctx.max_texture_size));
	}
	ctx.total_size = (long)(height * pitch * buffer_count * 2);
}

<*
 Free the buffer ring
 @param g_ctx : `context to free buffers for`
*>
fn void free_video_buffers(GlobalContext* g_ctx)
{
	BuffersContext* ctx = &g_ctx.buffers;
	foreach (buffer : ctx.frame_buffers) free_video_frame(buffer);
	ctx.frame_buffers.clear();
	ctx.frame_buffers.free();
}

<*
 Initialize the audio buffer
 @param g_ctx : `context to initialize buffer for`
 @require g_ctx.ffms.has_audio : `file must have audio`
*>
fn void init_audio_buffer(GlobalContext* g_ctx)
{
	BuffersContext* ctx   = &g_ctx.buffers;
	FfmsContext* ffms_ctx = &g_ctx.ffms;

	sz total_samples    = (sz)(ffms_ctx.sample_count * ffms_ctx.channel_count);
	short[] buffer_data = mem::alloc_array(short, total_samples);
	ctx.audio_buffer = buffer_data;

	ctx.audio_frame = mem::new(
		AudioFrame,
		(AudioFrame){
			.data = ctx.audio_buffer.ptr,
			.length = total_samples,
			.channel_count = ffms_ctx.channel_count,
			.sample_count = ffms_ctx.sample_count,
			.sample_rate = ffms_ctx.sample_rate,
			.duration_ms = (ffms_ctx.sample_count * 1000) / ffms_ctx.sample_rate,
			.is_valid = false,
		}
	);
}

<*
 Free the audio buffer. Used to facilitate audio track switching
 @param g_ctx : `context to free the buffer in`
*>
fn void free_audio_buffer(GlobalContext* g_ctx)
{
	BuffersContext* ctx = &g_ctx.buffers;

	mem::free(ctx.audio_frame);
	ctx.audio_frame = null;

	mem::free(ctx.audio_buffer);
	ctx.audio_buffer = {};
}

<*
 Initialize the visualization buffers
 @param g_ctx : `context to initialize buffers for`
*>
fn void init_visualization_buffers(GlobalContext* g_ctx)
{
	BuffersContext* ctx = &g_ctx.buffers;
	ctx.viz_buffers.init(mem);
}

<*
 Free the visualization buffers
 @param g_ctx : `context to initialize buffers for`
*>
fn void free_visualization_buffers(GlobalContext* g_ctx)
{
	BuffersContext* ctx = &g_ctx.buffers;

	foreach (buffer : ctx.viz_buffers) free_visualization_frame(buffer);

	ctx.viz_buffers.clear();
	ctx.viz_buffers.free();
}

<*
 Proc a video frame
 @param g_ctx : `context in use`
 @param frame_number : `frame number to fetch`
 @param timestamp : `timestamp of the frame to fetch`
 @return `pointer to the frame group`
*>
fn FrameGroup* proc_video_frame(GlobalContext* g_ctx, int frame_number, long timestamp)
{
	BuffersContext* ctx        = &g_ctx.buffers;
	List{FrameGroup*}* buffers = &ctx.frame_buffers;

	foreach (sz idx, FrameGroup* buffer : buffers)
	{
		if (buffer.video_frame.is_valid && buffer.video_frame.frame_number == frame_number)
		{
			// If the subtitles need to be re-rendered, the frame needs to be modifiable
			if (!libass::validate_hash(g_ctx, buffer.subtitle_frame))
			{
				// The frame is modifiable
				if (buffer.ref_count == 0)
				{
					// We're good to go
					libass::fetch_frame(g_ctx, timestamp, buffer.subtitle_frame);
				}
				else
				{
					// Frame is still in use, find another one
					continue;
				}
			}
			// Move buffer to the front of the list
			if (idx != 0)
			{
				buffers.remove_at(idx);
				buffers.push_front(buffer);
			}
			return buffer;
		}
	}

	// The frame was not cached, so we need to find an invalidated buffer
	// (or create a new one if there's space in the cache)
	FrameGroup* result = null;

	// There's space, so we can allocate a new buffer
	if (ctx.total_size < ctx.max_size)
	{
		FrameGroup* reference = buffers.get(0); // Clone geometry from the first buffer
		result = allocate_video_frame(reference.video_frame.width, reference.video_frame.height, reference.video_frame.pitch, ctx.max_texture_size);
		buffers.push_front(result);
		ctx.total_size += (long)(result.video_frame.height * result.video_frame.pitch) * 2;
	}

	// The cache is full, search for a free buffer
	if (result == null)
	{
		for (sz idx = buffers.len() - 1; idx >= 0; idx--)
		{
			FrameGroup* buffer = buffers.get(idx);
			if (buffer.ref_count > 0) continue;

			// Move buffer to the front of the list
			if (idx != 0)
			{
				buffers.remove_at(idx);
				buffers.push_front(buffer);
			}
			invalidate_video_frame(buffer);
			result = buffer;
			break;
		}
	}

	// Fallback scenario - cache is full and no buffers are free
	if (result == null)
	{
		log::warn("Buffer pool exhausted and no free buffers!");
		FrameGroup* reference = buffers.get(0); // Clone geometry from the first buffer
		result = allocate_video_frame(reference.video_frame.width, reference.video_frame.height, reference.video_frame.pitch, ctx.max_texture_size);
		buffers.push_front(result);
		ctx.total_size += (long)(result.video_frame.height * result.video_frame.pitch) * 2;
	}

	// Populate the frame
	if (catch ffms_err = ffms::fetch_frame(g_ctx, frame_number, result.video_frame))
	{
		char[128] buffer;
		log::error((String)io::bprintf(&buffer, "FFMS fetch_frame error: %s", ffms_err) ?? "");
		return null;
	}
	libass::fetch_frame(g_ctx, timestamp, result.subtitle_frame);
	return result;
}

<*
 Proc an events-view visualization frame
 @param g_ctx : `context to use`
 @param width : `width of the visualization`
 @param height : `height of the visualization`
 @param [in] params : `visualization parameters`
 @return `pointer to the rendered frame`
*>
fn Bitmap* proc_visualization_frame_events_view(GlobalContext* g_ctx, int width, int height, VisualizationEventsViewParams* params)
{
	BuffersContext* ctx = &g_ctx.buffers;
	Bitmap* result      = get_or_create_visualization_frame(ctx, width, height);

	visualization::render_events_view(g_ctx, result, params);
	return result;
}

<*
 Proc a syllables-view visualization frame
 @param g_ctx : `context to use`
 @param width : `width of the visualization`
 @param height : `height of the visualization`
 @param [in] params : `visualization parameters`
 @return `pointer to the rendered frame`
*>
fn Bitmap* proc_visualization_frame_syllables_view(GlobalContext* g_ctx, int width, int height, VisualizationSyllablesViewParams* params)
{
	BuffersContext* ctx = &g_ctx.buffers;
	Bitmap* result      = get_or_create_visualization_frame(ctx, width, height);

	visualization::render_syllables_view(g_ctx, result, params);
	return result;
}

<*
 Load the audio file into a buffer
 @param g_ctx : `context to use`
 @param progress_cb : `progress callback (optional)`
 @return `pointer to the populated buffer`
*>
fn AudioFrame*? get_audio(GlobalContext* g_ctx, ffms::ProgressCallback progress_cb)
{
	BuffersContext* ctx = &g_ctx.buffers;

	if (ctx.audio_frame == null) return ffms::NO_AUDIO_TRACKS~;
	if (!ctx.audio_frame.is_valid)
	{
		ffms::fetch_audio(
			g_ctx,
			ctx.audio_buffer.ptr,
			0,
			g_ctx.ffms.sample_count,
			progress_cb,
		)!;
		ctx.audio_frame.is_valid = true;
	}
	return ctx.audio_frame;
}

<*
 Allocates a new video frame group on the heap
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @param pitch : `frame pitch`
 @return `pointer to the created frame group`
*>
fn FrameGroup* allocate_video_frame(int width, int height, int pitch, int max_texture_size)
{
	int total_bytes         = height * pitch;
	char[] vid_pixel_buffer = mem::alloc_array(char, total_bytes);
	char[] sub_pixel_buffer = mem::alloc_array(char, total_bytes);

	VideoFrame* vid_frame = mem::new(
		VideoFrame,
		(VideoFrame){
			.frame_number = -1,
			.timestamp = 0,
			.width = width,
			.height = height,
			.pitch = pitch,
			.is_flipped = false,
			.data = vid_pixel_buffer.ptr,
			.is_valid = false,
		}
	);

	SubtitleFrame* sub_frame = mem::new(
		SubtitleFrame,
		(SubtitleFrame){
			.width = width,
			.height = height,
			.is_valid = false,
		}
	);

	sub_frame.atlas.init(max_texture_size, max_texture_size);

	FrameGroup* group = mem::new(
		FrameGroup,
		(FrameGroup){
			.video_frame = vid_frame,
			.subtitle_frame = sub_frame,
			.ref_count = 0,
		}
	);

	return group;
}

<*
 Free a video frame
 @param group : `frame group to free`
*>
fn void free_video_frame(FrameGroup* group)
{
	if (group == null) return;
	group.subtitle_frame.atlas.destroy();
	mem::free(group.video_frame.data);
	mem::free(group.video_frame);
	mem::free(group.subtitle_frame);
	mem::free(group);
}

<*
 Mark a frame as invalid so it can be reused
*>
fn void invalidate_video_frame(FrameGroup* frame)
{
	frame.video_frame.is_valid = false;
	frame.subtitle_frame.is_valid = false;
	frame.ref_count = 0;
}

<*
 Allocate a visualization frame
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @return `pointer to the created frame`
*>
fn Bitmap* allocate_visualization_frame(int width, int height)
{
	int pitch      = width * 4; // BGRA
	sz total_bytes = (sz)(height * pitch);

	char[] buffer = mem::alloc_array(char, total_bytes);

	Bitmap* frame = mem::new(
		Bitmap,
		(Bitmap){
			.width = width,
			.height = height,
			.pitch = pitch,
			.capacity = total_bytes,
			.data = buffer.ptr,
			.ref_count = 0,
		}
	);

	return frame;
}

<*
 Free a visualization buffer
 @param buffer : `buffer to free`
*>
fn void free_visualization_frame(Bitmap* buffer)
{
	mem::free(buffer.data);
	mem::free(buffer);
}

<*
 Get or create a visualization frame with the given size
 @param ctx : `buffers context`
 @param width : `width of the buffer in pixels`
 @param height : `height of the buffer in pixels`
 @return `pointer to the buffer`
*>
fn Bitmap* get_or_create_visualization_frame(BuffersContext* ctx, int width, int height)
{
	List{Bitmap*}* buffers = &ctx.viz_buffers;

	// If there's room to add a new buffer, do that
	if (buffers.len() < MAX_VIZ_BUFFERS)
	{
		Bitmap* new_buffer = allocate_visualization_frame(width, height);
		buffers.push_front(new_buffer);
		return new_buffer;
	}

	// Try to find a usable buffer, starting at the end
	for (sz idx = buffers.len() - 1; idx >= 0; idx--)
	{
		Bitmap* buffer = buffers.get(idx);
		if (buffer.ref_count > 0) continue;

		// Correct size, re-use the buffer
		if (buffer.width == width && buffer.height == height)
		{
			// Move to the front of the list
			if (idx != 0)
			{
				buffers.remove_at(idx);
				buffers.push_front(buffer);
			}
			return buffer;
		}

		// Wrong size, remove and create a new one with the correct size
		buffers.remove_at(idx);
		free_visualization_frame(buffer);

		buffer = allocate_visualization_frame(width, height);
		buffers.push_front(buffer);
		return buffer;
	}

	// No room and no free buffers - make a new one but this scenario is Not Good!!
	log::warn("Visualization buffer pool exhausted and no free buffers!");
	Bitmap* new_buffer = allocate_visualization_frame(width, height);
	buffers.push_front(new_buffer);
	return new_buffer;
}

<*
 Configure the maximum allowed texture size
 @param g_ctx : `context to use`
 @param size : `texture size in pixels`
*>
fn void set_maximum_texture_size(GlobalContext* g_ctx, int size)
{
	BuffersContext* ctx = &g_ctx.buffers;

	if (ctx.max_texture_size == size) return;

	ctx.max_texture_size = size;

	if (!ctx.frame_buffers.is_initialized()) return;
	foreach (buffer : ctx.frame_buffers)
	{
		buffer.subtitle_frame.atlas.max_width = size;
		buffer.subtitle_frame.atlas.max_height = size;
	}
}
