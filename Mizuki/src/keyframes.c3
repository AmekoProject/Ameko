// SPDX-License-Identifier: MPL-2.0

module mizuki::keyframes;
import std::collections;

import std::io;
import mizuki::context;

excuse { INVALID_KEYFRAME_TYPE, EMPTY_FILE, IO_ERROR }

const String AEGISUB_HEADER @local = "# keyframe format v1";
const String XVID_HEADER_1 @local  = "# XviD 2pass stat file";
const String XVID_HEADER_2 @local  = "# ffmpeg 2-pass log file, using xvid codec";
const String XVID_HEADER_3 @local  = "# avconv 2-pass log file, using xvid codec";
const String WWXD_HEADER @local    = "# WWXD log file, using qpfile format";

<*
 Load a keyframes file
 @param g_ctx : `context`
 @param file_name : `path to the keyframes file`
*>
fn void? load(GlobalContext* g_ctx, ZString file_name)
{
	File? kf_file = file::open(file_name.str_view(), "rb");
	if (catch kf_file) return IO_ERROR~;
	defer kf_file.close();

	String? header = io::treadline(&kf_file);
	if (catch header) return IO_ERROR~;
	if (header.len == 0) return EMPTY_FILE~;

	if (header.starts_with(AEGISUB_HEADER))
	{
		process_aegisub_keyframes(g_ctx, kf_file)!!;
	}
	else if (header.starts_with(XVID_HEADER_1) || header.starts_with(XVID_HEADER_2) || header.starts_with(XVID_HEADER_3))
	{
		process_xvid_keyframes(g_ctx, kf_file)!!;
	}
	else if (header.starts_with(WWXD_HEADER))
	{
		process_wwxd_keyframes(g_ctx, kf_file)!!;
	}
	else
	{
		return INVALID_KEYFRAME_TYPE~;
	}

	// Update keyframe timecodes & midcodes
	@pool()
	{
		FfmsContext* ctx = &g_ctx.ffms;
		if (ctx.kf_timecodes) mem::free(ctx.kf_timecodes);
		if (ctx.kf_midcodes) mem::free(ctx.kf_midcodes);
		List{long} kf_timecodes;
		List{long} kf_midcodes;
		kf_timecodes.init(tmem);
		kf_midcodes.init(tmem);

		foreach (kf : ctx.keyframes)
		{
			if (kf < 0 || kf >= ctx.timecodes.len) continue;
			kf_timecodes.push(ctx.timecodes[kf]);
			kf_midcodes.push(ctx.midcodes[kf]);
		}
		ctx.kf_timecodes = kf_timecodes.to_array(mem);
		ctx.kf_midcodes = kf_midcodes.to_array(mem);
	};
}

fn void? process_aegisub_keyframes(GlobalContext* g_ctx, File kf_file) @local
{
	FfmsContext* ctx = &g_ctx.ffms;
	List{CInt} keyframes;
	keyframes.init(mem);
	defer keyframes.free();

	io::treadline(&kf_file)!!; // skip FPS entry
	while (try line = io::treadline(&kf_file))
	{
		if (line.len == 0) continue;
		int? frame = line.to_int();
		if (catch frame) continue;
		keyframes.push(frame);
	}

	if (ctx.keyframes) mem::free(ctx.keyframes);
	ctx.keyframes = keyframes.to_array(mem);
}

fn void? process_xvid_keyframes(GlobalContext* g_ctx, File kf_file) @local
{
	FfmsContext* ctx = &g_ctx.ffms;
	List{CInt} keyframes;
	keyframes.init(mem);
	defer keyframes.free();
	int count = 0;

	while (try line = io::treadline(&kf_file))
	{
		if (line.len == 0) continue;
		if (line.starts_with("#")) continue;

		char key = line[0];
		if (key == 'i' || key == 'I') keyframes.push(count++);
		if (key == 'p' || key == 'P' || key == 'b' || key == 'B') count++;
	}

	if (ctx.keyframes) mem::free(ctx.keyframes);
	ctx.keyframes = keyframes.to_array(mem);
}

fn void? process_wwxd_keyframes(GlobalContext* g_ctx, File kf_file) @local
{
	FfmsContext* ctx = &g_ctx.ffms;
	List{CInt} keyframes;
	keyframes.init(mem);
	defer keyframes.free();

	while (try line = io::treadline(&kf_file))
	{
		if (line.len == 0) continue;
		if (line.starts_with("#")) continue;

		if (line.contains_char('I'))
		{
			sz? space = line.index_of_char(' ');
			if (catch space) continue;
			
			line = line[:space];
			int? frame = line.to_int();
			if (catch frame) continue;
			// wwxd keyframes are apparently 1-indexed, so shift down 1
			keyframes.push(--frame);
		}
	}

	if (ctx.keyframes) mem::free(ctx.keyframes);
	ctx.keyframes = keyframes.to_array(mem);
}

<*
 Convert fault (excuse) to an integer error code
*>
fn CInt get_error_code(fault ex)
{
	switch (ex)
	{
		case INVALID_KEYFRAME_TYPE: return -2;
		case EMPTY_FILE: return -3;
		case IO_ERROR: return -4;
	}
	return -1;
}