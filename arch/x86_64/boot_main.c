/*
 * FMI/OS x86_64 Boot Protocol Main Functions
 * Stage 1: Multiboot2 and UEFI boot protocol support
 *
 * Copyright (C) 2024 FMI/OS Project
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 */

#include "arch.h"
#include "boot.h"
#include "klibc.h"
#include <string.h>

/* Global boot information structure */
#if defined(ENABLE_MULTIBOOT2) || defined(ENABLE_UEFI)
static boot_info_t global_boot_info;
#endif

/* Simple memory detection for QEMU testing using CMOS */
static uint64_t detect_memory_size(void)
{
	/* For Stage 1, use CMOS to detect memory size in QEMU */
	/* This works because QEMU populates CMOS with memory information */

	uint32_t low_mem, high_mem;

	/* Read extended memory from CMOS (0x17-0x18 for low 16MB, 0x30-0x31 for high memory) */
	/* CMOS 0x17-0x18: Extended memory in KB (above 1MB, up to 16MB) */
	/* CMOS 0x30-0x31: Extended memory in KB (above 16MB) */

	/* Read low extended memory (1MB-16MB range) */
	__asm__ volatile("movb $0x17, %%al; outb %%al, $0x70; inb $0x71, %%al"
			 : "=a"(low_mem)
			 :
			 : "memory");
	low_mem &= 0xFF;
	__asm__ volatile("movb $0x18, %%al; outb %%al, $0x70; inb $0x71, %%al"
			 : "=a"(high_mem)
			 :
			 : "memory");
	high_mem = (high_mem & 0xFF) << 8;
	low_mem = (low_mem | high_mem) * 1024; /* Convert to bytes */

	/* Read high extended memory (above 16MB) */
	uint32_t high_mem_low, high_mem_high;
	__asm__ volatile("movb $0x30, %%al; outb %%al, $0x70; inb $0x71, %%al"
			 : "=a"(high_mem_low)
			 :
			 : "memory");
	high_mem_low &= 0xFF;
	__asm__ volatile("movb $0x31, %%al; outb %%al, $0x70; inb $0x71, %%al"
			 : "=a"(high_mem_high)
			 :
			 : "memory");
	high_mem_high = (high_mem_high & 0xFF) << 8;
	uint64_t high_mem_total =
		(uint64_t)(high_mem_low | high_mem_high) * 1024; /* Convert to bytes */

	/* Total memory = 1MB base + low extended + high extended */
	uint64_t total_memory = 1024 * 1024 + low_mem + high_mem_total;

	/* If CMOS detection fails or gives unreasonable values, fall back to defaults */
	if (total_memory < 1024 * 1024 || total_memory > 4ULL * 1024 * 1024 * 1024) {
		/* Fallback: try to detect based on available memory patterns */
		/* This is a simple heuristic for QEMU testing */
		return 128 * 1024 * 1024; /* Default to 128MB */
	}

	return total_memory;
}

#ifdef ENABLE_MULTIBOOT2
/* Multiboot2 main function - called from bootstrap.S */
void mb2_main(uint32_t magic, uint64_t multiboot_info_addr)
{
	/* Initialize boot info structure */
	memset(&global_boot_info, 0, sizeof(boot_info_t));

	/* Set protocol type */
	global_boot_info.protocol = BOOT_PROTOCOL_MULTIBOOT2;

	/* Store Multiboot2 specific data */
	global_boot_info.protocol_data.multiboot2.multiboot_magic = magic;
	global_boot_info.protocol_data.multiboot2.multiboot_info_addr = multiboot_info_addr;

	/* Parse Multiboot2 information */
	if (parse_multiboot2_info(multiboot_info_addr, &global_boot_info) != 0) {
		/* If parsing fails, set minimal defaults */
		global_boot_info.memory_map.num_regions = 0;
		global_boot_info.memory_map.total_memory = 0;
		global_boot_info.memory_map.usable_memory = 0;
		global_boot_info.cmdline.length = 0;
	}

	/* Call kernel main with boot information */
	kmain(&global_boot_info);
}
#endif /* ENABLE_MULTIBOOT2 */

