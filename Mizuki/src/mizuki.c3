// SPDX-License-Identifier: MPL-2.0

module mizuki;

import std;
import mizuki::keyframes;
import mizuki::context;
import mizuki::preview;
import mizuki::ffms;
import mizuki::log;

bool is_initialized = false;

<*
 Initialize Mizuki. Does nothing if already initialized.
 @return `0 on success`
*>
fn CInt initialize() @export
{
	if (is_initialized) return 0;

	log::info("Initializing Mizuki...");

	ffms::initialize();
	libass::initialize();

	is_initialized = true;
	log::info("Done!");

	return 0;
}

<*
 Create a new context
 @return `pointer to the created context`
*>
fn GlobalContext* create_context() @export
{
	return context::create_context();
}

<*
 Destroy a context
 @param [drop] g_ctx : `context to destroy`
*>
fn void destroy_context(GlobalContext* g_ctx) @export
{
	context::destroy_context(g_ctx);
}

<*
 Open a video file
 @param [&in] g_ctx : `context to use`
 @param file_name : `path of the file to load`
 @param cache_file_name : `path of the index cache file`
 @param color_matrix : `color matrix to use`
 @param progress_cb : `progress callback (optional)`
 @return `0 on success`
*>
fn CInt load_video(GlobalContext* g_ctx, ZString file_name, ZString cache_file_name, ZString color_matrix, ProgressCallback progress_cb) @export
{
	@pool_init(mem, 156 * 1024)
	{
		if (catch ex = ffms::load_video(g_ctx, file_name, cache_file_name, color_matrix, progress_cb))
		{
			return ffms::get_error_code(ex);
		}
		libass::configure_renderer(g_ctx, g_ctx.ffms.frame_width, g_ctx.ffms.frame_height);
		return 0;
	};
}

<*
 Close the video file
 @param [&in] g_ctx : `context to use`
 @return `0 on success`
*>
fn CInt close_video(GlobalContext* g_ctx) @export
{
	libass::clean_up(g_ctx);
	ffms::close_video(g_ctx);

	buffers::free_video_buffers(g_ctx);
	buffers::free_audio_buffer(g_ctx);
	buffers::free_visualization_buffers(g_ctx);
	return 0;
}

<*
 Open an audio file
 @param [&in] g_ctx : `context to use`
 @param file_name : `path of the file to load`
 @param cache_file_name : `path of the index cache file`
 @param track_number : `index of the track to load. -1 for automatic selection.`
 @return `0 on success`
*>
fn CInt load_audio(GlobalContext* g_ctx, ZString file_name, ZString cache_file_name, CInt track_number) @export
{
	g_ctx.visualization.cache.clear();
	@pool_init(mem, 156 * 1024)
	{
		if (catch ex = ffms::load_audio(g_ctx, file_name, cache_file_name, track_number))
		{
			return ffms::get_error_code(ex);
		}
		return 0;
	};
}

<*
 Close the audio file
 @param [&in] g_ctx : `context to use`
 @return `0 on success`
*>
fn CInt close_audio(GlobalContext* g_ctx) @export
{
	buffers::free_audio_buffer(g_ctx);
	return 0;
}

<*
 Initialize the video buffer pool
 @param [&in] g_ctx : `context to use`
 @param buffer_count : `number of buffers to start with`
 @param max_cache_size_mb : `maximum cache size in megabytes`
 @return `0 on success`
*>
fn CInt init_video_buffers(GlobalContext* g_ctx, CInt buffer_count, CInt max_cache_size_mb) @export
{
	FfmsContext* ctx = &g_ctx.ffms;
	buffers::init_video_buffers(
		g_ctx,
		buffer_count,
		max_cache_size_mb,
		ctx.frame_width,
		ctx.frame_height,
		ctx.frame_pitch,
	);
	return 0;
}

<*
 Free the video frame buffer pool
 @param [&in] g_ctx : `context to use`
 @return `0 on success`
*>
fn CInt free_video_buffers(GlobalContext* g_ctx) @export
{
	buffers::free_video_buffers(g_ctx);
	return 0;
}

<*
 Initialize the audio buffer
 @param [&in] g_ctx : `context to use`
 @return `0 on success`
*>
fn CInt init_audio_buffer(GlobalContext* g_ctx) @export
{
	buffers::init_audio_buffer(g_ctx);
	return 0;
}

<*
 Free the audio and visualization buffers
 @param [&in] g_ctx : `context to use`
 @return `0 on success`
