// SPDX-License-Identifier: MPL-2.0

module mizuki::visualization;

const int CACHE_BLOCK_SHIFT = 10;
const int CACHE_BLOCK_SIZE  = 1 << CACHE_BLOCK_SHIFT;
const sz CACHE_MAX_BYTES = 64 * 1024 * 1024;

struct SpectrumCache
{
	bool is_initialized;
	SpectrumCacheBlock** macroblocks;
	sz block_count;
	sz macroblock_count;

	sz effective_array_len;
	int fft_size;
	int hop;
	int bin_count;
	bool is_stereo;
	double power_scale;

	sz cached_bytes;
	sz max_bytes;

	SpectrumCacheBlock* lru_head;
	SpectrumCacheBlock* lru_tail;
}

struct SpectrumCacheEntry
{
	float* power;
}

struct SpectrumCacheBlock
{
	SpectrumCacheEntry* entries;
	sz macroblock_index;

	SpectrumCacheBlock* lru_prev;
	SpectrumCacheBlock* lru_next;
}

fn void SpectrumCache.init(
	SpectrumCache* this,
	sz effective_array_len,
	int fft_size,
	int hop,
	int bin_count,
	bool is_stereo,
	double power_scale,
	sz max_bytes
)
{
	this.clear();

	this.effective_array_len = effective_array_len;
	this.fft_size = fft_size;
	this.hop = hop;
	this.bin_count = bin_count;
	this.is_stereo = is_stereo;
	this.power_scale = power_scale;
	this.max_bytes = max_bytes;

	this.block_count = (effective_array_len + hop - 1) / hop;
	this.macroblock_count = (this.block_count + CACHE_BLOCK_SIZE - 1) / CACHE_BLOCK_SIZE;

	if (this.macroblock_count == 0) return;

	this.macroblocks = mem::new_array(SpectrumCacheBlock*, this.macroblock_count);
	this.is_initialized = true;
}

fn void SpectrumCache.clear(SpectrumCache* this)
{
	if (this.macroblocks != null)
	{
		for (sz i = 0; i < this.macroblock_count; i++)
		{
			SpectrumCacheBlock* block = this.macroblocks[i];

			if (block == null) continue;

			if (block.entries != null)
			{
				for (int j = 0; j < CACHE_BLOCK_SIZE; j++)
				{
					if (block.entries[j].power != null)
					{
						mem::free(block.entries[j].power);
					}
				}

				mem::free(block.entries);
			}

			mem::free(block);
		}

		mem::free(this.macroblocks);
	}

	this.is_initialized = false;
	*this = {};
}

fn SpectrumCacheEntry* SpectrumCache.get_entry(SpectrumCache* this, long sample)
{
	if (sample < 0 || this.hop <= 0) return null;
	if ((sz)sample >= this.effective_array_len) return null;

	// Each entry represents one FFT window
	sz spectrum_index   = (sz)sample / (sz)this.hop;
	sz macroblock_index = spectrum_index >> CACHE_BLOCK_SHIFT;
	sz entry_index      = spectrum_index & (CACHE_BLOCK_SIZE - 1);
	if (macroblock_index >= this.macroblock_count) return null;

	SpectrumCacheBlock* block = this.macroblocks[macroblock_index];

	// Initialize the block on first access
	if (block == null)
	{
		sz allocation_size = SpectrumCacheBlock::size + SpectrumCacheEntry::size * CACHE_BLOCK_SIZE;
		this.make_room(allocation_size, null);

		block = mem::new_array(SpectrumCacheBlock, 1);
		block.entries = mem::new_array(SpectrumCacheEntry, CACHE_BLOCK_SIZE);
		block.macroblock_index = macroblock_index;

		this.macroblocks[macroblock_index] = block;
		this.cached_bytes += allocation_size;

		this.lru_push_front(block);
	}
	else
	{
		this.lru_touch(block);
	}

	return &block.entries[entry_index];
}

fn void SpectrumCache.lru_remove(SpectrumCache* this, SpectrumCacheBlock* block)
{
	if (block.lru_prev != null)
	{
		block.lru_prev.lru_next = block.lru_next;
	}
	else
	{
		this.lru_head = block.lru_next;
	}

	if (block.lru_next != null)
	{
		block.lru_next.lru_prev = block.lru_prev;
	}
	else
	{
		this.lru_tail = block.lru_prev;
	}

	block.lru_prev = null;
	block.lru_next = null;
}

fn void SpectrumCache.lru_push_front(SpectrumCache* this, SpectrumCacheBlock* block)
{
	block.lru_prev = null;
	block.lru_next = this.lru_head;

	if (this.lru_head != null)
	{
		this.lru_head.lru_prev = block;
	}
	else
	{
		this.lru_tail = block;
	}

	this.lru_head = block;
}

fn void SpectrumCache.lru_touch(SpectrumCache* this, SpectrumCacheBlock* block)
{
	if (this.lru_head == block) return;

	this.lru_remove(block);
	this.lru_push_front(block);
}

fn void SpectrumCache.evict(SpectrumCache* this, SpectrumCacheBlock* block)
{
	this.lru_remove(block);
	this.macroblocks[block.macroblock_index] = null;

	sz block_bytes = SpectrumCacheBlock::size + SpectrumCacheEntry::size * CACHE_BLOCK_SIZE;

	for (sz i = 0; i < CACHE_BLOCK_SIZE; i++)
	{
		if (block.entries[i].power != null)
		{
			mem::free(block.entries[i].power);
			block_bytes += float::size * this.bin_count;
		}
	}

	mem::free(block.entries);
	mem::free(block);

	this.cached_bytes -= block_bytes;
}

fn void SpectrumCache.make_room(SpectrumCache* this, sz additional_bytes, SpectrumCacheBlock* witness)
{
	while (this.cached_bytes + additional_bytes > this.max_bytes)
	{
		SpectrumCacheBlock* victim = this.lru_tail;
		if (victim == witness) break;
		if (victim == null) break;

		this.evict(victim);
	}
}