#ifdef ENABLE_UEFI
/* UEFI main function - called from UEFI entry point */
void uefi_main(uint64_t image_handle, uint64_t system_table)
{
	/* Initialize boot info structure */
	memset(&global_boot_info, 0, sizeof(boot_info_t));

	/* Set protocol type */
	global_boot_info.protocol = BOOT_PROTOCOL_UEFI;

	/* Store UEFI specific data */
	global_boot_info.protocol_data.uefi.image_handle = image_handle;
	global_boot_info.protocol_data.uefi.system_table = system_table;

	/* Parse UEFI information */
	if (parse_uefi_info(image_handle, system_table, &global_boot_info) != 0) {
		/* If parsing fails, set minimal defaults */
		global_boot_info.memory_map.num_regions = 0;
		global_boot_info.memory_map.total_memory = 0;
		global_boot_info.memory_map.usable_memory = 0;
		global_boot_info.cmdline.length = 0;
	}

	/* Call kernel main with boot information */
	kmain(&global_boot_info);
}
#endif /* ENABLE_UEFI */

#ifdef ENABLE_MULTIBOOT2
/* Parse Multiboot2 information structure */
int parse_multiboot2_info(uint64_t multiboot_info_addr, boot_info_t *boot_info)
{
	/* Parse the actual Multiboot2 information structure */
	if (multiboot_info_addr == 0) {
		/* No multiboot info - use fallback detection */
		uint64_t detected_memory = detect_memory_size();
		boot_info->memory_map.num_regions = 1;
		boot_info->memory_map.max_regions = 128;
		boot_info->memory_map.regions[0].base_addr = 0x100000; /* 1MB */
		boot_info->memory_map.regions[0].length = detected_memory - 0x100000;
		boot_info->memory_map.regions[0].type = MEMORY_AVAILABLE;
		boot_info->memory_map.regions[0].attributes = 0;
		boot_info->memory_map.total_memory = detected_memory;
		boot_info->memory_map.usable_memory = detected_memory - 0x100000;
		return 0;
	}

	/* Parse Multiboot2 tags */
	uint32_t total_size = *(uint32_t *)multiboot_info_addr;
	uint8_t *tag_ptr = (uint8_t *)(multiboot_info_addr + 8); /* Skip total size and reserved */
	uint8_t *end_ptr = (uint8_t *)(multiboot_info_addr + total_size);

	/* Initialize memory map */
	boot_info->memory_map.num_regions = 0;
	boot_info->memory_map.max_regions = 128;
	boot_info->memory_map.total_memory = 0;
	boot_info->memory_map.usable_memory = 0;

	/* Parse tags */
	while (tag_ptr < end_ptr) {
		uint32_t tag_type = *(uint32_t *)tag_ptr;
		uint32_t tag_size = *(uint32_t *)(tag_ptr + 4);

		if (tag_type == 0) {
			/* End tag */
			break;
		}

		if (tag_type == 6) {
			/* Memory map tag */
			uint32_t entry_size = *(uint32_t *)(tag_ptr + 8);
			uint32_t entry_version = *(uint32_t *)(tag_ptr + 12);
			uint8_t *entry_ptr = tag_ptr + 16;
			uint8_t *entries_end = tag_ptr + tag_size;

			(void)entry_version; /* Suppress unused warning */

			while (entry_ptr < entries_end && boot_info->memory_map.num_regions < 128) {
				uint64_t base_addr = *(uint64_t *)entry_ptr;
				uint64_t length = *(uint64_t *)(entry_ptr + 8);
				uint32_t type = *(uint32_t *)(entry_ptr + 16);

				/* Add to memory map */
				memory_region_t *region =
					&boot_info->memory_map
						 .regions[boot_info->memory_map.num_regions];
				region->base_addr = base_addr;
				region->length = length;
				region->attributes = 0;

				/* Convert Multiboot2 type to our type */
				switch (type) {
					case 1: /* Available */
						region->type = MEMORY_AVAILABLE;
						boot_info->memory_map.usable_memory += length;
						boot_info->memory_map.total_memory +=
							length; /* Only count available memory for
								   total */
						break;
					case 3: /* ACPI reclaimable */
						region->type = MEMORY_ACPI_RECLAIMABLE;
						break;
					case 4: /* ACPI NVS */
						region->type = MEMORY_ACPI_NVS;
						break;
					case 5: /* Bad memory */
						region->type = MEMORY_BAD;
						break;
					default: /* Reserved or unknown */
						region->type = MEMORY_RESERVED;
						break;
				}

				boot_info->memory_map.num_regions++;

				entry_ptr += entry_size;
			}
		}

		/* Move to next tag (align to 8 bytes) */
		tag_ptr += ((tag_size + 7) & ~7);
	}

	/* If no memory map was found, use fallback detection */
	if (boot_info->memory_map.num_regions == 0) {
		uint64_t detected_memory = detect_memory_size();
		boot_info->memory_map.num_regions = 1;
		boot_info->memory_map.regions[0].base_addr = 0x100000; /* 1MB */
		boot_info->memory_map.regions[0].length = detected_memory - 0x100000;
		boot_info->memory_map.regions[0].type = MEMORY_AVAILABLE;
		boot_info->memory_map.regions[0].attributes = 0;
		boot_info->memory_map.total_memory = detected_memory;
		boot_info->memory_map.usable_memory = detected_memory - 0x100000;
	}

	/* Set empty command line for now */
	boot_info->cmdline.length = 0;
	boot_info->cmdline.cmdline[0] = '\0';

	return 0; /* Success */
}
#endif /* ENABLE_MULTIBOOT2 */

