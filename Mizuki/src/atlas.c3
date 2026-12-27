// SPDX-License-Identifier: MPL-2.0

module mizuki;

import c::libass;

fn bool Atlas.pack(Atlas* this, int width, int height, int* out_x, int* out_y)
{
	// Reserve a 1-pixel gutter on all sides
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

	if (h > this.pack_row_height) this.pack_row_height = h;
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
	uint opacity = 255 - (img.color & 0xFF);
    if (opacity == 0) return true;

	int atlas_x;
	int atlas_y;

	if (!this.pack(img.width, img.height, &atlas_x, &atlas_y)) return false;
	if (!this.reserve_regions(this.region_count + 1)) return false;

	this.clear_region(atlas_x, atlas_y, img.width, img.height);
	this.copy(img, atlas_x, atlas_y);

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

fn void Atlas.reset(Atlas* this)
{
	this.pack_x = 0;
	this.pack_y = 0;
	this.pack_row_height = 0;
	this.region_count = 0;
}

fn bool Atlas.init(Atlas* this, int width, int height)
{
    this.width = width;
    this.height = height;
    this.pitch = width;

    sz buffer_size = (sz)width * (sz)height;

    this.data = mem::alloc_array(char, buffer_size);
    if (!this.data) return false;

    this.regions = null;
    this.region_count = 0;
    this.region_capacity = 0;

    this.reset();
    return true;
}

fn void Atlas.destroy(Atlas* this)
{
	this.reset();

	mem::free(this.data);
    mem::free(this.regions);

    this.data = null;
    this.regions = null;
	this.region_capacity = 0;
}