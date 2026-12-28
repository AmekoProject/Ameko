// SPDX-License-Identifier: MPL-2.0

module mizuki;

import std::io;
import std::math;
import c::libass;

fn bool Atlas.pack_images(Atlas* this, Image* first)
{
	this.reset();

	int required_width = 1;
    int required_height = 1;
    int image_count = 0;

	// Determine minimum dimensions and region count
    Image* img = first;
	for (; img; img = img.next)
	{
		if (img.width <= 0 || img.height <= 0) continue;

		uint opacity = 255 - (img.color & 0xFF);
		if (opacity == 0) continue;

		int w = img.width + 2;
		int h = img.height + 2;

		if (w > this.max_width || h > this.max_height) return false;

		if (w > required_width) required_width = w;
		if (h > required_height) required_height = h;

		image_count++;
	}

	if (image_count == 0) return true;
	if (!this.reserve_regions(image_count)) return false;

	// Determine new atlas size
	int new_width = find_next_power_of_two(math::max(required_width, 256), this.max_width);
    int new_height = find_next_power_of_two(math::max(required_height, 256), this.max_height);
    if (new_width <= 0 || new_height <= 0) return false;

	// Make sure we don't resize smaller than existing
	if (this.width > new_width) new_width = this.width;
    if (this.height > new_height) new_height = this.height;
    if (!this.resize(new_width, new_height)) return false;

	// Retry until every image fits or we reach the maximum size
    while (true)
    {
        this.reset();
        img = first;
        bool packed = true;

        while (img)
        {
            if (!this.add_region(img))
            {
                packed = false;
                break;
            }
            img = img.next;
        }

        if (packed) return true;
        if (!this.grow())
		{
			io::printfn(
				"Unable to pack subtitle images. Atlas limit: %dx%d",
				this.max_width,
				this.max_height
			);
			return false;
		}
    }
}

fn bool Atlas.pack(Atlas* this, int width, int height, int* out_x, int* out_y)
{
	// Reserve 1-pixel padding on all sides
	int w = width + 2;
	int h = height + 2;

	// Reject images that can't fit in an empty row
	if (w > this.width || h > this.height) return false;

	// Start a new row if needed
	if (this.pack_x + w > this.width)
	{
		this.pack_x = 0;
		this.pack_y += this.pack_row_height;
		this.pack_row_height = 0;
	}

	// No more space in the atlas
	if (this.pack_y + h > this.height) return false;

	*out_x = this.pack_x + 1;
	*out_y = this.pack_y + 1;

	this.pack_x += w;
    int used_height = this.pack_y + h;

	if (h > this.pack_row_height) this.pack_row_height = h;
    if (this.pack_x > this.used_width) this.used_width = this.pack_x;
    if (used_height > this.used_height) this.used_height = used_height;

	return true;
}

fn void Atlas.copy(Atlas* this, Image* img, int atlas_x, int atlas_y)
{
	for (int row = 0; row < img.height; row++)
	{
		char* src = &img.bitmap[row * img.stride];
		char* dst = &this.data[(atlas_y + row) * this.pitch + atlas_x];

		mem::copy(dst, src, img.width);
	}
}

<*
 Fill the padding surrounding the region with a copy of the bounding pixels
 @param img : `ass_image to work with`
 @param atlas_x : `x coordinate of the region`
 @param atlas_y : `y coordinate of the region`
*>
fn void Atlas.fill_padding(Atlas* this, Image* img, int atlas_x, int atlas_y)
{
	// Replicate the left and right edges
    for (int y = 0; y < img.height; y++)
    {
        char* row = &this.data[(atlas_y + y) * this.pitch + atlas_x];
        row[-1] = row[0];
        row[img.width] = row[img.width - 1];
    }

	// Replicate the top edge
	char* top_src = &this.data[atlas_y * this.pitch + atlas_x - 1];
    char* top_dst = &this.data[(atlas_y - 1) * this.pitch + atlas_x - 1];
    mem::copy(top_dst, top_src, (sz)img.width + 2);

	// Replicate the bottom edge
	char* bottom_src = &this.data[(atlas_y + img.height - 1) * this.pitch + atlas_x - 1];
    char* bottom_dst = &this.data[(atlas_y + img.height) * this.pitch + atlas_x - 1];
    mem::copy(bottom_dst, bottom_src, (sz)img.width + 2);
}

