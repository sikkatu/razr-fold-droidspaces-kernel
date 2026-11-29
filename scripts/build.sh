#!/usr/bin/env bash
# Build the canoe (Razr Fold 2026 / blanc) kernel, build W3WBS36.36-123-2-1, with Droidspaces options.
# Derived from zorrobyte/razr-fold-2026-kernel-build. With DROIDSPACES=0 this builds a kernel whose exported
# symbol CRCs match all 431 stock modules (logs/phase10-crc-pristine.txt).
#
# Two steps, matching Moto's own flow:
#   1. build/kernel/build_kernel_product.sh <product> canoe <variant>  — generates
#      soc-repo/moto_product.bzl (mmi_product_name/type + build_target/variant). This file is NOT
#      in the published tree; without it the canoe target can't select the blanc product. The
#      wrapper has NO shebang and hardcodes the relative path 'kernel_platform/soc-repo', so it
#      MUST be run with bash from WORKDIR (the parent of kernel_platform).
#   2. soc-repo/build_with_bazel.py -t canoe <variant>  — the actual kleaf/bazel build.
#
#   variant: perf (pristine baseline that MUST boot first) | consolidate (dev, KMI enforcement off)
# Output dist: out/msm-kernel-canoe-<variant>/dist/  (Image, *.dtb, *.dtbo, vendor_dlkm.img, modules).
set -euo pipefail

VARIANT="${1:-perf}"
WORKDIR="${2:-$HOME/kp-canoe}"
PRODUCT="${PRODUCT:-blanc_g}"      # -> mmi_product_name=blanc, mmi_product_type=g
KP="$WORKDIR/kernel_platform"
HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 0) Droidspaces enablement (container kernel options only; no extra drivers).
#   (a) configs/droidspaces.fragment -> attached to the BASE //common:kernel_aarch64 as a
#       pre_defconfig_fragment (these are core-kernel options; vendor modules link against BASE symvers).
#   (b) check_defconfig="disabled" (savedefconfig would otherwise reject the added options).
#   (c) EXPORT_SYMBOL(put_ipc_ns/init_ipc_ns): with IPC_NS=y rust_binder.ko needs them.
#   (d) task_struct kABI patch (default DS_KABI=ds, the upstream Droidspaces patch for GKI 6.12): the two
#       SysV IPC members move into the 28-byte alignment hole before task_struct.se, inside unions named
#       __kabi_ignored_*, so the layout and the C kABI CRCs that the stock vendor modules were built
#       against stay identical (logs/phase7-*, phase8-abi). DS_KABI=reloc|use are older, unused variants.
#   (e) scripts/rust-compat.py: the prebuilt rust_binder.ko imports Rust symbols whose names/CRCs come from
#       the Rust bindings. It hides SYSVIPC from bindgen (#undef in bindings_helper.h) and builds
#       rust_helper_from_kuid also with USER_NS=y. RUST_COMPAT=0 skips it (to compare). It aborts BEFORE
#       the long build if its anchors are not found in the tree.
# Idempotent. Set DROIDSPACES=0 to build a pristine kernel (use this first to test the toolchain/ABI).
if [ "${DROIDSPACES:-1}" = "1" ]; then
	cp -f "$HARNESS_DIR/configs/droidspaces.fragment" "$KP/common/arch/arm64/configs/droidspaces.fragment"
	grep -q 'droidspaces.fragment' "$KP/common/BUILD.bazel" || \
		sed -i 's#^\(    name = "kernel_aarch64",\)$#\1\n    check_defconfig = "disabled",\n    pre_defconfig_fragments = ["arch/arm64/configs/droidspaces.fragment"],#' "$KP/common/BUILD.bazel"
	grep -q 'droidspaces.fragment' "$KP/common/BUILD.bazel" || { echo "!! failed to attach fragment to common/BUILD.bazel (anchor not found)"; exit 1; }
	grep -q 'EXPORT_SYMBOL(put_ipc_ns)' "$KP/common/ipc/namespace.c" || \
		echo 'EXPORT_SYMBOL(put_ipc_ns);' >> "$KP/common/ipc/namespace.c"
	grep -q 'EXPORT_SYMBOL(init_ipc_ns)' "$KP/common/ipc/msgutil.c" || \
		echo 'EXPORT_SYMBOL(init_ipc_ns);' >> "$KP/common/ipc/msgutil.c"
	# DS_KABI=ds (default): upstream Droidspaces patch (fits in the 28-byte hole before task_struct.se).
	# DS_KABI=reloc: sysvsem/sysvshm moved into the reserved slots as plain members.
	# DS_KABI=use: same slots through ANDROID_KABI_USE (also keeps the kABI type description unchanged).
	# Try "use" if scripts/check-modules.py reports CRC mismatches caused by task_struct.
	case "${DS_KABI:-ds}" in
		reloc) KP_PATCH=task_struct-sysvipc-kabi.patch ;;
		use)   KP_PATCH=task_struct-sysvipc-kabi-use.patch ;;
		ds)    KP_PATCH=droidspaces-upstream-6.12-sysvipc.patch ;;   # the patch the Droidspaces docs name for GKI 6.12+
		*) echo "DS_KABI must be reloc, use or ds"; exit 1 ;;
	esac
	grep -qE 'droidspaces: sysvsem/sysvshm|__kabi_ignored_0' "$KP/common/include/linux/sched.h" || \
		patch -p1 -d "$KP/common" < "$HARNESS_DIR/patches/droidspaces/$KP_PATCH"
	if [ "${RUST_COMPAT:-1}" = "1" ]; then
		python3 -I "$HARNESS_DIR/scripts/rust-compat.py" "$KP/common" || { echo "!! rust-compat failed, not building"; exit 1; }
	fi
	# OPT-IN ONLY: force-load stock modules despite CRC mismatch. Dangerous; off by default.
	if [ "${FORCE_LOAD_MODULES:-0}" = "1" ]; then
		VER="$KP/common/kernel/module/version.c"
		grep -q 'force-load' "$VER" || \
			sed -i '/disagrees about version of symbol/{n;s|return 0;|return 1; /* force-load */|}' "$VER"
		echo "!! FORCE_LOAD_MODULES=1: module CRC checks are bypassed"
	fi
	echo ">> droidspaces: fragment + ns exports + task_struct kABI patch + rust compat (RUST_COMPAT=${RUST_COMPAT:-1}) applied"
