. /lib/functions/xiaomi-dualboot.sh

# Flash the slot that is not running, then let U-Boot try it once. The
# running system stays untouched as the fallback, unless sysupgrade -s
# (UPGRADE_OPT_USE_CURR_PART) explicitly asks to rewrite the current slot.
xiaomi_dualboot_do_upgrade() {
	local slot target_slot

	slot=$(xiaomi_dualboot_slot) || {
		v "Unable to determine the running slot from /proc/cmdline"
		nand_do_upgrade_failed
		return 1
	}

	if [ -n "$UPGRADE_OPT_USE_CURR_PART" ]; then
		target_slot=$slot
	else
		target_slot=$((1 - slot))
	fi

	if [ "$target_slot" = 0 ]; then
		CI_UBIPART="rootfs"
	else
		CI_UBIPART="rootfs_1"
	fi
	v "Running from slot $slot, flashing $CI_UBIPART"

	# A slot that still carries stock firmware has an extra ubi_rootfs
	# volume. Drop it so kernel/rootfs get volume IDs 0/1 (the DTS boots
	# /dev/ubiblock0_1) and leave room for rootfs_data.
	remove_oem_ubi_volume ubi_rootfs
	remove_oem_ubi_volume wifi_fw
	remove_oem_ubi_volume bt_fw

	nand_do_flash_file "$1" || {
		nand_do_upgrade_failed
		return 1
	}

	# Only switch slots once the new one has been written completely.
	if [ -n "$UPGRADE_OPT_USE_CURR_PART" ]; then
		xiaomi_dualboot_setenv \
			"flag_try_sys1_failed 0" \
			"flag_try_sys2_failed 0" \
			"flag_last_success $slot" \
			"flag_boot_success 1" \
			"flag_ota_reboot 0" || {
			nand_do_upgrade_failed
			return 1
		}
	else
		xiaomi_dualboot_setenv \
			"flag_try_sys1_failed 0" \
			"flag_try_sys2_failed 0" \
			"flag_last_success $slot" \
			"flag_boot_success" \
			"flag_ota_reboot 1" || {
			nand_do_upgrade_failed
			return 1
		}
	fi

	nand_do_upgrade_success
}
