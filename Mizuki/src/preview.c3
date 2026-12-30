// SPDX-License-Identifier: MPL-2.0

module mizuki::preview;

import mizuki::context;
import c::libass;

<* Initialize previewer libass *>
fn void initialize(PreviewContext* ctx)
{
	ctx.library = libass::init_library();
}

<* Deinitialize previewer libass *>
fn void deinitialize(PreviewContext* ctx)
{
	if (ctx.renderer) libass::destroy_renderer(ctx.renderer);
	if (ctx.track) libass::free_track(ctx.track);
	if (ctx.library) libass::deinit_library(ctx.library);
	ctx.renderer = null;
	ctx.track = null;
	ctx.library = null;
}

<*
 Configure the renderer
 @param ctx : `context`
 @param frame_width : `width to render at`
 @param frame_height : `height to render at`
 @require frame_width > 0, frame_height > 0 : `frame must have a non-zero size`
*>
fn void configure_renderer(PreviewContext* ctx, int frame_width, int frame_height)
{
	if (ctx.renderer) libass::destroy_renderer(ctx.renderer);

	ctx.renderer = libass::create_renderer(ctx.library);
	libass::set_frame_size(ctx.renderer, frame_width, frame_height);
	libass::set_storage_size(ctx.renderer, frame_width, frame_height);
	libass::set_font_scale(ctx.renderer, 1.0);
	libass::set_fonts(ctx.renderer, null, "Sans", AUTODETECT, null, 1);
}

<* Update the subtitles and render to a bitmap *>
fn void fetch_frame(PreviewContext* ctx, Bitmap* out, ZString data, CInt data_len, ZString code_page)
{
	if (ctx.track) libass::free_track(ctx.track);
	ctx.track = libass::read_memory(ctx.library, data, data_len, code_page);

	libass::set_frame_size(ctx.renderer, ctx.frame_width, ctx.frame_height);
	libass::set_storage_size(ctx.renderer, ctx.frame_width, ctx.frame_height);

	sz buffer_size = (sz)(out.pitch * out.height);
	mem::set(out.data, 0, buffer_size);

	Image* img = libass::render_frame(ctx.renderer, ctx.track, 0, 0);

	while (img)
	{
		uint o = 255 - (img.color & 0xFF); // opacity
		uint r = img.color >> 24;
		uint g = (img.color >> 16) & 0xFF;
		uint b = (img.color >> 8) & 0xFF;

		for (int y = 0; y < img.height; y++)
		{
			for (int x = 0; x < img.width; x++)
			{
				int dest_x = x + img.x;
				int dest_y = y + img.y;

				if (dest_x < 0 || dest_x >= out.width || dest_y < 0 || dest_y >= out.height) continue;

				int src_index  = y * img.stride + x;
				int dest_index = dest_y * out.pitch + dest_x * 4;

				uint src_alpha = (uint)img.bitmap[src_index];
				uint k         = src_alpha * o / 255;
				uint inv       = 255 - k;

				char* px = &out.data[dest_index];
				px[0] = (char)((k * b + inv * px[0]) / 255);
				px[1] = (char)((k * g + inv * px[1]) / 255);
				px[2] = (char)((k * r + inv * px[2]) / 255);
				px[3] = (char)(k + inv * px[3] / 255);
			}
		}
		img = img.next;
	}
}