fi

# 1a) generate soc-repo/moto_product.bzl  (run from WORKDIR; wrapper paths are relative to it)
cd "$WORKDIR"
echo ">> generating moto_product.bzl via build_kernel_product.sh $PRODUCT canoe $VARIANT"
bash ./kernel_platform/build/kernel/build_kernel_product.sh "$PRODUCT" canoe "$VARIANT"
echo ">> moto_product.bzl:"; cat "$KP/soc-repo/moto_product.bzl" 2>/dev/null | sed 's/^/     /'

# 1b) generate configs/ext_config/moto_{perf,consolidate}_config.bzl from the .config fragments.
# canoe.bzl loads BOTH, so both are required even for a perf build. Args: <arch> <variant> <product>.
echo ">> generating ext_config .bzl via build_defconfig.sh canoe $VARIANT $PRODUCT"
bash ./kernel_platform/build/kernel/build_defconfig.sh canoe "$VARIANT" "$PRODUCT"
# build_defconfig.sh ends with `cd kernel_platform && ln -fs ../motorola`; since our motorola/ is a
# real synced dir, that creates a self-referential motorola/motorola symlink — remove it so Bazel's
# package globbing doesn't hit an infinite symlink loop.
rm -f "$KP/motorola/motorola"

# build_with_bazel.py symlinks build/msm_kernel_extensions.bzl and loads it as //build:...,
# so build/ must be a Bazel package. Nothing in the manifest owns the bare build/ dir, so ensure
# an (empty) BUILD file exists — the loader just needs the package to be present.
[ -f "$KP/build/BUILD.bazel" ] || : > "$KP/build/BUILD.bazel"

# build_with_bazel.py points bazel --output_user_root at soc-repo/bazel-cache (in-tree). The target
# query would then recurse into bazel's own execroot and fail loading external repos' test .bzl files
# (+ "infinite symlink expansion"). Exclude the cache from package scanning via .bazelignore (at the
# workspace root = kernel_platform). Idempotent.
BZI="$KP/.bazelignore"; touch "$BZI"
grep -qxF "soc-repo/bazel-cache" "$BZI" || echo "soc-repo/bazel-cache" >> "$BZI"