*>
fn CInt free_audio_buffer(GlobalContext* g_ctx) @export
{
	buffers::free_audio_buffer(g_ctx);
	buffers::free_visualization_buffers(g_ctx);
	return 0;
}

<*
 Set subtitle content
 @param [&in] g_ctx : `context to use`
 @param data : `subtitle data`
 @param data_len : `length of the subtitle data`
 @param code_page : `code page for the subtitle data`
 @return `0 on success`
*>
fn CInt set_subtitles(GlobalContext* g_ctx, ZString data, CInt data_len, ZString code_page) @export
{
	libass::set_subtitles(g_ctx, data, data_len, code_page);
	return 0;
}

<*
 Fetch a frame
 @param [&in] g_ctx : `context to use`
 @param frame_number : `frame number to fetch`
 @param timestamp : `timestamp of the frame to fetch`
 @return `video and subtitle frame`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
 @require frame_number >= 0 : `frame number must be non-negative`
 @require timestamp >= 0 : `timestamp must be non-negative`
*>
fn FrameGroup* get_frame(GlobalContext* g_ctx, CInt frame_number, long timestamp) @export
{
	return buffers::proc_video_frame(g_ctx, frame_number, timestamp);
}

<*
 Get the audio
 @param [&in] g_ctx : `context to use`
 @param progress_cb : `progress callback (optional)`
 @return `audio frame`

 @require g_ctx.ffms.audio_source != null : `audio source must be loaded`
*>
fn AudioFrame* get_audio(GlobalContext* g_ctx, ProgressCallback progress_cb) @export
{
	return buffers::get_audio(g_ctx, progress_cb)!!;
}

<*
 Get an events-view visualization frame
 @param [&in] g_ctx : `context to use`
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @param [&in] params : `visualization parameters`
 @return `pointer to the rendered frame`
*>
fn Bitmap* get_visualization_frame_events_view(
	GlobalContext* g_ctx,
	CInt width,
	CInt height,
	VisualizationEventsViewParams* params,
) @export
{
	if (width <= 0 || height <= 0) return null;

	return buffers::proc_visualization_frame_events_view(
		g_ctx,
		width,
		height,
		params,
	);
}

<*
 Get a syllables-view visualization frame
 @param [&in] g_ctx : `context to use`
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @param [&in] params : `visualization parameters`
 @return `pointer to the rendered frame`
*>
fn Bitmap* get_visualization_frame_syllables_view(
	GlobalContext* g_ctx,
	CInt width,
	CInt height,
	VisualizationSyllablesViewParams* params,
) @export
{
	if (width <= 0 || height <= 0) return null;

	return buffers::proc_visualization_frame_syllables_view(
		g_ctx,
		width,
		height,
		params,
	);
}

<*
 Initialize a subtitle preview context
 @param frame_width : `width of the preview frame`
 @param frame_height : `height of the preview frame`
 @return `pointer to the context`
 @require frame_width > 0, frame_height > 0 : `frame must have a non-zero size`
*>
fn PreviewContext* create_preview_context(CInt frame_width, CInt frame_height) @export
{
	return context::create_preview_context(frame_width, frame_height);
}

<*
 Destroy a subtitle preview context
 @param ctx : `context to destroy`
*>
fn void deatroy_preview_context(PreviewContext* ctx) @export
{
	context::destroy_preview_context(ctx);;
}

<*
 Render subtitles on a transparent frame
 @param [&in] ctx : `context`
 @param data : `subtitle file content`
 @param data_len : `length of data`
 @param code_page : `data code page`
 @return `preview bitmap`
*>
fn Bitmap* get_preview_frame(PreviewContext* ctx, ZString data, CInt data_len, ZString code_page) @export
{
	preview::fetch_frame(ctx, ctx.frame, data, data_len, code_page);
	return ctx.frame;
}

<*
 Get information about audio tracks
 @param [&in] g_ctx : `context to use`
 @param file_name : `path to the file to investigate`
 @return `array of audio track info structs`
*>
fn Array{TrackInfo} get_audio_track_info(GlobalContext* g_ctx, ZString file_name) @export
{
	Array{TrackInfo}? result = ffms::get_audio_track_info(g_ctx, file_name);
	if (catch result) return { .ptr = null, .len = 0 };
	return result;
}

<*
 Get the number of frames in the video
 @param [&in] g_ctx : `context to use`
 @return `number of frames`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn CInt get_frame_count(GlobalContext* g_ctx) @export
{
	return g_ctx.ffms.frame_count;
}

