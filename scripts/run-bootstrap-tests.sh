#!/bin/bash
# Bootstrap Test Suite Runner
# Runs comprehensive bootstrap tests across all supported configurations
#
# Usage: run-bootstrap-tests.sh [test_suite]
#
# Copyright (C) 2024 FMI/OS Project

POSIXLY_CORRECT='No bashing shell'

# Function to display usage
usage() {
	echo "Usage: $0 [test_suite]"
	echo ""
	echo "Test Suites:"
	echo "  all        - Run all bootstrap tests (default)"
	echo "  x86_64     - Run x86_64-specific tests only"
	echo "  uefi       - Run UEFI-specific tests only"
	echo "  memory     - Run memory detection tests only"
	echo "  cmdline    - Run command line parameter tests only"
	echo "  quick      - Run quick smoke tests only"
	echo ""
	echo "Examples:"
	echo "  $0"
	echo "  $0 x86_64"
	echo "  $0 uefi"
	exit 1
}

TEST_SUITE="${1:-all}"

# Validate test suite
case "$TEST_SUITE" in
	all|x86_64|uefi|memory|cmdline|quick)
		;;
	*)
		echo "ERROR: Invalid test suite '$TEST_SUITE'"
		usage
		;;
esac

echo "Bootstrap Test Suite Runner"
echo "=========================="
echo "Test Suite: $TEST_SUITE"
echo ""

# Check if required files exist
if ! test -f fmios.iso; then
	echo "ERROR: fmios.iso not found"
	echo "Run 'make fmios.iso' first"
	exit 1
fi

# Test runner script
BOOTSTRAP_TEST_SCRIPT="$(dirname "$0")/qemu-bootstrap-test.sh"
if ! test -f "$BOOTSTRAP_TEST_SCRIPT"; then
	echo "ERROR: Bootstrap test script not found: $BOOTSTRAP_TEST_SCRIPT"
	exit 1
fi

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0
FAILED_TESTS=""

# Function to run a test and track results
run_test() {
	local test_name="$1"
	local arch="$2"
	local memory="$3"
	local cores="$4"
	local test_type="$5"

	echo "Running test: $test_name"
	echo "  Architecture: $arch, Memory: ${memory}MB, Cores: $cores, Type: $test_type"

	TESTS_RUN=$((TESTS_RUN + 1))

	if "$BOOTSTRAP_TEST_SCRIPT" "$arch" "$memory" "$cores" "$test_type"; then
		echo "  ✓ PASSED: $test_name"
		TESTS_PASSED=$((TESTS_PASSED + 1))
	else
		echo "  ✗ FAILED: $test_name"
		TESTS_FAILED=$((TESTS_FAILED + 1))
		FAILED_TESTS="$FAILED_TESTS\n  - $test_name ($arch, ${memory}MB, ${cores} cores, $test_type)"
	fi
	echo ""
}

# Function to check if QEMU architecture is available
check_qemu_arch() {
	local arch="$1"
	local qemu_cmd=""

	case "$arch" in
		x86_64) qemu_cmd="qemu-system-x86_64" ;;
		arm64) qemu_cmd="qemu-system-aarch64" ;;
		riscv64) qemu_cmd="qemu-system-riscv64" ;;
	esac

	if command -v "$qemu_cmd" >/dev/null 2>&1; then
		return 0
	else
		echo "WARNING: $qemu_cmd not available, skipping $arch tests"
		return 1
	fi
}

# Function to check if UEFI firmware is available
check_uefi_support() {
	if test -f /usr/share/OVMF/OVMF_CODE_4M.fd || test -f /usr/share/qemu/OVMF.fd; then
		return 0
	else
		echo "WARNING: OVMF firmware not available, skipping UEFI tests"
		return 1
	fi
}

echo "Starting bootstrap tests..."
echo ""

# Quick smoke tests
if test "$TEST_SUITE" = "all" || test "$TEST_SUITE" = "quick"; then
	echo "=== Quick Smoke Tests ==="

	if check_qemu_arch x86_64; then
		run_test "x86_64 Basic Boot" "x86_64" "256" "1" "bios"
	fi

	echo ""
fi

