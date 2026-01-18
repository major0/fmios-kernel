#!/bin/bash
# QEMU Bootstrap Test Runner with Automated Validation
# Runs QEMU smoke tests and validates output using validation scripts
#
# Usage: qemu-bootstrap-test.sh <arch> <memory_mb> <cpu_cores> [test_type]
#
# Copyright (C) 2024 FMI/OS Project

POSIXLY_CORRECT='No bashing shell'

# Function to display usage
usage() {
	echo "Usage: $0 <arch> <memory_mb> <cpu_cores> [test_type]"
	echo ""
	echo "Arguments:"
	echo "  arch        - Target architecture (x86_64, arm64, riscv64)"
	echo "  memory_mb   - Memory size in MB"
	echo "  cpu_cores   - Number of CPU cores"
	echo "  test_type   - Test type (bios, uefi, cmdline) [default: bios]"
	echo ""
	echo "Examples:"
	echo "  $0 x86_64 512 2"
	echo "  $0 x86_64 256 1 uefi"
	echo "  $0 arm64 512 2 uefi"
	exit 1
}

# Check arguments
if test $# -lt 3; then
	echo "ERROR: Insufficient arguments"
	usage
fi

ARCH="$1"
MEMORY_MB="$2"
CPU_CORES="$3"
TEST_TYPE="${4:-bios}"

# Validate architecture
case "$ARCH" in
	x86_64|arm64|riscv64)
		;;
	*)
		echo "ERROR: Unsupported architecture '$ARCH'"
		usage
		;;
esac

# Validate test type
case "$TEST_TYPE" in
	bios|uefi|cmdline)
		;;
	*)
		echo "ERROR: Invalid test type '$TEST_TYPE'. Must be bios, uefi, or cmdline"
		usage
		;;
esac

echo "Running QEMU bootstrap test..."
echo "Architecture: $ARCH"
echo "Memory: ${MEMORY_MB}MB"
echo "CPU Cores: $CPU_CORES"
echo "Test Type: $TEST_TYPE"
echo ""

# Set up file paths
LOG_FILE="bootstrap_${ARCH}_${MEMORY_MB}mb_${CPU_CORES}cpu_${TEST_TYPE}.log"
ISO_FILE="fmios.iso"
CMDLINE_ISO="fmios-cmdline.iso"

# Clean up previous log files
rm -f "$LOG_FILE"

# Check if required files exist
if test "$TEST_TYPE" = "cmdline"; then
	if ! test -f "$CMDLINE_ISO"; then
		echo "ERROR: Command line test ISO '$CMDLINE_ISO' not found"
		echo "Run 'make grub-cmdline.cfg && make fmios-cmdline.iso' first"
		exit 1
	fi
	ISO_TO_USE="$CMDLINE_ISO"
else
	if ! test -f "$ISO_FILE"; then
		echo "ERROR: ISO file '$ISO_FILE' not found"
		echo "Run 'make fmios.iso' first"
		exit 1
	fi
	ISO_TO_USE="$ISO_FILE"
fi