<*
 Get the timestamp of each frame in the video
 @param [&in] g_ctx : `context to use`
 @return `list of frame times`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn Array{long} get_timecodes(GlobalContext* g_ctx) @export
{
	return {
		.ptr = g_ctx.ffms.timecodes.ptr,
		.len = g_ctx.ffms.timecodes.len,
	};
}

<*
 Get the midpoint timestamp of each frame in the video
 @param [&in] g_ctx : `context to use`
 @return `list of frame mid-times`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn Array{long} get_midcodes(GlobalContext* g_ctx) @export
{
	return {
		.ptr = g_ctx.ffms.midcodes.ptr,
		.len = g_ctx.ffms.midcodes.len,
	};
}

<*
 Get the interval between each frame in the video
 @param [&in] g_ctx : `context to use`
 @return `list of intervals`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn Array{long} get_frame_intervals(GlobalContext* g_ctx) @export
{
	return {
		.ptr = g_ctx.ffms.frame_intervals.ptr,
		.len = g_ctx.ffms.frame_intervals.len,
	};
}

<*
 Get the keyframes in the loaded video
 @param [&in] g_ctx : `context to use`
 @return `list of keyframes`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn Array{CInt} get_keyframes(GlobalContext* g_ctx) @export
{
	return {
		.ptr = g_ctx.ffms.keyframes.ptr,
		.len = g_ctx.ffms.keyframes.len,
	};
}

<*
 Get the number of channels in the loaded audio file
 @param [&in] g_ctx : `context to use`
 @return `number of channels`

 @require g_ctx.ffms.audio_source != null : `audio source must be loaded`
*>
fn CInt get_channel_count(GlobalContext* g_ctx) @export
{
	return g_ctx.ffms.channel_count;
}

<*
 Get the sample rate of the loaded audio file
 @param [&in] g_ctx : `context to use`
 @return `sample rate`

 @require g_ctx.ffms.audio_source != null : `audio source must be loaded`
*>
fn CInt get_sample_rate(GlobalContext* g_ctx) @export
{
	return g_ctx.ffms.sample_rate;
}

<*
 Get the number of samples in the loaded audio file
 @param [&in] g_ctx : `context to use`
 @return `number of samples`

 @require g_ctx.ffms.audio_source != null : `audio source must be loaded`
*>
fn long get_sample_count(GlobalContext* g_ctx) @export
{
	return g_ctx.ffms.sample_count;
}

<*
 Load a keyframes file
 @param [&in] g_ctx : `context to use`
 @return `0 on success`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn CInt load_keyframes(GlobalContext* g_ctx, ZString file_name) @export
{
	if (catch ex = keyframes::load(g_ctx, file_name))
	{
		return keyframes::get_error_code(ex);
	}
	return 0;
}

<*
 Profile subtitle performance
 @param [&in] g_ctx : `context to use`
 @param from_frame : `frame to start at, inclusive`
 @param to_frame : `frame to end at, exclusive`
 @param frame_width : `width to render at`
 @param frame_height : `height to render at`
 @param progress_cb : `progress callback`

 @require frame_width > 0, frame_height > 0 : `frame must have a non-zero size`
 @require to_frame >= from_frame : `to_frame must be after from_frame`
 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn Array{AssProfilePoint} profile_subtitles(
	GlobalContext* g_ctx,
	int from_frame,
	int to_frame,
	int frame_width,
	int frame_height,
	ProgressCallback progress_cb,
) @export
{
	return libass::profile_subtitles(
		g_ctx,
		from_frame,
		to_frame,
		frame_width,
		frame_height,
		progress_cb,
	);
}

<*
 Pre-load a font directory for profiling
 @param [&in] g_ctx : `context to use`
 @param dir_name : `path to the font directory`
 @return `0 on success`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn CInt preload_font_directory(GlobalContext* g_ctx, ZString dir_name) @export
{
	return libass::preload_font_directory(g_ctx, dir_name) ? 0 : -1;
}

<*
 Configure the maximum allowed texture size
 @param [&in] g_ctx : `context to use`
 @param size : `texture size in pixels`

 @require g_ctx.ffms.video_source != null : `video source must be loaded`
*>
fn void set_maximum_texture_size(GlobalContext* g_ctx, CInt size) @export
{
	buffers::set_maximum_texture_size(g_ctx, size);
}

<*
 Set the logging callback
 @param callback : `delegate function for logging`
*>
fn void set_log_callback(LogCallback callback) @export
{
	log::set_callback(callback);
}