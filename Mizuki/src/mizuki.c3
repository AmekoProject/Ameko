// SPDX-License-Identifier: MPL-2.0

module mizuki;

import std;
import mizuki::context;
import mizuki::ffms;

bool is_initialized = false;

<*
 Initialize Mizuki. Does nothing if already initialized.
 @return `0 on success`
*>
fn CInt initialize() @export
{
	if (is_initialized) return 0;

	ffms::initialize();
	libass::initialize();

	is_initialized = true;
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
	if (catch ex = ffms::load_video(g_ctx, file_name, cache_file_name, color_matrix, progress_cb))
	{
		return ffms::get_error_code(ex);
	}
	libass::configure_renderer(g_ctx, g_ctx.ffms.frame_width, g_ctx.ffms.frame_height);
	return 0;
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
	if (catch ex = ffms::load_audio(g_ctx, file_name, cache_file_name, track_number))
	{
		return ffms::get_error_code(ex);
	}
	return 0;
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
		(int)buffer_count,
		(int)max_cache_size_mb,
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

 @require frame_number >= 0 : `frame number must be non-negative`
 @require timestamp >= 0 : `timestamp must be non-negative`
*>
fn FrameGroup* get_frame(GlobalContext* g_ctx, CInt frame_number, long timestamp) @export
{
	return buffers::proc_video_frame(g_ctx, (int)frame_number, timestamp);
}

<*
 Get the audio
 @param [&in] g_ctx : `context to use`
 @param progress_cb : `progress callback (optional)`
*>
fn AudioFrame* get_audio(GlobalContext* g_ctx, ProgressCallback progress_cb) @export
{
	return null; // TODO
}

<*
 Get an events-view visualization frame
 @param [&in] g_ctx : `context to use`
 @param width : `width of the frame in pixels`
 @param height : `height of the frame in pixels`
 @param [&in] params : `visualization parameters`
 @return `pointer to the rendered frame`

 @require width > 0, height > 0 : `frame must have a non-zero size`
*>
fn Bitmap* get_visualization_frame_events_view(
	GlobalContext* g_ctx,
	CInt width,
	CInt height,
	VisualizationEventsViewParams* params,
) @export
{
	return buffers::proc_visualization_frame_events_view(
		g_ctx,
		(int)width,
		(int)height,
		params,
	);
}
