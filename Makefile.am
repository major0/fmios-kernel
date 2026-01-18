# Top-level Makefile.am for FMI/OS Stage 1

# Subdirectories to build in order
SUBDIRS = include lib arch/x86_64 kernel tests

# Architecture symlink management for Stage 1 (x86_64 only)
all-local: fmios.iso
	@echo "Setting up architecture symlinks for x86_64..."
	@test -d include || mkdir -p include
	@test -d lib || mkdir -p lib
	@test -L include/arch || $(LN_S) ../arch/x86_64/include include/arch
	@test -L lib/arch || $(LN_S) ../arch/x86_64/lib lib/arch

clean-local:
	@echo "Cleaning architecture symlinks..."
	rm -f include/arch lib/arch
	rm -f fmios.iso grub.cfg
	rm -rf isodir

distclean-local: clean-local

# QEMU testing support for Multiboot2 format with GRUB
if HAVE_QEMU
if HAVE_GRUB
if ENABLE_MULTIBOOT2
qemu-test: fmios.iso
	@echo "Running QEMU test with Multiboot2 kernel via GRUB..."
	@echo "Stage 1: Testing kernel boot and basic execution..."
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 256 1 bios

qemu-test-quick: fmios.iso
	@echo "Running quick bootstrap smoke test..."
	@$(top_srcdir)/scripts/run-bootstrap-tests.sh quick

qemu-test-comprehensive: fmios.iso
	@echo "Running comprehensive bootstrap test suite..."
	@$(top_srcdir)/scripts/run-bootstrap-tests.sh all

qemu-test-x86_64: fmios.iso
	@echo "Running x86_64-specific bootstrap tests..."
	@$(top_srcdir)/scripts/run-bootstrap-tests.sh x86_64

qemu-test-memory: fmios.iso
	@echo "Running memory detection tests..."
	@$(top_srcdir)/scripts/run-bootstrap-tests.sh memory
else
qemu-test qemu-test-quick qemu-test-comprehensive qemu-test-x86_64 qemu-test-memory:
	@echo "Multiboot2 support disabled - cannot run GRUB-based test"
	@echo "Use --enable-multiboot2 to enable Multiboot2 support"
endif
else
qemu-test qemu-test-quick qemu-test-comprehensive qemu-test-x86_64 qemu-test-memory:
	@echo "GRUB not available - cannot create ISO for Multiboot2 testing"
	@echo "Install grub-mkrescue and xorriso to enable ISO generation"
endif
else
qemu-test qemu-test-quick qemu-test-comprehensive qemu-test-x86_64 qemu-test-memory:
	@echo "QEMU not available - skipping test"
endif

# UEFI testing support using GRUB with OVMF firmware
if HAVE_QEMU
if HAVE_GRUB
qemu-test-uefi: fmios.iso
	@echo "Running UEFI bootstrap tests..."
	@$(top_srcdir)/scripts/run-bootstrap-tests.sh uefi

qemu-test-uefi-quick: fmios.iso
	@echo "Running quick UEFI bootstrap test..."
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 256 1 uefi

# UEFI memory map parsing tests with different memory configurations
test-uefi-memory-128mb: fmios.iso
	@echo "Testing UEFI memory detection with 128MB..."
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 128 1 uefi

test-uefi-memory-256mb: fmios.iso
	@echo "Testing UEFI memory detection with 256MB..."
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 256 1 uefi

test-uefi-memory-512mb: fmios.iso
	@echo "Testing UEFI memory detection with 512MB..."
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 512 1 uefi

# UEFI command line parameter extraction test
test-uefi-cmdline-params: grub-cmdline.cfg
	@echo "Testing UEFI command line parameter extraction..."
	@$(MAKE) fmios-cmdline.iso
	@$(top_srcdir)/scripts/qemu-bootstrap-test.sh x86_64 256 1 cmdline
