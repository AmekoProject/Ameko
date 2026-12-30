// SPDX-License-Identifier: MPL-2.0

module mizuki;

struct Array<Type>
{
	Type* ptr;
	int len;
}

struct BackingVersion
{
	int major;
	int minor;
	int patch;
}

struct TrackInfo
{
	CInt index;
	ZString codec;
	ZString language;
	ZString title;
}

struct AssProfilePoint
{
	CInt frame;
	long timestamp;
	double render_ms;
	CInt image_size;
	CInt image_count;
}

struct VideoFrame
{
	int frame_number;
	long timestamp;
	int width;
	int height;
	int pitch;
	bool is_flipped;
	char* data;
	bool is_valid;
}

struct SubtitleFrame
{
	uint hash;
	long timestamp;
	int width;
	int height;
	Atlas atlas;
	bool is_valid;
}

struct AudioFrame
{
	short* data;
	long length;
	int channel_count;
	long sample_count;
	int sample_rate;
	long duration_ms;
	bool is_valid;
}

struct FrameGroup
{
	VideoFrame* video_frame;
	SubtitleFrame* subtitle_frame;
	int ref_count;
}

struct Bitmap
{
	int width;
	int height;
	int pitch;
	sz capacity;
	char* data;
	int ref_count;
}

struct Atlas
{
	int width;
	int height;
	int pitch;
	char* data;
	AtlasRegion* regions;
	int region_count;
	int used_width;
	int used_height;
	sz region_capacity;

	// "Private" fields
	int max_width;
	int max_height;

    int pack_x;
    int pack_y;
    int pack_row_height;
}

struct AtlasRegion
{
	int dst_x;
	int dst_y;
	int atlas_x;
	int atlas_y;
	int width;
	int height;
	uint color;
}

<* Information about a syllable *>
struct SyllableInfo
{
	<* Duration of the syllable in milliseconds *>
	long duration_ms;
	<* Text content of the syllable *>
	char[48] text;
}

<* Parameters to use when rendering an events-view visualization *>
struct VisualizationEventsViewParams
{
	<* Number of milliseconds per pixel (horizontal scale) *>
	double ms_per_pixel;
	<* Amplitude scale (vertical scale) *>
	double amplitude_scale;
	<* Start position of the view (x=0) in milliseconds *>
	long start_ms;
	<* Current video position in milliseconds *>
	long video_playhead_ms;
	<* Current audio position in milliseconds (negative to hide) *>
	long audio_playhead_ms;
	<* Array of event bounds in milliseconds *>
	long* event_bounds;
	<* Length of the event bounds array *>
	CInt event_bounds_len;
	<* Index of the selected event *>
	CInt selected_event_idx;
	<* Visualization style *>
	ViewStyle style;
	<* Waveform color scheme *>
	WaveformColorScheme waveform_scheme;
	<* Spectrum color scheme *>
	SpectrumColorScheme spectrum_scheme;
}

<* Parameters to use when rendering an syllables-view visualization *>
struct VisualizationSyllablesViewParams
{
	<* Number of milliseconds per pixel (horizontal scale) *>
	double ms_per_pixel;
	<* Amplitude scale (vertical scale) *>
	double amplitude_scale;
	<* Start position of the view (x=0) in milliseconds *>
	long start_ms;
	<* Current video position in milliseconds *>
	long video_playhead_ms;
	<* Current audio position in milliseconds (negative to hide) *>
	long audio_playhead_ms;
	<* Start time of the event in milliseconds *>
	long event_start_ms;
	<* End time of the event in milliseconds *>
	long event_end_ms;
	<* Array of syllable infos *>
	SyllableInfo* syllables;
	<* Length of the syllables array *>
	CInt syllables_len;
	<* Visualization style *>
	ViewStyle style;
	<* Waveform color scheme *>
	WaveformColorScheme waveform_scheme;
	<* Spectrum color scheme *>
	SpectrumColorScheme spectrum_scheme;
}
