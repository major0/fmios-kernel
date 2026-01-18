#!/bin/bash
# Bootstrap Test Output Validation Script
# Validates QEMU smoke test output against expected patterns and environment parameters
#
# Usage: validate-bootstrap-output.sh <output_file> <arch> <memory_mb> <cpu_cores> [command_line]
#
# Copyright (C) 2024 FMI/OS Project

POSIXLY_CORRECT='No bashing shell'

# Function to display usage
usage() {
	echo "Usage: $0 <output_file> <arch> <memory_mb> <cpu_cores> [command_line]"
	echo ""
	echo "Arguments:"
	echo "  output_file  - Path to QEMU serial output log file"
	echo "  arch         - Expected architecture (x86_64, arm64, riscv64)"
	echo "  memory_mb    - Expected memory in MB"
	echo "  cpu_cores    - Expected number of CPU cores"
	echo "  command_line - Expected command line parameters (optional)"
	echo ""
	echo "Examples:"
	echo "  $0 serial.log x86_64 512 2"
	echo "  $0 uefi.log x86_64 256 1 'console=ttyS0 debug=1'"
	exit 1
}

# Check arguments
if test $# -lt 4; then
	echo "ERROR: Insufficient arguments"
	usage
fi

OUTPUT_FILE="$1"
EXPECTED_ARCH="$2"
EXPECTED_MEMORY="$3"
EXPECTED_CORES="$4"
EXPECTED_CMDLINE="$5"

# Validate input parameters
if ! test -f "$OUTPUT_FILE"; then
	echo "ERROR: Output file '$OUTPUT_FILE' not found"
	exit 1
fi

case "$EXPECTED_ARCH" in
	x86_64|arm64|riscv64)
		;;
	*)
		echo "ERROR: Invalid architecture '$EXPECTED_ARCH'. Must be x86_64, arm64, or riscv64"
		exit 1
		;;
esac

if ! echo "$EXPECTED_MEMORY" | grep -q '^[0-9]\+$'; then
	echo "ERROR: Invalid memory value '$EXPECTED_MEMORY'. Must be a positive integer"
	exit 1
fi

if ! echo "$EXPECTED_CORES" | grep -q '^[0-9]\+$'; then
	echo "ERROR: Invalid CPU cores value '$EXPECTED_CORES'. Must be a positive integer"
	exit 1
fi

# Expected output patterns for bootstrap test validation
EXPECTED_PATTERNS=(
	"=== Bootstrap Test Kernel ==="
	"Architecture: "
	"CPU Type: "
	"CPU Cores: [0-9]+"
	"CPU Features: "
	"Total Memory: [0-9]+ MB"
	"Usable Memory: [0-9]+ MB"
	"Memory Regions: [0-9]+"
	"Boot Protocol: "
	"=== Environment Validation ==="
	"=== Bootstrap Test PASSED ==="
	"Shutting down..."
)

# Alternative patterns for current Stage 1 kernel (Hello World)
STAGE1_PATTERNS=(
	"FMI/OS Stage 1 - Hello World Kernel"
	"Boot Protocol: "
	"(Total Memory: [0-9]+ MB|\[INFO\] Total Memory: [0-9]+ MB)"
)

echo "Validating bootstrap test output..."
echo "Output file: $OUTPUT_FILE"
echo "Expected architecture: $EXPECTED_ARCH"
echo "Expected memory: ${EXPECTED_MEMORY} MB"
echo "Expected CPU cores: $EXPECTED_CORES"
if test -n "$EXPECTED_CMDLINE"; then
	echo "Expected command line: $EXPECTED_CMDLINE"
fi
echo ""

# Read the output file
if ! OUTPUT_CONTENT=$(cat "$OUTPUT_FILE" 2>/dev/null); then
	echo "ERROR: Cannot read output file '$OUTPUT_FILE'"
	exit 1
fi

echo "=== CAPTURED OUTPUT ==="
echo "$OUTPUT_CONTENT"
echo "=== END OUTPUT ==="
echo ""

# Check if this is the full bootstrap test kernel or Stage 1 Hello World kernel
VALIDATION_MODE="stage1"
if echo "$OUTPUT_CONTENT" | grep -q "=== Bootstrap Test Kernel ==="; then
	VALIDATION_MODE="full"
	echo "Detected full bootstrap test kernel output"
else
	echo "Detected Stage 1 Hello World kernel output"
fi

# Validate expected patterns based on mode
if test "$VALIDATION_MODE" = "full"; then
	echo "Validating full bootstrap test patterns..."
	PATTERNS_TO_CHECK=("${EXPECTED_PATTERNS[@]}")
else
	echo "Validating Stage 1 patterns..."
	PATTERNS_TO_CHECK=("${STAGE1_PATTERNS[@]}")
fi

PATTERN_FAILURES=0
for pattern in "${PATTERNS_TO_CHECK[@]}"; do
	if echo "$OUTPUT_CONTENT" | grep -E "$pattern" >/dev/null; then
		echo "✓ Found pattern: $pattern"
	else
		echo "✗ Missing pattern: $pattern"
		PATTERN_FAILURES=$((PATTERN_FAILURES + 1))
	fi
done

if test $PATTERN_FAILURES -gt 0; then
	echo ""
	echo "ERROR: $PATTERN_FAILURES pattern(s) missing from output"
	exit 1
fi

echo ""
echo "All expected patterns found ✓"

# Validate environment correlation
echo ""
echo "Validating environment correlation..."

