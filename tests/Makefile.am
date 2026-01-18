# Tests Makefile.am for Stage 1

# Test programs
check_PROGRAMS = test_build test_build_properties test_iso_properties

# Basic build test
test_build_SOURCES = test_build.c
test_build_CFLAGS = $(TEST_CFLAGS) -I$(top_srcdir)/include
test_build_LDADD =

# Property-based build test
test_build_properties_SOURCES = test_build_properties.c
test_build_properties_CFLAGS = $(TEST_CFLAGS) -I$(top_srcdir)/include
test_build_properties_LDADD =

# ISO generation property test
test_iso_properties_SOURCES = test_iso_properties.c
test_iso_properties_CFLAGS = $(TEST_CFLAGS) -I$(top_srcdir)/include
test_iso_properties_LDADD =

# Test execution
TESTS = test_build test_build_properties test_iso_properties

# QEMU testing (if available)
if HAVE_QEMU
check-local: qemu-test-stage1 qemu-test-uefi-support bootstrap-validation-tests

qemu-test-stage1:
	@echo "Running Stage 1 QEMU test..."
	cd $(top_builddir) && $(MAKE) qemu-test

# UEFI support smoke tests with different memory configurations
qemu-test-uefi-support:
	@echo "Running UEFI support smoke tests..."
	@echo "Testing UEFI memory map parsing and command line parameter extraction..."
	cd $(top_builddir) && $(MAKE) test-uefi-memory-128mb
	cd $(top_builddir) && $(MAKE) test-uefi-memory-256mb
	cd $(top_builddir) && $(MAKE) test-uefi-memory-512mb
	cd $(top_builddir) && $(MAKE) test-uefi-cmdline-params
	@echo "All UEFI support tests completed"

# Bootstrap validation tests using automated scripts
bootstrap-validation-tests:
	@echo "Running bootstrap validation tests..."
	cd $(top_builddir) && $(MAKE) qemu-test-quick
	@echo "Bootstrap validation tests completed"

# Comprehensive bootstrap test suite
bootstrap-test-comprehensive:
	@echo "Running comprehensive bootstrap test suite..."
	cd $(top_builddir) && $(MAKE) qemu-test-comprehensive

# Memory detection validation tests
bootstrap-test-memory:
	@echo "Running memory detection validation tests..."
	cd $(top_builddir) && $(MAKE) qemu-test-memory

# x86_64-specific validation tests
bootstrap-test-x86_64:
	@echo "Running x86_64-specific validation tests..."
	cd $(top_builddir) && $(MAKE) qemu-test-x86_64
else
check-local:
	@echo "QEMU not available - skipping QEMU tests"
endif

.PHONY: check-local qemu-test-stage1 qemu-test-uefi-support bootstrap-validation-tests \
	bootstrap-test-comprehensive bootstrap-test-memory bootstrap-test-x86_64