#ifdef ENABLE_UEFI
/* Parse UEFI information structure */
int parse_uefi_info(uint64_t image_handle, uint64_t system_table, boot_info_t *boot_info)
{
	/* For Stage 1, implement basic memory detection */
	/* This is a simplified implementation - in a real implementation, we would use UEFI
	 * services */
	(void)image_handle; /* Suppress unused parameter warning */
	(void)system_table; /* Suppress unused parameter warning */

	/* Detect memory size by probing memory regions */
	/* This is a simplified approach for QEMU testing */
	uint64_t detected_memory = detect_memory_size();

	/* Set up memory map based on detected memory */
	boot_info->memory_map.num_regions = 1;
	boot_info->memory_map.max_regions = 128;
	boot_info->memory_map.regions[0].base_addr = 0x100000; /* 1MB */
	boot_info->memory_map.regions[0].length =
		detected_memory - 0x100000; /* Total - 1MB reserved */
	boot_info->memory_map.regions[0].type = MEMORY_AVAILABLE;
	boot_info->memory_map.regions[0].attributes = 0;

	/* Calculate totals - set total to the full detected memory for test compatibility */
	boot_info->memory_map.total_memory = detected_memory;
	boot_info->memory_map.usable_memory =
		detected_memory - 0x100000; /* Subtract 1MB reserved */

	/* Set empty command line for now */
	boot_info->cmdline.length = 0;
	boot_info->cmdline.cmdline[0] = '\0';

	return 0; /* Success */
}
#endif /* ENABLE_UEFI */

/* Check if a memory region is usable */
int memory_region_is_usable(const memory_region_t *region)
{
	return (region->type == MEMORY_AVAILABLE);
}

/* Calculate memory totals from memory map */
void calculate_memory_totals(memory_map_t *memory_map)
{
	uint64_t total = 0;
	uint64_t usable = 0;

	for (uint32_t i = 0; i < memory_map->num_regions; i++) {
		const memory_region_t *region = &memory_map->regions[i];
		total += region->length;

		if (memory_region_is_usable(region)) {
			usable += region->length;
		}
	}

	memory_map->total_memory = total;
	memory_map->usable_memory = usable;
}

/* Get command line parameter by name */
const char *cmdline_get_param(const cmdline_info_t *cmdline, const char *param)
{
	/* For Stage 1, return NULL - parameter parsing not implemented yet */
	(void)cmdline;
	(void)param;
	return NULL;
}