# dtc repo: the kleaf_local_repository rule uses soc-repo/BUILD.dtc as the dtc repo's build_file, but
# Moto's soc-repo ships a STALE BUILD.dtc that mismatches the published qcom-dtc source (it references
# version_non_gen.h and fdtoverlaymerge.c, neither of which exist). kernel-external-dtc ships its OWN
# correct BUILD.bazel (version_gen_header genrule; fdtget/fdtput/fdtdump/fdtoverlay — matching the
# actual sources). Use our vendored copy of that as the build_file, and remove the source's BUILD.bazel
# so the repo rule's readdir doesn't collide with the build_file symlink ("File exists").
cp -f "$HARNESS_DIR/configs/qcom-dtc-BUILD.bazel" "$KP/soc-repo/BUILD.dtc"
rm -f "$KP/external/qcom-dtc/BUILD.bazel"

# Moto's soc-repo/device.bazelrc holds REQUIRED device flags (allow_ddk_unsafe_headers +
# user_ddk_unsafe_headers=//soc-repo:unsafe_headers_qcom_group so vendor modules can include private
# kernel headers like drivers/base/regmap/internal.h; socrepo/qtisocrepo=true; check_visibility=false;
# JVM heap) — but nothing in this build flow loads it. Append it to a bazelrc kleaf DOES load
# (local.bazelrc, restored by --force-sync each run so this stays a single append).
# local.bazelrc isn't reset by repo sync (appends would accumulate across runs), so git-restore it to
# the pristine tracked version first, then append once. Drop the qtisocrepo lines: they reference
# //build/qcom_build_extensions, a package Moto never published, and nothing uses qtisocrepo.
git -C "$KP/build/kernel" checkout -- kleaf/bazelrc/local.bazelrc 2>/dev/null || true
grep -v "qcom_build_extensions" "$KP/soc-repo/device.bazelrc" >> "$KP/build/kernel/kleaf/bazelrc/local.bazelrc"

# carrier-channel-ids.dtsi in the dts tree is a symlink into motorola/kernel/modules, but its relative
# path (../../../../../motorola) is BROKEN in this layout (resolves to soc-repo/arch/motorola, which
# doesn't exist) — hence the DTB build's "file not found". Replace it with the real file from its
# actual location so it stages in the dtstree sandbox. set-e-safe; sync restores the symlink each run.
cds="$KP/soc-repo/arch/arm64/boot/dts/vendor/qcom/carrier-channel-ids.dtsi"
cds_real="$KP/motorola/kernel/modules/drivers/channel_id/carrier-channel-ids.dtsi"
if [ -L "$cds" ] && [ -f "$cds_real" ]; then rm -f "$cds"; cp -f "$cds_real" "$cds"; fi

# 2) build. KLEAF_USE_KLEAF_LOCALVERSION reproduces Moto's stock vermagic stamp.
cd "$KP/soc-repo"
# Skip the dtc TOOL dist (canoe_perf_dtc_dist): soc-repo/BUILD.bazel references @dtc//:fdtoverlaymerge,
# but Moto never published fdtoverlaymerge.c, so that dist is unbuildable from OSS. The kernel
# (canoe_perf_dist) only needs the dtc COMPILER, which builds fine. build_with_bazel.py's --skip both
# filters the target AND adds an undefined --//soc-repo:skip_<x>=true flag; patch it to treat 'dtc'
# like 'abi' (filter only, no flag). Idempotent-ish (sed no-ops if already patched / restored by sync).
sed -i "s/for s in self.skip_list if s != 'abi'/for s in self.skip_list if s not in ('abi', 'dtc')/" build_with_bazel.py
echo ">> building canoe $VARIANT (skip abl + dtc tool dist)"
export KLEAF_USE_KLEAF_LOCALVERSION=true
python3 build_with_bazel.py -t canoe "$VARIANT" --skip abl --skip dtc --notrim

DIST="$KP/out/msm-kernel-canoe-$VARIANT/dist"
echo; echo ">> dist: $DIST"
ls -la "$DIST"/Image "$DIST"/*.img 2>/dev/null || true
echo; echo ">> vermagic (stock on phone: 6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k):"
grep -a -o -m1 '6\.12\.38-android16[-0-9a-z]*' "$DIST/Image" 2>/dev/null || echo "   (version string not found in $DIST/Image)"