else
qemu-test-uefi test-uefi-memory-128mb test-uefi-memory-256mb test-uefi-memory-512mb test-uefi-cmdline-params:
	@echo "GRUB not available - cannot test GRUB-UEFI boot"
	@echo "Install grub-mkrescue and xorriso to enable UEFI testing"
endif
else
qemu-test-uefi test-uefi-memory-128mb test-uefi-memory-256mb test-uefi-memory-512mb test-uefi-cmdline-params:
	@echo "QEMU not available - skipping UEFI test"
endif

# ISO generation with GRUB for Multiboot2
if HAVE_GRUB
if ENABLE_MULTIBOOT2
fmios.iso: kernel/fmi-kernel grub.cfg
	@echo "Creating ISO image with GRUB bootloader..."
	@mkdir -p isodir/boot/grub
	@cp kernel/fmi-kernel isodir/boot/
	@cp grub.cfg isodir/boot/grub/
	@grub-mkrescue -o fmios.iso isodir
	@rm -rf isodir
else
fmios.iso:
	@echo "Multiboot2 support disabled - cannot create GRUB ISO"
	@echo "Use --enable-multiboot2 to enable ISO generation"
	@exit 1
endif
else
fmios.iso:
	@echo "GRUB not available - cannot create ISO"
	@echo "Install grub-mkrescue and xorriso to enable ISO generation"
	@exit 1
endif

# GRUB configuration file
if ENABLE_MULTIBOOT2
grub.cfg:
	@echo "Creating GRUB configuration..."
	@echo 'set timeout=1' > grub.cfg
	@echo 'set default=0' >> grub.cfg
	@echo 'menuentry "FMI/OS Kernel" {' >> grub.cfg
	@echo '    multiboot2 /boot/fmi-kernel' >> grub.cfg
	@echo '    boot' >> grub.cfg
	@echo '}' >> grub.cfg

# GRUB configuration file with command line parameters for testing
grub-cmdline.cfg:
	@echo "Creating GRUB configuration with command line parameters..."
	@echo 'set timeout=1' > grub-cmdline.cfg
	@echo 'set default=0' >> grub-cmdline.cfg
	@echo 'menuentry "FMI/OS Kernel with Parameters" {' >> grub-cmdline.cfg
	@echo '    multiboot2 /boot/fmi-kernel console=ttyS0,115200 debug=1 test=uefi' >> grub-cmdline.cfg
	@echo '    boot' >> grub-cmdline.cfg
	@echo '}' >> grub-cmdline.cfg

# Command line test ISO
fmios-cmdline.iso: kernel/fmi-kernel grub-cmdline.cfg
	@echo "Creating command line test ISO with GRUB bootloader..."
	@mkdir -p isodir-cmdline/boot/grub
	@cp kernel/fmi-kernel isodir-cmdline/boot/
	@cp grub-cmdline.cfg isodir-cmdline/boot/grub/grub.cfg
	@grub-mkrescue -o fmios-cmdline.iso isodir-cmdline
	@rm -rf isodir-cmdline
else
grub.cfg grub-cmdline.cfg:
	@echo "Multiboot2 support disabled - cannot create GRUB configuration"
	@exit 1
endif

# Make qemu-test and ISO generation available as targets
.PHONY: qemu-test qemu-test-quick qemu-test-comprehensive qemu-test-x86_64 qemu-test-memory \
	qemu-test-uefi qemu-test-uefi-quick test-uefi-memory-128mb test-uefi-memory-256mb \
	test-uefi-memory-512mb test-uefi-cmdline-params fmios.iso fmios-cmdline.iso

# Distribution files
EXTRA_DIST = \
	README.md \
	LICENSE.txt \
	scripts/ \
	.kiro/ \
	.clang-format \
	.editorconfig \
	.gitignore \
	.pre-commit-config.yaml

# Configure-generated files that should be cleaned
CLEANFILES = include/arch lib/arch fmios.iso grub.cfg grub-cmdline.cfg fmios-cmdline.iso \
	bootstrap_*.log serial.log uefi_*.log

# Ensure proper build order
kernel: include lib arch/x86_64
tests: kernel