# Architecture-specific QEMU commands
case "$ARCH" in
	x86_64)
		QEMU_CMD="qemu-system-x86_64"
		QEMU_MACHINE="-machine pc"
		if test "$TEST_TYPE" = "uefi"; then
			# Check for OVMF firmware
			if test -f /usr/share/OVMF/OVMF_CODE_4M.fd && test -f /usr/share/OVMF/OVMF_VARS_4M.fd; then
				echo "Using OVMF 4M firmware for UEFI test..."
				cp /usr/share/OVMF/OVMF_VARS_4M.fd "/tmp/OVMF_VARS_4M_$$.fd"
				QEMU_MACHINE="-machine q35"
				QEMU_FIRMWARE="-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
				-drive if=pflash,format=raw,file=/tmp/OVMF_VARS_4M_$$.fd"
				CLEANUP_FIRMWARE="/tmp/OVMF_VARS_4M_$$.fd"
			elif test -f /usr/share/qemu/OVMF.fd; then
				echo "Using legacy OVMF firmware for UEFI test..."
				QEMU_MACHINE="-machine q35"
				QEMU_FIRMWARE="-bios /usr/share/qemu/OVMF.fd"
				CLEANUP_FIRMWARE=""
			else
				echo "ERROR: OVMF firmware not found for UEFI testing"
				echo "Install ovmf package for UEFI support"
				exit 1
			fi
		else
			QEMU_FIRMWARE=""
			CLEANUP_FIRMWARE=""
		fi
		;;
	arm64)
		QEMU_CMD="qemu-system-aarch64"
		QEMU_MACHINE="-machine virt -cpu cortex-a57"
		if test "$TEST_TYPE" = "uefi"; then
			# ARM64 UEFI firmware (if available)
			if test -f /usr/share/qemu-efi-aarch64/QEMU_EFI.fd; then
				QEMU_FIRMWARE="-bios /usr/share/qemu-efi-aarch64/QEMU_EFI.fd"
			else
				echo "WARNING: ARM64 UEFI firmware not found, using default"
				QEMU_FIRMWARE=""
			fi
		else
			QEMU_FIRMWARE=""
		fi
		CLEANUP_FIRMWARE=""
		;;
	riscv64)
		QEMU_CMD="qemu-system-riscv64"
		QEMU_MACHINE="-machine virt -cpu rv64"
		if test "$TEST_TYPE" = "uefi"; then
			# RISC-V UEFI firmware (if available)
			echo "WARNING: RISC-V UEFI support may be limited"
		fi
		QEMU_FIRMWARE=""
		CLEANUP_FIRMWARE=""
		;;
esac

# Check if QEMU is available
if ! command -v "$QEMU_CMD" >/dev/null 2>&1; then
	echo "ERROR: $QEMU_CMD not found"
	echo "Install QEMU for $ARCH architecture support"
	exit 1
fi

# Build QEMU command
QEMU_FULL_CMD="$QEMU_CMD $QEMU_MACHINE -m ${MEMORY_MB}M -smp $CPU_CORES $QEMU_FIRMWARE \
	-cdrom $ISO_TO_USE -serial file:$LOG_FILE -display none -no-reboot"

echo "Running QEMU command:"
echo "$QEMU_FULL_CMD"
echo ""

# Run QEMU with timeout
QEMU_TIMEOUT=15
echo "Starting QEMU (timeout: ${QEMU_TIMEOUT}s)..."
timeout "${QEMU_TIMEOUT}s" $QEMU_FULL_CMD || true

# Clean up firmware files
if test -n "$CLEANUP_FIRMWARE" && test -f "$CLEANUP_FIRMWARE"; then
	rm -f "$CLEANUP_FIRMWARE"
fi

# Check if log file was created
if ! test -f "$LOG_FILE"; then
	echo "ERROR: No output log file created"
	echo "QEMU may have failed to start or produce output"
	exit 1
fi

echo "QEMU execution completed. Log file: $LOG_FILE"
echo ""

# Validate the output using the validation script
VALIDATION_SCRIPT="$(dirname "$0")/validate-bootstrap-output.sh"
if ! test -f "$VALIDATION_SCRIPT"; then
	echo "ERROR: Validation script not found: $VALIDATION_SCRIPT"
	exit 1
fi

echo "Validating output..."
EXPECTED_CMDLINE=""
if test "$TEST_TYPE" = "cmdline"; then
	EXPECTED_CMDLINE="console=ttyS0,115200 debug=1 test=uefi"
fi

if "$VALIDATION_SCRIPT" "$LOG_FILE" "$ARCH" "$MEMORY_MB" "$CPU_CORES" "$EXPECTED_CMDLINE"; then
	echo ""
	echo "SUCCESS: Bootstrap test passed for $ARCH"
	rm -f "$LOG_FILE"
	exit 0
else
	echo ""
	echo "FAILURE: Bootstrap test failed for $ARCH"
	echo "Log file preserved: $LOG_FILE"
	exit 1
fi