fn bool Atlas.reserve_regions(Atlas* this, int required)
{
	if (required <= this.region_capacity) return true;

	sz new_capacity = this.region_capacity;
	if (new_capacity == 0) new_capacity = 8;

	while (new_capacity < required)
	{
		sz next_capacity = new_capacity * 2;
		if (next_capacity < new_capacity) return false; // integer overflow
		new_capacity = next_capacity;
	}

	AtlasRegion* new_regions = mem::alloc_array(AtlasRegion, new_capacity);

	if (this.region_count > 0)
	{
		mem::copy(new_regions, this.regions, this.region_count * AtlasRegion::size);
	}

	if (this.regions) mem::free(this.regions);

	this.regions = new_regions;
	this.region_capacity = new_capacity;
	return true;
}

fn bool Atlas.add_region(Atlas* this, Image* img)
{
	if (img.width <= 0 || img.height <= 0) return true;

	uint opacity = 255 - (img.color & 0xFF);
    if (opacity == 0) return true;

	if (!this.reserve_regions(this.region_count + 1)) return false;

	int atlas_x;
	int atlas_y;

	if (!this.pack(img.width, img.height, &atlas_x, &atlas_y)) return false;

	this.clear_region(atlas_x, atlas_y, img.width, img.height);
	this.copy(img, atlas_x, atlas_y);
	this.fill_padding(img, atlas_x, atlas_y);

	AtlasRegion region = {
		.dst_x = img.x,
		.dst_y = img.y,
		.atlas_x = atlas_x,
		.atlas_y = atlas_y,
		.width = img.width,
		.height = img.height,
		.color = img.color,
	};

	this.regions[this.region_count++] = region;
	return true;
}

fn void Atlas.clear_region(Atlas* this, int x, int y, int width, int height)
{
	// Include the one-pixel gutter on every side.
	for (int row = 0; row < height + 2; row++)
	{
		char* dst = &this.data[(y - 1 + row) * this.pitch + (x - 1)];

		mem::set(dst, 0, (sz)width + 2);
	}
}

<*
 Make the atlas beeg
*>
fn bool Atlas.grow(Atlas* this)
{
	if (this.height < this.max_height)
    {
        return this.resize(
            this.width,
            this.height * 2
        );
    }

	if (this.width < this.max_width)
    {
        return this.resize(
            this.width * 2,
            this.height
        );
    }

	io::printfn("Maximum atlas size reached!");
    return false;
}

fn bool Atlas.resize(Atlas* this, int width, int height)
{
	if (width <= 0 || height <= 0) return false;
	if (width > this.max_width || height > this.max_height) return false;

	// No change
	if (width == this.width && height == this.height && this.data) return true;

	sz buffer_size = (sz)width * (sz)height;
    char* new_data = mem::alloc_array(char, buffer_size);
    if (!new_data) return false;

    if (this.data) mem::free(this.data);
	this.data = new_data;

    this.width = width;
    this.height = height;
    this.pitch = width;

    return true;
}

fn void Atlas.reset(Atlas* this)
{
	this.pack_x = 0;
	this.pack_y = 0;
	this.pack_row_height = 0;
	this.region_count = 0;
	this.used_width = 0;
    this.used_height = 0;
}

fn void Atlas.init(Atlas* this, int max_width, int max_height)
{
    this.width = 0;
    this.height = 0;
    this.pitch = 0;

	this.max_width = max_width;
	this.max_height = max_height;

	this.data = null;
    this.regions = null;

    this.region_count = 0;
    this.region_capacity = 0;

    this.reset();
}

fn void Atlas.destroy(Atlas* this)
{
	this.reset();

	if (this.data) mem::free(this.data);
    if (this.regions) mem::free(this.regions);

    this.data = null;
    this.regions = null;
	this.region_capacity = 0;
	this.width = 0;
    this.height = 0;
    this.pitch = 0;
}

<*
 Find the next power of two larger than the request to resize the atlas to
 @param value : `requested value`
 @param maximum : `maximum allowed value`
*>
fn int find_next_power_of_two(int value, int maximum) @local
{
	int result = 1;
    while (result < value)
    {
        if (result > maximum / 2) return 0;
        result *= 2;
    }

    return result;
}