# x86_64 comprehensive tests
if test "$TEST_SUITE" = "all" || test "$TEST_SUITE" = "x86_64"; then
	echo "=== x86_64 Comprehensive Tests ==="

	if check_qemu_arch x86_64; then
		# Basic BIOS tests
		run_test "x86_64 BIOS 128MB Single Core" "x86_64" "128" "1" "bios"
		run_test "x86_64 BIOS 256MB Single Core" "x86_64" "256" "1" "bios"
		run_test "x86_64 BIOS 512MB Dual Core" "x86_64" "512" "2" "bios"
		run_test "x86_64 BIOS 1GB Quad Core" "x86_64" "1024" "4" "bios"
	fi

	echo ""
fi

# UEFI tests
if test "$TEST_SUITE" = "all" || test "$TEST_SUITE" = "uefi"; then
	echo "=== UEFI Tests ==="

	if check_qemu_arch x86_64 && check_uefi_support; then
		run_test "x86_64 UEFI 128MB Single Core" "x86_64" "128" "1" "uefi"
		run_test "x86_64 UEFI 256MB Single Core" "x86_64" "256" "1" "uefi"
		run_test "x86_64 UEFI 512MB Dual Core" "x86_64" "512" "2" "uefi"
	fi

	# ARM64 UEFI tests (if available)
	if check_qemu_arch arm64; then
		echo "NOTE: ARM64 UEFI tests require ARM64 bootstrap implementation (Task 5)"
		# run_test "ARM64 UEFI 256MB Single Core" "arm64" "256" "1" "uefi"
		# run_test "ARM64 UEFI 512MB Dual Core" "arm64" "512" "2" "uefi"
	fi

	# RISC-V UEFI tests (if available)
	if check_qemu_arch riscv64; then
		echo "NOTE: RISC-V UEFI tests require RISC-V bootstrap implementation (Task 6)"
		# run_test "RISC-V UEFI 256MB Single Core" "riscv64" "256" "1" "uefi"
		# run_test "RISC-V UEFI 512MB Dual Core" "riscv64" "512" "2" "uefi"
	fi

	echo ""
fi

# Memory detection tests
if test "$TEST_SUITE" = "all" || test "$TEST_SUITE" = "memory"; then
	echo "=== Memory Detection Tests ==="

	if check_qemu_arch x86_64; then
		# Test various memory configurations
		run_test "Memory Detection 64MB" "x86_64" "64" "1" "bios"
		run_test "Memory Detection 128MB" "x86_64" "128" "1" "bios"
		run_test "Memory Detection 256MB" "x86_64" "256" "1" "bios"
		run_test "Memory Detection 512MB" "x86_64" "512" "1" "bios"
		run_test "Memory Detection 1GB" "x86_64" "1024" "1" "bios"

		# UEFI memory detection (if available)
		if check_uefi_support; then
			run_test "UEFI Memory Detection 128MB" "x86_64" "128" "1" "uefi"
			run_test "UEFI Memory Detection 256MB" "x86_64" "256" "1" "uefi"
			run_test "UEFI Memory Detection 512MB" "x86_64" "512" "1" "uefi"
		fi
	fi

	echo ""
fi

# Command line parameter tests
if test "$TEST_SUITE" = "all" || test "$TEST_SUITE" = "cmdline"; then
	echo "=== Command Line Parameter Tests ==="

	# Check if command line ISO exists
	if test -f grub-cmdline.cfg; then
		echo "Building command line test ISO..."
		if make fmios-cmdline.iso >/dev/null 2>&1; then
			if check_qemu_arch x86_64; then
				run_test "Command Line Parameters BIOS" "x86_64" "256" "1" "cmdline"

				if check_uefi_support; then
					run_test "Command Line Parameters UEFI" "x86_64" "256" "1" "cmdline"
				fi
			fi
		else
			echo "WARNING: Failed to build command line test ISO"
		fi
	else
		echo "WARNING: grub-cmdline.cfg not found, skipping command line tests"
		echo "Run 'make grub-cmdline.cfg' first"
	fi

	echo ""
fi

# Display results
echo "=== Test Results ==="
echo "Tests Run: $TESTS_RUN"
echo "Tests Passed: $TESTS_PASSED"
echo "Tests Failed: $TESTS_FAILED"

if test $TESTS_FAILED -gt 0; then
	echo ""
	echo "Failed Tests:"
	echo -e "$FAILED_TESTS"
	echo ""
	echo "OVERALL RESULT: FAILED"
	exit 1
else
	echo ""
	echo "OVERALL RESULT: PASSED"
	exit 0
fi