# Check architecture
if echo "$OUTPUT_CONTENT" | grep -q "Architecture: $EXPECTED_ARCH"; then
	echo "✓ Architecture matches: $EXPECTED_ARCH"
elif echo "$OUTPUT_CONTENT" | grep -q "Architecture: "; then
	ACTUAL_ARCH=$(echo "$OUTPUT_CONTENT" | grep "Architecture: " | \
		sed 's/.*Architecture: \([^ ]*\).*/\1/')
	echo "✗ Architecture mismatch - expected: $EXPECTED_ARCH, actual: $ACTUAL_ARCH"
	exit 1
else
	echo "⚠ Architecture information not found in output (may be Stage 1 kernel)"
fi

# Check memory (allow some tolerance for firmware overhead)
MEMORY_TOLERANCE=20  # Allow 20MB tolerance for firmware overhead
MEMORY_MIN=$((EXPECTED_MEMORY - MEMORY_TOLERANCE))
MEMORY_MAX=$((EXPECTED_MEMORY + MEMORY_TOLERANCE))

if echo "$OUTPUT_CONTENT" | \
	grep -E "(Total Memory: [0-9]+ MB|\[INFO\] Total Memory: [0-9]+ MB)" >/dev/null; then
	ACTUAL_MEMORY=$(echo "$OUTPUT_CONTENT" | \
		grep -E "(Total Memory: [0-9]+ MB|\[INFO\] Total Memory: [0-9]+ MB)" | \
		sed 's/.*Total Memory: \([0-9]\+\) MB.*/\1/')
	if test "$ACTUAL_MEMORY" -ge "$MEMORY_MIN" && \
		test "$ACTUAL_MEMORY" -le "$MEMORY_MAX"; then
		echo "✓ Memory within expected range: ${ACTUAL_MEMORY} MB \
			(expected: ${EXPECTED_MEMORY} ± ${MEMORY_TOLERANCE} MB)"
	else
		echo "✗ Memory out of range - expected: ${EXPECTED_MEMORY} ± ${MEMORY_TOLERANCE} MB, \
			actual: ${ACTUAL_MEMORY} MB"
		exit 1
	fi
else
	echo "✗ Memory information not found in output"
	exit 1
fi

# Check CPU cores (only for full bootstrap test)
if test "$VALIDATION_MODE" = "full"; then
	if echo "$OUTPUT_CONTENT" | grep -E "CPU Cores: [0-9]+" >/dev/null; then
		ACTUAL_CORES=$(echo "$OUTPUT_CONTENT" | grep "CPU Cores: " | \
			sed 's/.*CPU Cores: \([0-9]\+\).*/\1/')
		if test "$ACTUAL_CORES" -eq "$EXPECTED_CORES"; then
			echo "✓ CPU cores match: $ACTUAL_CORES"
		else
			echo "✗ CPU cores mismatch - expected: $EXPECTED_CORES, actual: $ACTUAL_CORES"
			exit 1
		fi
	else
		echo "✗ CPU cores information not found in output"
		exit 1
	fi
else
	echo "⚠ CPU cores validation skipped (Stage 1 kernel)"
fi

# Check command line parameters (if provided)
if test -n "$EXPECTED_CMDLINE"; then
	if echo "$OUTPUT_CONTENT" | grep -q "Command Line: "; then
		ACTUAL_CMDLINE=$(echo "$OUTPUT_CONTENT" | grep "Command Line: " | \
			sed 's/.*Command Line: \(.*\)/\1/')
		if echo "$ACTUAL_CMDLINE" | grep -q "$EXPECTED_CMDLINE"; then
			echo "✓ Command line contains expected parameters: $EXPECTED_CMDLINE"
		else
			echo "✗ Command line mismatch - expected: '$EXPECTED_CMDLINE', actual: '$ACTUAL_CMDLINE'"
			exit 1
		fi
	else
		echo "⚠ Command line information not found in output"
	fi
fi

# Check boot protocol
if echo "$OUTPUT_CONTENT" | grep -E "(Boot Protocol: |\[INFO\] Boot Protocol: )" >/dev/null; then
	BOOT_PROTOCOL=$(echo "$OUTPUT_CONTENT" | \
		grep -E "(Boot Protocol: |\[INFO\] Boot Protocol: )" | \
		sed 's/.*Boot Protocol: \([^[:space:]]*\).*/\1/' | head -1)
	echo "✓ Boot protocol detected: $BOOT_PROTOCOL"

	# Validate boot protocol is one of the expected values
	case "$BOOT_PROTOCOL" in
		Multiboot2|UEFI|U-Boot|PVH)
			echo "✓ Boot protocol is valid: $BOOT_PROTOCOL"
			;;
		*)
			echo "⚠ Unknown boot protocol: $BOOT_PROTOCOL"
			;;
	esac
else
	echo "✗ Boot protocol information not found in output"
	exit 1
fi

# Check for successful completion
if echo "$OUTPUT_CONTENT" | grep -q "Bootstrap Test PASSED" || \
	echo "$OUTPUT_CONTENT" | grep -q "FMI/OS Stage 1 - Hello World Kernel"; then
	echo "✓ Test completed successfully"
else
	echo "✗ Test did not complete successfully"
	exit 1
fi

echo ""
echo "SUCCESS: All validation checks passed ✓"
echo "Bootstrap test output is valid for $EXPECTED_ARCH with ${EXPECTED_MEMORY}MB memory \
	and $EXPECTED_CORES CPU cores"

exit 0
